package com.sctv.dl.feature.downloads

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class DownloadsViewModelTest {

    private val testDispatcher = StandardTestDispatcher()

    @BeforeEach
    fun setUp() {
        Dispatchers.setMain(testDispatcher)
    }

    @AfterEach
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun `splits tasks into activeTasks and completedTasks ordered for display`() =
        runTest(testDispatcher) {
            val downloading = task("c-down", DownloadStatus.DOWNLOADING, createdAt = 100L)
            val queued = task("c-queue", DownloadStatus.QUEUED, createdAt = 200L)
            val paused = task("c-pause", DownloadStatus.PAUSED, createdAt = 150L)
            val failed = task("c-fail", DownloadStatus.FAILED, createdAt = 300L, errorMessage = "网络中断")
            val canceled = task("c-cancel", DownloadStatus.CANCELED, createdAt = 50L)
            val completedOk = task(
                contentId = "c-ok",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = "content://media/external/video/media/1",
                createdAt = 400L,
                updatedAt = 900L,
            )

            val repo = FakeDownloadRepository(
                initialTasks = listOf(completedOk, failed, queued, paused, downloading, canceled),
                readableUris = mutableMapOf("content://media/external/video/media/1" to true),
            )
            val manager = FakeSctvDownloadManager()

            val viewModel = DownloadsViewModel(repo, manager)
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertTrue(state.isLoaded)
            assertEquals(
                listOf("c-down", "c-queue", "c-pause", "c-fail", "c-cancel"),
                state.activeTasks.map { it.contentId },
            )
            assertEquals(listOf("c-ok"), state.completedTasks.map { it.task.contentId })
            assertFalse(state.completedTasks.single().isFileMissing)
            assertTrue(state.canPauseAll)
            assertTrue(state.canResumeAll)
        }

    @Test
    fun `detects missing external MediaStore files without re-probing unchanged URIs on progress ticks`() =
        runTest(testDispatcher) {
            val existingUri = "content://media/external/video/media/10"
            val missingUri = "content://media/external/video/media/20"
            val initialTasks = listOf(
                task("c-active", DownloadStatus.DOWNLOADING, downloadedBytes = 10L, totalBytes = 100L),
                task("c-exists", DownloadStatus.COMPLETED, mediaStoreUri = existingUri, updatedAt = 200L),
                task("c-missing", DownloadStatus.COMPLETED, mediaStoreUri = missingUri, updatedAt = 100L),
                task("c-null", DownloadStatus.COMPLETED, mediaStoreUri = null, updatedAt = 50L),
            )
            val readableMap = mutableMapOf(
                existingUri to true,
                missingUri to false,
            )
            val repo = FakeDownloadRepository(initialTasks = initialTasks, readableUris = readableMap)
            val viewModel = DownloadsViewModel(repo, FakeSctvDownloadManager())
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            val firstState = viewModel.uiState.value
            val byId = firstState.completedTasks.associateBy { it.task.contentId }
            assertFalse(byId.getValue("c-exists").isFileMissing)
            assertTrue(byId.getValue("c-missing").isFileMissing)
            assertTrue(byId.getValue("c-null").isFileMissing)

            val probesAfterInitialLoad = repo.readabilityProbeCounts.toMap()
            assertEquals(1, probesAfterInitialLoad[existingUri])
            assertEquals(1, probesAfterInitialLoad[missingUri])

            // Emit progress update on active task; completed URIs must NOT trigger repeated IPC.
            repo.emit(
                initialTasks.map { item ->
                    if (item.contentId == "c-active") item.copy(downloadedBytes = 50L) else item
                },
            )
            advanceUntilIdle()
            assertEquals(probesAfterInitialLoad, repo.readabilityProbeCounts)

            // Simulate external deletion of the previously existing file and trigger resume/refresh check.
            readableMap[existingUri] = false
            viewModel.refreshAvailability()
            advanceUntilIdle()

            assertEquals(2, repo.readabilityProbeCounts[existingUri])
            assertTrue(
                viewModel.uiState.value.completedTasks
                    .first { it.task.contentId == "c-exists" }
                    .isFileMissing,
            )
        }

    @Test
    fun `redownload deletes stale completed record without removing local file then re-enqueues`() =
        runTest(testDispatcher) {
            val missingTask = task(
                contentId = "c-stale",
                status = DownloadStatus.COMPLETED,
                sourceUrl = "https://vod.sctv.com/stale-sd.mp4",
                quality = DownloadQuality.STANDARD,
                mediaStoreUri = "content://media/external/video/media/99",
            )
            val repo = FakeDownloadRepository(initialTasks = listOf(missingTask))
            val manager = FakeSctvDownloadManager()
            val viewModel = DownloadsViewModel(repo, manager)
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            viewModel.snackbarMessages.test {
                viewModel.redownload(missingTask)
                advanceUntilIdle()

                assertEquals("已重新加入下载队列", awaitItem())
            }

            assertEquals(listOf("c-stale" to false), manager.deleteCompletedCalls)
            assertEquals(1, manager.enqueuedSingleCalls.size)
            val call = manager.enqueuedSingleCalls.single()
            assertEquals(missingTask.programmeId, call.programmeId)
            assertEquals(missingTask.programmeName, call.programmeName)
            assertEquals(missingTask.dateId, call.dateId)
            assertEquals(missingTask.broadcastDate, call.broadcastDate)
            assertEquals(missingTask.contentId, call.content.id)
            assertEquals(missingTask.title, call.content.title)
            assertEquals(missingTask.sourceUrl, call.content.videoUrl)
            assertEquals(missingTask.sourceUrl, call.content.standardVideoUrl)
            assertTrue(call.content.playable)
        }

    @Test
    fun `redownload retries non-completed task directly`() = runTest(testDispatcher) {
        val failedTask = task(contentId = "c-fail", status = DownloadStatus.FAILED)
        val manager = FakeSctvDownloadManager()
        val viewModel = DownloadsViewModel(FakeDownloadRepository(listOf(failedTask)), manager)
        advanceUntilIdle()

        viewModel.redownload(failedTask)
        advanceUntilIdle()

        assertTrue(manager.deleteCompletedCalls.isEmpty())
        assertTrue(manager.enqueuedSingleCalls.isEmpty())
        assertEquals(listOf("c-fail"), manager.retryCalls)
    }

    @Test
    fun `wires pause resume cancel retry pauseAll resumeAll and deleteCompleted flags`() =
        runTest(testDispatcher) {
            val manager = FakeSctvDownloadManager()
            val viewModel = DownloadsViewModel(FakeDownloadRepository(), manager)
            advanceUntilIdle()

            viewModel.pause("id-1")
            viewModel.resume("id-2")
            viewModel.cancel("id-3")
            viewModel.retry("id-4")
            viewModel.pauseAll()
            viewModel.resumeAll()
            viewModel.deleteCompleted("id-5", deleteLocalFile = true)
            viewModel.deleteCompleted("id-6", deleteLocalFile = false)
            advanceUntilIdle()

            assertEquals(listOf("id-1"), manager.pauseCalls)
            assertEquals(listOf("id-2"), manager.resumeCalls)
            assertEquals(listOf("id-3"), manager.cancelCalls)
            assertEquals(listOf("id-4"), manager.retryCalls)
            assertEquals(1, manager.pauseAllCalls)
            assertEquals(1, manager.resumeAllCalls)
            assertEquals(
                listOf("id-5" to true, "id-6" to false),
                manager.deleteCompletedCalls,
            )
        }

    private fun task(
        contentId: String,
        status: DownloadStatus,
        sourceUrl: String = "https://vod.sctv.com/$contentId.mp4",
        quality: DownloadQuality = DownloadQuality.ORIGINAL,
        downloadedBytes: Long = 0L,
        totalBytes: Long = 1024L,
        mediaStoreUri: String? = null,
        errorMessage: String? = null,
        createdAt: Long = 1_000L,
        updatedAt: Long = 1_000L,
    ) = DownloadTask(
        contentId = contentId,
        programmeId = "prog-1",
        programmeName = "四川新闻联播",
        dateId = "date-1",
        broadcastDate = "2026-12-25",
        title = "测试剧集 $contentId",
        coverUrl = "https://img.sctv.com/$contentId.jpg",
        sourceUrl = sourceUrl,
        quality = quality,
        sanitizedFilename = "测试剧集_${contentId}_2026-12-25.mp4",
        status = status,
        downloadedBytes = downloadedBytes,
        totalBytes = totalBytes,
        speedBytesPerSec = if (status == DownloadStatus.DOWNLOADING) 512L else 0L,
        mediaStoreUri = mediaStoreUri,
        errorMessage = errorMessage,
        createdAtEpochMs = createdAt,
        updatedAtEpochMs = updatedAt,
    )

    private class FakeDownloadRepository(
        initialTasks: List<DownloadTask> = emptyList(),
        private val readableUris: Map<String, Boolean> = emptyMap(),
    ) : DownloadRepository {

        private val tasksFlow = MutableStateFlow(initialTasks)
        val readabilityProbeCounts = mutableMapOf<String, Int>()

        fun emit(tasks: List<DownloadTask>) {
            tasksFlow.value = tasks
        }

        override fun observeAllTasks(): Flow<List<DownloadTask>> = tasksFlow

        override fun observeCompletedTasks(): Flow<List<DownloadTask>> =
            tasksFlow.map { tasks -> tasks.filter { it.status == DownloadStatus.COMPLETED } }

        override fun observeActiveCount(): Flow<Int> =
            tasksFlow.map { tasks ->
                tasks.count { it.status == DownloadStatus.QUEUED || it.status == DownloadStatus.DOWNLOADING }
            }

        override fun observeTask(contentId: String): Flow<DownloadTask?> =
            tasksFlow.map { tasks -> tasks.firstOrNull { it.contentId == contentId } }

        override suspend fun getTask(contentId: String): DownloadTask? =
            tasksFlow.value.firstOrNull { it.contentId == contentId }

        override suspend fun isLocalFileReadable(uri: String?): Boolean {
            if (uri.isNullOrBlank()) {
                return false
            }
            readabilityProbeCounts[uri] = (readabilityProbeCounts[uri] ?: 0) + 1
            return readableUris[uri] ?: false
        }
    }

    private data class EnqueueSingleCall(
        val programmeId: String,
        val programmeName: String,
        val dateId: String,
        val broadcastDate: String?,
        val content: ProgrammeContent,
    )

    private class FakeSctvDownloadManager(
        private val enqueueResult: Boolean = true,
    ) : SctvDownloadManager {

        val enqueuedSingleCalls = mutableListOf<EnqueueSingleCall>()
        val pauseCalls = mutableListOf<String>()
        val resumeCalls = mutableListOf<String>()
        val cancelCalls = mutableListOf<String>()
        val retryCalls = mutableListOf<String>()
        var pauseAllCalls = 0
        var resumeAllCalls = 0
        val deleteCompletedCalls = mutableListOf<Pair<String, Boolean>>()

        override suspend fun enqueueSingle(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            content: ProgrammeContent,
        ): Boolean {
            enqueuedSingleCalls += EnqueueSingleCall(
                programmeId = programmeId,
                programmeName = programmeName,
                dateId = dateId,
                broadcastDate = broadcastDate,
                content = content,
            )
            return enqueueResult
        }

        override suspend fun enqueueBatch(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            contents: List<ProgrammeContent>,
        ): Int = contents.size

        override suspend fun pause(contentId: String) {
            pauseCalls += contentId
        }

        override suspend fun resume(contentId: String) {
            resumeCalls += contentId
        }

        override suspend fun cancel(contentId: String) {
            cancelCalls += contentId
        }

        override suspend fun cancelAll() = Unit

        override suspend fun retry(contentId: String) {
            retryCalls += contentId
        }

        override suspend fun redownload(contentId: String): Boolean = enqueueResult

        override suspend fun pauseAll() {
            pauseAllCalls += 1
        }

        override suspend fun resumeAll() {
            resumeAllCalls += 1
        }

        override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) {
            deleteCompletedCalls += contentId to deleteLocalFile
        }
    }
}
