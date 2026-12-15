package com.zynk.zynk_music

import org.junit.Assert.*
import org.junit.Test

class DownloadCrashHandlerTest {
    @Test fun recordsTheExactFatalExceptionBeforeDelegating() {
        val calls = mutableListOf<String>()
        val error = IllegalStateException("fatal reader error")
        val thread = Thread.currentThread()
        DownloadCrashHandler({ actualThread, actualError ->
            assertSame(thread, actualThread)
            assertSame(error, actualError)
            calls.add("record")
        }, Thread.UncaughtExceptionHandler { actualThread, actualError ->
            assertSame(thread, actualThread)
            assertSame(error, actualError)
            calls.add("delegate")
        }).uncaughtException(thread, error)
        assertEquals(listOf("record", "delegate"), calls)
    }

    @Test fun stillDelegatesWhenDiagnosticStorageFails() {
        val error = IllegalStateException("original fatal error")
        var delegated: Throwable? = null
        val handler = DownloadCrashHandler({ _, _ -> throw IllegalStateException("storage failed") },
            Thread.UncaughtExceptionHandler { _, actualError -> delegated = actualError })
        try {
            handler.uncaughtException(Thread.currentThread(), error)
            fail("The recording failure should propagate after delegation")
        } catch (expected: IllegalStateException) {
            assertEquals("storage failed", expected.message)
        }
        assertSame(error, delegated)
    }
}
