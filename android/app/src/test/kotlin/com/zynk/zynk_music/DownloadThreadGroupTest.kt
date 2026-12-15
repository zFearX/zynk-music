package com.zynk.zynk_music

import org.junit.Assert.*
import org.junit.Test
import java.util.concurrent.atomic.AtomicReference

class DownloadThreadGroupTest {
    private class Parent : ThreadGroup("TestDownloadParent") {
        val fatal = AtomicReference<Throwable?>()
        override fun uncaughtException(thread: Thread, error: Throwable) { fatal.set(error) }
    }

    @Test fun handlesExceptionsFromReaderThreadsCreatedInsideTheWorker() {
        val parent = Parent()
        val recorded = AtomicReference<Throwable?>()
        val error = IllegalStateException("reader failed")
        val group = DownloadThreadGroup(parent) { _, actual -> recorded.set(actual); true }
        val worker = Thread(group, {
            val reader = Thread { throw error }
            reader.start()
            reader.join()
        })
        worker.start()
        worker.join(5000)
        assertFalse(worker.isAlive)
        assertSame(error, recorded.get())
        assertNull(parent.fatal.get())
    }

    @Test fun delegatesVmFatalErrorsWithoutPretendingToRecover() {
        val parent = Parent()
        var recovered = false
        val error = OutOfMemoryError("test")
        DownloadThreadGroup(parent) { _, _ -> recovered = true; true }
            .uncaughtException(Thread.currentThread(), error)
        assertFalse(recovered)
        assertSame(error, parent.fatal.get())
    }

    @Test fun delegatesOriginalErrorWhenRecoveryFails() {
        val parent = Parent()
        val error = IllegalStateException("original")
        DownloadThreadGroup(parent) { _, _ -> throw IllegalArgumentException("recovery failed") }
            .uncaughtException(Thread.currentThread(), error)
        assertSame(error, parent.fatal.get())
    }
}
