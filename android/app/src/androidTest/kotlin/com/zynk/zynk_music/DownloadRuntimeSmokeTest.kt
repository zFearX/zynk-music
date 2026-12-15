package com.zynk.zynk_music

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class DownloadRuntimeSmokeTest {
    // The native runtime does not need Flutter or a running player to be tested.
    private class Messenger : BinaryMessenger {
        override fun send(channel: String, message: ByteBuffer?) {}
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }

    @Test(timeout = 180000) fun initializesPinnedEngineAndConvertsRealAudioOnAndroid() {
        val app = InstrumentationRegistry.getInstrumentation().targetContext
        val bridge = NativeYoutubeDownloads(app, Messenger())
        val work = File(app.cacheDir, "download-smoke-${System.nanoTime()}")
        assertTrue(work.mkdirs())
        try {
            bridge.initialize()
            val version = YoutubeDL.execute(YoutubeDLRequest("").addOption("--version"), "smoke-version", false, null)
            assertTrue(version.out.contains("2026.12.12"))
            val frames = 8000
            val wav = ByteBuffer.allocate(44 + frames * 2).order(ByteOrder.LITTLE_ENDIAN)
            wav.put("RIFF".toByteArray()).putInt(36 + frames * 2).put("WAVEfmt ".toByteArray())
            wav.putInt(16).putShort(1).putShort(1).putInt(8000).putInt(16000).putShort(2).putShort(16)
            wav.put("data".toByteArray()).putInt(frames * 2)
            repeat(frames) { wav.putShort((kotlin.math.sin(it * 2 * Math.PI * 440 / 8000) * 3000).toInt().toShort()) }
            val source = File(work, "input.wav").apply { writeBytes(wav.array()) }
            val request = YoutubeDLRequest(android.net.Uri.fromFile(source).toString())
                .addOption("--enable-file-urls").addOption("--ignore-config").addOption("-x")
                .addOption("--audio-format", "mp3").addOption("--audio-quality", "192K")
                .addOption("-o", File(work, "audio.%(ext)s").absolutePath)
            YoutubeDL.execute(request, "smoke", false, null)
            val output = File(work, "audio.mp3").readBytes()
            assertTrue(output.size > 1000)
            assertTrue(String(output.copyOfRange(0, 3)) == "ID3" || (output[0].toInt() and 255) == 255)
        } finally {
            bridge.close()
            work.deleteRecursively()
        }
    }
}
