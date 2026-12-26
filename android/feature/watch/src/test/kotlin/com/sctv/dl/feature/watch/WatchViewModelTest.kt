package com.sctv.dl.feature.watch

import app.cash.turbine.test
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.download.SctvDownloadManager
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.search.CachedSearchClip
import com.sctv.dl.core.player.ActivePlaybackState
import com.sctv.dl.core.player.PlaybackProgress
import com.sctv.dl.core.player.PlaybackQueueItem
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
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
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )

            viewModel.snackbarMessages.test {
                viewModel.bindArgs(
                    WatchRouteArgs(
                        programmeId = "p1",
                        dateFallback = "2026-12-22",
                    ),
                )
                advanceUntilIdle()

                assertEquals("2026-12-22 无播出，已定位至 2026-12-20", awaitItem())
            }

            val state = viewModel.uiState.value
            assertFalse(state.isOfflineMode)
            assertEquals("d-20", state.activeDateId)
            assertEquals("2026-12-20", state.activeCalendarDate)
            assertEquals(listOf("c-20"), state.contents.map { it.id })
            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals("c-20", playback.loadQueueCalls.single().items.single().content.id)
        }

    @Test
    fun `multi-edition calendar date exposes ordered editions and switching edition clears batch selection`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "新闻现场", null)),
                datesByProgramme = mapOf(
                    "p1" to listOf(
                        BroadcastDate(id = "d-morning", date = "2026-12-25"),
                        BroadcastDate(id = "d-evening", date = "2026-12-25"),
                        BroadcastDate(id = "d-prev", date = "2026-12-24"),
                    ),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d-morning") to listOf(
                        clip("m1", "早间头条", playable = true),
                        clip("m2", "早间快讯", playable = true),
                    ),
                    ("p1" to "d-evening") to listOf(
                        clip("e1", "晚间焦点", playable = true),
                    ),
                ),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d-morning"))
            advanceUntilIdle()

            val initial = viewModel.uiState.value
            assertEquals(
                listOf("d-morning", "d-evening"),
                initial.editionsForActiveDay.map { it.id },
            )
            assertEquals(1, initial.activeEditionNumber)

            viewModel.enterBatchMode("m1")
            viewModel.toggleBatchSelection("m2")
            runCurrent()
            assertTrue(viewModel.uiState.value.isBatchMode)
            assertEquals(setOf("m1", "m2"), viewModel.uiState.value.selectedContentIds)

            // Switching to the second edition on the same calendar day must clear batch state.
            viewModel.selectEdition("d-evening")
            advanceUntilIdle()

            val switched = viewModel.uiState.value
            assertEquals("d-evening", switched.activeDateId)
            assertEquals(2, switched.activeEditionNumber)
            assertFalse(switched.isBatchMode)
            assertTrue(switched.selectedContentIds.isEmpty())
            assertEquals(listOf("e1"), switched.contents.map { it.id })
        }

    @Test
    fun `dedicated offline mode makes zero programme network calls and loads completed downloads queue`() =
        runTest(testDispatcher) {
            val completedOne = completedTask(
                contentId = "off-1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-24",
                title = "离线视频一",
                uri = "content://media/external/video/media/101",
            )
            val completedTwo = completedTask(
                contentId = "off-2",
                programmeId = "p2",
                programmeName = "今日视线",
                dateId = "d2",
                broadcastDate = "2026-12-25",
                title = "离线视频二",
                uri = "content://media/external/video/media/102",
            )
            val programmeRepo = FakeProgrammeRepository()
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(completedOne, completedTwo),
                readableUris = setOf(completedOne.mediaStoreUri!!, completedTwo.mediaStoreUri!!),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(
                WatchRouteArgs(
                    programmeId = "p2",
                    offlineContentId = "off-2",
                ),
            )
            advanceUntilIdle()

            assertEquals(0, programmeRepo.getProgrammesCalls)
            assertEquals(0, programmeRepo.getDatesCalls)
            assertEquals(0, programmeRepo.getContentsCalls)

            val state = viewModel.uiState.value
            assertTrue(state.isOfflineMode)
            assertEquals(listOf("off-1", "off-2"), state.offlineTasks.map { it.contentId })
            assertEquals("off-2", state.activeOfflineTask?.contentId)
            assertEquals(1, playback.loadQueueCalls.size)

            val loaded = playback.loadQueueCalls.single()
            assertEquals(1, loaded.startIndex)
            assertTrue(loaded.items.all { it.isOfflineOnly })
            assertEquals(listOf("off-1", "off-2"), loaded.items.map { it.content.id })
        }

    @Test
    fun `resuming downloaded clip from history starts local playback immediately even if getDates fails offline`() =
        runTest(testDispatcher) {
            val localUri = "content://media/external/video/media/777"
            val downloaded = completedTask(
                contentId = "vid-local",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "本地已缓存新闻",
                uri = localUri,
            )
            val programmeRepo = FakeProgrammeRepository(
                datesError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "当前无网络连接"),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(downloaded),
                readableUris = setOf(localUri),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(
                WatchRouteArgs(
                    programmeId = "p1",
                    dateId = "d1",
                    videoId = "vid-local",
                ),
            )
            runCurrent()

            // Local playback begins right away without waiting for or failing on remote metadata.
            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals("vid-local", playback.loadQueueCalls.single().items.single().content.id)

            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertFalse(state.isOfflineMode)
            assertNull(state.datesError)
            assertNotNull(state.offlineNotice)
            assertEquals("vid-local", state.playbackState.currentItem?.content?.id)
        }

    @Test
    fun `batch selection excludes unplayable items and downloadSelected enqueues batch then exits batch mode`() =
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

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            // Attempting to start or toggle batch selection with an unplayable item must ignore it.
            viewModel.enterBatchMode("c-bad")
            runCurrent()
            assertTrue(viewModel.uiState.value.isBatchMode)
            assertTrue(viewModel.uiState.value.selectedContentIds.isEmpty())

            viewModel.toggleBatchSelection("c-ok-1")
            viewModel.toggleBatchSelection("c-bad")
            viewModel.toggleBatchSelection("c-ok-2")
            runCurrent()
            assertEquals(setOf("c-ok-1", "c-ok-2"), viewModel.uiState.value.selectedContentIds)

            // selectAllPlayable must likewise exclude playable == false rows.
            viewModel.selectAllPlayable()
            runCurrent()
            assertEquals(setOf("c-ok-1", "c-ok-2"), viewModel.uiState.value.selectedContentIds)

            viewModel.downloadSelected()
            advanceUntilIdle()

            assertEquals(1, downloadManager.batchCalls.size)
            val batch = downloadManager.batchCalls.single()
            assertEquals("p1", batch.programmeId)
            assertEquals("d1", batch.dateId)
            assertEquals(listOf("c-ok-1", "c-ok-2"), batch.contents.map { it.id })
            assertFalse(viewModel.uiState.value.isBatchMode)
            assertTrue(viewModel.uiState.value.selectedContentIds.isEmpty())
        }

    @Test
    fun `toggleSelectAllPlayable switches cleanly between selecting all playable items and clearing selection`() =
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
            val viewModel = createViewModel(programmeRepository = programmeRepo)

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            viewModel.enterBatchMode("c-ok-1")
            runCurrent()
            assertFalse(viewModel.uiState.value.isAllPlayableSelected)

            // Partial selection -> toggle selects all playable items (excluding unplayable).
            viewModel.toggleSelectAllPlayable()
            runCurrent()
            assertTrue(viewModel.uiState.value.isBatchMode)
            assertTrue(viewModel.uiState.value.isAllPlayableSelected)
            assertEquals(setOf("c-ok-1", "c-ok-2"), viewModel.uiState.value.selectedContentIds)

            // All playable selected -> toggle clears selection while staying in batch mode.
            viewModel.toggleSelectAllPlayable()
            runCurrent()
            assertTrue(viewModel.uiState.value.isBatchMode)
            assertFalse(viewModel.uiState.value.isAllPlayableSelected)
            assertTrue(viewModel.uiState.value.selectedContentIds.isEmpty())

            // Empty selection -> toggle selects all playable items again.
            viewModel.toggleSelectAllPlayable()
            runCurrent()
            assertTrue(viewModel.uiState.value.isAllPlayableSelected)
            assertEquals(setOf("c-ok-1", "c-ok-2"), viewModel.uiState.value.selectedContentIds)
        }

    @Test
    fun `onNavigateBack invokes pauseAndPersist on playback controller`() =
        runTest(testDispatcher) {
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(playbackController = playback)

            viewModel.onNavigateBack()

            assertEquals(1, playback.pauseAndPersistCalls)
        }

    @Test
    fun `bindArgs with identical args is idempotent and does not reload playback`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(("p1" to "d1") to listOf(clip("c1", "头条", playable = true))),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )
            val args = WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "c1")

            viewModel.bindArgs(args)
            advanceUntilIdle()
            viewModel.bindArgs(args)
            advanceUntilIdle()

            assertEquals(1, programmeRepo.getDatesCalls)
            assertEquals(1, programmeRepo.getContentsCalls)
            assertEquals(1, playback.loadQueueCalls.size)
        }

    @Test
    fun `downloadCurrent skips enqueue when episode is already completed`() =
        runTest(testDispatcher) {
            val existing = completedTask(
                contentId = "c1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "头条",
                uri = "content://media/external/video/media/9",
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(("p1" to "d1") to listOf(clip("c1", "头条", playable = true))),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(existing),
                readableUris = setOf(existing.mediaStoreUri!!),
            )
            val downloadManager = FakeSctvDownloadManager()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                downloadManager = downloadManager,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            viewModel.snackbarMessages.test {
                viewModel.downloadCurrent()
                advanceUntilIdle()
                assertEquals("该视频已下载，可在「下载」中查看", awaitItem())
            }
            assertTrue(downloadManager.singleCalls.isEmpty())
        }

    @Test
    fun `currentDownloadTask returns null when active episode 2 is not downloaded even if episode 1 is`() =
        runTest(testDispatcher) {
            val ep1Download = completedTask(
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
                    ),
                ),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(ep1Download),
                readableUris = setOf(ep1Download.mediaStoreUri!!),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "ep2"))
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertEquals("ep2", state.scopedCurrentItem?.content?.id)
            assertNull(state.currentDownloadTask)
        }

    @Test
    fun `stale currentItem from another programme is ignored for title download status and downloadCurrent`() =
        runTest(testDispatcher) {
            val otherTask = completedTask(
                contentId = "other-ep",
                programmeId = "p-other",
                programmeName = "其他节目",
                dateId = "d-other",
                broadcastDate = "2026-12-20",
                title = "旧节目标题",
                uri = "content://media/external/video/media/2",
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p-new", "新节目", null)),
                datesByProgramme = mapOf("p-new" to listOf(BroadcastDate("d-new", "2026-12-25"))),
                contentsByKey = mapOf(
                    ("p-new" to "d-new") to listOf(clip("new-ep", "新节目片段", playable = true)),
                ),
                contentsError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "列表加载失败"),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(otherTask),
                readableUris = setOf(otherTask.mediaStoreUri!!),
            )
            val downloadManager = FakeSctvDownloadManager()
            val playback = FakeWatchPlaybackController()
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
                downloadRepository = downloadRepo,
                downloadManager = downloadManager,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p-new", dateId = "d-new"))
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertNull(state.scopedCurrentItem)
            assertEquals("新节目", state.activeTitle)
            assertNull(state.currentDownloadTask)

            viewModel.downloadCurrent()
            advanceUntilIdle()
            assertTrue(downloadManager.singleCalls.isEmpty())
        }

    @Test
    fun `selectDate cancels in-flight initial loadContents and discards stale response`() =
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
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            runCurrent()

            // Initial d1 fetch is suspended while user switches to d2.
            viewModel.selectDate("d2")
            advanceUntilIdle()

            assertEquals("d2", viewModel.uiState.value.activeDateId)
            assertEquals(listOf("c2"), viewModel.uiState.value.contents.map { it.id })
            assertEquals(listOf("c2"), playback.loadQueueCalls.last().items.map { it.content.id })

            // Completing the stale d1 request must not overwrite d2 contents or playback queue.
            d1Gate.complete(listOf(clip("c1-stale", "过期25日内容", playable = true)))
            advanceUntilIdle()

            assertEquals("d2", viewModel.uiState.value.activeDateId)
            assertEquals(listOf("c2"), viewModel.uiState.value.contents.map { it.id })
            assertEquals(1, playback.loadQueueCalls.size)
        }

    @Test
    fun `retryOnlineLoad preserves already-playing local clip without reloading queue`() =
        runTest(testDispatcher) {
            val localUri = "content://media/external/video/media/888"
            val localTask = completedTask(
                contentId = "vid-local",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "本地缓存",
                uri = localUri,
            )
            val programmeRepo = FakeProgrammeRepository(
                datesError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "无网络"),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(localTask),
                readableUris = setOf(localUri),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "vid-local"))
            advanceUntilIdle()
            assertEquals(1, playback.loadQueueCalls.size)

            // Retry while offline must NOT interrupt or reload the active local clip.
            viewModel.retryOnlineLoad()
            advanceUntilIdle()

            assertEquals(1, playback.loadQueueCalls.size)
            assertEquals("vid-local", viewModel.uiState.value.scopedCurrentItem?.content?.id)
            assertNotNull(viewModel.uiState.value.offlineNotice)
        }

    @Test
    fun `playOfflineContent resolves live index by contentId and reloads queue after drift`() =
        runTest(testDispatcher) {
            val first = completedTask(
                contentId = "off-a",
                programmeId = "p1",
                programmeName = "节目一",
                dateId = "d1",
                broadcastDate = "2026-12-24",
                title = "离线A",
                uri = "content://media/external/video/media/11",
            )
            val second = completedTask(
                contentId = "off-b",
                programmeId = "p2",
                programmeName = "节目二",
                dateId = "d2",
                broadcastDate = "2026-12-25",
                title = "离线B",
                uri = "content://media/external/video/media/12",
            )
            val addedLater = completedTask(
                contentId = "off-c",
                programmeId = "p3",
                programmeName = "节目三",
                dateId = "d3",
                broadcastDate = "2026-12-26",
                title = "新完成离线C",
                uri = "content://media/external/video/media/13",
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(first, second),
                readableUris = setOf(first.mediaStoreUri!!, second.mediaStoreUri!!, addedLater.mediaStoreUri!!),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", offlineContentId = "off-a"))
            advanceUntilIdle()

            // Reorder completed list so UI order diverges from active player queue order.
            downloadRepo.setCompletedOrder(listOf(second, first))
            advanceUntilIdle()

            viewModel.playOfflineContent("off-b")
            advanceUntilIdle()
            assertEquals(listOf(1), playback.playIndexCalls)
            assertEquals("off-b", viewModel.uiState.value.scopedCurrentItem?.content?.id)

            // Add a newly completed clip absent from the active queue; playback reloads at off-c.
            downloadRepo.setCompletedOrder(listOf(addedLater, second, first))
            advanceUntilIdle()

            viewModel.playOfflineContent("off-c")
            advanceUntilIdle()
            assertEquals(2, playback.loadQueueCalls.size)
            assertEquals(0, playback.loadQueueCalls.last().startIndex)
            assertEquals("off-c", viewModel.uiState.value.scopedCurrentItem?.content?.id)
        }

    @Test
    fun `dateFallback snackbar is buffered even when emitted before collector attaches`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf(
                    "p1" to listOf(BroadcastDate(id = "d-20", date = "2026-12-20")),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d-20") to listOf(clip("c-20", "12月20日节目", playable = true)),
                ),
            )
            val viewModel = createViewModel(programmeRepository = programmeRepo)

            // Bind before any subscriber attaches to snackbarMessages.
            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateFallback = "2026-12-22"))
            advanceUntilIdle()

            viewModel.snackbarMessages.test {
                assertEquals("2026-12-22 无播出，已定位至 2026-12-20", awaitItem())
            }
        }

    @Test
    fun `switching from offline mode to online mode for same clip replaces offline-only queue`() =
        runTest(testDispatcher) {
            val localUri = "content://media/external/video/media/901"
            val offlineTask = completedTask(
                contentId = "shared-id",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "同一条新闻",
                uri = localUri,
            )
            val otherOfflineTask = completedTask(
                contentId = "other-off",
                programmeId = "p2",
                programmeName = "今日视线",
                dateId = "d2",
                broadcastDate = "2026-12-24",
                title = "其他离线视频",
                uri = "content://media/external/video/media/902",
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(
                        clip("shared-id", "同一条新闻", playable = true),
                        clip("sibling-id", "同日另一条", playable = true),
                    ),
                ),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(offlineTask, otherOfflineTask),
                readableUris = setOf(localUri, otherOfflineTask.mediaStoreUri!!),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            // Start in dedicated offline mode (cross-programme isOfflineOnly = true queue).
            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", offlineContentId = "shared-id"))
            advanceUntilIdle()
            assertEquals(1, playback.loadQueueCalls.size)
            assertTrue(playback.loadQueueCalls.single().items.all { it.isOfflineOnly })

            // Tap "在线查看该节目 ›" for the exact same programmeId/dateId/videoId.
            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "shared-id"))
            advanceUntilIdle()

            assertFalse(viewModel.uiState.value.isOfflineMode)
            assertEquals(2, playback.loadQueueCalls.size)
            val onlineQueue = playback.loadQueueCalls.last().items
            assertTrue(onlineQueue.none { it.isOfflineOnly })
            assertEquals("shared-id", onlineQueue.single().content.id)
            assertEquals("https://vod.sctv.com/shared-id.mp4", onlineQueue.single().content.videoUrl)
            assertFalse(viewModel.uiState.value.scopedCurrentItem!!.isOfflineOnly)
            assertEquals("shared-id", viewModel.uiState.value.scopedCurrentItem?.content?.id)
        }

    @Test
    fun `online scopedCurrentItem ignores lingering offline-only item for same programme and videoId`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "无网络"),
            )
            val playback = FakeWatchPlaybackController()
            playback.seedCurrentItem(
                PlaybackQueueItem(
                    programmeId = "p1",
                    programmeName = "四川新闻联播",
                    dateId = "d1",
                    broadcastDate = "2026-12-25",
                    content = clip("shared-id", "离线中视频", playable = true).copy(videoUrl = null),
                    isOfflineOnly = true,
                ),
            )
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "shared-id"))
            advanceUntilIdle()

            assertNull(viewModel.uiState.value.scopedCurrentItem)
        }

    @Test
    fun `toggleBookmarkCurrent toggles saved state with snackbar feedback and blocks unplayable clips`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-26"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(
                        clip("c1", "可收藏视频", playable = true),
                        clip("c-dead", "失效视频", playable = false),
                    ),
                ),
            )
            val savedRepo = FakeSavedVideoRepository()
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                savedVideoRepository = savedRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "c1"))
            advanceUntilIdle()

            assertTrue(viewModel.uiState.value.canBookmarkCurrent)
            assertFalse(viewModel.uiState.value.isCurrentSaved)

            viewModel.snackbarMessages.test {
                viewModel.toggleBookmarkCurrent()
                advanceUntilIdle()

                assertEquals("已收藏视频", awaitItem())
                assertTrue(viewModel.uiState.value.isCurrentSaved)

                viewModel.toggleBookmarkCurrent()
                advanceUntilIdle()

                assertEquals("已取消收藏", awaitItem())
                assertFalse(viewModel.uiState.value.isCurrentSaved)
            }

            // Unplayable edition disables bookmarking cleanly.
            val unplayableRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p2", "老节目", null)),
                datesByProgramme = mapOf("p2" to listOf(BroadcastDate("d2", "2018-01-01"))),
                contentsByKey = mapOf(
                    ("p2" to "d2") to listOf(clip("dead-only", "失效片段", playable = false)),
                ),
            )
            val unplayableVm = createViewModel(
                programmeRepository = unplayableRepo,
                savedVideoRepository = savedRepo,
            )
            unplayableVm.bindArgs(WatchRouteArgs(programmeId = "p2", dateId = "d2"))
            advanceUntilIdle()

            assertFalse(unplayableVm.uiState.value.canBookmarkCurrent)
            unplayableVm.toggleBookmarkCurrent()
            advanceUntilIdle()
            assertFalse(unplayableVm.uiState.value.isCurrentSaved)
        }

    @Test
    fun `externally deleted completed video is hidden on Watch, falls back share URI, and allows re-download`() =
        runTest(testDispatcher) {
            val missingUri = "content://media/external/video/media/404"
            val staleCompleted = completedTask(
                contentId = "c1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-26",
                title = "相册已删视频",
                uri = missingUri,
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-26"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(clip("c1", "相册已删视频", playable = true)),
                ),
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(staleCompleted),
                readableUris = emptySet(),
            )
            val downloadManager = FakeSctvDownloadManager()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                downloadManager = downloadManager,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()

            // Watch treats the missing Gallery file as not downloaded so UI & share stay accurate.
            assertNull(viewModel.uiState.value.currentDownloadTask)
            assertFalse("c1" in viewModel.uiState.value.downloadTasksByContentId)
            assertNull(viewModel.resolveShareableLocalUri())

            // Tapping Download immediately re-enqueues instead of blocking with "该视频已下载".
            viewModel.snackbarMessages.test {
                viewModel.downloadCurrent()
                advanceUntilIdle()
                assertEquals("已加入下载队列", awaitItem())
            }
            assertEquals(listOf("c1"), downloadManager.singleCalls.map { it.id })
        }

    @Test
    fun `refreshDownloadAvailability reflects external deletion and gallery trash restoration`() =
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
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1"))
            advanceUntilIdle()
            assertEquals("c1", viewModel.uiState.value.currentDownloadTask?.contentId)
            assertEquals(uri, viewModel.resolveShareableLocalUri())

            // User deletes video in Gallery and returns to Watch (ON_RESUME -> refreshDownloadAvailability).
            downloadRepo.setReadableUris(emptySet())
            viewModel.refreshDownloadAvailability()
            advanceUntilIdle()
            assertNull(viewModel.uiState.value.currentDownloadTask)
            assertNull(viewModel.resolveShareableLocalUri())

            // User restores video from Gallery Trash and returns to Watch.
            downloadRepo.setReadableUris(setOf(uri))
            viewModel.refreshDownloadAvailability()
            advanceUntilIdle()
            assertEquals("c1", viewModel.uiState.value.currentDownloadTask?.contentId)
            assertEquals(uri, viewModel.resolveShareableLocalUri())
        }

    @Test
    fun `offline mode filters externally deleted files from queue and rejects missing target`() =
        runTest(testDispatcher) {
            val alive = completedTask(
                contentId = "off-alive",
                programmeId = "p1",
                programmeName = "节目一",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "存在视频",
                uri = "content://media/external/video/media/1",
            )
            val missing = completedTask(
                contentId = "off-missing",
                programmeId = "p2",
                programmeName = "节目二",
                dateId = "d2",
                broadcastDate = "2026-12-24",
                title = "相册已删视频",
                uri = "content://media/external/video/media/2",
            )
            val downloadRepo = FakeDownloadRepository(
                tasks = listOf(alive, missing),
                readableUris = setOf(alive.mediaStoreUri!!),
            )
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", offlineContentId = "off-alive"))
            advanceUntilIdle()

            assertEquals(listOf("off-alive"), viewModel.uiState.value.offlineTasks.map { it.contentId })
            assertEquals(listOf("off-alive"), playback.loadQueueCalls.single().items.map { it.content.id })

            // Trying to open the missing offline target directly surfaces a clean error state.
            val missingPlayback = FakeWatchPlaybackController()
            val missingVm = createViewModel(
                downloadRepository = downloadRepo,
                playbackController = missingPlayback,
            )
            missingVm.bindArgs(WatchRouteArgs(programmeId = "p2", offlineContentId = "off-missing"))
            advanceUntilIdle()

            assertEquals("该离线视频不存在或已被移除", missingVm.uiState.value.contentsError)
            assertTrue(missingPlayback.loadQueueCalls.isEmpty())
        }

    @Test
    fun `500ms progress ticks and unrelated background downloads do not re-emit WatchUiState`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(clip("c1", "测试视频", playable = true)),
                ),
            )
            val downloadRepo = FakeDownloadRepository()
            val playback = FakeWatchPlaybackController()
            val viewModel = createViewModel(
                programmeRepository = programmeRepo,
                downloadRepository = downloadRepo,
                playbackController = playback,
            )

            viewModel.bindArgs(WatchRouteArgs(programmeId = "p1", dateId = "d1", videoId = "c1"))
            advanceUntilIdle()

            viewModel.uiState.test {
                // Consume settled initial snapshot.
                awaitItem()

                // High-frequency playback progress ticks must bypass WatchUiState completely.
                playback.emitProgressTick(positionMs = 5_000L)
                playback.emitProgressTick(positionMs = 5_500L)
                advanceUntilIdle()
                expectNoEvents()
                assertEquals(5_500L, viewModel.playbackProgress.value.positionMs)

                // Unrelated download progress tick for another programme must also be ignored.
                downloadRepo.setCompletedOrder(
                    listOf(
                        DownloadTask(
                            contentId = "other-programme-clip",
                            programmeId = "p999",
                            programmeName = "其他节目",
                            dateId = "d999",
                            broadcastDate = "2026-12-25",
                            title = "后台下载中",
                            coverUrl = null,
                            sourceUrl = "https://vod.sctv.com/other.mp4",
                            quality = DownloadQuality.ORIGINAL,
                            sanitizedFilename = "other.mp4",
                            status = DownloadStatus.DOWNLOADING,
                            downloadedBytes = 1024L,
                            totalBytes = 4096L,
                            speedBytesPerSec = 512L,
                            mediaStoreUri = null,
                            errorMessage = null,
                            createdAtEpochMs = 1_000L,
                            updatedAtEpochMs = 2_000L,
                        ),
                    ),
                )
                advanceUntilIdle()
                expectNoEvents()
            }
        }

    private fun createViewModel(
        programmeRepository: ProgrammeRepository = FakeProgrammeRepository(),
        watchHistoryRepository: WatchHistoryRepository = FakeWatchHistoryRepository(),
        savedVideoRepository: SavedVideoRepository = FakeSavedVideoRepository(),
        preferencesRepository: PreferencesRepository = FakePreferencesRepository(),
        downloadRepository: DownloadRepository = FakeDownloadRepository(),
        mediaSourceResolver: MediaSourceResolver = FakeMediaSourceResolver(downloadRepository),
        downloadManager: SctvDownloadManager = FakeSctvDownloadManager(),
        playbackController: WatchPlaybackController = FakeWatchPlaybackController(),
    ): WatchViewModel = WatchViewModel(
        programmeRepository = programmeRepository,
        watchHistoryRepository = watchHistoryRepository,
        savedVideoRepository = savedVideoRepository,
        preferencesRepository = preferencesRepository,
        downloadRepository = downloadRepository,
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

    private class FakeWatchHistoryRepository : WatchHistoryRepository {
        private val entries = MutableStateFlow<List<WatchHistoryEntry>>(emptyList())

        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = entries
        override suspend fun getEntry(contentId: String): WatchHistoryEntry? =
            entries.value.firstOrNull { it.contentId == contentId }

        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            entries.update { current -> listOf(entry) + current.filterNot { it.contentId == entry.contentId } }
        }

        override suspend fun delete(contentId: String) {
            entries.update { current -> current.filterNot { it.contentId == contentId } }
        }

        override suspend fun clearAll() {
            entries.value = emptyList()
        }
    }

    private class FakePreferencesRepository : PreferencesRepository {
        private val state = MutableStateFlow(UserPreferences())
        override val preferences: Flow<UserPreferences> = state.asStateFlow()

        override suspend fun setThemeMode(mode: ThemeMode) {
            state.update { it.copy(themeMode = mode) }
        }

        override suspend fun setUseDynamicColor(enabled: Boolean) {
            state.update { it.copy(useDynamicColor = enabled) }
        }

        override suspend fun togglePinnedProgramme(programmeId: String) {}
        override suspend fun setDefaultPlaybackSpeed(speed: Float) {
            state.update { it.copy(defaultPlaybackSpeed = speed) }
        }

        override suspend fun setAutoPlay(enabled: Boolean) {
            state.update { it.copy(autoPlay = enabled) }
        }

        override suspend fun setAutoPlayNext(enabled: Boolean) {
            state.update { it.copy(autoPlayNext = enabled) }
        }

        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {
            state.update { it.copy(defaultDownloadQuality = quality) }
        }

        override suspend fun setWifiOnlyDownloads(enabled: Boolean) {
            state.update { it.copy(wifiOnlyDownloads = enabled) }
        }
    }

    private class FakeDownloadRepository(
        tasks: List<DownloadTask> = emptyList(),
        readableUris: Set<String> = emptySet(),
    ) : DownloadRepository {
        private val state = MutableStateFlow(tasks)
        private val completedState = MutableStateFlow(tasks.filter { it.status == DownloadStatus.COMPLETED })
        private var currentReadableUris: Set<String> = readableUris

        fun setCompletedOrder(tasks: List<DownloadTask>) {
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
            if (task != null && task.status == DownloadStatus.COMPLETED && downloadRepository.isLocalFileReadable(task.mediaStoreUri)) {
                return ResolvedPlaybackSource(task.mediaStoreUri!!, task.quality, isLocal = true)
            }
            return content.videoUrl?.let { ResolvedPlaybackSource(it, DownloadQuality.ORIGINAL, isLocal = false) }
        }

        override suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource? {
            val task = downloadRepository.getTask(contentId) ?: return null
            return if (task.status == DownloadStatus.COMPLETED && downloadRepository.isLocalFileReadable(task.mediaStoreUri)) {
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

        override suspend fun pause(contentId: String) {}
        override suspend fun resume(contentId: String) {}
        override suspend fun cancel(contentId: String) {}
        override suspend fun retry(contentId: String) {}
        override suspend fun pauseAll() {}
        override suspend fun resumeAll() {}
        override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) {}
    }

    private class FakeWatchPlaybackController : WatchPlaybackController {
        val loadQueueCalls = mutableListOf<LoadQueueCall>()
        val playIndexCalls = mutableListOf<Int>()
        var pauseAndPersistCalls = 0

        private val _playbackState = MutableStateFlow(ActivePlaybackState())
        override val playbackState: StateFlow<ActivePlaybackState> = _playbackState.asStateFlow()

        private val _playbackProgress = MutableStateFlow(PlaybackProgress())
        override val playbackProgress: StateFlow<PlaybackProgress> = _playbackProgress.asStateFlow()

        fun emitProgressTick(positionMs: Long, durationMs: Long = 120_000L, bufferedMs: Long = positionMs + 5_000L) {
            _playbackProgress.value = PlaybackProgress(
                positionMs = positionMs,
                durationMs = durationMs,
                bufferedPositionMs = bufferedMs,
            )
        }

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
                isLocalPlayback = items.getOrNull(safeIndex)?.isOfflineOnly == true,
            )
        }

        override suspend fun switchQuality(quality: DownloadQuality) {
            _playbackState.update { it.copy(activeQuality = quality) }
        }

        override suspend fun setSpeed(speed: Float) {
            _playbackState.update { it.copy(speed = speed) }
        }

        override fun setTemporarySpeed(speed: Float?) {}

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
            _playbackState.update { it.copy(positionMs = positionMs) }
        }

        override fun seekBy(deltaMs: Long) {
            val next = (_playbackProgress.value.positionMs + deltaMs).coerceAtLeast(0L)
            _playbackProgress.update { it.copy(positionMs = next) }
            _playbackState.update { it.copy(positionMs = next) }
        }

        override suspend fun playIndex(index: Int) {
            playIndexCalls += index
            _playbackState.update { state ->
                val item = state.queue.getOrNull(index) ?: return@update state
                state.copy(currentItem = item, currentIndex = index, isPlaying = true)
            }
        }

        override suspend fun playNext() {}
        override suspend fun retryCurrent() {}

        override fun pauseAndPersist() {
            pauseAndPersistCalls += 1
            _playbackState.update { it.copy(isPlaying = false) }
        }

        override fun clearResumedNotice() {
            _playbackState.update { it.copy(resumedFromMs = null) }
        }

        override fun restartFromBeginning() {
            _playbackProgress.update { it.copy(positionMs = 0L) }
            _playbackState.update { it.copy(positionMs = 0L, resumedFromMs = null) }
        }

        override fun clearTransientMessage() {
            _playbackState.update { it.copy(transientMessage = null) }
        }
    }
}
