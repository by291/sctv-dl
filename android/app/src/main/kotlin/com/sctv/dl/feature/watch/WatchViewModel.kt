package com.sctv.dl.feature.watch

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.Player
import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.media.player.ActivePlaybackState
import com.sctv.dl.core.media.player.PlaybackController
import com.sctv.dl.core.media.player.PlaybackCoordinator
import com.sctv.dl.core.media.player.PlaybackEvent
import com.sctv.dl.core.media.player.PlaybackProgress
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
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
import kotlinx.coroutines.withContext

/**
 * Navigation arguments accepted by [WatchScreen].
 *
 * When [offlineContentId] is non-null, Watch opens in dedicated offline mode and makes zero
 * metadata calls to [ProgrammeRepository].
 */
data class WatchRouteArgs(
    val programmeId: String,
    val dateId: String? = null,
    val dateFallback: String? = null,
    val videoId: String? = null,
    val offlineContentId: String? = null,
)

/**
 * Immutable core UI snapshot consumed by [WatchScreen].
 *
 * High-frequency download progress ticks are intentionally excluded and exposed on
 * [WatchViewModel.downloadTasksByContentId] so active transfers only recompose the specific
 * download button and episode status badges rather than the entire Watch screen.
 */
data class WatchUiState(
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
    val activeEditionNumber: Int = 1,
    val contents: List<ProgrammeContent> = emptyList(),
    val offlineTasks: List<DownloadTask> = emptyList(),
    val activeOfflineTask: DownloadTask? = null,
    val savedContentIds: Set<String> = emptySet(),
    val isBatchMode: Boolean = false,
    val selectedContentIds: Set<String> = emptySet(),
    val playbackState: ActivePlaybackState = ActivePlaybackState(),
) {
    /**
     * Active playback item scoped to this Watch route so a lingering stream from another
     * programme in the singleton coordinator is never attributed to the current screen.
     */
    val scopedCurrentItem: PlaybackQueueItem?
        get() {
            val item = playbackState.currentItem ?: return null
            return if (isOfflineMode) {
                item.takeIf { current ->
                    current.isOfflineOnly && offlineTasks.any { it.contentId == current.content.id }
                }
            } else {
                item.takeIf { current ->
                    !current.isOfflineOnly && current.programmeId == programmeId && (
                        current.dateId == activeDateId ||
                            contents.any { it.id == current.content.id } ||
                            current.content.id == args?.videoId
                        )
                }
            }
        }

    /** Active online episode targeted by Download and Bookmark actions below the player. */
    val activeOnlineContent: ProgrammeContent?
        get() = if (isOfflineMode) {
            null
        } else {
            scopedCurrentItem?.content ?: contents.firstOrNull { it.playable }
        }

    /** True when the active online clip is playable and its edition dateId has resolved. */
    val canBookmarkCurrent: Boolean
        get() = !isOfflineMode &&
            !activeDateId.isNullOrBlank() &&
            activeOnlineContent?.playable == true

    /** True when [activeOnlineContent] is currently saved in the user's local bookmarks. */
    val isCurrentSaved: Boolean
        get() = activeOnlineContent?.id?.let { it in savedContentIds } == true

    /** Adjacent older broadcast date ID, or `null` when unavailable or at the archive start. */
    val previousDateId: String?
        get() {
            val index = dateIndex ?: return null
            val dateId = activeDateId ?: return null
            return index.previousDateId(dateId)
        }

    /** Adjacent newer broadcast date ID, or `null` when unavailable or at the latest edition. */
    val nextDateId: String?
        get() {
            val index = dateIndex ?: return null
            val dateId = activeDateId ?: return null
            return index.nextDateId(dateId)
        }

    /** Headline title shown beneath the player. */
    val activeTitle: String
        get() = scopedCurrentItem?.content?.title
            ?: activeOfflineTask?.title
            ?: programmeName

    /** Whether at least one episode in the active online edition is playable/downloadable. */
    val hasPlayableEpisodes: Boolean
        get() = contents.any { it.playable }

    /** True when at least one playable episode exists and every playable episode is selected. */
    val isAllPlayableSelected: Boolean
        get() {
            var hasPlayable = false
            for (content in contents) {
                if (content.playable) {
                    hasPlayable = true
                    if (content.id !in selectedContentIds) {
                        return false
                    }
                }
            }
            return hasPlayable
        }

    /** Count of selected playable clips in batch download mode. */
    val batchSelectedCount: Int
        get() = selectedContentIds.size
}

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
    val selectedContentIds: Set<String> = emptySet(),
)

/**
 * State holder driving both online programme playback (10-year calendar navigation, multi-edition
 * switching, non-blocking local-first resume with seamless queue upgrade, and batch downloads)
 * and dedicated zero-network offline playback backed by [DownloadRepository].
 */
@HiltViewModel
class WatchViewModel internal constructor(
    private val programmeRepository: ProgrammeRepository,
    private val savedVideoRepository: SavedVideoRepository,
    private val downloadRepository: DownloadRepository,
    private val availabilityStore: LocalDownloadAvailabilityStore,
    private val mediaSourceResolver: MediaSourceResolver,
    private val downloadManager: SctvDownloadManager,
    private val playbackController: PlaybackController,
    private val computationDispatcher: CoroutineDispatcher = Dispatchers.Default,
) : ViewModel() {

    @Inject
    constructor(
        programmeRepository: ProgrammeRepository,
        savedVideoRepository: SavedVideoRepository,
        downloadRepository: DownloadRepository,
        availabilityStore: LocalDownloadAvailabilityStore,
        mediaSourceResolver: MediaSourceResolver,
        downloadManager: SctvDownloadManager,
        playbackCoordinator: PlaybackCoordinator,
    ) : this(
        programmeRepository = programmeRepository,
        savedVideoRepository = savedVideoRepository,
        downloadRepository = downloadRepository,
        availabilityStore = availabilityStore,
        mediaSourceResolver = mediaSourceResolver,
        downloadManager = downloadManager,
        playbackController = playbackCoordinator,
        computationDispatcher = Dispatchers.Default,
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

    /** Live in-process Media3 [Player] exposed directly to `SctvVideoPlayer`. */
    val playerFlow: StateFlow<Player?> = playbackController.playerFlow

    /** High-frequency playback timeline forwarded straight to `SctvVideoPlayer`. */
    val playbackProgress: StateFlow<PlaybackProgress> = playbackController.playbackProgress

    /** One-shot playback events (`ResumedFrom`, `TransientMessage`) from [PlaybackController]. */
    val playbackEvents: Flow<PlaybackEvent> = playbackController.playbackEvents

    /** One-shot buffered snackbar messages for date snaps, bookmarks, and download actions. */
    val snackbarMessages: Flow<String> = _snackbarMessages.receiveAsFlow()

    private val savedContentIdsFlow: StateFlow<Set<String>> = savedVideoRepository
        .observeSavedVideos()
        .map { entries -> entries.mapTo(HashSet(entries.size)) { it.contentId } }
        .distinctUntilChanged()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            initialValue = emptySet(),
        )

    private val verifiedCompletedTasksFlow: StateFlow<List<DownloadTask>> = combine(
        downloadRepository.observeCompletedTasks(),
        availabilityStore.availabilityByUri,
    ) { completedTasks, availabilityMap ->
        completedTasks.filter { task -> isCompletedTaskAvailable(task, availabilityMap) }
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = emptyList(),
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
        playbackController.playbackState
            .map { it.currentItem?.content?.id }
            .distinctUntilChanged(),
        downloadRepository.observeAllTasks(),
        availabilityStore.availabilityByUri,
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
            initialValue = emptyMap(),
        )

    /** Combined low-frequency UI snapshot consumed by [WatchScreen]. */
    val uiState: StateFlow<WatchUiState> = combine(
        localState,
        playbackController.playbackState,
        verifiedCompletedTasksFlow,
        savedContentIdsFlow,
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
            playbackState = playback,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = WatchUiState(),
    )

    /**
     * Binds Navigation 3 route [args] idempotently so configuration changes such as rotation never
     * tear down or reload an active stream.
     */
    fun bindArgs(args: WatchRouteArgs) {
        if (boundArgs == args) {
            return
        }

        boundArgs = args
        loadJob?.cancel()
        contentsJob?.cancel()
        programmeMetaJob?.cancel()

        if (args.offlineContentId != null) {
            localState.value = LocalWatchState(
                args = args,
                isOfflineMode = true,
                programmeId = args.programmeId,
            )
            loadOfflineMode(args.offlineContentId)
        } else {
            localState.value = LocalWatchState(
                args = args,
                isOfflineMode = false,
                programmeId = args.programmeId,
                isDatesLoading = true,
            )
            loadOnlineMode(args = args, forceRefresh = false)
        }
    }

    /** Retries loading online broadcast dates and episodes, bypassing in-memory TTL caches. */
    fun retryOnlineLoad() {
        val args = boundArgs ?: return
        if (args.offlineContentId != null) {
            return
        }

        loadJob?.cancel()
        contentsJob?.cancel()
        programmeMetaJob?.cancel()
        localState.update {
            it.copy(
                isDatesLoading = true,
                datesError = null,
                contentsError = null,
                offlineNotice = null,
            )
        }
        loadOnlineMode(args = args, forceRefresh = true)
    }

    /** Retries loading episodes for the currently active broadcast edition. */
    fun retryContents() {
        val current = localState.value
        val dateId = current.activeDateId ?: return
        if (current.isOfflineMode) {
            return
        }

        contentsJob?.cancel()
        contentsJob = viewModelScope.launch {
            loadContents(
                programmeId = current.programmeId,
                dateId = dateId,
                preferredVideoId = null,
                keepExistingPlaybackIfSameVideo = false,
                forceRefresh = true,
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

    /** Switches to a specific broadcast edition [dateId] on the active calendar day or archive. */
    fun selectEdition(dateId: String) {
        selectDate(dateId)
    }

    /**
     * Selects a broadcast edition by [dateId], clearing any active batch selection and loading
     * that edition's clip list.
     */
    fun selectDate(dateId: String) {
        val current = localState.value
        if (current.isOfflineMode) {
            return
        }

        val index = current.dateIndex ?: return
        val target = index.byId[dateId] ?: return
        if (dateId == current.activeDateId) {
            return
        }

        localState.update {
            it.copy(
                activeDateId = target.id,
                activeCalendarDate = target.date,
                editionsForActiveDay = index.editionsFor(target.date),
                isBatchMode = false,
                selectedContentIds = emptySet(),
                offlineNotice = null,
                contentsError = null,
            )
        }

        contentsJob?.cancel()
        contentsJob = viewModelScope.launch {
            loadContents(
                programmeId = current.programmeId,
                dateId = target.id,
                preferredVideoId = null,
                keepExistingPlaybackIfSameVideo = false,
                forceRefresh = false,
            )
        }
    }

    /**
     * Toggles local bookmark state for the currently active playable online video and emits a
     * concise confirmation message.
     */
    fun toggleBookmarkCurrent() {
        val snapshot = uiState.value
        val content = snapshot.activeOnlineContent ?: return
        val dateId = snapshot.activeDateId?.takeIf { it.isNotBlank() } ?: return
        if (snapshot.isOfflineMode || !content.playable) {
            return
        }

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
                    savedAtMs = System.currentTimeMillis(),
                ),
            )
            _snackbarMessages.trySend(if (nowSaved) "已收藏视频" else "已取消收藏")
        }
    }

    /**
     * Plays an episode row from the current online edition. Reuses the active queue via
     * [PlaybackController.playIndex] when the episode list already matches.
     */
    fun selectEpisode(content: ProgrammeContent) {
        val current = uiState.value
        if (current.isOfflineMode) {
            return
        }

        val isDownloaded = downloadTasksByContentId.value[content.id]?.status == DownloadStatus.COMPLETED
        if (!content.playable && !isDownloaded) {
            return
        }

        val queueItems = buildOnlineQueue(
            programmeId = current.programmeId,
            programmeName = current.programmeName.ifBlank { current.programmeId },
            dateId = current.activeDateId.orEmpty(),
            broadcastDate = current.activeCalendarDate,
            contents = current.contents,
            preferredVideoId = content.id,
        )
        val targetIndex = queueItems.indexOfFirst { it.content.id == content.id }
        if (targetIndex < 0) {
            return
        }

        viewModelScope.launch {
            val existingQueueIds = playbackController.playbackState.value.queue.map { it.content.id }
            val newQueueIds = queueItems.map { it.content.id }
            if (existingQueueIds == newQueueIds) {
                playbackController.playIndex(targetIndex)
            } else {
                playbackController.loadQueue(items = queueItems, startIndex = targetIndex)
            }
        }
    }

    /**
     * Re-verifies completed MediaStore URIs through the shared [LocalDownloadAvailabilityStore]
     * whenever the user returns from Gallery/Files so external deletions reflect immediately.
     */
    fun refreshDownloadAvailability() {
        viewModelScope.launch {
            val completedTasks = downloadRepository.observeCompletedTasks().first()
            availabilityStore.filterReadable(completedTasks = completedTasks, forceRecheck = true)
        }
    }

    /**
     * Returns a verified readable local `MediaStore` URI for the active episode if available, or
     * `null` so sharing transparently falls back to text when the local video was removed.
     */
    suspend fun resolveShareableLocalUri(): String? {
        val snapshot = uiState.value
        val activeTask = if (snapshot.isOfflineMode) {
            snapshot.activeOfflineTask
        } else {
            snapshot.activeOnlineContent?.id?.let { downloadTasksByContentId.value[it] }
        }
        val uri = activeTask
            ?.takeIf { it.status == DownloadStatus.COMPLETED }
            ?.mediaStoreUri
            ?.takeIf(String::isNotBlank)
            ?: return null

        val readable = downloadRepository.isLocalFileReadable(uri)
        if (!readable) {
            availabilityStore.markUnavailable(uri)
            return null
        }
        return uri
    }

    /** Switches offline playback to [contentId], verifying on-device readability first. */
    fun playOfflineContent(contentId: String) {
        val current = uiState.value
        if (!current.isOfflineMode) {
            return
        }

        viewModelScope.launch {
            val candidateTasks = current.offlineTasks.ifEmpty {
                downloadRepository.observeCompletedTasks().first()
            }
            val targetTask = candidateTasks.firstOrNull { it.contentId == contentId }
            val targetUri = targetTask?.mediaStoreUri?.takeIf(String::isNotBlank)
            if (targetTask == null || targetUri == null || !downloadRepository.isLocalFileReadable(targetUri)) {
                availabilityStore.markUnavailable(targetUri)
                _snackbarMessages.send("该离线视频不存在或已被移除")
                return@launch
            }

            val activeQueue = playbackController.playbackState.value.queue
            val existingIndex = activeQueue.indexOfFirst {
                it.isOfflineOnly && it.content.id == contentId
            }
            if (existingIndex >= 0) {
                playbackController.playIndex(existingIndex)
                return@launch
            }

            val readableTasks = availabilityStore.filterReadable(
                completedTasks = candidateTasks,
                forceRecheck = true,
            )
            val targetIndex = readableTasks.indexOfFirst { it.contentId == contentId }
            if (targetIndex < 0) {
                _snackbarMessages.send("该离线视频不存在或已被移除")
                return@launch
            }

            playbackController.loadQueue(
                items = readableTasks.map(::toOfflineQueueItem),
                startIndex = targetIndex,
            )
        }
    }

    /** Enters batch download selection mode, optionally pre-selecting [initialContentId]. */
    fun enterBatchMode(initialContentId: String? = null) {
        val current = localState.value
        if (current.isOfflineMode) {
            return
        }

        val initialSelection = initialContentId
            ?.let { id -> current.contents.firstOrNull { it.id == id } }
            ?.takeIf { it.playable }
            ?.let { setOf(it.id) }
            ?: emptySet()

        localState.update {
            it.copy(
                isBatchMode = true,
                selectedContentIds = initialSelection,
            )
        }
    }

    /** Toggles batch selection for a single episode, ignoring unplayable entries. */
    fun toggleBatchSelection(contentId: String) {
        val item = localState.value.contents.firstOrNull { it.id == contentId } ?: return
        if (!item.playable) {
            return
        }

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
            val playableIds = state.contents
                .filter { it.playable }
                .mapTo(HashSet()) { it.id }
            val allSelected = playableIds.isNotEmpty() &&
                playableIds.all { it in state.selectedContentIds }
            state.copy(
                selectedContentIds = if (allSelected) emptySet() else playableIds,
            )
        }
    }

    /** Exits batch download mode and clears all selected episode IDs. */
    fun exitBatchMode() {
        localState.update {
            it.copy(
                isBatchMode = false,
                selectedContentIds = emptySet(),
            )
        }
    }

    /** Enqueues all selected playable episodes via [SctvDownloadManager] and exits batch mode. */
    fun downloadSelected() {
        val snapshot = uiState.value
        val dateId = snapshot.activeDateId ?: run {
            exitBatchMode()
            return
        }
        val selectedContents = snapshot.contents.filter {
            it.id in snapshot.selectedContentIds && it.playable
        }
        if (selectedContents.isEmpty()) {
            exitBatchMode()
            return
        }

        val programmeId = snapshot.programmeId
        val programmeName = snapshot.programmeName.ifBlank { programmeId }
        val broadcastDate = snapshot.activeCalendarDate

        viewModelScope.launch {
            val enqueuedCount = downloadManager.enqueueBatch(
                programmeId = programmeId,
                programmeName = programmeName,
                dateId = dateId,
                broadcastDate = broadcastDate,
                contents = selectedContents,
            )
            exitBatchMode()

            val feedback = if (enqueuedCount > 0) {
                "已加入下载队列（$enqueuedCount 个视频）"
            } else {
                "所选视频已在队列或已下载"
            }
            _snackbarMessages.send(feedback)
        }
    }

    /** Enqueues the active online episode or emits status feedback when already tracked. */
    fun downloadCurrent() {
        val snapshot = uiState.value
        if (snapshot.isOfflineMode) {
            return
        }

        val scopedItem = snapshot.scopedCurrentItem
        val activeContent = scopedItem?.content
            ?: snapshot.contents.firstOrNull { it.playable }
            ?: run {
                viewModelScope.launch { _snackbarMessages.send("当前暂无可下载的视频") }
                return
            }

        val existingTask = downloadTasksByContentId.value[activeContent.id]
        val nonCompletedNotice = when (existingTask?.status) {
            DownloadStatus.DOWNLOADING -> "该视频正在下载中"
            DownloadStatus.QUEUED -> "该视频已在下载队列中"
            DownloadStatus.PAUSED -> "该视频已暂停下载，请在「下载」中继续"
            else -> null
        }
        if (nonCompletedNotice != null) {
            viewModelScope.launch { _snackbarMessages.send(nonCompletedNotice) }
            return
        }

        val dateId = scopedItem?.dateId ?: snapshot.activeDateId ?: return
        val programmeName = scopedItem?.programmeName?.takeIf(String::isNotBlank)
            ?: snapshot.programmeName.ifBlank { snapshot.programmeId }
        val broadcastDate = scopedItem?.broadcastDate ?: snapshot.activeCalendarDate

        viewModelScope.launch {
            if (existingTask?.status == DownloadStatus.COMPLETED) {
                val uri = existingTask.mediaStoreUri?.takeIf(String::isNotBlank)
                if (uri != null && downloadRepository.isLocalFileReadable(uri)) {
                    _snackbarMessages.send("该视频已下载，可在「下载」中查看")
                    return@launch
                }
                availabilityStore.markUnavailable(uri)
            }

            val queued = downloadManager.enqueueSingle(
                programmeId = snapshot.programmeId,
                programmeName = programmeName,
                dateId = dateId,
                broadcastDate = broadcastDate,
                content = activeContent,
            )
            _snackbarMessages.send(if (queued) "已加入下载队列" else "当前视频暂不可下载")
        }
    }

    /** Switches active playback stream quality while preserving position. */
    fun selectQuality(quality: DownloadQuality) {
        viewModelScope.launch { playbackController.switchQuality(quality) }
    }

    /** Updates active playback speed and persists it as the default preference. */
    fun selectSpeed(speed: Float) {
        viewModelScope.launch { playbackController.setSpeed(speed) }
    }

    /** Temporarily overrides speed during press-and-hold without mutating saved preferences. */
    fun setTemporarySpeed(speed: Float?) {
        playbackController.setTemporarySpeed(speed)
    }

    /** Updates auto-play-on-open preference and applies it to the active session. */
    fun setAutoPlay(enabled: Boolean) {
        viewModelScope.launch { playbackController.setAutoPlay(enabled) }
    }

    /** Updates auto-play-next preference and applies it to the active session. */
    fun setAutoPlayNext(enabled: Boolean) {
        viewModelScope.launch { playbackController.setAutoPlayNext(enabled) }
    }

    /** Toggles between play and pause. */
    fun togglePlayPause() = playbackController.togglePlayPause()

    /** Seeks to an absolute timestamp in milliseconds. */
    fun seekTo(positionMs: Long) = playbackController.seekTo(positionMs)

    /** Seeks relative to the active playback timestamp. */
    fun seekBy(deltaMs: Long) = playbackController.seekBy(deltaMs)

    /** Advances to the next playable item in the queue. */
    fun playNext() {
        viewModelScope.launch { playbackController.playNext() }
    }

    /** Retries playback of the active stream after a playback error. */
    fun retryCurrent() {
        viewModelScope.launch { playbackController.retryCurrent() }
    }

    /** Restarts the active episode from `00:00`. */
    fun restartFromBeginning() = playbackController.restartFromBeginning()

    private fun loadOfflineMode(offlineContentId: String) {
        loadJob = viewModelScope.launch {
            val completedTasks = downloadRepository.observeCompletedTasks().first()
            val candidateTarget = completedTasks.firstOrNull { it.contentId == offlineContentId }
                ?: downloadRepository.getTask(offlineContentId)?.takeIf {
                    it.status == DownloadStatus.COMPLETED
                }

            val candidateTasks = when {
                candidateTarget == null -> completedTasks
                completedTasks.any { it.contentId == candidateTarget.contentId } -> completedTasks
                else -> listOf(candidateTarget) + completedTasks
            }

            val readableTasks = availabilityStore.filterReadable(
                completedTasks = candidateTasks,
                forceRecheck = true,
            )
            val targetTask = readableTasks.firstOrNull { it.contentId == offlineContentId }

            if (readableTasks.isEmpty() || targetTask == null) {
                localState.update {
                    it.copy(
                        contentsError = "该离线视频不存在或已被移除",
                        initialOfflineTask = null,
                    )
                }
                return@launch
            }

            val queue = readableTasks.map(::toOfflineQueueItem)
            val startIndex = queue.indexOfFirst { it.content.id == offlineContentId }.coerceAtLeast(0)

            localState.update {
                it.copy(
                    programmeId = targetTask.programmeId,
                    programmeName = targetTask.programmeName,
                    programmeCoverUrl = targetTask.coverUrl,
                    activeDateId = targetTask.dateId,
                    activeCalendarDate = targetTask.broadcastDate,
                    initialOfflineTask = targetTask,
                )
            }

            playbackController.loadQueue(items = queue, startIndex = startIndex)
        }
    }

    private fun loadOnlineMode(
        args: WatchRouteArgs,
        forceRefresh: Boolean,
    ) {
        loadJob = viewModelScope.launch {
            val localPlaybackStarted = startLocalFirstResumeIfAvailable(args)
            fetchProgrammeMetadataAsync(args.programmeId)

            val rawDates = try {
                programmeRepository.getDates(
                    programmeId = args.programmeId,
                    forceRefresh = forceRefresh,
                )
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                handleDatesLoadError(error = error, localPlaybackStarted = localPlaybackStarted)
                return@launch
            }

            // Build the 10-year (3,400+ row) broadcast date index off the main thread.
            val index = withContext(computationDispatcher) {
                BroadcastDateIndex.from(rawDates)
            }
            if (index.entries.isEmpty()) {
                localState.update { state ->
                    state.copy(
                        dateIndex = index,
                        isDatesLoading = false,
                        contents = emptyList(),
                        datesError = if (localPlaybackStarted) null else "该节目暂无可播出的期次",
                    )
                }
                return@launch
            }

            val targetDate = resolveInitialBroadcastDate(index = index, args = args)
            localState.update { state ->
                state.copy(
                    dateIndex = index,
                    activeDateId = targetDate.id,
                    activeCalendarDate = targetDate.date,
                    editionsForActiveDay = index.editionsFor(targetDate.date),
                    isDatesLoading = false,
                    datesError = null,
                    offlineNotice = null,
                )
            }

            contentsJob?.cancel()
            contentsJob = viewModelScope.launch {
                loadContents(
                    programmeId = args.programmeId,
                    dateId = targetDate.id,
                    preferredVideoId = args.videoId,
                    keepExistingPlaybackIfSameVideo = localPlaybackStarted,
                    forceRefresh = forceRefresh,
                )
            }
        }
    }

    /**
     * Starts verified local playback immediately when resuming a downloaded episode so slow or
     * offline metadata calls never delay playback start.
     */
    private suspend fun startLocalFirstResumeIfAvailable(args: WatchRouteArgs): Boolean {
        val videoId = args.videoId ?: return false
        val localTask = downloadRepository.getTask(videoId) ?: return false
        mediaSourceResolver.resolveOfflineOnly(videoId) ?: return false

        localState.update {
            it.copy(
                programmeName = it.programmeName.ifBlank { localTask.programmeName },
                programmeCoverUrl = it.programmeCoverUrl ?: localTask.coverUrl,
                activeDateId = args.dateId ?: localTask.dateId,
                activeCalendarDate = localTask.broadcastDate,
            )
        }

        val activeItem = playbackController.playbackState.value.currentItem
        val alreadyPlayingSame = activeItem?.content?.id == videoId &&
            activeItem.programmeId == args.programmeId &&
            !activeItem.isOfflineOnly

        if (!alreadyPlayingSame) {
            val resumeItem = PlaybackQueueItem(
                programmeId = args.programmeId,
                programmeName = localTask.programmeName,
                dateId = args.dateId ?: localTask.dateId,
                broadcastDate = localTask.broadcastDate,
                content = ProgrammeContent(
                    id = localTask.contentId,
                    title = localTask.title,
                    coverUrl = localTask.coverUrl,
                    videoUrl = localTask.sourceUrl,
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = true,
                ),
                isOfflineOnly = false,
            )
            playbackController.loadQueue(items = listOf(resumeItem), startIndex = 0)
        }

        return true
    }

    private fun fetchProgrammeMetadataAsync(programmeId: String) {
        programmeMetaJob = viewModelScope.launch {
            val programme = try {
                programmeRepository.getProgrammes(forceRefresh = false)
                    .firstOrNull { it.id == programmeId }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Throwable) {
                null
            }

            if (programme != null) {
                localState.update { state ->
                    state.copy(
                        programmeName = programme.name,
                        programmeCoverUrl = programme.coverUrl ?: state.programmeCoverUrl,
                    )
                }
            }
        }
    }

    private fun handleDatesLoadError(
        error: Throwable,
        localPlaybackStarted: Boolean,
    ) {
        val message = error.message?.takeIf { it.isNotBlank() } ?: "期次列表加载失败，请检查网络后重试"
        localState.update { state ->
            if (localPlaybackStarted) {
                state.copy(
                    isDatesLoading = false,
                    datesError = null,
                    offlineNotice = "当前离线，正在播放本地缓存内容",
                )
            } else {
                state.copy(
                    isDatesLoading = false,
                    datesError = message,
                )
            }
        }
    }

    private suspend fun resolveInitialBroadcastDate(
        index: BroadcastDateIndex,
        args: WatchRouteArgs,
    ): BroadcastDate {
        if (args.dateId != null) {
            index.byId[args.dateId]?.let { return it }
        }

        if (args.dateFallback != null) {
            val resolved = index.findClosestBroadcastDate(args.dateFallback)
            if (resolved != null) {
                if (resolved.date != args.dateFallback) {
                    _snackbarMessages.send("${args.dateFallback} 无播出，已定位至 ${resolved.date}")
                }
                return resolved
            }
        }

        return index.latestDate?.let { latest -> index.editionsFor(latest).firstOrNull() }
            ?: index.entries.first()
    }

    private suspend fun loadContents(
        programmeId: String,
        dateId: String,
        preferredVideoId: String?,
        keepExistingPlaybackIfSameVideo: Boolean,
        forceRefresh: Boolean,
    ) {
        localState.update { it.copy(isContentsLoading = true, contentsError = null) }

        val items = try {
            programmeRepository.getContents(
                programmeId = programmeId,
                dateId = dateId,
                forceRefresh = forceRefresh,
            )
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Throwable) {
            if (isStaleContentsRequest(programmeId, dateId)) {
                return
            }
            val message = error.message?.takeIf { it.isNotBlank() } ?: "本期节目加载失败，请稍后重试"
            localState.update { state ->
                if (keepExistingPlaybackIfSameVideo) {
                    state.copy(
                        isContentsLoading = false,
                        contentsError = null,
                        offlineNotice = "当前离线，正在继续播放本地缓存内容",
                    )
                } else {
                    state.copy(isContentsLoading = false, contentsError = message)
                }
            }
            return
        }

        if (isStaleContentsRequest(programmeId, dateId)) {
            return
        }

        val currentState = localState.value
        localState.update {
            it.copy(
                contents = items,
                isContentsLoading = false,
                contentsError = null,
                offlineNotice = null,
            )
        }

        if (items.isEmpty()) {
            return
        }

        val queue = buildOnlineQueue(
            programmeId = programmeId,
            programmeName = currentState.programmeName.ifBlank { programmeId },
            dateId = dateId,
            broadcastDate = currentState.activeCalendarDate,
            contents = items,
            preferredVideoId = preferredVideoId,
        )
        if (queue.isEmpty()) {
            return
        }

        // Seamless local-first resume: keep the active stream playing uninterrupted while
        // upgrading the single-item placeholder queue to the full edition queue so Next / AutoPlayNext work.
        val activeItem = playbackController.playbackState.value.currentItem
        val shouldUpgradeInPlace = keepExistingPlaybackIfSameVideo &&
            preferredVideoId != null &&
            activeItem != null &&
            !activeItem.isOfflineOnly &&
            activeItem.programmeId == programmeId &&
            activeItem.content.id == preferredVideoId

        if (shouldUpgradeInPlace && playbackController.upgradeQueueKeepingCurrent(queue)) {
            return
        }

        val startIndex = if (preferredVideoId != null) {
            queue.indexOfFirst { it.content.id == preferredVideoId }.takeIf { it >= 0 } ?: 0
        } else {
            0
        }

        playbackController.loadQueue(items = queue, startIndex = startIndex)
    }

    private fun isStaleContentsRequest(programmeId: String, dateId: String): Boolean {
        val current = localState.value
        return current.isOfflineMode ||
            current.programmeId != programmeId ||
            current.activeDateId != dateId
    }

    private fun buildOnlineQueue(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        contents: List<ProgrammeContent>,
        preferredVideoId: String?,
    ): List<PlaybackQueueItem> {
        val completedIds = verifiedCompletedTasksFlow.value.mapTo(HashSet()) { it.contentId }

        return contents
            .filter { item ->
                item.playable || item.id == preferredVideoId || item.id in completedIds
            }
            .map { item ->
                PlaybackQueueItem(
                    programmeId = programmeId,
                    programmeName = programmeName,
                    dateId = dateId,
                    broadcastDate = broadcastDate,
                    content = item,
                    isOfflineOnly = false,
                )
            }
    }

    private fun toOfflineQueueItem(task: DownloadTask): PlaybackQueueItem = PlaybackQueueItem(
        programmeId = task.programmeId,
        programmeName = task.programmeName,
        dateId = task.dateId,
        broadcastDate = task.broadcastDate,
        content = ProgrammeContent(
            id = task.contentId,
            title = task.title,
            coverUrl = task.coverUrl,
            videoUrl = null,
            standardVideoUrl = null,
            pubTime = null,
            playable = true,
        ),
        isOfflineOnly = true,
    )

    private fun isCompletedTaskAvailable(
        task: DownloadTask,
        availabilityMap: Map<String, Boolean>,
    ): Boolean {
        if (task.status != DownloadStatus.COMPLETED) {
            return true
        }
        val uri = task.mediaStoreUri?.takeIf(String::isNotBlank) ?: return false
        return availabilityMap[uri] != false
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 5_000L
    }
}
