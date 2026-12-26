package com.sctv.dl.feature.bookmarks

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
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
 * progress without ever auto-removing finished videos from the user's saved list. Uses
 * [SharingStarted.WhileSubscribed] and visibility gating so occluded or hidden tabs do not churn
 * Room queries on 5-second playback persistence ticks.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class BookmarksViewModel @Inject constructor(
    private val savedVideoRepository: SavedVideoRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
) : ViewModel() {

    private val isVisibleFlow = MutableStateFlow(true)
    private val _events = MutableSharedFlow<BookmarksEvent>(extraBufferCapacity = 4)

    /** One-shot events backing undoable swipe-removal snackbars and clear confirmations. */
    val events: SharedFlow<BookmarksEvent> = _events.asSharedFlow()

    // Memoize reverse-chronological sorting upstream so watch-history ticks never re-sort bookmarks.
    private val sortedSavedEntriesFlow: Flow<List<SavedVideoEntry>> = savedVideoRepository
        .observeSavedVideos()
        .map { savedEntries ->
            savedEntries.sortedWith(
                compareByDescending<SavedVideoEntry> { it.savedAtMs }
                    .thenBy { it.contentId },
            )
        }
        .distinctUntilChanged()

    // Pause Room watch-history observation while Bookmarks is occluded behind a detail overlay,
    // retaining the last snapshot in stateIn so Predictive Back reveals an intact list immediately.
    private val visibleHistoryFlow: StateFlow<List<WatchHistoryEntry>> = isVisibleFlow
        .flatMapLatest { visible ->
            if (visible) {
                watchHistoryRepository.observeHistory()
            } else {
                emptyFlow()
            }
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = emptyList(),
        )

    /** Reverse-chronological saved videos enriched with optional watch progress. */
    val uiState: StateFlow<BookmarksUiState> = combine(
        sortedSavedEntriesFlow,
        visibleHistoryFlow,
    ) { sortedSavedEntries, historyEntries ->
        val historyByContentId = historyEntries.associateBy { it.contentId }
        val sortedItems = sortedSavedEntries.map { entry ->
            BookmarkListItem(
                entry = entry,
                watchHistory = historyByContentId[entry.contentId],
            )
        }

        BookmarksUiState(
            isLoaded = true,
            items = sortedItems,
        )
    }
        // Drop emissions caused by watch-history updates on non-bookmarked videos or sub-second ticks.
        .distinctUntilChanged(::areStatesVisuallyEqual)
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = BookmarksUiState(),
        )

    /**
     * Updates whether Bookmarks is currently visible so Layer-0 occlusion pauses history churn.
     */
    fun setVisible(visible: Boolean) {
        isVisibleFlow.value = visible
    }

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

    private fun areStatesVisuallyEqual(
        previous: BookmarksUiState,
        current: BookmarksUiState,
    ): Boolean {
        if (previous.isLoaded != current.isLoaded || previous.items.size != current.items.size) {
            return false
        }

        for (i in previous.items.indices) {
            val oldItem = previous.items[i]
            val newItem = current.items[i]
            if (oldItem.entry != newItem.entry) {
                return false
            }

            val oldHistory = oldItem.watchHistory
            val newHistory = newItem.watchHistory
            if ((oldHistory == null) != (newHistory == null)) {
                return false
            }
            if (
                oldHistory != null &&
                newHistory != null && (
                    oldHistory.positionMs / 1_000L != newHistory.positionMs / 1_000L ||
                        oldHistory.durationMs / 1_000L != newHistory.durationMs / 1_000L
                    )
            ) {
                return false
            }
        }

        return true
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 5_000L
    }
}
