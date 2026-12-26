package com.sctv.dl.feature.search

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.search.CachedSearchClip
import com.sctv.dl.core.model.search.QuickJumpEngine
import com.sctv.dl.core.model.search.QuickJumpGroup
import dagger.hilt.android.lifecycle.HiltViewModel
import java.time.LocalDate
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * Relative-date shortcut chip displayed in the zero-query Quick Jump view.
 */
data class QuickDateChip(
    val label: String,
    val queryValue: String,
    val isoDate: String,
)

/**
 * Immutable UI snapshot driving [QuickJumpSearchView].
 */
data class SearchUiState(
    val query: String = "",
    val groups: List<QuickJumpGroup> = emptyList(),
    val quickDateChips: List<QuickDateChip> = emptyList(),
)

/**
 * Zero-network-on-keystroke state holder powering the Quick Jump search overlay.
 *
 * Updates grouped search results synchronously on every [onQueryChange] call using in-memory
 * programmes, pinned IDs, persisted watch history, and [ProgrammeRepository.cachedSearchClips].
 */
@HiltViewModel
class SearchViewModel internal constructor(
    private val programmeRepository: ProgrammeRepository,
    private val savedVideoRepository: SavedVideoRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
    private val referenceDateProvider: () -> LocalDate,
) : ViewModel() {

    @Inject
    constructor(
        programmeRepository: ProgrammeRepository,
        savedVideoRepository: SavedVideoRepository,
        watchHistoryRepository: WatchHistoryRepository,
        preferencesRepository: PreferencesRepository,
    ) : this(
        programmeRepository = programmeRepository,
        savedVideoRepository = savedVideoRepository,
        watchHistoryRepository = watchHistoryRepository,
        preferencesRepository = preferencesRepository,
        referenceDateProvider = { LocalDate.now() },
    )

    private var latestProgrammes: List<Programme> = emptyList()
    private var latestPinnedIds: List<String> = emptyList()
    private var latestSavedVideos: List<SavedVideoEntry> = emptyList()
    private var latestHistory: List<WatchHistoryEntry> = emptyList()
    private var latestClips: List<CachedSearchClip> = programmeRepository.cachedSearchClips.value
    private var isLoadingProgrammes = false

    private val _uiState = MutableStateFlow(buildUiState(query = ""))

    /** Synchronously updated query text, relative-date chips, and grouped Quick Jump rows. */
    val uiState: StateFlow<SearchUiState> = _uiState.asStateFlow()

    init {
        observeLocalSources()
        loadProgrammesIfNeeded()
    }

    /**
     * Resets the input query cleanly whenever the overlay opens and retries programme metadata
     * only if nothing has been cached in memory yet.
     */
    fun onOverlayOpened() {
        _uiState.value = buildUiState(query = "")
        if (latestProgrammes.isEmpty()) {
            loadProgrammesIfNeeded()
        }
    }

    /**
     * Updates the query and recomputes grouped results synchronously with zero network calls.
     */
    fun onQueryChange(newQuery: String) {
        _uiState.value = buildUiState(query = newQuery)
    }

    private fun observeLocalSources() {
        viewModelScope.launch {
            preferencesRepository.preferences.collect { prefs ->
                latestPinnedIds = prefs.pinnedProgrammeIds
                recomputeCurrentQuery()
            }
        }

        viewModelScope.launch {
            savedVideoRepository.observeSavedVideos().collect { saved ->
                latestSavedVideos = saved
                recomputeCurrentQuery()
            }
        }

        viewModelScope.launch {
            watchHistoryRepository.observeHistory().collect { history ->
                latestHistory = history
                recomputeCurrentQuery()
            }
        }

        viewModelScope.launch {
            programmeRepository.cachedSearchClips.collect { clips ->
                latestClips = clips
                recomputeCurrentQuery()
            }
        }
    }

    private fun loadProgrammesIfNeeded() {
        if (isLoadingProgrammes) {
            return
        }

        isLoadingProgrammes = true
        viewModelScope.launch {
            try {
                // Uses the shared 5-minute TTL cache populated by Home, never invoked on keystroke.
                latestProgrammes = programmeRepository.getProgrammes(forceRefresh = false)
                recomputeCurrentQuery()
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Throwable) {
                // Keep search usable with date chips and local watch history while offline.
            } finally {
                isLoadingProgrammes = false
            }
        }
    }

    private fun recomputeCurrentQuery() {
        _uiState.value = buildUiState(query = _uiState.value.query)
    }

    private fun buildUiState(query: String): SearchUiState {
        val referenceDate = referenceDateProvider()
        val groups = QuickJumpEngine.search(
            query = query,
            programmes = latestProgrammes,
            pinnedIds = latestPinnedIds,
            savedVideos = latestSavedVideos,
            historyEntries = latestHistory,
            cachedClips = latestClips,
            referenceDate = referenceDate,
        )

        return SearchUiState(
            query = query,
            groups = groups,
            quickDateChips = listOf(
                QuickDateChip(
                    label = "今天",
                    queryValue = "今天",
                    isoDate = referenceDate.toString(),
                ),
                QuickDateChip(
                    label = "昨天",
                    queryValue = "昨天",
                    isoDate = referenceDate.minusDays(1L).toString(),
                ),
                QuickDateChip(
                    label = "前天",
                    queryValue = "前天",
                    isoDate = referenceDate.minusDays(2L).toString(),
                ),
            ),
        )
    }
}
