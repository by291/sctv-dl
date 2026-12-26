package com.sctv.dl.feature.watch

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.media.player.PlaybackController
import com.sctv.dl.core.media.player.PlaybackCoordinator
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

private data class LocalWatchState(
    val args: WatchRouteArgs? = null,
    val isOfflineMode: Boolean = false,
    val programmeId: String = "",
    val programmeName: String = "",
    val programmeCoverUrl: String? = null,
    val isDatesLoading: Boolean = false,
    val datesError: String? = null,
    val isContentsLoading: Boolean = false,
    val contentsError: String? = null,
    val offlineNotice: String? = null,
    val dateIndex: BroadcastDateIndex? = null,
    val activeDateId: String? = null,
    val activeCalendarDate: String? = null,
    val editionsForActiveDay: List<BroadcastDate> = emptyList(),
    val contents: List<ProgrammeContent> = emptyList(),
    val initialOfflineTask: DownloadTask? = null,
    val isBatchMode: Boolean = false,
    val selectedContentIds: Set<String> = emptySet()
)

/**
 * State holder driving both online programme playback (10-year calendar navigation, multi-edition
 * switching, non-blocking local-first resume with seamless queue upgrade, and batch downloads)
 * and dedicated zero-network offline playback backed by [DownloadRepository].
 */
@HiltViewModel
class WatchViewModel internal constructor(
    programmeRepository: ProgrammeRepository,
    private val savedVideoRepository: SavedVideoRepository,
    private val downloadRepository: DownloadRepository,
    private val availabilityStore: LocalDownloadAvailabilityStore,
    mediaSourceResolver: MediaSourceResolver,
    downloadManager: SctvDownloadManager,
    /** Playback command and state contract exposed directly to [WatchScreen]. */
    val playback: PlaybackController,
    computationDispatcher: CoroutineDispatcher = Dispatchers.Default
) : ViewModel() {

    @Inject
    constructor(
        programmeRepository: ProgrammeRepository,
        savedVideoRepository: SavedVideoRepository,
        downloadRepository: DownloadRepository,
        availabilityStore: LocalDownloadAvailabilityStore,
        mediaSourceResolver: MediaSourceResolver,
        downloadManager: SctvDownloadManager,
        playbackCoordinator: PlaybackCoordinator
    ) : this(
        programmeRepository = programmeRepository,
        savedVideoRepository = savedVideoRepository,
        downloadRepository = downloadRepository,
        availabilityStore = availabilityStore,
        mediaSourceResolver = mediaSourceResolver,
        downloadManager = downloadManager,
        playback = playbackCoordinator,
        computationDispatcher = Dispatchers.Default
    )

    private val playbackLoader = WatchPlaybackLoader(
        programmeRepository = programmeRepository,
        downloadRepository = downloadRepository,
        availabilityStore = availabilityStore,
        mediaSourceResolver = mediaSourceResolver,
        playback = playback,
        computationDispatcher = computationDispatcher
    )
    private val downloadActions = WatchDownloadActions(
        downloadRepository = downloadRepository,
        availabilityStore = availabilityStore,
        downloadManager = downloadManager
    )

    private val localState = MutableStateFlow(LocalWatchState())
    private val _snackbarMessages = Channel<String>(Channel.BUFFERED)

    private var boundArgs: WatchRouteArgs? = null
    private var loadJob: Job? = null
    private var contentsJob: Job? = null
    private var programmeMetaJob: Job? = null

    init {
        // Proactively probe newly discovered completed URIs once through the shared store so
        // externally deleted Gallery files never appear as downloaded even before ON_RESUME.
        viewModelScope.launch {
            downloadRepository.observeCompletedTasks().collectLatest { completedTasks ->
                availabilityStore.filterReadable(completedTasks = completedTasks, forceRecheck = false)
            }
        }
    }

    /** One-shot buffered snackbar messages for date snaps, bookmarks, and download actions. */
    val snackbarMessages: Flow<String> = _snackbarMessages.receiveAsFlow()

    private val savedContentIdsFlow: StateFlow<Set<String>> = savedVideoRepository
        .observeSavedVideos()
        .map { entries -> entries.mapTo(HashSet(entries.size)) { it.contentId } }
        .distinctUntilChanged()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = emptySet()
        )

    private val verifiedCompletedTasksFlow: StateFlow<List<DownloadTask>> = combine(
        downloadRepository.observeCompletedTasks(),
        availabilityStore.availabilityByUri
    ) { completedTasks, availabilityMap ->
        completedTasks.filter { task -> isCompletedTaskAvailable(task, availabilityMap) }
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = emptyList()
    )

    /**
     * Live download task map scoped strictly to episodes relevant to this Watch route.
     *
     * Exposed separately from [uiState] so 500 ms byte/speed ticks only recompose download badges
     * and the download action button without recomposing the player or date navigator.
     */
    val downloadTasksByContentId: StateFlow<Map<String, DownloadTask>> = combine(
        localState
            .map { local ->
                if (local.isOfflineMode) {
                    emptySet()
                } else {
                    buildSet(local.contents.size + 1) {
                        local.args?.videoId?.let(::add)
                        local.contents.forEach { add(it.id) }
                    }
                }
            }
            .distinctUntilChanged(),
        playback.playbackState
            .map { it.currentItem?.content?.id }
            .distinctUntilChanged(),
        downloadRepository.observeAllTasks(),
        availabilityStore.availabilityByUri
    ) { relevantIds, activeContentId, allTasks, availabilityMap ->
        val result = LinkedHashMap<String, DownloadTask>()
        for (task in allTasks) {
            val isRelevant = task.contentId in relevantIds || task.contentId == activeContentId
            if (isRelevant && isCompletedTaskAvailable(task, availabilityMap)) {
                result[task.contentId] = task
            }
        }
        result
    }
        .distinctUntilChanged()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = emptyMap()
        )

    /** Combined low-frequency UI snapshot consumed by [WatchScreen]. */
    val uiState: StateFlow<WatchUiState> = combine(
        localState,
        playback.playbackState,
        verifiedCompletedTasksFlow,
        savedContentIdsFlow
    ) { local, playback, completedTasks, savedIds ->
        val offlineTasks = if (local.isOfflineMode) completedTasks else emptyList()
        val activeOfflineTask = if (local.isOfflineMode) {
            val playingId = playback.currentItem?.takeIf { it.isOfflineOnly }?.content?.id
            val targetId = local.args?.offlineContentId
            offlineTasks.firstOrNull { it.contentId == playingId }
                ?: offlineTasks.firstOrNull { it.contentId == targetId }
                ?: local.initialOfflineTask
        } else {
            null
        }

        val activeEditionNumber = local.editionsForActiveDay
            .indexOfFirst { it.id == local.activeDateId }
            .let { index -> if (index >= 0) index + 1 else 1 }

        WatchUiState(
            args = local.args,
            isOfflineMode = local.isOfflineMode,
            programmeId = activeOfflineTask?.programmeId ?: local.programmeId,
            programmeName = activeOfflineTask?.programmeName ?: local.programmeName,
            programmeCoverUrl = activeOfflineTask?.coverUrl ?: local.programmeCoverUrl,
            isDatesLoading = local.isDatesLoading,
            datesError = local.datesError,
            isContentsLoading = local.isContentsLoading,
            contentsError = local.contentsError,
            offlineNotice = local.offlineNotice,
            dateIndex = local.dateIndex,
            activeDateId = activeOfflineTask?.dateId ?: local.activeDateId,
            activeCalendarDate = activeOfflineTask?.broadcastDate ?: local.activeCalendarDate,
            editionsForActiveDay = local.editionsForActiveDay,
            activeEditionNumber = activeEditionNumber,
            contents = local.contents,
            offlineTasks = offlineTasks,
            activeOfflineTask = activeOfflineTask,
            savedContentIds = savedIds,
            isBatchMode = local.isBatchMode,
            selectedContentIds = local.selectedContentIds,
            playbackState = playback
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = WatchUiState()
    )

    /**
     * Binds Navigation 3 route [args] idempotently so configuration changes such as rotation never
     * tear down or reload an active stream.
     */
    fun bindArgs(args: WatchRouteArgs) {
        if (boundArgs == args) return

        boundArgs = args
        loadJob?.cancel()
        contentsJob?.cancel()
        programmeMetaJob?.cancel()

        if (args.offlineContentId != null) {
            localState.value = LocalWatchState(
                args = args,
                isOfflineMode = true,
                programmeId = args.programmeId
            )
            loadOfflineMode(args.offlineContentId)
        } else {
            localState.value = LocalWatchState(
                args = args,
                isOfflineMode = false,
                programmeId = args.programmeId,
                isDatesLoading = true
            )
            loadOnlineMode(args = args, forceRefresh = false)
        }
    }

    /** Retries loading online broadcast dates and episodes, bypassing in-memory TTL caches. */
    fun retryOnlineLoad() {
        val args = boundArgs ?: return
        if (args.offlineContentId != null) return

        loadJob?.cancel()
        contentsJob?.cancel()
        programmeMetaJob?.cancel()
        localState.update {
            it.copy(
                isDatesLoading = true,
                datesError = null,
                contentsError = null,
                offlineNotice = null
            )
        }
        loadOnlineMode(args = args, forceRefresh = true)
    }

    /** Retries loading episodes for the currently active broadcast edition. */
    fun retryContents() {
        val current = localState.value
        val dateId = current.activeDateId ?: return
        if (current.isOfflineMode) return

        contentsJob?.cancel()
        contentsJob = viewModelScope.launch {
            loadContents(
                programmeId = current.programmeId,
                dateId = dateId,
                preferredVideoId = null,
                keepExistingPlaybackIfSameVideo = false,
                forceRefresh = true
            )
        }
    }

    /** Steps to the chronologically previous (older) broadcast day. */
    fun stepToPreviousDate() {
        uiState.value.previousDateId?.let(::selectDate)
    }

    /** Steps to the chronologically next (newer) broadcast day. */
    fun stepToNextDate() {
        uiState.value.nextDateId?.let(::selectDate)
    }

    /** Selects a broadcast edition by [dateId], clearing batch selection and loading its clips. */
    fun selectDate(dateId: String) {
        val current = localState.value
        if (current.isOfflineMode) return

        val index = current.dateIndex ?: return
        val target = index.byId[dateId] ?: return
        if (dateId == current.activeDateId) return

        localState.update {
            it.copy(
                activeDateId = target.id,
                activeCalendarDate = target.date,
                editionsForActiveDay = index.editionsFor(target.date),
                isBatchMode = false,
                selectedContentIds = emptySet(),
                offlineNotice = null,
                contentsError = null
            )
        }

        contentsJob?.cancel()
        contentsJob = viewModelScope.launch {
            loadContents(
                programmeId = current.programmeId,
                dateId = target.id,
                preferredVideoId = null,
                keepExistingPlaybackIfSameVideo = false,
                forceRefresh = false
            )
        }
    }

    /** Toggles local bookmark state for the currently active playable online video. */
    fun toggleBookmarkCurrent() {
        val snapshot = uiState.value
        val content = snapshot.activeOnlineContent ?: return
        val dateId = snapshot.activeDateId?.takeIf { it.isNotBlank() } ?: return
        if (snapshot.isOfflineMode || !content.playable) return

        viewModelScope.launch {
            val nowSaved = savedVideoRepository.toggle(
                SavedVideoEntry(
                    contentId = content.id,
                    programmeId = snapshot.programmeId,
                    programmeName = snapshot.programmeName,
                    dateId = dateId,
                    broadcastDate = snapshot.activeCalendarDate,
                    title = content.title,
                    coverUrl = content.coverUrl,
                    savedAtMs = System.currentTimeMillis()
                )
            )
            _snackbarMessages.trySend(if (nowSaved) "已收藏视频" else "已取消收藏")
        }
    }

    /** Plays an episode row from the current online edition. */
    fun selectEpisode(content: ProgrammeContent) {
        val snapshot = uiState.value
        val tasks = downloadTasksByContentId.value
        val completedIds = verifiedCompletedTasksFlow.value.mapTo(HashSet()) { it.contentId }
        viewModelScope.launch {
            playbackLoader.playOnlineEpisode(
                snapshot = snapshot,
                content = content,
                downloadTasks = tasks,
                completedIds = completedIds
            )
        }
    }

    /** Re-verifies completed MediaStore URIs through the shared [LocalDownloadAvailabilityStore]. */
    fun refreshDownloadAvailability() {
        viewModelScope.launch {
            val completedTasks = downloadRepository.observeCompletedTasks().first()
            availabilityStore.filterReadable(completedTasks = completedTasks, forceRecheck = true)
        }
    }

    /** Returns a verified readable local `MediaStore` URI for sharing, or `null` if unavailable. */
    suspend fun resolveShareableLocalUri(): String? = downloadActions.resolveShareableLocalUri(
        snapshot = uiState.value,
        downloadTasks = downloadTasksByContentId.value
    )

    /** Switches offline playback to [contentId], verifying on-device readability first. */
    fun playOfflineContent(contentId: String) {
        val current = uiState.value
        if (!current.isOfflineMode) return

        viewModelScope.launch {
            val errorMessage = playbackLoader.playOfflineContent(
                contentId = contentId,
                currentOfflineTasks = current.offlineTasks
            )
            if (errorMessage != null) {
                _snackbarMessages.send(errorMessage)
            }
        }
    }

    /** Enters batch download selection mode, optionally pre-selecting [initialContentId]. */
    fun enterBatchMode(initialContentId: String? = null) {
        val current = localState.value
        if (current.isOfflineMode) return

        val initialSelection = initialContentId
            ?.let { id -> current.contents.firstOrNull { it.id == id } }
            ?.takeIf { it.playable }
            ?.let { setOf(it.id) }
            ?: emptySet()

        localState.update {
            it.copy(isBatchMode = true, selectedContentIds = initialSelection)
        }
    }

    /** Toggles batch selection for a single episode, ignoring unplayable entries. */
    fun toggleBatchSelection(contentId: String) {
        val item = localState.value.contents.firstOrNull { it.id == contentId } ?: return
        if (!item.playable) return

        localState.update { state ->
            val updated = if (contentId in state.selectedContentIds) {
                state.selectedContentIds - contentId
            } else {
                state.selectedContentIds + contentId
            }
            state.copy(selectedContentIds = updated)
        }
    }

    /** Toggles batch selection between selecting all playable episodes and clearing selection. */
    fun toggleSelectAllPlayable() {
        localState.update { state ->
            val playableIds = state.contents.filter { it.playable }.mapTo(HashSet()) { it.id }
            val allSelected = playableIds.isNotEmpty() &&
                playableIds.all { it in state.selectedContentIds }
            state.copy(selectedContentIds = if (allSelected) emptySet() else playableIds)
        }
    }

    /** Exits batch download mode and clears all selected episode IDs. */
    fun exitBatchMode() {
        localState.update { it.copy(isBatchMode = false, selectedContentIds = emptySet()) }
    }

    /** Enqueues all selected playable episodes via [SctvDownloadManager] and exits batch mode. */
    fun downloadSelected() {
        val snapshot = uiState.value
        viewModelScope.launch {
            val feedback = downloadActions.enqueueSelected(snapshot)
            exitBatchMode()
            if (feedback != null) _snackbarMessages.send(feedback)
        }
    }

    /** Enqueues the active online episode or emits status feedback when already tracked. */
    fun downloadCurrent() {
        val snapshot = uiState.value
        val tasks = downloadTasksByContentId.value
        viewModelScope.launch {
            val feedback = downloadActions.enqueueCurrent(snapshot = snapshot, downloadTasks = tasks)
            if (feedback != null) _snackbarMessages.send(feedback)
        }
    }

    /** Executes a suspending [PlaybackController] command inside [viewModelScope]. */
    fun launchPlayback(action: suspend PlaybackController.() -> Unit) {
        viewModelScope.launch { playback.action() }
    }

    private fun loadOfflineMode(offlineContentId: String) {
        loadJob = viewModelScope.launch {
            val result = playbackLoader.loadOfflineSession(offlineContentId)
            val targetTask = result.targetTask
            if (targetTask == null) {
                localState.update {
                    it.copy(contentsError = result.errorMessage, initialOfflineTask = null)
                }
                return@launch
            }

            localState.update {
                it.copy(
                    programmeId = targetTask.programmeId,
                    programmeName = targetTask.programmeName,
                    programmeCoverUrl = targetTask.coverUrl,
                    activeDateId = targetTask.dateId,
                    activeCalendarDate = targetTask.broadcastDate,
                    initialOfflineTask = targetTask
                )
            }
        }
    }

    private fun loadOnlineMode(args: WatchRouteArgs, forceRefresh: Boolean) {
        loadJob = viewModelScope.launch {
            val localTask = playbackLoader.startLocalFirstResumeIfAvailable(args)
            val localPlaybackStarted = localTask != null
            if (localTask != null) {
                localState.update {
                    it.copy(
                        programmeName = it.programmeName.ifBlank { localTask.programmeName },
                        programmeCoverUrl = it.programmeCoverUrl ?: localTask.coverUrl,
                        activeDateId = args.dateId ?: localTask.dateId,
                        activeCalendarDate = localTask.broadcastDate
                    )
                }
            }
            programmeMetaJob = viewModelScope.launch {
                val programme = playbackLoader.fetchProgrammeMetadata(args.programmeId) ?: return@launch
                localState.update { state ->
                    state.copy(
                        programmeName = programme.name,
                        programmeCoverUrl = programme.coverUrl ?: state.programmeCoverUrl
                    )
                }
            }

            when (val result = playbackLoader.loadOnlineDates(args = args, forceRefresh = forceRefresh)) {
                is WatchPlaybackLoader.OnlineDatesResult.Failed -> {
                    localState.update { state ->
                        if (localPlaybackStarted) {
                            state.copy(
                                isDatesLoading = false,
                                datesError = null,
                                offlineNotice = "当前离线，正在播放本地缓存内容"
                            )
                        } else {
                            state.copy(isDatesLoading = false, datesError = result.errorMessage)
                        }
                    }
                }

                is WatchPlaybackLoader.OnlineDatesResult.Empty -> {
                    localState.update { state ->
                        state.copy(
                            dateIndex = result.index,
                            isDatesLoading = false,
                            contents = emptyList(),
                            datesError = if (localPlaybackStarted) null else "该节目暂无可播出的期次"
                        )
                    }
                }

                is WatchPlaybackLoader.OnlineDatesResult.Loaded -> {
                    if (result.fallbackNotice != null) {
                        _snackbarMessages.send(result.fallbackNotice)
                    }
                    localState.update { state ->
                        state.copy(
                            dateIndex = result.index,
                            activeDateId = result.targetDate.id,
                            activeCalendarDate = result.targetDate.date,
                            editionsForActiveDay = result.index.editionsFor(result.targetDate.date),
                            isDatesLoading = false,
                            datesError = null,
                            offlineNotice = null
                        )
                    }
                    contentsJob?.cancel()
                    contentsJob = viewModelScope.launch {
                        loadContents(
                            programmeId = args.programmeId,
                            dateId = result.targetDate.id,
                            preferredVideoId = args.videoId,
                            keepExistingPlaybackIfSameVideo = localPlaybackStarted,
                            forceRefresh = forceRefresh
                        )
                    }
                }
            }
        }
    }

    private suspend fun loadContents(
        programmeId: String,
        dateId: String,
        preferredVideoId: String?,
        keepExistingPlaybackIfSameVideo: Boolean,
        forceRefresh: Boolean
    ) {
        localState.update { it.copy(isContentsLoading = true, contentsError = null) }
        val currentState = localState.value

        val result = playbackLoader.loadContentsAndSyncQueue(
            programmeId = programmeId,
            programmeName = currentState.programmeName,
            dateId = dateId,
            broadcastDate = currentState.activeCalendarDate,
            preferredVideoId = preferredVideoId,
            keepExistingPlaybackIfSameVideo = keepExistingPlaybackIfSameVideo,
            forceRefresh = forceRefresh,
            completedIds = verifiedCompletedTasksFlow.value.mapTo(HashSet()) { it.contentId },
            isStale = {
                val state = localState.value
                state.isOfflineMode || state.programmeId != programmeId || state.activeDateId != dateId
            }
        )

        when (result) {
            WatchPlaybackLoader.ContentsLoadResult.Stale -> Unit

            is WatchPlaybackLoader.ContentsLoadResult.Failed -> {
                localState.update { state ->
                    if (keepExistingPlaybackIfSameVideo) {
                        state.copy(
                            isContentsLoading = false,
                            contentsError = null,
                            offlineNotice = "当前离线，正在继续播放本地缓存内容"
                        )
                    } else {
                        state.copy(isContentsLoading = false, contentsError = result.errorMessage)
                    }
                }
            }

            is WatchPlaybackLoader.ContentsLoadResult.Loaded -> {
                localState.update {
                    it.copy(
                        contents = result.items,
                        isContentsLoading = false,
                        contentsError = null,
                        offlineNotice = null
                    )
                }
            }
        }
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 5_000L
    }
}
