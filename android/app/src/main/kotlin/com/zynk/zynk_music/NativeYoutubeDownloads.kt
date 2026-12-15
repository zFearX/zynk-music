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
import java.util.concurrent.atomic.AtomicBoolean

class NativeYoutubeDownloads(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "zynk/downloads")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val watchdog = Executors.newSingleThreadScheduledExecutor()
    private var active: Job? = null
    private data class Job(val id: String, val cancelled: AtomicBoolean = AtomicBoolean(false))
    private var initialized = false

    init {
        channel.setMethodCallHandler { call, result ->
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
        }
    }

    @Synchronized
    private fun initialize() {
        if (initialized) return
        YoutubeDL.init(app)
        FFmpeg.init(app)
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

    private fun cancel(job: Job) {
        job.cancelled.set(true)
        YoutubeDL.destroyProcessById(job.id)
    }

    private fun download(job: Job, videoId: String, result: MethodChannel.Result) {
        val directory = File(app.cacheDir, "zynk-youtube/${job.id}")
        var keepFile = false
        val timeout = watchdog.schedule({ cancel(job) }, 4, TimeUnit.MINUTES)
        try {
            initialize()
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
                if (job.cancelled.get()) YoutubeDL.destroyProcessById(job.id)
                else main.post { channel.invokeMethod("progress", mapOf("jobId" to job.id, "percent" to progress)) }
            }
            if (job.cancelled.get()) throw YoutubeDL.CanceledException()
            val output = File(directory, "audio.mp3")
            check(output.exists() && output.length() in 1..33554432L) { "Áudio indisponível ou acima do limite de 32 MB." }
            keepFile = true
            main.post { result.success(output.absolutePath) }
        } catch (error: Exception) {
            val raw = error.message ?: ""
            val message = when {
                job.cancelled.get() -> "Download cancelado."
                raw.contains("429") || raw.contains("Too Many Requests", true) -> "O YouTube limitou temporariamente esta conexão. Aguarde antes de tentar novamente."
                raw.contains("403") || raw.contains("Sign in", true) -> "O YouTube não autorizou o download nesta conexão."
                else -> "Não foi possível baixar o áudio. Confira a conexão e a disponibilidade do vídeo."
            }
            main.post { result.error(if (job.cancelled.get()) "cancelled" else "download_failed", message, null) }
        } finally {
            timeout.cancel(false)
            if (!keepFile) directory.deleteRecursively()
            main.post { if (active?.id == job.id) active = null }
        }
    }

    fun close() {
        active?.let { cancel(it) }
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
        watchdog.shutdownNow()
    }
}
