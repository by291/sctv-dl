package com.sctv.dl.feature.watch

import androidx.media3.common.Player
import app.cash.turbine.test
import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.media.player.ActivePlaybackState
import com.sctv.dl.core.media.player.PlaybackController
import com.sctv.dl.core.media.player.PlaybackEvent
import com.sctv.dl.core.media.player.PlaybackProgress
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.CachedSearchClip
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import com.sctv.dl.core.model.SavedVideoEntry
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class WatchViewModelTest {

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
    fun `online load resolves dateFallback to closest earlier broadcast date and emits snackbar`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf(
                    "p1" to listOf(
                        BroadcastDate(id = "d-20", date = "2026-12-20"),
                        BroadcastDate(id = "d-23", date = "2026-12-23"),
                    ),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d-20") to listOf(clip("c-20", "12月20日节目", playable = true)),
                ),
            )
            val playback = FakePlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )
            activateStreams(viewModel)

            viewModel.snackbarMessages.test {
                viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateFallback = "2026-12-22"))
                advanceUntilIdle()
                assertEquals("2026-12-22 无播出，已定位至 2026-12-20", awaitItem())
            }

            assertEquals("d-20", viewModel.uiState.value.activeDateId)
            assertEquals("2026-12-20", viewModel.uiState.value.activeCalendarDate)
            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals(listOf("c-20"), playback.loadQueueCalls.single().items.map { it.content.id })
        }

    @Test
    fun `local-first resume upgrades single-item queue to full edition without interrupting playback`() =
        runTest(testDispatcher) {
            val localEp1 = completedTask(
                contentId = "ep1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "第一条",
                uri = "content://media/external/video/media/1",
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(
                        clip("ep1", "第一条", playable = true),
                        clip("ep2", "第二条", playable = true),
                        clip("ep3", "第三条", playable = true),
                    ),
                ),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(localEp1),
                readableUris = setOf(localEp1.mediaStoreUri!!),
            )
            val playback = FakePlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "ep1"))
            advanceUntilIdle()

            // Initial loadQueue started the local clip immediately (1 item), then once edition
            // contents arrived, upgradeQueueKeepingCurrent expanded the queue in-place without
            // issuing a second interrupting loadQueue call.
            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals(listOf("ep1"), playback.loadQueueCalls.single().items.map { it.content.id })
            assertEquals(1, playback.upgradeQueueCalls.size)
            assertEquals(
                listOf("ep1", "ep2", "ep3"),
                playback.upgradeQueueCalls.single().map { it.content.id },
            )
            assertEquals(listOf("ep1", "ep2", "ep3"), playback.playbackState.value.queue.map { it.content.id })
            assertTrue(playback.playbackState.value.hasNext)
        }

    @Test
    fun `offline mode makes zero metadata network calls and filters externally deleted files`() =
        runTest(testDispatcher) {
            val alive = completedTask(
                contentId = "off-alive",
                programmeId = "p1",
                programmeName = "节目一",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "存在视频",
                uri = "content://media/external/video/media/10",
            )
            val deleted = completedTask(
                contentId = "off-deleted",
                programmeId = "p1",
                programmeName = "节目一",
                dateId = "d1",
                broadcastDate = "2026-12-24",
                title = "已删视频",
                uri = "content://media/external/video/media/404",
            )
            val programmeRepo = FakeProgrammeRepository()
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(alive, deleted),
                readableUris = setOf(alive.mediaStoreUri!!),
            )
            val playback = FakePlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(
                WatchRouteArgs(programmeId = "p1", dateId = "d1", offlineContentId = "off-alive"),
            )
            advanceUntilIdle()

            assertEquals(0, programmeRepo.getProgrammesCalls)
            assertEquals(0, programmeRepo.getDatesCalls)
            assertEquals(0, programmeRepo.getContentsCalls)
            assertEquals(listOf("off-alive"), viewModel.uiState.value.offlineTasks.map { it.contentId })
            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals(listOf("off-alive"), playback.loadQueueCalls.single().items.map { it.content.id })
        }

    @Test
    fun `batch mode ignores unplayable episodes and enqueues only selected playable clips`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(
                        clip("c-ok-1", "可播片段一", playable = true),
                        clip("c-bad", "历史失效片段", playable = false),
                        clip("c-ok-2", "可播片段二", playable = true),
                    ),
                ),
            )
            val downloadManager = FakeSctvDownloadManager()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadManager = downloadManager,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            viewModel.enterBatchMode("c-bad")
            runCurrent()
            assertTrue(viewModel.uiState.value.isBatchMode)
            assertTrue(viewModel.uiState.value.selectedContentIds.isEmpty())

            viewModel.toggleBatchSelection("c-ok-1")
            viewModel.toggleBatchSelection("c-bad")
            runCurrent()
            assertEquals(setOf("c-ok-1"), viewModel.uiState.value.selectedContentIds)
            assertFalse(viewModel.uiState.value.isAllPlayableSelected)

            viewModel.toggleSelectAllPlayable()
            runCurrent()
            assertTrue(viewModel.uiState.value.isAllPlayableSelected)
            assertEquals(setOf("c-ok-1", "c-ok-2"), viewModel.uiState.value.selectedContentIds)

            viewModel.downloadSelected()
            advanceUntilIdle()

            assertEquals(1, downloadManager.batchCalls.size)
            assertEquals(listOf("c-ok-1", "c-ok-2"), downloadManager.batchCalls.single().contents.map { it.id })
            assertFalse(viewModel.uiState.value.isBatchMode)
        }

    @Test
    fun `externally deleted completed video updates via LocalDownloadAvailabilityStore and allows redownload`() =
        runTest(testDispatcher) {
            val uri = "content://media/external/video/media/505"
            val task = completedTask(
                contentId = "c1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-26",
                title = "可恢复视频",
                uri = uri,
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-26"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(clip("c1", "可恢复视频", playable = true)),
                ),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(task),
                readableUris = setOf(uri),
            )
            val downloadManager = FakeSctvDownloadManager()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                downloadManager = downloadManager,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()
            assertEquals("c1", viewModel.downloadTasksByContentId.value["c1"]?.contentId)
            assertEquals(uri, viewModel.resolveShareableLocalUri())

            // External Gallery deletion -> ON_RESUME triggers refreshDownloadAvailability.
            downloadRepo.setReadableUris(emptySet())
            viewModel.refreshDownloadAvailability()
            advanceUntilIdle()
            assertNull(viewModel.downloadTasksByContentId.value["c1"])
            assertNull(viewModel.resolveShareableLocalUri())

            viewModel.snackbarMessages.test {
                viewModel.downloadCurrent()
                advanceUntilIdle()
                assertEquals("已加入下载队列", awaitItem())
            }
            assertEquals(listOf("c1"), downloadManager.singleCalls.map { it.id })
        }

    @Test
    fun `selectDate cancels stale contents load and discards out-of-order response`() =
        runTest(testDispatcher) {
            val d1Gate = CompletableDeferred<List<ProgrammeContent>>()
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf(
                    "p1" to listOf(
                        BroadcastDate("d1", "2026-12-25"),
                        BroadcastDate("d2", "2026-12-24"),
                    ),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d2") to listOf(clip("c2", "24日内容", playable = true)),
                ),
                contentsInterceptor = { _, dateId, _ ->
                    if (dateId == "d1") d1Gate.await() else null
                },
            )
            val playback = FakePlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            runCurrent()
            viewModel.selectDate("d2")
            advanceUntilIdle()

            d1Gate.complete(listOf(clip("stale-c1", "迟到的25日内容", playable = true)))
            advanceUntilIdle()

            assertEquals("d2", viewModel.uiState.value.activeDateId)
            assertEquals(listOf("c2"), viewModel.uiState.value.contents.map { it.id })
        }

    @Test
    fun `download byte ticks update downloadTasksByContentId without recomposing WatchUiState`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(("p1" to "d1") to listOf(clip("c1", "头条", playable = true))),
            )
            val downloadRepo = FakeDownloadRepository()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            viewModel.uiState.test {
                awaitItem() // settled WatchUiState

                // High-frequency byte tick for active episode updates downloadTasksByContentId,
                // NOT WatchUiState!
                downloadRepo.setTasks(
                    listOf(
                        DownloadTask(
                            contentId = "c1",
                            programmeId = "p1",
                            programmeName = "四川新闻联播",
                            dateId = "d1",
                            broadcastDate = "2026-12-25",
                            title = "头条",
                            coverUrl = null,
                            sourceUrl = "https://vod.sctv.com/c1.mp4",
                            quality = DownloadQuality.ORIGINAL,
                            sanitizedFilename = "头条.mp4",
                            status = DownloadStatus.DOWNLOADING,
                            downloadedBytes = 1_024L,
                            totalBytes = 10_240L,
                            speedBytesPerSec = 512L,
                        ),
                    ),
                )
                advanceUntilIdle()

                expectNoEvents()
                assertEquals(1_024L, viewModel.downloadTasksByContentId.value["c1"]?.downloadedBytes)
            }
        }

    @Test
    fun `stale currentItem from another programme is ignored for title and bookmarking`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p-new", "新节目", null)),
                datesByProgramme = mapOf("p-new" to listOf(BroadcastDate("d-new", "2026-12-25"))),
                contentsError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "列表加载失败"),
            )
            val playback = FakePlaybackController()
            playback.seedCurrentItem(
                PlaybackQueueItem(
                    programmeId = "p-other",
                    programmeName = "其他节目",
                    dateId = "d-other",
                    broadcastDate = "2026-12-20",
                    content = clip("other-ep", "旧节目标题", playable = true),
                ),
            )
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )
            activateStreams(viewModel)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p-new", dateId = "d-new"))
            advanceUntilIdle()

            assertNull(viewModel.uiState.value.scopedCurrentItem)
            assertEquals("新节目", viewModel.uiState.value.activeTitle)
            assertFalse(viewModel.uiState.value.canBookmarkCurrent)
        }

    private fun TestScope.activateStreams(viewModel: WatchViewModel) {
        backgroundScope.launch { viewModel.uiState.collect {} }
        backgroundScope.launch { viewModel.downloadTasksByContentId.collect {} }
    }

    private fun createViewModel(
        programmeRepository: ProgrammeRepository = FakeProgrammeRepository(),
        savedVideoRepository: SavedVideoRepository = FakeSavedVideoRepository(),
        downloadRepository: DownloadRepository = FakeDownloadRepository(),
        availabilityStore: LocalDownloadAvailabilityStore = LocalDownloadAvailabilityStore(downloadRepository),
        mediaSourceResolver: MediaSourceResolver = FakeMediaSourceResolver(downloadRepository),
        downloadManager: SctvDownloadManager = FakeSctvDownloadManager(),
        playbackController: PlaybackController = FakePlaybackController(),
    ): WatchViewModel = WatchViewModel(
        programmeRepository = programmeRepository,
        savedVideoRepository = savedVideoRepository,
        downloadRepository = downloadRepository,
        availabilityStore = availabilityStore,
        mediaSourceResolver = mediaSourceResolver,
        downloadManager = downloadManager,
        playbackController = playbackController,
        computationDispatcher = testDispatcher,
    )

    private fun clip(id: String, title: String, playable: Boolean) = ProgrammeContent(
        id = id,
        title = title,
        coverUrl = "https://img.sctv.com/$id.jpg",
        videoUrl = if (playable) "https://vod.sctv.com/$id.mp4" else null,
        standardVideoUrl = if (playable) "https://vod.sctv.com/$id-sd.mp4" else null,
        pubTime = "2026-12-25 18:30:00",
        playable = playable,
    )

    private fun completedTask(
        contentId: String,
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        title: String,
        uri: String,
    ) = DownloadTask(
        contentId = contentId,
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = dateId,
        broadcastDate = broadcastDate,
        title = title,
        coverUrl = null,
        sourceUrl = "https://vod.sctv.com/$contentId.mp4",
        quality = DownloadQuality.ORIGINAL,
        sanitizedFilename = "$title.mp4",
        status = DownloadStatus.COMPLETED,
        downloadedBytes = 10_000_000L,
        totalBytes = 10_000_000L,
        mediaStoreUri = uri,
    )

    private data class LoadQueueCall(
        val items: List<PlaybackQueueItem>,
        val startIndex: Int,
        val resumePositionMs: Long?,
    )

    private data class BatchDownloadCall(
        val programmeId: String,
        val programmeName: String,
        val dateId: String,
        val broadcastDate: String?,
        val contents: List<ProgrammeContent>,
    )

    private class FakeProgrammeRepository(
        private val programmes: List<Programme> = emptyList(),
        private val datesByProgramme: Map<String, List<BroadcastDate>> = emptyMap(),
        private val contentsByKey: Map<Pair<String, String>, List<ProgrammeContent>> = emptyMap(),
        var datesError: Throwable? = null,
        var contentsError: Throwable? = null,
        var contentsInterceptor: (suspend (String, String, Boolean) -> List<ProgrammeContent>?)? = null,
    ) : ProgrammeRepository {

        var getProgrammesCalls = 0
        var getDatesCalls = 0
        var getContentsCalls = 0

        private val _cachedSearchClips = MutableStateFlow<List<CachedSearchClip>>(emptyList())
        override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
            _cachedSearchClips.asStateFlow()

        override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> {
            getProgrammesCalls += 1
            return programmes
        }

        override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> {
            getDatesCalls += 1
            datesError?.let { throw it }
            return datesByProgramme[programmeId].orEmpty()
        }

        override suspend fun getContents(
            programmeId: String,
            dateId: String,
            forceRefresh: Boolean,
        ): List<ProgrammeContent> {
            getContentsCalls += 1
            contentsInterceptor?.invoke(programmeId, dateId, forceRefresh)?.let { return it }
            contentsError?.let { throw it }
            return contentsByKey[programmeId to dateId].orEmpty()
        }

        override fun clearMetadataCache() {
            _cachedSearchClips.value = emptyList()
        }
    }

    private class FakeSavedVideoRepository : SavedVideoRepository {
        private val entries = MutableStateFlow<List<SavedVideoEntry>>(emptyList())

        override fun observeSavedVideos(): Flow<List<SavedVideoEntry>> = entries

        override fun observeIsSaved(contentId: String): Flow<Boolean> =
            entries.map { list -> list.any { it.contentId == contentId } }

        override suspend fun toggle(entry: SavedVideoEntry): Boolean {
            val exists = entries.value.any { it.contentId == entry.contentId }
            if (exists) {
                remove(entry.contentId)
                return false
            }
            save(entry)
            return true
        }

        override suspend fun save(entry: SavedVideoEntry) {
            entries.update { current ->
                listOf(entry) + current.filterNot { it.contentId == entry.contentId }
            }
        }

        override suspend fun remove(contentId: String) {
            entries.update { current -> current.filterNot { it.contentId == contentId } }
        }

        override suspend fun clearAll() {
            entries.value = emptyList()
        }
    }

    private class FakeDownloadRepository(
        tasks: List<DownloadTask> = emptyList(),
        readableUris: Set<String> = emptySet(),
    ) : DownloadRepository {
        private val state = MutableStateFlow(tasks)
        private val completedState = MutableStateFlow(tasks.filter { it.status == DownloadStatus.COMPLETED })
        private var currentReadableUris: Set<String> = readableUris

        fun setTasks(tasks: List<DownloadTask>) {
            state.value = tasks
            completedState.value = tasks.filter { it.status == DownloadStatus.COMPLETED }
        }

        fun setReadableUris(uris: Set<String>) {
            currentReadableUris = uris
        }

        override fun observeAllTasks(): Flow<List<DownloadTask>> = state
        override fun observeCompletedTasks(): Flow<List<DownloadTask>> = completedState

        override fun observeActiveCount(): Flow<Int> =
            state.map { list ->
                list.count { it.status == DownloadStatus.QUEUED || it.status == DownloadStatus.DOWNLOADING }
            }

        override fun observeTask(contentId: String): Flow<DownloadTask?> =
            state.map { list -> list.firstOrNull { it.contentId == contentId } }

        override suspend fun getTask(contentId: String): DownloadTask? =
            state.value.firstOrNull { it.contentId == contentId }

        override suspend fun isLocalFileReadable(uri: String?): Boolean =
            uri != null && uri in currentReadableUris
    }

    private class FakeMediaSourceResolver(
        private val downloadRepository: DownloadRepository,
    ) : MediaSourceResolver {
        override suspend fun resolvePlaybackSource(
            content: ProgrammeContent,
            preferredQuality: DownloadQuality?,
        ): ResolvedPlaybackSource? {
            val task = downloadRepository.getTask(content.id)
            if (task != null &&
                task.status == DownloadStatus.COMPLETED &&
                downloadRepository.isLocalFileReadable(task.mediaStoreUri)
            ) {
                return ResolvedPlaybackSource(task.mediaStoreUri!!, task.quality, isLocal = true)
            }
            return content.videoUrl?.let { ResolvedPlaybackSource(it, DownloadQuality.ORIGINAL, isLocal = false) }
        }

        override suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource? {
            val task = downloadRepository.getTask(contentId) ?: return null
            return if (task.status == DownloadStatus.COMPLETED &&
                downloadRepository.isLocalFileReadable(task.mediaStoreUri)
            ) {
                ResolvedPlaybackSource(task.mediaStoreUri!!, task.quality, isLocal = true)
            } else {
                null
            }
        }
    }

    private class FakeSctvDownloadManager : SctvDownloadManager {
        val singleCalls = mutableListOf<ProgrammeContent>()
        val batchCalls = mutableListOf<BatchDownloadCall>()

        override suspend fun enqueueSingle(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            content: ProgrammeContent,
        ): Boolean {
            singleCalls += content
            return true
        }

        override suspend fun enqueueBatch(
            programmeId: String,
            programmeName: String,
            dateId: String,
            broadcastDate: String?,
            contents: List<ProgrammeContent>,
        ): Int {
            batchCalls += BatchDownloadCall(programmeId, programmeName, dateId, broadcastDate, contents)
            return contents.size
        }

        override suspend fun pause(contentId: String) = Unit
        override suspend fun resume(contentId: String) = Unit
        override suspend fun cancel(contentId: String) = Unit
        override suspend fun cancelAll() = Unit
        override suspend fun retry(contentId: String) = Unit
        override suspend fun redownload(contentId: String): Boolean = true
        override suspend fun pauseAll() = Unit
        override suspend fun resumeAll() = Unit
        override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) = Unit
    }

    private class FakePlaybackController : PlaybackController {
        val loadQueueCalls = mutableListOf<LoadQueueCall>()
        val upgradeQueueCalls = mutableListOf<List<PlaybackQueueItem>>()
        val playIndexCalls = mutableListOf<Int>()

        private val _playbackState = MutableStateFlow(ActivePlaybackState())
        override val playbackState: StateFlow<ActivePlaybackState> = _playbackState.asStateFlow()

        private val _playbackProgress = MutableStateFlow(PlaybackProgress())
        override val playbackProgress: StateFlow<PlaybackProgress> = _playbackProgress.asStateFlow()

        override val playbackEvents: Flow<PlaybackEvent> = emptyFlow()
        override val playerFlow: StateFlow<Player?> = MutableStateFlow(null)

        fun seedCurrentItem(item: PlaybackQueueItem) {
            _playbackState.value = ActivePlaybackState(
                currentItem = item,
                queue = listOf(item),
                currentIndex = 0,
                isPlaying = true,
            )
        }

        override suspend fun loadQueue(
            items: List<PlaybackQueueItem>,
            startIndex: Int,
            resumePositionMs: Long?,
        ) {
            loadQueueCalls += LoadQueueCall(items, startIndex, resumePositionMs)
            val safeIndex = startIndex.coerceIn(0, (items.size - 1).coerceAtLeast(0))
            _playbackState.value = ActivePlaybackState(
                currentItem = items.getOrNull(safeIndex),
                queue = items,
                currentIndex = if (items.isEmpty()) -1 else safeIndex,
                isPlaying = items.isNotEmpty(),
                hasNext = safeIndex + 1 < items.size,
                isLocalPlayback = items.getOrNull(safeIndex)?.isOfflineOnly == true,
            )
        }

        override suspend fun upgradeQueueKeepingCurrent(items: List<PlaybackQueueItem>): Boolean {
            upgradeQueueCalls += items
            val currentId = _playbackState.value.currentItem?.content?.id ?: return false
            val newIndex = items.indexOfFirst { it.content.id == currentId }
            if (newIndex < 0) return false
            _playbackState.update { state ->
                state.copy(
                    currentItem = items[newIndex],
                    queue = items,
                    currentIndex = newIndex,
                    hasNext = newIndex + 1 < items.size,
                )
            }
            return true
        }

        override suspend fun switchQuality(quality: DownloadQuality) {
            _playbackState.update { it.copy(activeQuality = quality) }
        }

        override suspend fun setSpeed(speed: Float) {
            _playbackState.update { it.copy(speed = speed) }
        }

        override fun setTemporarySpeed(speed: Float?) = Unit

        override suspend fun setAutoPlay(enabled: Boolean) {
            _playbackState.update { it.copy(autoPlay = enabled) }
        }

        override suspend fun setAutoPlayNext(enabled: Boolean) {
            _playbackState.update { it.copy(autoPlayNext = enabled) }
        }

        override fun togglePlayPause() {
            _playbackState.update { it.copy(isPlaying = !it.isPlaying) }
        }

        override fun seekTo(positionMs: Long) {
            _playbackProgress.update { it.copy(positionMs = positionMs) }
        }

        override fun seekBy(deltaMs: Long) {
            _playbackProgress.update { it.copy(positionMs = (it.positionMs + deltaMs).coerceAtLeast(0L)) }
        }

        override suspend fun playIndex(index: Int) {
            playIndexCalls += index
            _playbackState.update { state ->
                val item = state.queue.getOrNull(index) ?: return@update state
                state.copy(
                    currentItem = item,
                    currentIndex = index,
                    isPlaying = true,
                    hasNext = index + 1 < state.queue.size,
                )
            }
        }

        override suspend fun playNext() = Unit
        override suspend fun retryCurrent() = Unit
        override fun pauseAndPersist() {
            _playbackState.update { it.copy(isPlaying = false) }
        }

        override fun restartFromBeginning() {
            _playbackProgress.update { it.copy(positionMs = 0L) }
        }
    }
}
