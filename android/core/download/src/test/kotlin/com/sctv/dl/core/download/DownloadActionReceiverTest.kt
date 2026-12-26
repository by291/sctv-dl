package com.sctv.dl.core.download

import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.dao.DownloadTaskStatusRow
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.ProgrammeContent
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test

class DownloadActionReceiverTest {

    @Test
    fun `dispatches pause cancel pauseAll and cancelAll actions and ignores blank contentId`() = runTest {
        val manager = RecordingDownloadManager()
        val dao = FakeActiveTaskDao(
            activeTasks = listOf(sampleTask("c1"), sampleTask("c2")),
        )

        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, "c1", manager, dao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, " ", manager, dao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, "c2", manager, dao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, null, manager, dao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE_ALL, null, manager, dao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL_ALL, null, manager, dao)

        assertEquals(listOf("c1"), manager.pausedIds)
        assertEquals(listOf("c2", "c1", "c2"), manager.canceledIds)
        assertEquals(1, manager.pauseAllCalls)
    }

    @Test
    fun `swallows IO and SQLite runtime exceptions to prevent process crashes`() = runTest {
        val failingManager = RecordingDownloadManager(
            pauseError = IOException("disk full"),
            cancelError = IllegalStateException("sqlite busy"),
            pauseAllError = RuntimeException("transient failure"),
        )
        val failingDao = FakeActiveTaskDao(
            getActiveError = IllegalStateException("database locked"),
        )

        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE, "c1", failingManager, failingDao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL, "c1", failingManager, failingDao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_PAUSE_ALL, null, failingManager, failingDao)
        handleDownloadNotificationAction(DownloadNotifications.ACTION_CANCEL_ALL, null, failingManager, failingDao)
    }

    @Test
    fun `rethrows CancellationException to preserve coroutine cancellation`() {
        val cancelledManager = RecordingDownloadManager(
            pauseError = CancellationException("cancelled"),
        )
        val dao = FakeActiveTaskDao()

        assertThrows(CancellationException::class.java) {
            runTest {
                handleDownloadNotificationAction(
                    action = DownloadNotifications.ACTION_PAUSE,
                    contentId = "c1",
                    downloadManager = cancelledManager,
                    downloadTaskDao = dao,
                )
            }
        }
    }

    private fun sampleTask(contentId: String): DownloadTaskEntity = DownloadTaskEntity(
        contentId = contentId,
        programmeId = "p1",
        programmeName = "四川新闻联播",
        dateId = "d1",
        broadcastDate = "2026-12-25",
        title = "标题 $contentId",
        coverUrl = null,
        sanitizedFilename = "2026-12-25_$contentId.mp4",
        sourceUrl = "https://fscgc.scgchc.com/$contentId.mp4",
        quality = DownloadQuality.ORIGINAL.name,
        status = DownloadStatus.DOWNLOADING.name,
        downloadedBytes = 0L,
        totalBytes = 1_000L,
        speedBytesPerSec = 0L,
        eTag = null,
        lastModified = null,
        stagingPath = null,
        mediaStoreUri = null,
        errorMessage = null,
        createdAtEpochMs = 1_000L,
        updatedAtEpochMs = 1_000L,
    )

    private class RecordingDownloadManager(
        private val pauseError: Throwable? = null,
        private val cancelError: Throwable? = null,
        private val pauseAllError: Throwable? = null,
    ) : SctvDownloadManager {
        val pausedIds = mutableListOf<String>()
        val canceledIds = mutableListOf<String>()
        var pauseAllCalls = 0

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

        override suspend fun retry(contentId: String) = Unit

        override suspend fun pauseAll() {
            pauseAllError?.let { throw it }
            pauseAllCalls += 1
        }

        override suspend fun resumeAll() = Unit

        override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) = Unit
    }

    private class FakeActiveTaskDao(
        private val activeTasks: List<DownloadTaskEntity> = emptyList(),
        private val getActiveError: Throwable? = null,
    ) : DownloadTaskDao {
        override fun observeAll(): Flow<List<DownloadTaskEntity>> = emptyFlow()
        override fun observeStatuses(): Flow<List<DownloadTaskStatusRow>> = emptyFlow()
        override fun observeCompleted(): Flow<List<DownloadTaskEntity>> = emptyFlow()
        override fun observeActiveCount(): Flow<Int> = emptyFlow()
        override fun observeByContentId(contentId: String): Flow<DownloadTaskEntity?> = emptyFlow()
        override suspend fun getByContentId(contentId: String): DownloadTaskEntity? = null
        override suspend fun getQueuedTasks(): List<DownloadTaskEntity> = emptyList()

        override suspend fun getActiveTasks(): List<DownloadTaskEntity> {
            getActiveError?.let { throw it }
            return activeTasks
        }

        override suspend fun getInProgressOrPausedTasks(): List<DownloadTaskEntity> = emptyList()
        override suspend fun cancelTaskAtomic(contentId: String, updatedAtEpochMs: Long) = Unit
        override suspend fun retryTaskAtomic(
            contentId: String,
            resetProgress: Boolean,
            updatedAtEpochMs: Long,
        ) = Unit
        override suspend fun pauseAllActive(updatedAtEpochMs: Long): Int = 0
        override suspend fun resumeAllPaused(updatedAtEpochMs: Long): Int = 0
        override suspend fun cancelAllActive(updatedAtEpochMs: Long): Int = 0

        override suspend fun upsert(task: DownloadTaskEntity) = Unit
        override suspend fun upsertAll(tasks: List<DownloadTaskEntity>) = Unit
        override suspend fun updateProgress(
            contentId: String,
            downloadedBytes: Long,
            totalBytes: Long,
            speedBytesPerSec: Long,
            updatedAtEpochMs: Long,
        ) = Unit

        override suspend fun updateResumeHeaders(
            contentId: String,
            eTag: String?,
            lastModified: String?,
            stagingPath: String?,
            updatedAtEpochMs: Long,
        ) = Unit

        override suspend fun updateStatus(
            contentId: String,
            status: String,
            errorMessage: String?,
            updatedAtEpochMs: Long,
        ) = Unit

        override suspend fun claimQueuedTask(contentId: String, updatedAtEpochMs: Long): Int = 0
        override suspend fun markCompleted(
            contentId: String,
            mediaStoreUri: String,
            totalBytes: Long,
            updatedAtEpochMs: Long,
        ) = Unit

        override suspend fun deleteByContentId(contentId: String) = Unit
    }
}
