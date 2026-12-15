package com.zynk.zynk_music

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.system.Os
import android.system.OsConstants
import android.util.Log

internal class DownloadDiagnostics(private val app: Context) {
    private val prefs = app.getSharedPreferences("zynk-download-diagnostics", Context.MODE_PRIVATE)

    fun installCrashRecorder() {
        synchronized(DownloadCrashHandler::class.java) {
            val previous = Thread.getDefaultUncaughtExceptionHandler() ?: return
            if (previous is DownloadCrashHandler) return
            Thread.setDefaultUncaughtExceptionHandler(DownloadCrashHandler({ thread, error ->
                // Keep fatal and handled failures separate; neither is sent off-device.
                prefs.edit().putString("fatal", error.stackTraceToString().take(16384))
                    .putString("fatal_thread", thread.name.take(120))
                    .putString("fatal_stage", prefs.getString("stage", "none"))
                    .putLong("fatal_time", System.currentTimeMillis()).commit()
            }, previous))
        }
    }

    fun engineLine(line: String) {
        // Retain a bounded, redacted tail in memory and persist only on failure.
        synchronized(output) {
            output.append(line.replace(Regex("https?://\\S+"), "[url]").take(1024)).append('\n')
            if (output.length > 8192) output.delete(0, output.length - 8192)
        }
    }

    private val output = StringBuilder()

    fun begin() {
        synchronized(output) { output.setLength(0) }
        downloadFailureBoundary({
        prefs.edit().putString("previous_stage", prefs.getString("stage", "none"))
            .putLong("previous_time", prefs.getLong("time", 0)).commit()
        }, { error -> Log.w("ZynkDownload", "Could not record previous stage", error); Unit })
        stage("starting")
    }

    fun stage(value: String) {
        downloadFailureBoundary({
            // Diagnostics must never abort a successful conversion or save.
            if (DownloadDiagnosticStage.isValid(value)) {
                prefs.edit().putString("stage", value).putLong("time", System.currentTimeMillis()).commit()
                Log.i("ZynkDownload", "stage=$value")
            } else {
                Log.w("ZynkDownload", "Ignored invalid diagnostic stage")
            }
            Unit
        }, { error -> Log.w("ZynkDownload", "Could not record stage", error); Unit })
    }

    fun failure(error: Throwable) {
        Log.e("ZynkDownload", "Download failed at ${prefs.getString("stage", "unknown")}", error)
        downloadFailureBoundary({
            val tail = synchronized(output) { output.toString() }
            prefs.edit().putString("failure", error.stackTraceToString().take(8192))
                .putLong("failure_time", System.currentTimeMillis())
                .putString("failure_stage", prefs.getString("stage", "none"))
                .putString("engine_output", tail).commit()
            Unit
        }, { storageError -> Log.w("ZynkDownload", "Could not store diagnostic", storageError); Unit })
    }

    fun report(): String = buildString {
        appendLine("Zynk MP3 diagnostics v2")
        val info = app.packageManager.getPackageInfo(app.packageName, 0)
        appendLine("app_version=${info.versionName}; update_time=${info.lastUpdateTime}; pid=${android.os.Process.myPid()}")
        appendLine("model=${Build.MANUFACTURER} ${Build.MODEL}; sdk=${Build.VERSION.SDK_INT}")
        appendLine("abis=${Build.SUPPORTED_ABIS.joinToString()}; page_size=${Os.sysconf(OsConstants._SC_PAGESIZE)}")
        appendLine("stage=${prefs.getString("stage", "none")}; time=${prefs.getLong("time", 0)}")
        appendLine("previous_stage=${prefs.getString("previous_stage", "none")}; time=${prefs.getLong("previous_time", 0)}")
        appendLine("last_failure=${prefs.getString("failure", "none")}")
        appendLine("failure_time=${prefs.getLong("failure_time", 0)}; failure_stage=${prefs.getString("failure_stage", "unknown")}")
        appendLine("engine_output=${prefs.getString("engine_output", "none")}")
        appendLine("fatal_time=${prefs.getLong("fatal_time", 0)}; fatal_thread=${prefs.getString("fatal_thread", "none")}; fatal_stage=${prefs.getString("fatal_stage", "none")}")
        appendLine("fatal_exception=${prefs.getString("fatal", "none")}")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val manager = app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            manager.getHistoricalProcessExitReasons(app.packageName, 0, 5)
                .filter { it.processName == app.packageName }.take(3).forEach {
                    appendLine("exit: reason=${it.reason}; status=${it.status}; time=${it.timestamp}; pss_kb=${it.pss}; ${it.description}")
                }
        }
    }
}
