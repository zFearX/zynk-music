package com.zynk.zynk_music

// Record the fatal exception, then preserve Android's existing crash behavior.
// This does not turn a failed thread into an apparently successful download.
internal class DownloadCrashHandler(
    private val record: (Thread, Throwable) -> Unit,
    private val delegate: Thread.UncaughtExceptionHandler
) : Thread.UncaughtExceptionHandler {
    override fun uncaughtException(thread: Thread, error: Throwable) {
        try {
            record(thread, error)
        } finally {
            delegate.uncaughtException(thread, error)
        }
    }
}
