package com.sctv.dl.feature.search

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.CachedSearchClip
import com.sctv.dl.feature.search.engine.QuickJumpAction
import com.sctv.dl.feature.search.engine.QuickJumpGroupKind
import java.time.LocalDate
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
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class SearchViewModelTest {

    private val testDispatcher = StandardTestDispatcher()
    private val fixedDate = LocalDate.of(2026, 12, 25)

    @BeforeEach
    fun setUp() {
        Dispatchers.setMain(testDispatcher)
    }

    @AfterEach
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun `returns zero-query defaults and quick date chips when query is blank`() =
        runTest(testDispatcher) {
            val programmes = listOf(
                Programme("p1", "四川新闻联播", null),
                Programme("p2", "今日视线", null),
            )
            val history = listOf(
                historyEntry("h1", "p1", "四川新闻联播", "昨天的晚间新闻", 100L),
                historyEntry("h2", "p2", "今日视线", "街头采访", 90L),
                historyEntry("h3", "p1", "四川新闻联播", "早间快报", 80L),
                historyEntry("h4", "p2", "今日视线", "应被截断的第四条", 70L),
            )
            val viewModel = SearchViewModel(
                programmeRepository = FakeProgrammeRepository(programmes = programmes),
                savedVideoRepository = FakeSavedVideoRepository(),
                watchHistoryRepository = FakeWatchHistoryRepository(history),
                preferencesRepository = FakePreferencesRepository(
                    initial = UserPreferences(pinnedProgrammeIds = listOf("p2")),
                ),
                referenceDateProvider = { fixedDate },
                computationDispatcher = testDispatcher,
            )
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertEquals("", state.query)
            assertEquals(listOf("今天", "昨天", "前天"), state.quickDateChips.map { it.label })
            assertEquals(
                listOf("2026-12-25", "2026-12-24", "2026-12-23"),
                state.quickDateChips.map { it.isoDate },
            )

            assertEquals(
                listOf(QuickJumpGroupKind.PROGRAMME, QuickJumpGroupKind.HISTORY),
                state.groups.map { it.kind },
            )
            // Pinned programme ranks first with badge.
            assertEquals("p2", (state.groups[0].items.first().action as QuickJumpAction.OpenProgramme).programme.id)
            assertEquals("置顶", state.groups[0].items.first().badge)
            // Default history caps at 3 items.
            assertEquals(3, state.groups[1].items.size)
        }

    @Test
    fun `updates groups synchronously on keystroke with zero network fetches and ranks date jump first`() =
        runTest(testDispatcher) {
            val programmes = listOf(
                Programme("p1", "四川新闻联播", null),
                Programme("p2", "今日视线", null),
            )
            val cachedClip = CachedSearchClip(
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d-20261225",
                broadcastDate = "2026-12-25",
                content = ProgrammeContent(
                    id = "clip-1",
                    title = "成渝高铁新进展",
                    coverUrl = null,
                    videoUrl = "https://vod.sctv.com/clip-1.mp4",
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = true,
                ),
            )
            val unplayableClip = CachedSearchClip(
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d-20261224",
                broadcastDate = "2026-12-24",
                content = ProgrammeContent(
                    id = "clip-2",
                    title = "成渝高铁旧版无视频",
                    coverUrl = null,
                    videoUrl = null,
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = false,
                ),
            )
            val programmeRepo = FakeProgrammeRepository(
                programmes = programmes,
                initialClips = listOf(cachedClip, unplayableClip),
            )
            val viewModel = SearchViewModel(
                programmeRepository = programmeRepo,
                savedVideoRepository = FakeSavedVideoRepository(),
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                referenceDateProvider = { fixedDate },
                computationDispatcher = testDispatcher,
            )
            advanceUntilIdle()

            val baselineProgrammeCalls = programmeRepo.getProgrammesCalls
            assertEquals(0, programmeRepo.getDatesCalls)
            assertEquals(0, programmeRepo.getContentsCalls)

            viewModel.uiState.test {
                // Initial blank state.
                awaitItem()

                // Keystroke 1: "xwlb 20251001" synchronously puts 日期直达 first.
                viewModel.onQueryChange("xwlb 20251001")
                val dateJumpState = awaitItem()
                assertEquals(QuickJumpGroupKind.DATE_JUMP, dateJumpState.groups.first().kind)
                assertEquals("日期直达", dateJumpState.groups.first().title)
                val openDate = dateJumpState.groups.first().items.first().action as QuickJumpAction.OpenDate
                assertEquals("p1", openDate.programmeId)
                assertEquals("2025-10-01", openDate.isoDate)

                // Keystroke 2: "高铁" synchronously surfaces cached clips including unplayable flag.
                viewModel.onQueryChange("高铁")
                val clipState = awaitItem()
                val clipGroup = clipState.groups.first { it.kind == QuickJumpGroupKind.CACHED_CLIP }
                assertEquals("最新播出", clipGroup.title)
                assertTrue(clipGroup.items[0].playable)
                assertFalse(clipGroup.items[1].playable)
                assertEquals("暂无视频", clipGroup.items[1].badge)

                // Keystroke 3: clearing query restores zero-query defaults synchronously.
                viewModel.onQueryChange("")
                val resetState = awaitItem()
                assertEquals(listOf(QuickJumpGroupKind.PROGRAMME), resetState.groups.map { it.kind })
            }

            // Strictly zero repository fetches triggered by typing.
            assertEquals(baselineProgrammeCalls, programmeRepo.getProgrammesCalls)
            assertEquals(0, programmeRepo.getDatesCalls)
            assertEquals(0, programmeRepo.getContentsCalls)
        }

    @Test
    fun `onOverlayOpened resets query cleanly without refetching already loaded programmes`() =
        runTest(testDispatcher) {
            val programmeRepo = FakeProgrammeRepository(
                programmes = listOf(Programme("p1", "四川新闻联播", null)),
            )
            val viewModel = SearchViewModel(
                programmeRepository = programmeRepo,
                savedVideoRepository = FakeSavedVideoRepository(),
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                referenceDateProvider = { fixedDate },
                computationDispatcher = testDispatcher,
            )
            advanceUntilIdle()
            val baselineCalls = programmeRepo.getProgrammesCalls

            viewModel.onQueryChange("昨天")
            advanceUntilIdle()
            assertEquals("昨天", viewModel.uiState.value.query)

            viewModel.onOverlayOpened()
            advanceUntilIdle()

            assertEquals("", viewModel.uiState.value.query)
            assertEquals(baselineCalls, programmeRepo.getProgrammesCalls)
        }

    @Test
    fun `surfaces saved videos in zero-query and keyword results reactively`() =
        runTest(testDispatcher) {
            val savedRepo = FakeSavedVideoRepository(
                listOf(
                    SavedVideoEntry(
                        contentId = "s1",
                        programmeId = "p2",
                        programmeName = "今日视线",
                        dateId = "d-s1",
                        broadcastDate = "2026-12-25",
                        title = "非遗手艺专题报道",
                        coverUrl = null,
                        savedAtMs = 500L,
                    ),
                ),
            )
            val viewModel = SearchViewModel(
                programmeRepository = FakeProgrammeRepository(programmes = emptyList()),
                savedVideoRepository = savedRepo,
                watchHistoryRepository = FakeWatchHistoryRepository(),
                preferencesRepository = FakePreferencesRepository(),
                referenceDateProvider = { fixedDate },
                computationDispatcher = testDispatcher,
            )
            advanceUntilIdle()

            assertEquals(
                listOf(QuickJumpGroupKind.SAVED),
                viewModel.uiState.value.groups.map { it.kind },
            )
            assertEquals("已收藏", viewModel.uiState.value.groups.single().items.single().badge)

            viewModel.onQueryChange("非遗")
            advanceUntilIdle()
            assertEquals(
                listOf("saved:s1"),
                viewModel.uiState.value.groups.single().items.map { it.id },
            )
        }

    private fun historyEntry(
        contentId: String,
        programmeId: String,
        programmeName: String,
        title: String,
        watchedAt: Long,
    ) = WatchHistoryEntry(
        contentId = contentId,
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = "d-$contentId",
        broadcastDate = "2026-12-24",
        title = title,
        coverUrl = null,
        positionMs = 60_000L,
        durationMs = 300_000L,
        watchedAtEpochMs = watchedAt,
    )

    private class FakeProgrammeRepository(
        private val programmes: List<Programme>,
        initialClips: List<CachedSearchClip> = emptyList(),
    ) : ProgrammeRepository {

        var getProgrammesCalls = 0
        var getDatesCalls = 0
        var getContentsCalls = 0

        private val _cachedSearchClips = MutableStateFlow(initialClips)
        override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
            _cachedSearchClips.asStateFlow()

        override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> {
            getProgrammesCalls += 1
            return programmes
        }

        override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> {
            getDatesCalls += 1
            return emptyList()
        }

        override suspend fun getContents(
            programmeId: String,
            dateId: String,
            forceRefresh: Boolean,
        ): List<ProgrammeContent> {
            getContentsCalls += 1
            return emptyList()
        }

        override fun clearMetadataCache() {
            _cachedSearchClips.value = emptyList()
        }
    }

    private class FakeSavedVideoRepository(
        entries: List<SavedVideoEntry> = emptyList(),
    ) : SavedVideoRepository {

        private val flow = MutableStateFlow(entries)
        override fun observeSavedVideos(): Flow<List<SavedVideoEntry>> = flow
        override fun observeIsSaved(contentId: String): Flow<Boolean> =
            flow.map { list -> list.any { it.contentId == contentId } }

        override suspend fun toggle(entry: SavedVideoEntry): Boolean = false
        override suspend fun save(entry: SavedVideoEntry) {
            flow.update { listOf(entry) + it }
        }
        override suspend fun remove(contentId: String) {
            flow.update { list -> list.filterNot { it.contentId == contentId } }
        }
        override suspend fun clearAll() {
            flow.value = emptyList()
        }
    }

    private class FakeWatchHistoryRepository(
        entries: List<WatchHistoryEntry> = emptyList(),
    ) : WatchHistoryRepository {

        private val flow = MutableStateFlow(entries)
        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = flow
        override suspend fun getEntry(contentId: String): WatchHistoryEntry? = null
        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            flow.update { listOf(entry) + it }
        }
        override suspend fun delete(contentId: String) {
            flow.update { list -> list.filterNot { it.contentId == contentId } }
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
        override suspend fun setThemeMode(mode: ThemeMode) {}
        override suspend fun setUseDynamicColor(enabled: Boolean) {}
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
        override suspend fun setDefaultPlaybackSpeed(speed: Float) {}
        override suspend fun setAutoPlay(enabled: Boolean) {}
        override suspend fun setAutoPlayNext(enabled: Boolean) {}
        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {}
        override suspend fun setWifiOnlyDownloads(enabled: Boolean) {}
    }
}
