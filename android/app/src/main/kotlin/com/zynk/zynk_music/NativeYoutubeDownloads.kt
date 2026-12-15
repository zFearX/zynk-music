package com.zynk.zynk_music

import android.content.Context
import android.os.Handler
import android.os.Build
import android.util.Log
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
            logFailure(error)
            cancel(job)
            true
        }
    }
    private val worker = Executors.newSingleThreadExecutor { action ->
        Thread(readerGroup, action, "ZynkDownloadWorker")
    }
    private var initialized = false

    init {
        // Remove reports retained by earlier support builds; no new reports are collected.
        downloadFailureBoundary({
            if (Build.VERSION.SDK_INT >= 24) app.deleteSharedPreferences("zynk-download-diagnostics")
            Unit
        }, { error -> logFailure(error) })
        channel.setMethodCallHandler { call, result ->
            downloadFailureBoundary({
            when (call.method) {
                "download" -> {
                    val id = call.argument<String>("videoId") ?: ""
                    val jobId = call.argument<String>("jobId") ?: ""
                    if (!id.matches(Regex("[A-Za-z0-9_-]{11}")) || !jobId.matches(Regex("[a-zA-Z0-9-]{1,64}"))) {
                        result.error("invalid_id", "Identificador de download inválido.", null)
                    } else if (active != null) {
                        result.error("busy", "Já existe um download em andamento.", null)
                    } else {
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

        YoutubeDL.init(app)

        FFmpeg.init(app)
        installCompatibleCodecs()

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
                    { error -> logFailure(error) })
            }
        }, { error -> logFailure(error) })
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

            YoutubeDL.execute(request, job.id, false) { progress, _, _ ->
                // This callback runs on the library's own reader thread, outside
                // the download worker's failure boundary.
                downloadFailureBoundary({
                if (!job.cancelled.get() && !closed.get()) main.post {
                    downloadFailureBoundary({
                        if (!closed.get()) channel.invokeMethod("progress", mapOf("jobId" to job.id, "percent" to progress.coerceIn(0f, 100f)))
                    }, { error -> logFailure(error) })
                }
                }, { error -> logFailure(error) })
            }
            if (job.cancelled.get()) throw YoutubeDL.CanceledException()
            val output = File(directory, "audio.mp3")
            check(output.exists() && output.length() in 1..33554432L) { "Áudio indisponível ou acima do limite de 32 MB." }
            keepFile = true

            main.post {
                downloadFailureBoundary({ if (!closed.get()) result.success(output.absolutePath) },
                    { error -> logFailure(error) })
            }
        }, { error ->
            val readerError = job.readerFailure.get()
            reportFailure(result, readerError ?: error, job.cancelled.get() && readerError == null)
        })
        downloadFailureBoundary({
            timeout?.cancel(false)
            if (!keepFile) directory.deleteRecursively()
            main.post { if (active?.id == job.id) active = null }
        }, { error -> logFailure(error) })
    }

    private fun reportFailure(result: MethodChannel.Result, error: Throwable, cancelled: Boolean) {
        logFailure(error)
            val raw = error.message ?: ""
            val message = when {
                cancelled -> "Download cancelado."
                error is LinkageError -> "Falha ao carregar o motor de download (${error.javaClass.simpleName}). Atualize o aplicativo."
                raw.contains("429") || raw.contains("Too Many Requests", true) -> "O YouTube limitou temporariamente esta conexão. Aguarde antes de tentar novamente."
                raw.contains("403") || raw.contains("Sign in", true) -> "O YouTube não autorizou o download nesta conexão."
                else -> "Não foi possível baixar o áudio. Confira a conexão e a disponibilidade do vídeo."
            }
            main.post {
                downloadFailureBoundary({
                    if (!closed.get()) result.error(if (cancelled) "cancelled" else "download_failed", message, error.javaClass.simpleName)
                }, { replyError -> logFailure(replyError) })
            }
    }

    private fun logFailure(error: Throwable) {
        Log.e("ZynkDownload", "Download failed", error)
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
