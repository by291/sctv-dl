package com.sctv.dl.core.media.download

import com.sctv.dl.core.model.ProgrammeContent
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test

class DownloadActionReceiverTest {

    @Test
    fun `dispatches pause cancel pauseAll and cancelAll actions and ignores blank contentId`() = runTest {
        val manager = RecordingDownloadManager()

        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, "c1", manager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, " ", manager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, "c2", manager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, null, manager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE_ALL, null, manager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL_ALL, null, manager)

        assertEquals(listOf("c1"), manager.pausedIds)
        assertEquals(listOf("c2"), manager.canceledIds)
        assertEquals(1, manager.pauseAllCalls)
        assertEquals(1, manager.cancelAllCalls)
    }

    @Test
    fun `swallows IO and SQLite runtime exceptions to prevent process crashes`() = runTest {
        val failingManager = RecordingDownloadManager(
            pauseError = IOException("disk full"),
            cancelError = IllegalStateException("sqlite busy"),
            pauseAllError = RuntimeException("transient failure"),
            cancelAllError = IllegalStateException("database locked"),
        )

        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, "c1", failingManager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, "c1", failingManager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE_ALL, null, failingManager)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL_ALL, null, failingManager)
    }

    @Test
    fun `rethrows CancellationException to preserve coroutine cancellation`() {
        val cancelledManager = RecordingDownloadManager(
            pauseError = CancellationException("cancelled"),
        )

        assertThrows(CancellationException::class.java) {
            runTest {
                handleDownloadNotificationAction(
                    action = DownloadNotifications.ACTION_PAUSE,
                    contentId = "c1",
                    downloadManager = cancelledManager,
                )
            }
        }
    }

    private class RecordingDownloadManager(
        private val pauseError: Throwable? = null,
        private val cancelError: Throwable? = null,
        private val pauseAllError: Throwable? = null,
        private val cancelAllError: Throwable? = null,
    ) : SctvDownloadManager {
        val pausedIds = mutableListOf<String>()
        val canceledIds = mutableListOf<String>()
        var pauseAllCalls = 0
        var cancelAllCalls = 0

        override suspend fun enqueueSingle(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            content: ProgrammeContent,
        ): Boolean = false

        override suspend fun enqueueBatch(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            contents: List<ProgrammeContent>,
        ): Int = 0

        override suspend fun pause(contentId: String) {
            pauseError?.let { throw it }
            pausedIds += contentId
        }

        override suspend fun resume(contentId: String) = Unit

        override suspend fun cancel(contentId: String) {
            cancelError?.let { throw it }
            canceledIds += contentId
        }

        override suspend fun cancelAll() {
            cancelAllError?.let { throw it }
            cancelAllCalls += 1
        }

        override suspend fun retry(contentId: String) = Unit

        override suspend fun redownload(contentId: String): Boolean = false

        override suspend fun pauseAll() {
            pauseAllError?.let { throw it }
            pauseAllCalls += 1
        }

        override suspend fun resumeAll() = Unit

        override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) = Unit
    }
}
