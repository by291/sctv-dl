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
import com.sctv.dl.core.model.CachedSearchClip
import com.sctv.dl.feature.search.engine.PinyinMatcher
import com.sctv.dl.feature.search.engine.QuickJumpEngine
import com.sctv.dl.feature.search.engine.QuickJumpGroup
import dagger.hilt.android.lifecycle.HiltViewModel
import java.time.LocalDate
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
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

private data class SearchSourceSnapshot(
    val programmes: List<Programme> = emptyList(),
    val pinnedIds: List<String> = emptyList(),
    val savedVideos: List<SavedVideoEntry> = emptyList(),
    val history: List<WatchHistoryEntry> = emptyList(),
    val cachedClips: List<CachedSearchClip> = emptyList(),
)

/**
 * Zero-network-on-keystroke state holder powering the Quick Jump search overlay.
 *
 * Streams query edits through a conflated [StateFlow] pipeline executed on [computationDispatcher]
 * (`Dispatchers.Default`) so rapid typing and Pinyin scoring over hundreds of cached clips never
 * block the main thread, while warming `pinyin4j` eagerly in `init`.
 */
@HiltViewModel
class SearchViewModel internal constructor(
    private val programmeRepository: ProgrammeRepository,
    private val savedVideoRepository: SavedVideoRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
    private val referenceDateProvider: () -> LocalDate,
    private val computationDispatcher: CoroutineDispatcher = Dispatchers.Default,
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
        computationDispatcher = Dispatchers.Default,
    )

    private val queryFlow = MutableStateFlow("")
    private val programmesFlow = MutableStateFlow<List<Programme>>(emptyList())
    private var isLoadingProgrammes = false

    private val sourcesFlow = combine(
        programmesFlow,
        preferencesRepository.preferences
            .map { it.pinnedProgrammeIds }
            .distinctUntilChanged(),
        savedVideoRepository.observeSavedVideos(),
        watchHistoryRepository.observeHistory(),
        programmeRepository.cachedSearchClips,
    ) { programmes, pinnedIds, savedVideos, history, cachedClips ->
        SearchSourceSnapshot(
            programmes = programmes,
            pinnedIds = pinnedIds,
            savedVideos = savedVideos,
            history = history,
            cachedClips = cachedClips,
        )
    }

    /** Reactive query text, relative-date chips, and grouped Quick Jump rows computed off Main. */
    val uiState: StateFlow<SearchUiState> = combine(
        queryFlow,
        sourcesFlow,
    ) { query, sources ->
        query to sources
    }
        // Conflate burst keystrokes so intermediate queries are skipped without blocking Main.
        .conflate()
        .map { (query, sources) ->
            buildUiState(query = query, sources = sources)
        }
        .flowOn(computationDispatcher)
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = buildUiState(
                query = "",
                sources = SearchSourceSnapshot(
                    cachedClips = programmeRepository.cachedSearchClips.value,
                ),
            ),
        )

    init {
        // Warm pinyin4j's static dictionary off the main thread before the user types ASCII pinyin.
        viewModelScope.launch(computationDispatcher) {
            PinyinMatcher.warmUp()
        }
        loadProgrammesIfNeeded()
    }

    /**
     * Resets the input query cleanly whenever the overlay opens and retries programme metadata
     * only if nothing has been cached in memory yet.
     */
    fun onOverlayOpened() {
        queryFlow.value = ""
        if (programmesFlow.value.isEmpty()) {
            loadProgrammesIfNeeded()
        }
    }

    /**
     * Updates the search query and schedules conflated off-main-thread scoring with zero network calls.
     */
    fun onQueryChange(newQuery: String) {
        queryFlow.value = newQuery
    }

    private fun loadProgrammesIfNeeded() {
        if (isLoadingProgrammes) {
            return
        }

        isLoadingProgrammes = true
        viewModelScope.launch {
            try {
                // Uses the shared 5-minute TTL cache populated by Home, never invoked on keystroke.
                programmesFlow.value = programmeRepository.getProgrammes(forceRefresh = false)
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Throwable) {
                // Keep search usable with date chips and local watch history while offline.
            } finally {
                isLoadingProgrammes = false
            }
        }
    }

    private fun buildUiState(
        query: String,
        sources: SearchSourceSnapshot,
    ): SearchUiState {
        val referenceDate = referenceDateProvider()
        val groups = QuickJumpEngine.search(
            query = query,
            programmes = sources.programmes,
            pinnedIds = sources.pinnedIds,
            savedVideos = sources.savedVideos,
            historyEntries = sources.history,
            cachedClips = sources.cachedClips,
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
