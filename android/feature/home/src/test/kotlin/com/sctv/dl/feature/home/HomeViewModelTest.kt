package com.sctv.dl.feature.home

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.search.CachedSearchClip
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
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
class HomeViewModelTest {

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
    fun `orders pinned programmes before unpinned while preserving catalogue order within each group`() =
        runTest(testDispatcher) {
            val catalogue = listOf(
                programme("p1", "四川新闻联播"),
                programme("p2", "今日视线"),
                programme("p3", "新闻现场"),
                programme("p4", "蜀地观察"),
                programme("p5", "川江纪事"),
            )
            val programmeRepo = FakeProgrammeRepository(programmes = catalogue)
            val historyRepo = FakeWatchHistoryRepository()
            // Intentionally specify pinned IDs out of catalogue order to verify group order stability.
            val preferencesRepo = FakePreferencesRepository(
                initial = UserPreferences(pinnedProgrammeIds = listOf("p4", "p2")),
            )

            val viewModel = HomeViewModel(programmeRepo, historyRepo, preferencesRepo, testDispatcher)
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertFalse(state.isLoading)
            assertNull(state.errorMessage)
            assertEquals(
                listOf("p2", "p4", "p1", "p3", "p5"),
                state.programmes.map { it.id },
            )
            assertEquals(setOf("p2", "p4"), state.pinnedProgrammeIds)
        }

    @Test
    fun `loads spotlight latest clips without blocking programme grid render`() =
        runTest(testDispatcher) {
            val spotlightGate = CompletableDeferred<List<BroadcastDate>>()
            val catalogue = listOf(
                programme("p1", "四川新闻联播"),
                programme("p2", "今日视线"),
                programme("p3", "新闻现场"),
                programme("p4", "蜀地观察"),
                programme("p5", "川江纪事"),
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = catalogue,
                datesByProgramme = mapOf(
                    "p1" to listOf(
                        BroadcastDate(id = "d1-old", date = "2026-12-24"),
                        BroadcastDate(id = "d1-new", date = "2026-12-25"),
                    ),
                    "p2" to listOf(BroadcastDate(id = "d2-new", date = "2026-12-25")),
                    "p3" to listOf(BroadcastDate(id = "d3-new", date = "2026-12-25")),
                    "p4" to listOf(BroadcastDate(id = "d4-new", date = "2026-12-25")),
                    "p5" to listOf(BroadcastDate(id = "d5-new", date = "2026-12-25")),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d1-new") to listOf(
                        clip("c1-dead", "不可播旧条", playable = false),
                        clip("c1-live", "成渝双城记", playable = true),
                    ),
                    ("p2" to "d2-new") to listOf(clip("c2-live", "今日关注", playable = true)),
                    ("p3" to "d3-new") to listOf(clip("c3-live", "现场直击", playable = true)),
                    ("p4" to "d4-new") to listOf(clip("c4-live", "观察室", playable = true)),
                    ("p5" to "d5-new") to listOf(clip("c5-live", "江畔纪行", playable = true)),
                ),
                datesInterceptor = { _, _ -> spotlightGate.await() },
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }

            // Flush programme load while spotlight dates remain suspended.
            runCurrent()

            val midState = viewModel.uiState.value
            assertFalse(midState.isLoading)
            assertEquals(5, midState.programmes.size)
            assertTrue(midState.isSpotlightLoading)
            assertTrue(midState.spotlightItems.isEmpty())

            // Release spotlight dates; fallback uses the first 4 catalogue programmes when unpinned.
            spotlightGate.complete(emptyList())
            programmeRepo.datesInterceptor = null
            advanceUntilIdle()

            val loadedState = viewModel.uiState.value
            assertFalse(loadedState.isSpotlightLoading)
            assertEquals(listOf("p1", "p2", "p3", "p4"), loadedState.spotlightItems.map { it.programmeId })
            assertEquals("d1-new", loadedState.spotlightItems.first().dateId)
            assertEquals("c1-live", loadedState.spotlightItems.first().videoId)
            assertEquals("2026-12-25", loadedState.spotlightItems.first().broadcastDate)
        }

    @Test
    fun `spotlight prioritizes pinned programmes and caps continue watching at 6 entries`() =
        runTest(testDispatcher) {
            val catalogue = listOf(
                programme("p1", "四川新闻联播"),
                programme("p2", "今日视线"),
                programme("p3", "新闻现场"),
                programme("p4", "蜀地观察"),
                programme("p5", "川江纪事"),
            )
            val history = (1..8).map { index ->
                WatchHistoryEntry(
                    contentId = "h$index",
                    programmeId = "p1",
                    programmeName = "四川新闻联播",
                    dateId = "d$index",
                    broadcastDate = "2026-12-2$index",
                    title = "剧集 $index",
                    coverUrl = null,
                    positionMs = index * 10_000L,
                    durationMs = 100_000L,
                    watchedAtEpochMs = 1_000L - index,
                )
            }
            val programmeRepo = FakeProgrammeRepository(
                programmes = catalogue,
                datesByProgramme = mapOf(
                    "p1" to listOf(BroadcastDate(id = "d1", date = "2026-12-25")),
                    "p2" to listOf(BroadcastDate(id = "d2", date = "2026-12-25")),
                    "p3" to listOf(BroadcastDate(id = "d3", date = "2026-12-25")),
                    "p5" to listOf(BroadcastDate(id = "d5", date = "2026-12-25")),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(clip("c1", "四川新闻联播最新", playable = true)),
                    ("p2" to "d2") to listOf(clip("c2", "今日视线最新", playable = true)),
                    ("p3" to "d3") to listOf(clip("c3", "新闻现场最新", playable = true)),
                    ("p5" to "d5") to listOf(clip("c5", "川江纪事最新", playable = true)),
                ),
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(history),
                preferencesRepository = FakePreferencesRepository(
                    initial = UserPreferences(pinnedProgrammeIds = listOf("p5", "p3")),
                ),
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }

            advanceUntilIdle()

            val state = viewModel.uiState.value
            // Pinned programmes come first in catalogue order, filled up to 4 with top catalogue items.
            assertEquals(listOf("p3", "p5", "p1", "p2"), state.spotlightItems.map { it.programmeId })
            assertEquals(listOf(true, true, false, false), state.spotlightItems.map { it.isPinned })
            assertEquals(listOf("h1", "h2", "h3", "h4", "h5", "h6"), state.continueWatching.map { it.contentId })
        }

    @Test
    fun `refresh triggers forceRefresh true for programmes and spotlight`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(programme("p1", "四川新闻联播")),
                datesByProgramme = mapOf("p1" to listOf(BroadcastDate("d1", "2026-12-25"))),
                contentsByKey = mapOf(("p1" to "d1") to listOf(clip("c1", "最新一期", playable = true))),
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            assertEquals(listOf(false), programmeRepo.programmeForceRefreshCalls)
            assertEquals(listOf("p1" to false), programmeRepo.dateForceRefreshCalls)
            assertEquals(listOf(Triple("p1", "d1", false)), programmeRepo.contentForceRefreshCalls)

            viewModel.refresh()
            advanceUntilIdle()

            assertEquals(listOf(false, true), programmeRepo.programmeForceRefreshCalls)
            assertEquals(listOf("p1" to false, "p1" to true), programmeRepo.dateForceRefreshCalls)
            assertEquals(
                listOf(Triple("p1", "d1", false), Triple("p1", "d1", true)),
                programmeRepo.contentForceRefreshCalls,
            )
            assertFalse(viewModel.uiState.value.isRefreshing)
        }

    @Test
    fun `togglePin persists pin state and emits Chinese snackbar feedback`() =
        runTest(testDispatcher) {
            val target = programme("p1", "四川新闻联播")
            val programmeRepo = FakeProgrammeRepository(programmes = listOf(target))
            val preferencesRepo = FakePreferencesRepository()
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = preferencesRepo,
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            viewModel.snackbarMessages.test {
                viewModel.togglePin(target)
                assertEquals("已置顶「四川新闻联播」", awaitItem())
                advanceUntilIdle()
                assertEquals(setOf("p1"), viewModel.uiState.value.pinnedProgrammeIds)

                viewModel.togglePin(target)
                assertEquals("已取消置顶「四川新闻联播」", awaitItem())
                advanceUntilIdle()
                assertTrue(viewModel.uiState.value.pinnedProgrammeIds.isEmpty())
            }
        }

    @Test
    fun `surfaces error message when initial load fails and recovers on refresh`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(programme("p1", "四川新闻联播")),
                programmeError = ProgrammeFailure(ProgrammeFailureKind.NETWORK, "网络连接失败"),
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            val failedState = viewModel.uiState.value
            assertFalse(failedState.isLoading)
            assertNotNull(failedState.errorMessage)
            assertTrue(failedState.programmes.isEmpty())

            programmeRepo.programmeError = null
            viewModel.refresh()
            advanceUntilIdle()

            val recoveredState = viewModel.uiState.value
            assertNull(recoveredState.errorMessage)
            assertEquals(listOf("p1"), recoveredState.programmes.map { it.id })
        }

    @Test
    fun `overlapping spotlight replacement keeps isSpotlightLoading true until latest job finishes`() =
        runTest(testDispatcher) {
            val firstGate = CompletableDeferred<List<BroadcastDate>>()
            val secondGate = CompletableDeferred<List<BroadcastDate>>()
            val catalogue = listOf(
                programme("p1", "四川新闻联播"),
                programme("p2", "今日视线"),
                programme("p3", "新闻现场"),
                programme("p4", "蜀地观察"),
                programme("p5", "川江纪事"),
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = catalogue,
                datesByProgramme = mapOf(
                    "p2" to listOf(BroadcastDate("d2", "2026-12-25")),
                    "p3" to listOf(BroadcastDate("d3", "2026-12-25")),
                    "p4" to listOf(BroadcastDate("d4", "2026-12-25")),
                ),
                contentsByKey = mapOf(
                    ("p1" to "d1") to listOf(clip("c1", "旧版头条", playable = true)),
                    ("p2" to "d2") to listOf(clip("c2", "今日视线头条", playable = true)),
                    ("p3" to "d3") to listOf(clip("c3", "新闻现场头条", playable = true)),
                    ("p4" to "d4") to listOf(clip("c4", "蜀地观察头条", playable = true)),
                    ("p5" to "d5") to listOf(clip("c5", "新版置顶头条", playable = true)),
                ),
                datesInterceptor = { programmeId, _ ->
                    when (programmeId) {
                        "p1" -> firstGate.await()
                        "p5" -> secondGate.await()
                        else -> emptyList()
                    }
                },
            )
            val preferencesRepo = FakePreferencesRepository(
                initial = UserPreferences(pinnedProgrammeIds = listOf("p1")),
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = preferencesRepo,
                computationDispatcher = testDispatcher,
            )

            viewModel.uiState
                .map { it.isSpotlightLoading }
                .distinctUntilChanged()
                .test {
                    // Initial default false before spotlight request begins.
                    assertFalse(awaitItem())

                    runCurrent()
                    // Request #1 (p1 pinned + p2, p3, p4) is now in flight waiting on firstGate.
                    assertTrue(awaitItem())

                    // Replace request #1 by pinning p5 while p1 is still suspended.
                    preferencesRepo.togglePinnedProgramme("p1")
                    preferencesRepo.togglePinnedProgramme("p5")
                    runCurrent()

                    // Must NOT emit a premature false when request #1 is cancelled.
                    expectNoEvents()
                    assertTrue(viewModel.uiState.value.isSpotlightLoading)

                    // Release superseded gate; loading must remain true waiting for request #2 (p5).
                    firstGate.complete(listOf(BroadcastDate("d1", "2026-12-24")))
                    runCurrent()
                    expectNoEvents()
                    assertTrue(viewModel.uiState.value.isSpotlightLoading)

                    // Complete latest request #2; only now should loading transition to false.
                    secondGate.complete(listOf(BroadcastDate("d5", "2026-12-25")))
                    advanceUntilIdle()

                    assertFalse(awaitItem())
                    assertEquals(
                        listOf("p5", "p1", "p2", "p3"),
                        viewModel.uiState.value.spotlightItems.map { it.programmeId },
                    )
                    assertEquals("c5", viewModel.uiState.value.spotlightItems.first().videoId)
                }
        }

    @Test
    fun `cold start with delayed pins and pull-to-refresh each trigger one exact spotlight batch`() =
        runTest(testDispatcher) {
            val catalogue = listOf(
                programme("p1", "四川新闻联播"),
                programme("p2", "今日视线"),
                programme("p3", "新闻现场"),
                programme("p4", "蜀地观察"),
                programme("p5", "川江纪事"),
            )
            val delayedPrefs = DelayedPreferencesRepository()
            val programmeRepo = FakeProgrammeRepository(
                programmes = catalogue,
                datesByProgramme = mapOf(
                    "p2" to listOf(BroadcastDate("d2", "2026-12-25")),
                    "p3" to listOf(BroadcastDate("d3", "2026-12-25")),
                    "p4" to listOf(BroadcastDate("d4", "2026-12-25")),
                ),
                contentsByKey = mapOf(
                    ("p2" to "d2") to listOf(clip("c2", "今日视线最新", playable = true)),
                    ("p3" to "d3") to listOf(clip("c3", "新闻现场最新", playable = true)),
                    ("p4" to "d4") to listOf(clip("c4", "蜀地观察最新", playable = true)),
                ),
            )
            val viewModel = HomeViewModel(
                programmeRepository = programmeRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = delayedPrefs,
                computationDispatcher = testDispatcher,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }

            // Catalogue finishes while DataStore has not yet emitted persisted pins.
            runCurrent()
            assertFalse(viewModel.uiState.value.isLoading)
            assertEquals(5, viewModel.uiState.value.programmes.size)
            assertTrue(programmeRepo.dateForceRefreshCalls.isEmpty())

            // Emit persisted pins (p4, p2); expect pinned-first filled to 4: [p2, p4, p1, p3] with forceRefresh = false.
            delayedPrefs.emit(UserPreferences(pinnedProgrammeIds = listOf("p4", "p2")))
            advanceUntilIdle()
            assertEquals(
                listOf("p2" to false, "p4" to false, "p1" to false, "p3" to false),
                programmeRepo.dateForceRefreshCalls,
            )

            // Pull-to-refresh must trigger exactly one batch with forceRefresh = true.
            viewModel.refresh()
            advanceUntilIdle()
            assertEquals(
                listOf(
                    "p2" to false, "p4" to false, "p1" to false, "p3" to false,
                    "p2" to true, "p4" to true, "p1" to true, "p3" to true,
                ),
                programmeRepo.dateForceRefreshCalls,
            )

            // Subsequent pin toggle (p5) must reorder targets and NOT inherit forceRefresh = true.
            delayedPrefs.togglePinnedProgramme("p5")
            advanceUntilIdle()
            assertEquals(
                listOf(
                    "p2" to false, "p4" to false, "p1" to false, "p3" to false,
                    "p2" to true, "p4" to true, "p1" to true, "p3" to true,
                    "p2" to false, "p4" to false, "p5" to false, "p1" to false,
                ),
                programmeRepo.dateForceRefreshCalls,
            )
        }

    @Test
    fun `occluded HomeViewModel pauses watch-history churn until visible again`() =
        runTest(testDispatcher) {
            val historyRepo = FakeWatchHistoryRepository(
                listOf(
                    WatchHistoryEntry(
                        contentId = "h1",
                        programmeId = "p1",
                        programmeName = "四川新闻联播",
                        dateId = "d1",
                        broadcastDate = "2026-12-25",
                        title = "新闻联播",
                        coverUrl = null,
                        positionMs = 10_000L,
                        durationMs = 100_000L,
                        watchedAtEpochMs = 1_000L,
                    ),
                ),
            )
            val viewModel = HomeViewModel(
                programmeRepository = FakeProgrammeRepository(listOf(programme("p1", "四川新闻联播"))),
                watchHistoryRepository = historyRepo,
                preferencesRepository = FakePreferencesRepository(),
                computationDispatcher = testDispatcher,
            )

            viewModel.uiState.test {
                advanceUntilIdle()
                val settled = expectMostRecentItem()
                assertEquals(10_000L, settled.continueWatching.single().positionMs)

                // Occlude Home (e.g., WatchScreen pushed on Layer 1).
                viewModel.setVisible(false)
                advanceUntilIdle()

                historyRepo.recordProgress(
                    settled.continueWatching.single().copy(
                        positionMs = 25_000L,
                        watchedAtEpochMs = 2_000L,
                    ),
                )
                advanceUntilIdle()
                expectNoEvents()
                // Last snapshot stays intact for Predictive Back preview.
                assertEquals(10_000L, viewModel.uiState.value.continueWatching.single().positionMs)

                // Pop WatchScreen -> Home becomes visible and immediately reflects 25s.
                viewModel.setVisible(true)
                advanceUntilIdle()
                val resumed = awaitItem()
                assertEquals(25_000L, resumed.continueWatching.single().positionMs)
            }
        }

    private fun programme(id: String, name: String) = Programme(
        id = id,
        name = name,
        coverUrl = "https://img.sctv.com/$id.jpg",
    )

    private fun clip(id: String, title: String, playable: Boolean) = ProgrammeContent(
        id = id,
        title = title,
        coverUrl = "https://img.sctv.com/$id.jpg",
        videoUrl = if (playable) "https://vod.sctv.com/$id.mp4" else null,
        standardVideoUrl = null,
        pubTime = "2026-12-25 18:30:00",
        playable = playable,
    )

    private class FakeProgrammeRepository(
        private val programmes: List<Programme>,
        private val datesByProgramme: Map<String, List<BroadcastDate>> = emptyMap(),
        private val contentsByKey: Map<Pair<String, String>, List<ProgrammeContent>> = emptyMap(),
        var programmeError: Throwable? = null,
        var datesInterceptor: (suspend (String, Boolean) -> List<BroadcastDate>)? = null,
    ) : ProgrammeRepository {

        val programmeForceRefreshCalls = mutableListOf<Boolean>()
        val dateForceRefreshCalls = mutableListOf<Pair<String, Boolean>>()
        val contentForceRefreshCalls = mutableListOf<Triple<String, String, Boolean>>()

        private val _cachedSearchClips = MutableStateFlow<List<CachedSearchClip>>(emptyList())
        override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
            _cachedSearchClips.asStateFlow()

        override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> {
            programmeForceRefreshCalls += forceRefresh
            programmeError?.let { throw it }
            return programmes
        }

        override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> {
            dateForceRefreshCalls += programmeId to forceRefresh
            datesInterceptor?.let { interceptor ->
                val override = interceptor(programmeId, forceRefresh)
                if (override.isNotEmpty()) {
                    return override
                }
            }
            return datesByProgramme[programmeId].orEmpty()
        }

        override suspend fun getContents(
            programmeId: String,
            dateId: String,
            forceRefresh: Boolean,
        ): List<ProgrammeContent> {
            contentForceRefreshCalls += Triple(programmeId, dateId, forceRefresh)
            return contentsByKey[programmeId to dateId].orEmpty()
        }

        override fun clearMetadataCache() {
            _cachedSearchClips.value = emptyList()
        }
    }

    private class FakeWatchHistoryRepository(
        entries: List<WatchHistoryEntry> = emptyList(),
    ) : WatchHistoryRepository {

        private val flow = MutableStateFlow(entries)

        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = flow

        override suspend fun getEntry(contentId: String): WatchHistoryEntry? =
            flow.value.firstOrNull { it.contentId == contentId }

        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            flow.update { current -> listOf(entry) + current.filterNot { it.contentId == entry.contentId } }
        }

        override suspend fun delete(contentId: String) {
            flow.update { current -> current.filterNot { it.contentId == contentId } }
        }

        override suspend fun clearAll() {
            flow.value = emptyList()
        }
    }

    private class FakePreferencesRepository(
        initial: UserPreferences = UserPreferences(),
    ) : PreferencesRepository {

        private val state = MutableStateFlow(initial)
        override val preferences: Flow<UserPreferences> = state.asStateFlow()

        override suspend fun setThemeMode(mode: ThemeMode) {
            state.update { it.copy(themeMode = mode) }
        }

        override suspend fun setUseDynamicColor(enabled: Boolean) {
            state.update { it.copy(useDynamicColor = enabled) }
        }

        override suspend fun togglePinnedProgramme(programmeId: String) {
            state.update { current ->
                val updated = if (programmeId in current.pinnedProgrammeIds) {
                    current.pinnedProgrammeIds - programmeId
                } else {
                    current.pinnedProgrammeIds + programmeId
                }
                current.copy(pinnedProgrammeIds = updated)
            }
        }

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

    private class DelayedPreferencesRepository : PreferencesRepository {

        private val state = MutableSharedFlow<UserPreferences>(replay = 1)
        private var current = UserPreferences()
        override val preferences: Flow<UserPreferences> = state

        suspend fun emit(value: UserPreferences) {
            current = value
            state.emit(value)
        }

        override suspend fun setThemeMode(mode: ThemeMode) {}
        override suspend fun setUseDynamicColor(enabled: Boolean) {}

        override suspend fun togglePinnedProgramme(programmeId: String) {
            val updated = if (programmeId in current.pinnedProgrammeIds) {
                current.pinnedProgrammeIds - programmeId
            } else {
                current.pinnedProgrammeIds + programmeId
            }
            emit(current.copy(pinnedProgrammeIds = updated))
        }

        override suspend fun setDefaultPlaybackSpeed(speed: Float) {}
        override suspend fun setAutoPlay(enabled: Boolean) {}
        override suspend fun setAutoPlayNext(enabled: Boolean) {}
        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {}
        override suspend fun setWifiOnlyDownloads(enabled: Boolean) {}
    }
}
