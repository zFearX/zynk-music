package com.zynk.zynk_music

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

class NativeYoutubeDownloads(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "zynk/downloads")
    private val main = Handler(Looper.getMainLooper())
    private val watchdog = Executors.newSingleThreadScheduledExecutor()
    private val canceller = Executors.newSingleThreadExecutor()
    private val diagnostics = DownloadDiagnostics(app)
    private val closed = AtomicBoolean(false)
    @Volatile private var active: Job? = null
    private data class Job(
        val id: String,
        val cancelled: AtomicBoolean = AtomicBoolean(false),
        val readerFailure: AtomicReference<Throwable?> = AtomicReference(null)
    )
    private val readerGroup = DownloadThreadGroup(Thread.currentThread().threadGroup!!) { _, error ->
        val job = active
        if (job == null || closed.get()) false else {
            job.readerFailure.compareAndSet(null, error)
            diagnostics.failure(error)
            cancel(job)
            true
        }
    }
    private val worker = Executors.newSingleThreadExecutor { action ->
        Thread(readerGroup, action, "ZynkDownloadWorker")
    }
    private var initialized = false

    init {
        diagnostics.installCrashRecorder()
        channel.setMethodCallHandler { call, result ->
            downloadFailureBoundary({
            when (call.method) {
                "diagnostics" -> result.success(diagnostics.report())
                "recordStage" -> {
                    diagnostics.stage(call.argument<String>("stage") ?: "unknown")
                    result.success(null)
                }
                "download" -> {
                    val id = call.argument<String>("videoId") ?: ""
                    val jobId = call.argument<String>("jobId") ?: ""
                    if (!id.matches(Regex("[A-Za-z0-9_-]{11}")) || !jobId.matches(Regex("[a-zA-Z0-9-]{1,64}"))) {
                        result.error("invalid_id", "Identificador de download inválido.", null)
                    } else if (active != null) {
                        result.error("busy", "Já existe um download em andamento.", null)
                    } else {
                        diagnostics.begin()
                        val job = Job(jobId)
                        active = job
                        worker.execute { download(job, id, result) }
                    }
                }
                "cancel" -> {
                    active?.takeIf { it.id == call.argument<String>("jobId") }?.let { cancel(it) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
            }, { error -> reportFailure(result, error, false) })
        }
    }

    @Synchronized
    internal fun initialize() {
        if (initialized) return
        diagnostics.stage("initializing_python")
        YoutubeDL.init(app)
        diagnostics.stage("initializing_ffmpeg")
        FFmpeg.init(app)
        installCompatibleCodecs()
        diagnostics.stage("installing_engine")
        // Replace only our bundled engine when its pinned version changes.
        val engineDir = File(app.noBackupFilesDir, "${YoutubeDL.baseName}/${YoutubeDL.ytdlpDirName}")
        engineDir.mkdirs()
        val engine = File(engineDir, YoutubeDL.ytdlpBin)
        val expected = "64dc23fcd1838b1c085d20b4e60c63add7d8847f93348f58f28dc91ddf9a07cf"
        val prefs = app.getSharedPreferences("zynk-download-engine", Context.MODE_PRIVATE)
        if (prefs.getString("sha256", "") != expected || !engine.exists()) {
            val bytes = app.resources.openRawResource(R.raw.zynk_ytdlp_engine).use { it.readBytes() }
            val actual = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
            check(actual == expected) { "Falha na verificação do motor de download." }
            val partial = File(engineDir, "zynk-engine.part")
            partial.writeBytes(bytes)
            check(partial.renameTo(engine)) { "Não foi possível instalar o motor de download." }
            prefs.edit().putString("sha256", expected).apply()
        }
        initialized = true
    }

    private fun installCompatibleCodecs() {
        diagnostics.stage("repairing_ffmpeg_runtime")
        val source = File(app.applicationInfo.nativeLibraryDir)
        val destination = File(app.noBackupFilesDir, "youtubedl-android/packages/ffmpeg/usr/lib")
        check(destination.isDirectory) { "FFmpeg runtime directory is missing" }
        // Replace only our app-private extracted runtime. The APK/NDK stay intact.
        for (name in listOf("libc++_shared.so", "libsharpyuv.so", "libwebp.so", "libwebpdecoder.so", "libwebpdemux.so", "libwebpmux.so")) {
            val input = File(source, name)
            check(input.isFile && input.length() > 0) { "Missing packaged download dependency: $name" }
            val partial = File(destination, "zynk-$name.part")
            input.inputStream().use { src -> partial.outputStream().use { dst -> src.copyTo(dst) } }
            check(partial.renameTo(File(destination, name))) { "Could not install download dependency: $name" }
        }
    }

    private fun cancel(job: Job) {
        if (!job.cancelled.compareAndSet(false, true)) return
        // The wrapper waits for child processes; never run that on the UI thread.
        downloadFailureBoundary({
            canceller.execute {
                downloadFailureBoundary({ YoutubeDL.destroyProcessById(job.id); Unit },
                    { error -> diagnostics.failure(error) })
            }
        }, { error -> diagnostics.failure(error) })
    }

    private fun download(job: Job, videoId: String, result: MethodChannel.Result) {
        val directory = File(app.cacheDir, "zynk-youtube/${job.id}")
        var keepFile = false
        var timeout: ScheduledFuture<*>? = null
        downloadFailureBoundary({
            timeout = watchdog.schedule({ cancel(job) }, 4, TimeUnit.MINUTES)
            initialize()
            job.readerFailure.get()?.let { throw it }
            if (job.cancelled.get()) throw YoutubeDL.CanceledException()
            check(directory.mkdirs()) { "Não foi possível criar a pasta temporária." }
            val request = YoutubeDLRequest("https://www.youtube.com/watch?v=$videoId")
            request.addOption("--ignore-config").addOption("--no-playlist").addOption("--newline")
            request.addOption("--socket-timeout", 20).addOption("--retries", 1).addOption("--extractor-retries", 1)
            request.addOption("--sleep-requests", "1.5").addOption("--max-filesize", 33554432)
            request.addOption("--match-filter", "duration <= 1200 & !is_live")
            request.addOption("-f", "bestaudio/best").addOption("-x").addOption("--audio-format", "mp3")
            request.addOption("--audio-quality", "192K").addOption("-o", File(directory, "audio.%(ext)s").absolutePath)
            diagnostics.stage("extracting_audio")
            var converting = false
            YoutubeDL.execute(request, job.id, false) { progress, _, line ->
                // This callback runs on the library's own reader thread, outside
                // the download worker's failure boundary.
                downloadFailureBoundary({
                diagnostics.engineLine(line)
                if (!converting && (line.startsWith("[ExtractAudio]") || line.startsWith("[ffmpeg]"))) {
                    converting = true
                    diagnostics.stage("converting_mp3")
                }
                if (!job.cancelled.get() && !closed.get()) main.post {
                    downloadFailureBoundary({
                        if (!closed.get()) channel.invokeMethod("progress", mapOf("jobId" to job.id, "percent" to progress.coerceIn(0f, 100f)))
                    }, { error -> diagnostics.failure(error) })
                }
                }, { error -> diagnostics.failure(error) })
            }
            if (job.cancelled.get()) throw YoutubeDL.CanceledException()
            val output = File(directory, "audio.mp3")
            check(output.exists() && output.length() in 1..33554432L) { "Áudio indisponível ou acima do limite de 32 MB." }
            keepFile = true
            diagnostics.stage("mp3_ready")
            main.post {
                downloadFailureBoundary({ if (!closed.get()) result.success(output.absolutePath) },
                    { error -> diagnostics.failure(error) })
            }
        }, { error ->
            val readerError = job.readerFailure.get()
            reportFailure(result, readerError ?: error, job.cancelled.get() && readerError == null)
        })
        downloadFailureBoundary({
            timeout?.cancel(false)
            if (!keepFile) directory.deleteRecursively()
            main.post { if (active?.id == job.id) active = null }
        }, { error -> diagnostics.failure(error) })
    }

    private fun reportFailure(result: MethodChannel.Result, error: Throwable, cancelled: Boolean) {
        diagnostics.failure(error)
            val raw = error.message ?: ""
            val message = when {
                cancelled -> "Download cancelado."
                error is LinkageError -> "Falha ao carregar o motor de download (${error.javaClass.simpleName}). Copie o diagnóstico para identificar a incompatibilidade."
                raw.contains("429") || raw.contains("Too Many Requests", true) -> "O YouTube limitou temporariamente esta conexão. Aguarde antes de tentar novamente."
                raw.contains("403") || raw.contains("Sign in", true) -> "O YouTube não autorizou o download nesta conexão."
                else -> "Não foi possível baixar o áudio. Confira a conexão e a disponibilidade do vídeo."
            }
            main.post {
                downloadFailureBoundary({
                    if (!closed.get()) result.error(if (cancelled) "cancelled" else "download_failed", message, error.javaClass.simpleName)
                }, { replyError -> diagnostics.failure(replyError) })
            }
    }

    fun close() {
        if (!closed.compareAndSet(false, true)) return
        active?.let { cancel(it) }
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
        watchdog.shutdownNow()
        canceller.shutdown()
    }
}
