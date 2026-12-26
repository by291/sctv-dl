package com.sctv.dl.feature.library

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Display row combining a bookmarked [entry] with its optional linked [watchHistory] progress.
 */
data class BookmarkListItem(val entry: SavedVideoEntry, val watchHistory: WatchHistoryEntry? = null)

/**
 * Immutable UI snapshot consumed by [BookmarksScreen].
 */
data class BookmarksUiState(val isLoaded: Boolean = false, val items: List<BookmarkListItem> = emptyList())

/**
 * One-shot snackbar events emitted after single-row swipe removal or bulk bookmark clearing.
 */
sealed interface BookmarksEvent {
    data class EntryRemoved(val entry: SavedVideoEntry) : BookmarksEvent
    data object Cleared : BookmarksEvent
}

/**
 * State holder for the Bookmarks (`我的收藏`) top-level destination.
 *
 * Relies on `OccludableLifecycleHost` + [SharingStarted.WhileSubscribed] so occluded tabs stop
 * collecting Room watch-history writes automatically without manual `isVisible` flags.
 */
@HiltViewModel
class BookmarksViewModel @Inject constructor(
    private val savedVideoRepository: SavedVideoRepository,
    private val watchHistoryRepository: WatchHistoryRepository
) : ViewModel() {

    private val _events = Channel<BookmarksEvent>(Channel.BUFFERED)

    /** One-shot events backing undoable swipe-removal snackbars and clear confirmations. */
    val events: Flow<BookmarksEvent> = _events.receiveAsFlow()

    private val sortedSavedEntriesFlow: Flow<List<SavedVideoEntry>> = savedVideoRepository
        .observeSavedVideos()
        .map { entries ->
            entries.sortedWith(
                compareByDescending<SavedVideoEntry> { it.savedAtMs }
                    .thenBy { it.contentId }
            )
        }
        .distinctUntilChanged()

    /** Reverse-chronological saved videos enriched with optional watch progress. */
    val uiState: StateFlow<BookmarksUiState> = combine(
        sortedSavedEntriesFlow,
        watchHistoryRepository.observeHistory()
    ) { sortedSavedEntries, historyEntries ->
        val historyByContentId = historyEntries.associateBy { it.contentId }
        val sortedItems = sortedSavedEntries.map { entry ->
            BookmarkListItem(
                entry = entry,
                watchHistory = historyByContentId[entry.contentId]
            )
        }

        BookmarksUiState(
            isLoaded = true,
            items = sortedItems
        )
    }
        .distinctUntilChanged(::areBookmarkStatesVisuallyEqual)
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = BookmarksUiState()
        )

    /** Removes [entry] from saved bookmarks and emits [BookmarksEvent.EntryRemoved]. */
    fun removeEntry(entry: SavedVideoEntry) {
        viewModelScope.launch {
            savedVideoRepository.remove(entry.contentId)
            _events.trySend(BookmarksEvent.EntryRemoved(entry))
        }
    }

    /** Restores a previously unbookmarked [entry] including its original saved timestamp. */
    fun undoRemove(entry: SavedVideoEntry) {
        viewModelScope.launch {
            savedVideoRepository.save(entry)
        }
    }

    /** Clears every saved bookmark and emits [BookmarksEvent.Cleared]. */
    fun clearAll() {
        viewModelScope.launch {
            savedVideoRepository.clearAll()
            _events.trySend(BookmarksEvent.Cleared)
        }
    }

    private fun areBookmarkStatesVisuallyEqual(previous: BookmarksUiState, current: BookmarksUiState): Boolean {
        if (previous.isLoaded != current.isLoaded || previous.items.size != current.items.size) {
            return false
        }

        for (i in previous.items.indices) {
            val old = previous.items[i]
            val now = current.items[i]
            val oldHistory = old.watchHistory
            val nowHistory = now.watchHistory
            if (old.entry != now.entry || (oldHistory == null) != (nowHistory == null)) {
                return false
            }
            if (oldHistory != null && nowHistory != null) {
                if (
                    oldHistory.positionMs / 1_000L != nowHistory.positionMs / 1_000L ||
                    oldHistory.durationMs / 1_000L != nowHistory.durationMs / 1_000L
                ) {
                    return false
                }
            }
        }

        return true
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 5_000L
    }
}
