package com.sctv.dl.feature.library

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.WatchHistoryEntry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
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
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class HistoryViewModelTest {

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
    fun `exposes reverse-chronological history capped at 100 entries`() = runTest(testDispatcher) {
        val unsortedEntries = (1..105).map { index ->
            entry(contentId = "h-$index", watchedAtEpochMs = index.toLong())
        }.shuffled()
        val repo = FakeWatchHistoryRepository(unsortedEntries)

        val viewModel = HistoryViewModel(repo)
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            viewModel.uiState.collect {}
        }
        advanceUntilIdle()

        val state = viewModel.uiState.value
        assertTrue(state.isLoaded)
        assertEquals(100, state.entries.size)
        assertEquals("h-105", state.entries.first().contentId)
        assertEquals("h-6", state.entries.last().contentId)
    }

    @Test
    fun `delete removes entry emits undo event and undoDelete restores entry`() = runTest(testDispatcher) {
        val older = entry("h-1", watchedAtEpochMs = 100L)
        val newer = entry("h-2", watchedAtEpochMs = 200L)
        val repo = FakeWatchHistoryRepository(listOf(older, newer))
        val viewModel = HistoryViewModel(repo)
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            viewModel.uiState.collect {}
        }
        advanceUntilIdle()

        viewModel.events.test {
            viewModel.deleteEntry(newer)
            advanceUntilIdle()

            assertEquals(listOf("h-1"), viewModel.uiState.value.entries.map { it.contentId })
            assertEquals(HistoryEvent.EntryDeleted(newer), awaitItem())

            viewModel.undoDelete(newer)
            advanceUntilIdle()

            assertEquals(listOf("h-2", "h-1"), viewModel.uiState.value.entries.map { it.contentId })
        }
    }

    @Test
    fun `clearAll removes every history entry and emits Cleared event`() = runTest(testDispatcher) {
        val repo = FakeWatchHistoryRepository(
            listOf(entry("h-1", 100L), entry("h-2", 200L))
        )
        val viewModel = HistoryViewModel(repo)
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            viewModel.uiState.collect {}
        }
        advanceUntilIdle()

        viewModel.events.test {
            viewModel.clearAll()
            advanceUntilIdle()

            assertTrue(viewModel.uiState.value.entries.isEmpty())
            assertEquals(HistoryEvent.Cleared, awaitItem())
        }
    }

    private fun entry(contentId: String, watchedAtEpochMs: Long) = WatchHistoryEntry(
        contentId = contentId,
        programmeId = "prog-1",
        programmeName = "四川新闻联播",
        dateId = "date-1",
        broadcastDate = "2026-12-25",
        title = "剧集 $contentId",
        coverUrl = "https://img.sctv.com/$contentId.jpg",
        positionMs = 45_000L,
        durationMs = 180_000L,
        watchedAtEpochMs = watchedAtEpochMs
    )

    private class FakeWatchHistoryRepository(initialEntries: List<WatchHistoryEntry> = emptyList()) :
        WatchHistoryRepository {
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
