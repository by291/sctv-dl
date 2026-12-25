package com.sctv.dl.feature.home

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.WatchHistoryEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.distinctUntilChangedBy
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Display model representing a highlighted latest broadcast edition in the Home spotlight carousel.
 */
data class SpotlightItem(
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String,
    val videoId: String,
    val title: String,
    val coverUrl: String?,
    val pubTime: String?,
    val isPinned: Boolean,
)

/**
 * Immutable UI snapshot consumed by [HomeScreen].
 */
data class HomeUiState(
    val isLoading: Boolean = true,
    val isRefreshing: Boolean = false,
    val errorMessage: String? = null,
    val programmes: List<Programme> = emptyList(),
    val pinnedProgrammeIds: Set<String> = emptySet(),
    val spotlightItems: List<SpotlightItem> = emptyList(),
    val isSpotlightLoading: Boolean = false,
    val continueWatching: List<WatchHistoryEntry> = emptyList(),
)

/**
 * State holder for the Home discovery wall.
 *
 * Loads the programme catalogue immediately without waiting on spotlight edition lookups,
 * keeps pinned programmes sorted before unpinned programmes while preserving catalogue order
 * inside each group, and feeds recent playback history into the Continue Watching shelf.
 */
@HiltViewModel
class HomeViewModel @Inject constructor(
    private val programmeRepository: ProgrammeRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
) : ViewModel() {

    private val rawProgrammesFlow = MutableStateFlow<List<Programme>>(emptyList())
    private val isLoadingFlow = MutableStateFlow(true)
    private val isRefreshingFlow = MutableStateFlow(false)
    private val errorMessageFlow = MutableStateFlow<String?>(null)
    private val rawSpotlightItemsFlow = MutableStateFlow<List<SpotlightItem>>(emptyList())
    private val isSpotlightLoadingFlow = MutableStateFlow(false)

    private val _snackbarMessages = MutableSharedFlow<String>(extraBufferCapacity = 4)

    /** One-shot Chinese status messages for pin toggles and non-blocking refresh failures. */
    val snackbarMessages: SharedFlow<String> = _snackbarMessages.asSharedFlow()

    private val pinnedIdsFlow: StateFlow<Set<String>> = preferencesRepository.preferences
        .map { prefs -> prefs.pinnedProgrammeIds.toSet() }
        .distinctUntilChanged()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = emptySet(),
        )

    private val continueWatchingFlow: StateFlow<List<WatchHistoryEntry>> =
        watchHistoryRepository.observeHistory()
            .map { entries -> entries.take(MAX_CONTINUE_WATCHING_ITEMS) }
            .stateIn(
                scope = viewModelScope,
                started = SharingStarted.Eagerly,
                initialValue = emptyList(),
            )

    private var loadJob: Job? = null
    private var spotlightJob: Job? = null
    private var lastSpotlightTargetIds: List<String> = emptyList()

    /** Aggregated state driving loading shimmers, spotlight, history shelf, and poster grid. */
    val uiState: StateFlow<HomeUiState> = combine(
        rawProgrammesFlow,
        pinnedIdsFlow,
        combine(
            isLoadingFlow,
            isRefreshingFlow,
            errorMessageFlow,
        ) { isLoading, isRefreshing, errorMessage ->
            Triple(isLoading, isRefreshing, errorMessage)
        },
        combine(
            rawSpotlightItemsFlow,
            isSpotlightLoadingFlow,
            continueWatchingFlow,
        ) { spotlightItems, isSpotlightLoading, continueWatching ->
            Triple(spotlightItems, isSpotlightLoading, continueWatching)
        },
    ) { programmes, pinnedIds, loadMeta, secondary ->
        val (isLoading, isRefreshing, errorMessage) = loadMeta
        val (spotlightItems, isSpotlightLoading, continueWatching) = secondary

        HomeUiState(
            isLoading = isLoading,
            isRefreshing = isRefreshing,
            errorMessage = errorMessage,
            programmes = orderProgrammesWithPins(programmes, pinnedIds),
            pinnedProgrammeIds = pinnedIds,
            spotlightItems = spotlightItems.map { item ->
                item.copy(isPinned = item.programmeId in pinnedIds)
            },
            isSpotlightLoading = isSpotlightLoading,
            continueWatching = continueWatching,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = HomeUiState(),
    )

    init {
        observeSpotlightTargets()
        loadHome(forceRefresh = false)
    }

    /**
     * Triggers a pull-to-refresh or retry reload bypassing in-memory TTL caches.
     */
    fun refresh() {
        loadHome(forceRefresh = true)
    }

    /**
     * Toggles the pinned status of [programme] and emits a localized snackbar confirmation.
     */
    fun togglePin(programme: Programme) {
        viewModelScope.launch {
            val wasPinned = programme.id in preferencesRepository.preferences
                .first()
                .pinnedProgrammeIds
            preferencesRepository.togglePinnedProgramme(programme.id)

            val feedback = if (wasPinned) {
                "已取消置顶「${programme.name}」"
            } else {
                "已置顶「${programme.name}」"
            }
            _snackbarMessages.emit(feedback)
        }
    }

    private fun observeSpotlightTargets() {
        viewModelScope.launch {
            combine(rawProgrammesFlow, pinnedIdsFlow) { programmes, pinnedIds ->
                selectSpotlightTargets(programmes, pinnedIds)
            }
                .distinctUntilChangedBy { targets -> targets.map { it.id } }
                .collect { targets ->
                    if (targets.isEmpty()) {
                        lastSpotlightTargetIds = emptyList()
                        spotlightJob?.cancel()
                        rawSpotlightItemsFlow.value = emptyList()
                        isSpotlightLoadingFlow.value = false
                        return@collect
                    }

                    val targetIds = targets.map { it.id }
                    if (targetIds != lastSpotlightTargetIds) {
                        scheduleSpotlightLoad(targets = targets, forceRefresh = false)
                    }
                }
        }
    }

    private fun loadHome(forceRefresh: Boolean) {
        loadJob?.cancel()
        loadJob = viewModelScope.launch {
            if (forceRefresh) {
                isRefreshingFlow.value = true
            } else if (rawProgrammesFlow.value.isEmpty()) {
                isLoadingFlow.value = true
            }

            try {
                val programmes = programmeRepository.getProgrammes(forceRefresh = forceRefresh)
                rawProgrammesFlow.value = programmes
                errorMessageFlow.value = null
                isLoadingFlow.value = false
                isRefreshingFlow.value = false

                // Resolve spotlight editions asynchronously so the poster grid renders immediately.
                val pinnedIds = preferencesRepository.preferences
                    .first()
                    .pinnedProgrammeIds
                    .toSet()
                val targets = selectSpotlightTargets(programmes, pinnedIds)
                if (targets.isEmpty()) {
                    lastSpotlightTargetIds = emptyList()
                    spotlightJob?.cancel()
                    rawSpotlightItemsFlow.value = emptyList()
                    isSpotlightLoadingFlow.value = false
                } else {
                    scheduleSpotlightLoad(targets = targets, forceRefresh = forceRefresh)
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                val message = error.message?.takeIf { it.isNotBlank() } ?: "节目列表加载失败，请稍后重试"
                isLoadingFlow.value = false
                isRefreshingFlow.value = false

                // Preserve existing cached posters when a background pull-to-refresh fails.
                if (rawProgrammesFlow.value.isEmpty()) {
                    errorMessageFlow.value = message
                } else {
                    _snackbarMessages.emit(message)
                }
            }
        }
    }

    private fun scheduleSpotlightLoad(
        targets: List<Programme>,
        forceRefresh: Boolean,
    ) {
        lastSpotlightTargetIds = targets.map { it.id }
        spotlightJob?.cancel()
        isSpotlightLoadingFlow.value = true

        spotlightJob = viewModelScope.launch {
            try {
                val pinnedSnapshot = pinnedIdsFlow.value
                val items = coroutineScope {
                    targets.map { programme ->
                        async {
                            fetchLatestSpotlightItem(
                                programme = programme,
                                isPinned = programme.id in pinnedSnapshot,
                                forceRefresh = forceRefresh,
                            )
                        }
                    }.awaitAll().filterNotNull()
                }
                rawSpotlightItemsFlow.value = items
            } finally {
                isSpotlightLoadingFlow.value = false
            }
        }
    }

    private suspend fun fetchLatestSpotlightItem(
        programme: Programme,
        isPinned: Boolean,
        forceRefresh: Boolean,
    ): SpotlightItem? = try {
        val dates = programmeRepository.getDates(
            programmeId = programme.id,
            forceRefresh = forceRefresh,
        )
        if (dates.isEmpty()) {
            return null
        }

        val index = BroadcastDateIndex.from(dates)
        val latestDate = index.latestDate
        val latestEdition = latestDate?.let { index.editionsFor(it).firstOrNull() }
            ?: dates.first()

        val contents = programmeRepository.getContents(
            programmeId = programme.id,
            dateId = latestEdition.id,
            forceRefresh = forceRefresh,
        )
        val playableClip = contents.firstOrNull { it.playable } ?: return null

        SpotlightItem(
            programmeId = programme.id,
            programmeName = programme.name,
            dateId = latestEdition.id,
            broadcastDate = latestEdition.date,
            videoId = playableClip.id,
            title = playableClip.title,
            coverUrl = playableClip.coverUrl?.takeIf { it.isNotBlank() } ?: programme.coverUrl,
            pubTime = playableClip.pubTime,
            isPinned = isPinned,
        )
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Throwable) {
        // Isolate per-programme spotlight failures so sibling cards still populate.
        null
    }

    private fun orderProgrammesWithPins(
        programmes: List<Programme>,
        pinnedIds: Set<String>,
    ): List<Programme> {
        if (pinnedIds.isEmpty()) {
            return programmes
        }

        val pinned = mutableListOf<Programme>()
        val unpinned = mutableListOf<Programme>()
        for (programme in programmes) {
            if (programme.id in pinnedIds) {
                pinned += programme
            } else {
                unpinned += programme
            }
        }

        return pinned + unpinned
    }

    private fun selectSpotlightTargets(
        programmes: List<Programme>,
        pinnedIds: Set<String>,
    ): List<Programme> {
        if (programmes.isEmpty()) {
            return emptyList()
        }

        // Highlight pinned programmes when present; fall back to the first flagship catalogue items.
        val pinned = programmes.filter { it.id in pinnedIds }
        val pool = if (pinned.isNotEmpty()) pinned else programmes
        return pool.take(MAX_SPOTLIGHT_ITEMS)
    }

    companion object {
        private const val MAX_SPOTLIGHT_ITEMS = 4
        private const val MAX_CONTINUE_WATCHING_ITEMS = 6
    }
}
