package com.sctv.dl.feature.bookmarks

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Display row combining a bookmarked [entry] with its optional linked [watchHistory] progress.
 */
data class BookmarkListItem(
    val entry: SavedVideoEntry,
    val watchHistory: WatchHistoryEntry? = null,
)

/**
 * Immutable UI snapshot consumed by [BookmarksScreen].
 */
data class BookmarksUiState(
    val isLoaded: Boolean = false,
    val items: List<BookmarkListItem> = emptyList(),
)

/**
 * One-shot snackbar events emitted after single-row swipe removal or bulk bookmark clearing.
 */
sealed interface BookmarksEvent {
    /** Emitted after removing [entry] so the snackbar can offer an immediate undo action. */
    data class EntryRemoved(val entry: SavedVideoEntry) : BookmarksEvent

    /** Emitted after clearing all bookmarked videos. */
    data object Cleared : BookmarksEvent
}

/**
 * State holder for the Bookmarks (`我的收藏`) top-level destination.
 *
 * Combines locally bookmarked videos with watch history so cards can display live playback
 * progress without ever auto-removing finished videos from the user's saved list.
 */
@HiltViewModel
class BookmarksViewModel @Inject constructor(
    private val savedVideoRepository: SavedVideoRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
) : ViewModel() {

    private val _events = MutableSharedFlow<BookmarksEvent>(extraBufferCapacity = 4)

    /** One-shot events backing undoable swipe-removal snackbars and clear confirmations. */
    val events: SharedFlow<BookmarksEvent> = _events.asSharedFlow()

    /** Reverse-chronological saved videos enriched with optional watch progress. */
    val uiState: StateFlow<BookmarksUiState> = combine(
        savedVideoRepository.observeSavedVideos(),
        watchHistoryRepository.observeHistory(),
    ) { savedEntries, historyEntries ->
        val historyByContentId = historyEntries.associateBy { it.contentId }
        val sortedItems = savedEntries
            .sortedWith(
                compareByDescending<SavedVideoEntry> { it.savedAtMs }
                    .thenBy { it.contentId },
            )
            .map { entry ->
                BookmarkListItem(
                    entry = entry,
                    watchHistory = historyByContentId[entry.contentId],
                )
            }

        BookmarksUiState(
            isLoaded = true,
            items = sortedItems,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = BookmarksUiState(),
    )

    /**
     * Removes [entry] from saved videos and emits [BookmarksEvent.EntryRemoved] for snackbar undo.
     */
    fun removeEntry(entry: SavedVideoEntry) {
        viewModelScope.launch {
            savedVideoRepository.remove(entry.contentId)
            _events.emit(BookmarksEvent.EntryRemoved(entry))
        }
    }

    /**
     * Restores a previously removed [entry] preserving its original [SavedVideoEntry.savedAtMs].
     */
    fun undoRemove(entry: SavedVideoEntry) {
        viewModelScope.launch {
            savedVideoRepository.save(entry)
        }
    }

    /**
     * Removes every saved video entry and emits [BookmarksEvent.Cleared].
     */
    fun clearAll() {
        viewModelScope.launch {
            savedVideoRepository.clearAll()
            _events.emit(BookmarksEvent.Cleared)
        }
    }
}
