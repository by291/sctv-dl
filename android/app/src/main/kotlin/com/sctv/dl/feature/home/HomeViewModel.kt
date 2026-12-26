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
import java.util.concurrent.atomic.AtomicLong
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.shareIn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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
 * Atomic snapshot of the loaded catalogue paired with the refresh nonce that produced it.
 */
private data class CatalogueSnapshot(
    val programmes: List<Programme>,
    val forceRefresh: Boolean,
    val refreshNonce: Long,
)

/**
 * Coordinated spotlight fetch command emitted strictly once per distinct catalogue/pin/refresh change.
 */
private data class SpotlightRequest(
    val requestId: Long,
    val targets: List<Programme>,
    val pinnedIds: Set<String>,
    val forceRefresh: Boolean,
)

/**
 * State holder for the Home discovery wall.
 *
 * Loads the programme catalogue immediately without waiting on spotlight edition lookups,
 * keeps pinned programmes sorted before unpinned programmes while preserving catalogue order
 * inside each group, and coordinates spotlight loading through a single reactive flow so cold
 * start and pull-to-refresh each trigger exactly one spotlight batch with no loading flicker.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class HomeViewModel internal constructor(
    private val programmeRepository: ProgrammeRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
    private val computationDispatcher: CoroutineDispatcher,
) : ViewModel() {

    @Inject
    constructor(
        programmeRepository: ProgrammeRepository,
        watchHistoryRepository: WatchHistoryRepository,
        preferencesRepository: PreferencesRepository,
    ) : this(
        programmeRepository = programmeRepository,
        watchHistoryRepository = watchHistoryRepository,
        preferencesRepository = preferencesRepository,
        computationDispatcher = Dispatchers.Default,
    )

    private val catalogueFlow = MutableStateFlow<CatalogueSnapshot?>(null)
    private val isLoadingFlow = MutableStateFlow(true)
    private val isRefreshingFlow = MutableStateFlow(false)
    private val errorMessageFlow = MutableStateFlow<String?>(null)
    private val rawSpotlightItemsFlow = MutableStateFlow<List<SpotlightItem>>(emptyList())
    private val isSpotlightLoadingFlow = MutableStateFlow(false)
    private val isVisibleFlow = MutableStateFlow(true)

    private val _snackbarMessages = MutableSharedFlow<String>(extraBufferCapacity = 4)

    /** One-shot Chinese status messages for pin toggles and non-blocking refresh failures. */
    val snackbarMessages: SharedFlow<String> = _snackbarMessages.asSharedFlow()

    // Shared stream carrying only real persisted preference emissions (no synthetic emptySet()).
    private val sharedPinnedIds: SharedFlow<Set<String>> = preferencesRepository.preferences
        .map { prefs -> prefs.pinnedProgrammeIds.toSet() }
        .distinctUntilChanged()
        .shareIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            replay = 1,
        )

    private val pinnedIdsFlow: StateFlow<Set<String>> = sharedPinnedIds
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = emptySet(),
        )

    // Gate Room watch-history observation on Layer-0 visibility so 5-second Watch persistence
    // writes never churn an occluded HomeScreen, while retaining the last snapshot for Predictive Back.
    private val continueWatchingFlow: StateFlow<List<WatchHistoryEntry>> = isVisibleFlow
        .flatMapLatest { visible ->
            if (visible) {
                watchHistoryRepository.observeHistory()
                    .map { entries -> entries.take(MAX_CONTINUE_WATCHING_ITEMS) }
                    .distinctUntilChanged(::areContinueWatchingEntriesVisuallyEqual)
            } else {
                emptyFlow()
            }
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = emptyList(),
        )

    // Memoize pinned programme ordering upstream so watch-history ticks never re-sort the catalogue.
    private val orderedProgrammesFlow: Flow<List<Programme>> = combine(
        catalogueFlow
            .map { snapshot -> snapshot?.programmes.orEmpty() }
            .distinctUntilChanged(),
        pinnedIdsFlow,
    ) { programmes, pinnedIds ->
        orderProgrammesWithPins(programmes, pinnedIds)
    }.distinctUntilChanged()

    private val spotlightItemsFlow: Flow<List<SpotlightItem>> = combine(
        rawSpotlightItemsFlow,
        pinnedIdsFlow,
    ) { spotlightItems, pinnedIds ->
        spotlightItems.map { item ->
            item.copy(isPinned = item.programmeId in pinnedIds)
        }
    }.distinctUntilChanged()

    private val refreshNonceCounter = AtomicLong(0L)
    private val spotlightRequestCounter = AtomicLong(0L)
    private var lastDispatchedRefreshNonce = -1L
    private var loadJob: Job? = null

    /** Aggregated state driving loading shimmers, spotlight, history shelf, and poster grid. */
    val uiState: StateFlow<HomeUiState> = combine(
        orderedProgrammesFlow,
        pinnedIdsFlow,
        combine(
            isLoadingFlow,
            isRefreshingFlow,
            errorMessageFlow,
        ) { isLoading, isRefreshing, errorMessage ->
            Triple(isLoading, isRefreshing, errorMessage)
        },
        combine(
            spotlightItemsFlow,
            isSpotlightLoadingFlow,
            continueWatchingFlow,
        ) { spotlightItems, isSpotlightLoading, continueWatching ->
            Triple(spotlightItems, isSpotlightLoading, continueWatching)
        },
    ) { orderedProgrammes, pinnedIds, loadMeta, secondary ->
        val (isLoading, isRefreshing, errorMessage) = loadMeta
        val (spotlightItems, isSpotlightLoading, continueWatching) = secondary

        HomeUiState(
            isLoading = isLoading,
            isRefreshing = isRefreshing,
            errorMessage = errorMessage,
            programmes = orderedProgrammes,
            pinnedProgrammeIds = pinnedIds,
            spotlightItems = spotlightItems,
            isSpotlightLoading = isSpotlightLoading,
            continueWatching = continueWatching,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = HomeUiState(),
    )

    init {
        observeSpotlightTargets()
        loadHome(forceRefresh = false)
    }

    /**
     * Updates whether Home is currently visible (not occluded by a detail overlay, PiP, or
     * another tab) so background watch-history writes do not churn an invisible Layer-0 screen.
     */
    fun setVisible(visible: Boolean) {
        isVisibleFlow.value = visible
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
            val wasPinned = programme.id in sharedPinnedIds.first()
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
            combine(
                catalogueFlow.filterNotNull(),
                sharedPinnedIds,
            ) { snapshot, pinnedIds ->
                Triple(
                    selectSpotlightTargets(snapshot.programmes, pinnedIds),
                    pinnedIds,
                    snapshot,
                )
            }
                .distinctUntilChanged { previous, current ->
                    val prevTargets = previous.first.map { it.id }
                    val currTargets = current.first.map { it.id }
                    prevTargets == currTargets &&
                        previous.third.refreshNonce == current.third.refreshNonce
                }
                .map { (targets, pinnedIds, snapshot) ->
                    // Consume forceRefresh only for the refresh nonce that requested it so later
                    // pin toggles reuse the TTL cache instead of forcing unnecessary upstream reloads.
                    val isNewRefresh = snapshot.refreshNonce != lastDispatchedRefreshNonce
                    lastDispatchedRefreshNonce = snapshot.refreshNonce
                    val effectiveForceRefresh = snapshot.forceRefresh && isNewRefresh

                    SpotlightRequest(
                        requestId = spotlightRequestCounter.incrementAndGet(),
                        targets = targets,
                        pinnedIds = pinnedIds,
                        forceRefresh = effectiveForceRefresh,
                    )
                }
                .collectLatest { request ->
                    executeSpotlightRequest(request)
                }
        }
    }

    private suspend fun executeSpotlightRequest(request: SpotlightRequest) {
        if (request.targets.isEmpty()) {
            rawSpotlightItemsFlow.value = emptyList()
            if (request.requestId == spotlightRequestCounter.get()) {
                isSpotlightLoadingFlow.value = false
            }
            return
        }

        isSpotlightLoadingFlow.value = true

        try {
            val items = coroutineScope {
                request.targets.map { programme ->
                    async {
                        fetchLatestSpotlightItem(
                            programme = programme,
                            isPinned = programme.id in request.pinnedIds,
                            forceRefresh = request.forceRefresh,
                        )
                    }
                }.awaitAll().filterNotNull()
            }

            if (request.requestId == spotlightRequestCounter.get()) {
                rawSpotlightItemsFlow.value = items
            }
        } finally {
            // Only the newest dispatched request may clear loading; a superseded job exiting
            // during cancellation must never hide the shimmer belonging to its replacement.
            if (request.requestId == spotlightRequestCounter.get()) {
                isSpotlightLoadingFlow.value = false
            }
        }
    }

    private fun loadHome(forceRefresh: Boolean) {
        loadJob?.cancel()
        loadJob = viewModelScope.launch {
            val hasLoadedProgrammes = catalogueFlow.value?.programmes?.isNotEmpty() == true
            if (forceRefresh) {
                isRefreshingFlow.value = true
            } else if (!hasLoadedProgrammes) {
                isLoadingFlow.value = true
            }

            try {
                val programmes = programmeRepository.getProgrammes(forceRefresh = forceRefresh)
                // Publish catalogue and refresh metadata atomically so observeSpotlightTargets()
                // triggers exactly one spotlight batch with the matching forceRefresh flag.
                catalogueFlow.value = CatalogueSnapshot(
                    programmes = programmes,
                    forceRefresh = forceRefresh,
                    refreshNonce = refreshNonceCounter.incrementAndGet(),
                )
                errorMessageFlow.value = null
                isLoadingFlow.value = false
                isRefreshingFlow.value = false
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                val message = error.message?.takeIf { it.isNotBlank() } ?: "节目列表加载失败，请稍后重试"
                isLoadingFlow.value = false
                isRefreshingFlow.value = false

                // Preserve existing cached posters when a background pull-to-refresh fails.
                if (!hasLoadedProgrammes) {
                    errorMessageFlow.value = message
                } else {
                    _snackbarMessages.emit(message)
                }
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

        // Resolve the single newest valid broadcast edition in one O(N) pass off the main thread
        // instead of building full 3,400-row BroadcastDateIndex maps 4x on Dispatchers.Main.
        val latestEdition = withContext(computationDispatcher) {
            BroadcastDateIndex.findLatestEdition(dates)
        } ?: return null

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

        // Mirror Web behavior: put pinned programmes first and fill remaining slots up to
        // MAX_SPOTLIGHT_ITEMS with regular catalogue programmes in upstream order.
        return orderProgrammesWithPins(programmes, pinnedIds).take(MAX_SPOTLIGHT_ITEMS)
    }

    private fun areContinueWatchingEntriesVisuallyEqual(
        previous: List<WatchHistoryEntry>,
        current: List<WatchHistoryEntry>,
    ): Boolean {
        if (previous.size != current.size) {
            return false
        }

        for (i in previous.indices) {
            val old = previous[i]
            val now = current[i]
            if (
                old.contentId != now.contentId ||
                old.programmeId != now.programmeId ||
                old.programmeName != now.programmeName ||
                old.dateId != now.dateId ||
                old.broadcastDate != now.broadcastDate ||
                old.title != now.title ||
                old.coverUrl != now.coverUrl ||
                old.positionMs / 1_000L != now.positionMs / 1_000L ||
                old.durationMs / 1_000L != now.durationMs / 1_000L
            ) {
                return false
            }
        }

        return true
    }

    companion object {
        private const val MAX_SPOTLIGHT_ITEMS = 4
        private const val MAX_CONTINUE_WATCHING_ITEMS = 6
        private const val STOP_TIMEOUT_MS = 5_000L
    }
}
