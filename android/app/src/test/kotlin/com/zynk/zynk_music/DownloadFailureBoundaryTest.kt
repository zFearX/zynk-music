package com.zynk.zynk_music

import org.junit.Assert.*
import org.junit.Test

class DownloadFailureBoundaryTest {
    @Test fun convertsMissingClassIntoDownloadFailure() {
        var caught: Throwable? = null
        downloadFailureBoundary({ throw NoClassDefFoundError("optional engine") }, { caught = it })
        assertTrue(caught is NoClassDefFoundError)
    }

    @Test fun convertsMissingNativeLibraryIntoDownloadFailure() {
        var caught: Throwable? = null
        downloadFailureBoundary({ throw UnsatisfiedLinkError("unsupported ABI") }, { caught = it })
        assertTrue(caught is UnsatisfiedLinkError)
    }

    @Test fun convertsMissingMethodIntoDownloadFailure() {
        var caught: Throwable? = null
        downloadFailureBoundary({ throw NoSuchMethodError("optional API") }, { caught = it })
        assertTrue(caught is NoSuchMethodError)
    }

    @Test fun handlesRegularEngineExceptions() {
        assertEquals("failed", downloadFailureBoundary({ throw IllegalStateException() }, { "failed" }))
    }

    @Test fun returnsSuccessfulResult() {
        assertEquals("ok", downloadFailureBoundary({ "ok" }, { fail("Unexpected failure"); "failed" }))
    }

    @Test(expected = OutOfMemoryError::class)
    fun doesNotPretendToRecoverFromExhaustedMemory() {
        downloadFailureBoundary({ throw OutOfMemoryError("test") }, { fail("VM failure was swallowed") })
    }
}
