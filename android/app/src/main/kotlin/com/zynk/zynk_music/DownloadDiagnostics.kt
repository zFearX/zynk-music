package com.zynk.zynk_music

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.system.Os
import android.system.OsConstants
import android.util.Log

internal class DownloadDiagnostics(private val app: Context) {
    private val prefs = app.getSharedPreferences("zynk-download-diagnostics", Context.MODE_PRIVATE)

    fun begin() {
        downloadFailureBoundary({
        prefs.edit().putString("previous_stage", prefs.getString("stage", "none"))
            .putLong("previous_time", prefs.getLong("time", 0)).commit()
        }, { error -> Log.w("ZynkDownload", "Could not record previous stage", error); Unit })
        stage("starting")
    }

    fun stage(value: String) {
        require(value.matches(Regex("[a-z_]{1,40}")))
        downloadFailureBoundary({
        prefs.edit().putString("stage", value).putLong("time", System.currentTimeMillis()).commit()
        Log.i("ZynkDownload", "stage=$value")
        Unit
        }, { error -> Log.w("ZynkDownload", "Could not record stage", error); Unit })
    }

    fun failure(error: Throwable) {
        Log.e("ZynkDownload", "Download failed at ${prefs.getString("stage", "unknown")}", error)
        downloadFailureBoundary({
            prefs.edit().putString("failure", error.stackTraceToString().take(8192)).commit()
            Unit
        }, { storageError -> Log.w("ZynkDownload", "Could not store diagnostic", storageError); Unit })
    }

    fun report(): String = buildString {
        appendLine("Zynk MP3 diagnostics v1")
        appendLine("model=${Build.MANUFACTURER} ${Build.MODEL}; sdk=${Build.VERSION.SDK_INT}")
        appendLine("abis=${Build.SUPPORTED_ABIS.joinToString()}; page_size=${Os.sysconf(OsConstants._SC_PAGESIZE)}")
        appendLine("stage=${prefs.getString("stage", "none")}; time=${prefs.getLong("time", 0)}")
        appendLine("previous_stage=${prefs.getString("previous_stage", "none")}; time=${prefs.getLong("previous_time", 0)}")
        appendLine("last_failure=${prefs.getString("failure", "none")}")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val manager = app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            manager.getHistoricalProcessExitReasons(app.packageName, 0, 5)
                .filter { it.processName == app.packageName }.take(3).forEach {
                    appendLine("exit: reason=${it.reason}; status=${it.status}; time=${it.timestamp}; pss_kb=${it.pss}; ${it.description}")
                }
        }
    }
}
