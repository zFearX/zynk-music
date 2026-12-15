package com.zynk.zynk_music

// The upstream engine starts reader threads which inherit the worker's group.
// Fail the owning download when a reader throws; VM-fatal errors still reach
// Android's normal uncaught-exception handler.
internal class DownloadThreadGroup(
    parent: ThreadGroup,
    private val recover: (Thread, Throwable) -> Boolean
) : ThreadGroup(parent, "ZynkDownload") {
    override fun uncaughtException(thread: Thread, error: Throwable) {
        if (error is Exception || error is LinkageError) {
            try {
                if (recover(thread, error)) return
            } catch (_: Exception) {
                // A failed recovery must delegate the original exception.
            } catch (_: LinkageError) {
                // A failed recovery must delegate the original exception.
            }
        }
        super.uncaughtException(thread, error)
    }
}
