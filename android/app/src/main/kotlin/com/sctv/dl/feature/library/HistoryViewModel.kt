package com.sctv.dl.feature.library

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.WatchHistoryEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Immutable UI snapshot consumed by [HistoryScreen].
 */
data class HistoryUiState(val isLoaded: Boolean = false, val entries: List<WatchHistoryEntry> = emptyList())

/**
 * One-shot snackbar events emitted after single-row swipe deletion or bulk history clearing.
 */
sealed interface HistoryEvent {
    data class EntryDeleted(val entry: WatchHistoryEntry) : HistoryEvent
    data object Cleared : HistoryEvent
}

/**
 * State holder for the Watch History (`观看历史`) screen.
 *
 * Exposes up to [MAX_HISTORY_ENTRIES] entries sorted most-recently-watched first and supports
 * swipe deletion with exact entry restoration via [undoDelete] plus bulk clearing via [clearAll].
 */
@HiltViewModel
class HistoryViewModel @Inject constructor(private val watchHistoryRepository: WatchHistoryRepository) : ViewModel() {

    private val _events = Channel<HistoryEvent>(Channel.BUFFERED)

    /** One-shot events backing undoable delete snackbars and clear confirmations. */
    val events: Flow<HistoryEvent> = _events.receiveAsFlow()

    /** Reverse-chronological watch history snapshot capped at [MAX_HISTORY_ENTRIES]. */
    val uiState: StateFlow<HistoryUiState> = watchHistoryRepository.observeHistory()
        .map { entries ->
            HistoryUiState(
                isLoaded = true,
                entries = entries
                    .sortedByDescending { it.watchedAtEpochMs }
                    .take(MAX_HISTORY_ENTRIES)
            )
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = HistoryUiState()
        )

    /** Deletes [entry] from history and emits [HistoryEvent.EntryDeleted] for undo. */
    fun deleteEntry(entry: WatchHistoryEntry) {
        viewModelScope.launch {
            watchHistoryRepository.delete(entry.contentId)
            _events.trySend(HistoryEvent.EntryDeleted(entry))
        }
    }

    /** Restores a previously deleted [entry] including its original resume position and timestamp. */
    fun undoDelete(entry: WatchHistoryEntry) {
        viewModelScope.launch {
            watchHistoryRepository.recordProgress(entry)
        }
    }

    /** Clears every watch history record and emits [HistoryEvent.Cleared]. */
    fun clearAll() {
        viewModelScope.launch {
            watchHistoryRepository.clearAll()
            _events.trySend(HistoryEvent.Cleared)
        }
    }

    companion object {
        const val MAX_HISTORY_ENTRIES = 100
        private const val STOP_TIMEOUT_MS = 5_000L
    }
}
