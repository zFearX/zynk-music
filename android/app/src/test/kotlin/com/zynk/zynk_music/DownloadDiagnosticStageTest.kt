package com.zynk.zynk_music

import org.junit.Assert.*
import org.junit.Test

class DownloadDiagnosticStageTest {
    @Test fun acceptsTheCompleteNativeAndFlutterMp3SaveSequence() {
        val stages = listOf(
            "starting", "initializing_python", "initializing_ffmpeg",
            "repairing_ffmpeg_runtime", "installing_engine", "extracting_audio",
            "converting_mp3", "mp3_ready", "reading_mp3", "mp3_read",
            "save_picker", "saved", "save_cancelled", "unknown"
        )
        stages.forEach { assertTrue("Rejected production stage: $it", DownloadDiagnosticStage.isValid(it)) }
    }

    @Test fun rejectsUnsafeAndOversizedInputWithoutThrowing() {
        listOf("", "../mp3", "mp3\nready", "MP3", " mp3_ready", "a".repeat(41))
            .forEach { assertFalse(DownloadDiagnosticStage.isValid(it)) }
        assertTrue(DownloadDiagnosticStage.isValid("a".repeat(40)))
    }
}
