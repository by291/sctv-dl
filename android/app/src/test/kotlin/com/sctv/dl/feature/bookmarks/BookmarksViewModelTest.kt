package com.sctv.dl.feature.bookmarks

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class BookmarksViewModelTest {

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
    fun `combines saved videos newest first with optional watch history progress`() =
        runTest(testDispatcher) {
            val savedRepo = FakeSavedVideoRepository(
                listOf(
                    savedEntry(contentId = "b-1", savedAtMs = 100L),
                    savedEntry(contentId = "b-2", savedAtMs = 300L),
                ),
            )
            val historyRepo = FakeWatchHistoryRepository(
                listOf(
                    historyEntry(contentId = "b-2", positionMs = 90_000L, durationMs = 180_000L),
                ),
            )

            val viewModel = BookmarksViewModel(savedRepo, historyRepo)
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            val state = viewModel.uiState.value
            assertTrue(state.isLoaded)
            assertEquals(listOf("b-2", "b-1"), state.items.map { it.entry.contentId })
            assertEquals(90_000L, state.items[0].watchHistory?.positionMs)
            assertNull(state.items[1].watchHistory)
        }

    @Test
    fun `removeEntry emits undo event and undoRemove restores entry in original order`() =
        runTest(testDispatcher) {
            val older = savedEntry(contentId = "b-1", savedAtMs = 100L)
            val newer = savedEntry(contentId = "b-2", savedAtMs = 200L)
            val savedRepo = FakeSavedVideoRepository(listOf(older, newer))
            val viewModel = BookmarksViewModel(savedRepo, FakeWatchHistoryRepository())
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            viewModel.events.test {
                viewModel.removeEntry(older)
                advanceUntilIdle()

                assertEquals(listOf("b-2"), viewModel.uiState.value.items.map { it.entry.contentId })
                assertEquals(BookmarksEvent.EntryRemoved(older), awaitItem())

                viewModel.undoRemove(older)
                advanceUntilIdle()

                assertEquals(
                    listOf("b-2", "b-1"),
                    viewModel.uiState.value.items.map { it.entry.contentId },
                )
            }
        }

    @Test
    fun `clearAll removes every bookmark and emits Cleared event`() =
        runTest(testDispatcher) {
            val savedRepo = FakeSavedVideoRepository(
                listOf(
                    savedEntry(contentId = "b-1", savedAtMs = 100L),
                    savedEntry(contentId = "b-2", savedAtMs = 200L),
                ),
            )
            val viewModel = BookmarksViewModel(savedRepo, FakeWatchHistoryRepository())
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            viewModel.events.test {
                viewModel.clearAll()
                advanceUntilIdle()

                assertTrue(viewModel.uiState.value.items.isEmpty())
                assertEquals(BookmarksEvent.Cleared, awaitItem())
            }
        }

    @Test
    fun `ignores unrelated watch-history ticks and pauses history updates while occluded`() =
        runTest(testDispatcher) {
            val savedRepo = FakeSavedVideoRepository(listOf(savedEntry(contentId = "b-1", savedAtMs = 100L)))
            val historyRepo = FakeWatchHistoryRepository(
                listOf(historyEntry(contentId = "b-1", positionMs = 10_000L, durationMs = 100_000L)),
            )
            val viewModel = BookmarksViewModel(savedRepo, historyRepo)

            viewModel.uiState.test {
                advanceUntilIdle()
                val settled = expectMostRecentItem()
                assertEquals(10_000L, settled.items.single().watchHistory?.positionMs)

                // History update for an unbookmarked clip must not trigger an emission.
                historyRepo.recordProgress(
                    historyEntry(contentId = "unrelated", positionMs = 5_000L, durationMs = 60_000L),
                )
                advanceUntilIdle()
                expectNoEvents()

                // While occluded behind WatchScreen, even bookmarked progress ticks pause cleanly.
                viewModel.setVisible(false)
                advanceUntilIdle()
                historyRepo.recordProgress(
                    historyEntry(contentId = "b-1", positionMs = 30_000L, durationMs = 100_000L),
                )
                advanceUntilIdle()
                expectNoEvents()

                viewModel.setVisible(true)
                advanceUntilIdle()
                assertEquals(30_000L, awaitItem().items.single().watchHistory?.positionMs)
            }
        }

    private fun savedEntry(contentId: String, savedAtMs: Long) = SavedVideoEntry(
        contentId = contentId,
        programmeId = "prog-1",
        programmeName = "四川新闻联播",
        dateId = "date-1",
        broadcastDate = "2026-12-26",
        title = "收藏片段 $contentId",
        coverUrl = "https://img.sctv.com/$contentId.jpg",
        savedAtMs = savedAtMs,
    )

    private fun historyEntry(contentId: String, positionMs: Long, durationMs: Long) =
        WatchHistoryEntry(
            contentId = contentId,
            programmeId = "prog-1",
            programmeName = "四川新闻联播",
            dateId = "date-1",
            broadcastDate = "2026-12-26",
            title = "收藏片段 $contentId",
            coverUrl = "https://img.sctv.com/$contentId.jpg",
            positionMs = positionMs,
            durationMs = durationMs,
            watchedAtEpochMs = 500L,
        )

    private class FakeSavedVideoRepository(
        initialEntries: List<SavedVideoEntry> = emptyList(),
    ) : SavedVideoRepository {

        private val flow = MutableStateFlow(initialEntries)

        override fun observeSavedVideos(): Flow<List<SavedVideoEntry>> = flow

        override fun observeIsSaved(contentId: String): Flow<Boolean> =
            flow.map { entries -> entries.any { it.contentId == contentId } }

        override suspend fun toggle(entry: SavedVideoEntry): Boolean {
            val exists = flow.value.any { it.contentId == entry.contentId }
            if (exists) {
                remove(entry.contentId)
                return false
            }
            save(entry)
            return true
        }

        override suspend fun save(entry: SavedVideoEntry) {
            flow.update { current ->
                listOf(entry) + current.filterNot { it.contentId == entry.contentId }
            }
        }

        override suspend fun remove(contentId: String) {
            flow.update { current -> current.filterNot { it.contentId == contentId } }
        }

        override suspend fun clearAll() {
            flow.value = emptyList()
        }
    }

    private class FakeWatchHistoryRepository(
        initialEntries: List<WatchHistoryEntry> = emptyList(),
    ) : WatchHistoryRepository {

        private val flow = MutableStateFlow(initialEntries)

        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = flow

        override suspend fun getEntry(contentId: String): WatchHistoryEntry? =
            flow.value.firstOrNull { it.contentId == contentId }

        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            flow.update { current ->
                listOf(entry) + current.filterNot { it.contentId == entry.contentId }
            }
        }

        override suspend fun delete(contentId: String) {
            flow.update { current -> current.filterNot { it.contentId == contentId } }
        }

        override suspend fun clearAll() {
            flow.value = emptyList()
        }
    }
}
