package com.zynk.zynk_music

internal object DownloadDiagnosticStage {
    private val format = Regex("[a-z][a-z0-9_]{0,39}")
    fun isValid(value: String): Boolean = format.matches(value)
}
