package com.zynk.zynk_music

// Loading an optional engine can throw LinkageError, which is not Exception.
// Do not swallow VM-fatal errors such as OutOfMemoryError or ThreadDeath.
internal inline fun <T> downloadFailureBoundary(action: () -> T, failed: (Throwable) -> T): T =
    try {
        action()
    } catch (error: LinkageError) {
        failed(error)
    } catch (error: Exception) {
        failed(error)
    }
