package com.sctv.dl.feature.watch

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.Player
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.download.SctvDownloadManager
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.player.ActivePlaybackState
import com.sctv.dl.core.player.PlaybackCoordinator
import com.sctv.dl.core.player.PlaybackProgress
import com.sctv.dl.core.player.PlaybackQueueItem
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
 * Auto-PiP state reported to the host Activity so Android 12+ enters Picture-in-Picture cleanly
 * with the live player window bounds.
 */
data class WatchPipState(
    val isAutoPipEnabled: Boolean,
    val videoSourceRect: android.graphics.Rect? = null,
)

/**
 * Narrow playback contract decoupling [WatchViewModel] from the concrete [PlaybackCoordinator]
 * so unit tests can run deterministically on the JVM without Media3 mocks.
 */
internal interface WatchPlaybackController {
    val playbackState: StateFlow<ActivePlaybackState>
    val playbackProgress: StateFlow<PlaybackProgress>

    suspend fun loadQueue(
        items: List<PlaybackQueueItem>,
        startIndex: Int,
        resumePositionMs: Long? = null,
    )

    suspend fun switchQuality(quality: DownloadQuality)
    suspend fun setSpeed(speed: Float)
    fun setTemporarySpeed(speed: Float?)
    suspend fun setAutoPlay(enabled: Boolean)
    suspend fun setAutoPlayNext(enabled: Boolean)
    fun togglePlayPause()
    fun seekTo(positionMs: Long)
    fun seekBy(deltaMs: Long)
    suspend fun playIndex(index: Int)
    suspend fun playNext()
    suspend fun retryCurrent()
    fun pauseAndPersist()
    fun clearResumedNotice()
    fun restartFromBeginning()
    fun clearTransientMessage()
}

private fun PlaybackCoordinator.asWatchPlaybackController(): WatchPlaybackController =
    object : WatchPlaybackController {
        override val playbackState: StateFlow<ActivePlaybackState>
            get() = this@asWatchPlaybackController.playbackState

        override val playbackProgress: StateFlow<PlaybackProgress>
            get() = this@asWatchPlaybackController.playbackProgress

        override suspend fun loadQueue(
            items: List<PlaybackQueueItem>,
            startIndex: Int,
            resumePositionMs: Long?,
        ) = this@asWatchPlaybackController.loadQueue(items, startIndex, resumePositionMs)

        override suspend fun switchQuality(quality: DownloadQuality) =
            this@asWatchPlaybackController.switchQuality(quality)

        override suspend fun setSpeed(speed: Float) =
            this@asWatchPlaybackController.setSpeed(speed)

        override fun setTemporarySpeed(speed: Float?) =
            this@asWatchPlaybackController.setTemporarySpeed(speed)

        override suspend fun setAutoPlay(enabled: Boolean) =
            this@asWatchPlaybackController.setAutoPlay(enabled)

        override suspend fun setAutoPlayNext(enabled: Boolean) =
            this@asWatchPlaybackController.setAutoPlayNext(enabled)

        override fun togglePlayPause() = this@asWatchPlaybackController.togglePlayPause()

        override fun seekTo(positionMs: Long) = this@asWatchPlaybackController.seekTo(positionMs)

        override fun seekBy(deltaMs: Long) = this@asWatchPlaybackController.seekBy(deltaMs)

        override suspend fun playIndex(index: Int) = this@asWatchPlaybackController.playIndex(index)

        override suspend fun playNext() = this@asWatchPlaybackController.playNext()

        override suspend fun retryCurrent() = this@asWatchPlaybackController.retryCurrent()

        override fun pauseAndPersist() = this@asWatchPlaybackController.pauseAndPersist(persistDelayMs = 300L)

        override fun clearResumedNotice() = this@asWatchPlaybackController.clearResumedNotice()

        override fun restartFromBeginning() = this@asWatchPlaybackController.restartFromBeginning()

        override fun clearTransientMessage() =
            this@asWatchPlaybackController.clearTransientMessage()
    }

/**
 * Immutable UI snapshot consumed by [WatchScreen] and its supporting sheets and drawers.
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
    val downloadTasksByContentId: Map<String, DownloadTask> = emptyMap(),
    val savedContentIds: Set<String> = emptySet(),
    val isBatchMode: Boolean = false,
    val selectedContentIds: Set<String> = emptySet(),
    val isCalendarOpen: Boolean = false,
    val isSettingsSheetOpen: Boolean = false,
    val isEpisodesDrawerOpen: Boolean = false,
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
        get() {
            val contentId = activeOnlineContent?.id ?: return false
            return contentId in savedContentIds
        }

    /** Download task matching the active episode (or first playable clip before load completes). */
    val currentDownloadTask: DownloadTask?
        get() = if (isOfflineMode) {
            activeOfflineTask
        } else {
            activeOnlineContent?.id?.let { downloadTasksByContentId[it] }
        }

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
    val isCalendarOpen: Boolean = false,
    val isSettingsSheetOpen: Boolean = false,
    val isEpisodesDrawerOpen: Boolean = false,
)

/**
 * State holder driving both online programme playback (with 10-year calendar navigation,
 * multi-edition switching, non-blocking local-first resume, and batch downloads) and dedicated
 * offline playback backed strictly by [DownloadRepository].
 */
@HiltViewModel
class WatchViewModel internal constructor(
    private val programmeRepository: ProgrammeRepository,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val savedVideoRepository: SavedVideoRepository,
    private val preferencesRepository: PreferencesRepository,
    private val downloadRepository: DownloadRepository,
    private val mediaSourceResolver: MediaSourceResolver,
    private val downloadManager: SctvDownloadManager,
    private val playbackController: WatchPlaybackController,
    /** Live in-process Media3 player exposed to `SctvVideoPlayer`. */
    val playerFlow: StateFlow<Player?> = MutableStateFlow(null),
    private val computationDispatcher: CoroutineDispatcher = Dispatchers.Default,
) : ViewModel() {

    @Inject
    constructor(
        programmeRepository: ProgrammeRepository,
        watchHistoryRepository: WatchHistoryRepository,
        savedVideoRepository: SavedVideoRepository,
        preferencesRepository: PreferencesRepository,
        downloadRepository: DownloadRepository,
        mediaSourceResolver: MediaSourceResolver,
        downloadManager: SctvDownloadManager,
        playbackCoordinator: PlaybackCoordinator,
    ) : this(
        programmeRepository = programmeRepository,
        watchHistoryRepository = watchHistoryRepository,
        savedVideoRepository = savedVideoRepository,
        preferencesRepository = preferencesRepository,
        downloadRepository = downloadRepository,
        mediaSourceResolver = mediaSourceResolver,
        downloadManager = downloadManager,
        playbackController = playbackCoordinator.asWatchPlaybackController(),
        playerFlow = playbackCoordinator.playerFlow,
        computationDispatcher = Dispatchers.Default,
    )

    private val localState = MutableStateFlow(LocalWatchState())
    private val _snackbarMessages = Channel<String>(Channel.BUFFERED)
    private val availabilityCache = mutableMapOf<String, Boolean>()
    private val availabilityMapFlow = MutableStateFlow<Map<String, Boolean>>(emptyMap())
    private val availabilityRecheckNonce = MutableStateFlow(0L)
    private var lastHandledRecheckNonce = 0L

    /** One-shot buffered notifications for date snaps, bookmarks, downloads, and offline notices. */
    val snackbarMessages: Flow<String> = _snackbarMessages.receiveAsFlow()

    /**
     * High-frequency playback timeline stream forwarded straight to `SctvVideoPlayer` so 500ms
     * position ticks bypass [uiState] and only update visible seekbar/clock composables.
     */
    val playbackProgress: StateFlow<PlaybackProgress> = playbackController.playbackProgress

    private val downloadTasksFlow: StateFlow<List<DownloadTask>> = downloadRepository
        .observeAllTasks()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = emptyList(),
        )

    private val savedContentIdsFlow: StateFlow<Set<String>> = savedVideoRepository
        .observeSavedVideos()
        .map { entries -> entries.mapTo(HashSet(entries.size)) { it.contentId } }
        .distinctUntilChanged()
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = emptySet(),
        )

    // Derive completed tasks directly from downloadTasksFlow instead of subscribing to a second
    // Room observeCompletedTasks() query that re-runs on every download progress tick.
    private val verifiedDownloadsFlow: StateFlow<Pair<Map<String, DownloadTask>, List<DownloadTask>>> =
        combine(
            downloadTasksFlow,
            availabilityMapFlow,
        ) { allTasks, availabilityMap ->
            val tasksById = HashMap<String, DownloadTask>(allTasks.size)
            val availableCompleted = ArrayList<DownloadTask>()
            for (task in allTasks) {
                if (!isCompletedTaskAvailable(task, availabilityMap)) {
                    continue
                }
                tasksById[task.contentId] = task
                if (task.status == DownloadStatus.COMPLETED) {
                    availableCompleted += task
                }
            }
            availableCompleted.sortWith(compareByDescending<DownloadTask> { it.updatedAtEpochMs })
            tasksById to availableCompleted
        }.stateIn(
            scope = viewModelScope,
            started = SharingStarted.Eagerly,
            initialValue = emptyMap<String, DownloadTask>() to emptyList(),
        )

    // Strip high-frequency position/buffer fields defensively so WatchUiState never wakes up on
    // 500ms ticks even if a test fake updates those fields on playbackState.
    private val playbackMetaFlow: Flow<ActivePlaybackState> = playbackController.playbackState
        .map { state ->
            state.copy(
                positionMs = 0L,
                bufferedPositionMs = 0L,
            )
        }
        .distinctUntilChanged()

    // Narrow download updates to the content IDs relevant to the active Watch route so background
    // progress ticks for unrelated downloads do not trigger WatchUiState recompositions.
    private val scopedDownloadsFlow: Flow<Pair<Map<String, DownloadTask>, List<DownloadTask>>> =
        combine(
            localState
                .map { local ->
                    val relevantOnlineIds = if (local.isOfflineMode) {
                        emptySet()
                    } else {
                        buildSet(local.contents.size + 1) {
                            local.args?.videoId?.let(::add)
                            for (content in local.contents) {
                                add(content.id)
                            }
                        }
                    }
                    local.isOfflineMode to relevantOnlineIds
                }
                .distinctUntilChanged(),
            playbackMetaFlow
                .map { it.currentItem?.content?.id }
                .distinctUntilChanged(),
            verifiedDownloadsFlow,
        ) { (isOfflineMode, relevantOnlineIds), activeContentId, (tasksById, verifiedCompleted) ->
            if (isOfflineMode) {
                emptyMap<String, DownloadTask>() to verifiedCompleted
            } else {
                val relevantTasks = LinkedHashMap<String, DownloadTask>()
                for (contentId in relevantOnlineIds) {
                    tasksById[contentId]?.let { relevantTasks[contentId] = it }
                }
                if (activeContentId != null) {
                    tasksById[activeContentId]?.let { relevantTasks[activeContentId] = it }
                }
                relevantTasks to emptyList()
            }
        }.distinctUntilChanged()

    private var boundArgs: WatchRouteArgs? = null
    private var loadJob: Job? = null
    private var contentsJob: Job? = null
    private var programmeMetaJob: Job? = null

    init {
        observeCompletedAvailability()
    }

    /** Combined reactive UI snapshot consumed by [WatchScreen]. */
    val uiState: StateFlow<WatchUiState> = combine(
        localState,
        playbackMetaFlow,
        scopedDownloadsFlow,
        savedContentIdsFlow,
    ) { local, playback, (tasksById, verifiedCompleted), savedIds ->
        val completedTasks = if (local.isOfflineMode) verifiedCompleted else emptyList()

        val activeOfflineTask = if (local.isOfflineMode) {
            val playingId = playback.currentItem?.takeIf { it.isOfflineOnly }?.content?.id
            val targetId = local.args?.offlineContentId
            completedTasks.firstOrNull { it.contentId == playingId }
                ?: completedTasks.firstOrNull { it.contentId == targetId }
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
            offlineTasks = completedTasks,
            activeOfflineTask = activeOfflineTask,
            downloadTasksByContentId = tasksById,
            savedContentIds = savedIds,
            isBatchMode = local.isBatchMode,
            selectedContentIds = local.selectedContentIds,
            isCalendarOpen = local.isCalendarOpen,
            isSettingsSheetOpen = local.isSettingsSheetOpen,
            isEpisodesDrawerOpen = local.isEpisodesDrawerOpen,
            playbackState = playback,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = WatchUiState(),
    )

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

    /**
     * Retries loading online broadcast dates and episodes, bypassing in-memory TTL caches.
     */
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

    /**
     * Retries loading episodes for the currently active broadcast edition.
     */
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
        val targetId = uiState.value.previousDateId ?: return
        selectDate(targetId)
    }

    /** Steps to the chronologically next (newer) broadcast day. */
    fun stepToNextDate() {
        val targetId = uiState.value.nextDateId ?: return
        selectDate(targetId)
    }

    /** Switches to a specific broadcast edition [dateId] on the active calendar day or archive. */
    fun selectEdition(dateId: String) {
        selectDate(dateId)
        localState.update { it.copy(isCalendarOpen = false) }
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

        // Switching editions/dates always clears batch selection cleanly to prevent cross-edition queues.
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

    /** Selects a calendar day from [HistoricalCalendarSheet] (used for single-edition dates). */
    fun selectCalendarDate(isoDate: String) {
        val editions = localState.value.dateIndex?.editionsFor(isoDate).orEmpty()
        val firstEdition = editions.firstOrNull() ?: return
        selectEdition(firstEdition.id)
    }

    /** Opens the 10-year historical broadcast calendar sheet. */
    fun openCalendar() {
        if (localState.value.isOfflineMode) return
        localState.update { it.copy(isCalendarOpen = true) }
    }

    /** Dismisses the historical broadcast calendar sheet. */
    fun closeCalendar() {
        localState.update { it.copy(isCalendarOpen = false) }
    }

    /** Opens the portrait playback settings bottom sheet. */
    fun openSettingsSheet() {
        localState.update { it.copy(isSettingsSheetOpen = true) }
    }

    /** Dismisses the portrait playback settings bottom sheet. */
    fun closeSettingsSheet() {
        localState.update { it.copy(isSettingsSheetOpen = false) }
    }

    /** Opens the landscape fullscreen episodes drawer. */
    fun openEpisodesDrawer() {
        localState.update { it.copy(isEpisodesDrawerOpen = true) }
    }

    /** Closes the landscape fullscreen episodes drawer. */
    fun closeEpisodesDrawer() {
        localState.update { it.copy(isEpisodesDrawerOpen = false) }
    }

    /**
     * Plays an episode row from the current online edition. When the episode is not currently in
     * the coordinator's active queue (for example, after local-first single-clip resume), loads
     * the full edition queue starting at that clip.
     */
    fun selectEpisode(content: ProgrammeContent) {
        val current = uiState.value
        if (current.isOfflineMode) {
            return
        }

        val isDownloaded = current.downloadTasksByContentId[content.id]?.status == DownloadStatus.COMPLETED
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
     * Re-probes completed download URIs (for example, when returning from Gallery or Files where
     * an exported MP4 may have been deleted or restored) so Watch badges, actions, sharing, and
     * offline queues reflect actual on-device file availability.
     */
    fun refreshDownloadAvailability() {
        val hasCompleted = downloadTasksFlow.value.any { it.status == DownloadStatus.COMPLETED }
        if (!hasCompleted && availabilityCache.isEmpty()) {
            return
        }
        availabilityRecheckNonce.value += 1L
    }

    /**
     * Returns a verified readable local `MediaStore` URI for the active episode if available, or
     * `null` so sharing transparently falls back to text when the local video was removed.
     */
    suspend fun resolveShareableLocalUri(): String? {
        val uri = uiState.value.currentDownloadTask
            ?.takeIf { it.status == DownloadStatus.COMPLETED }
            ?.mediaStoreUri
            ?.takeIf(String::isNotBlank)
            ?: return null

        val readable = downloadRepository.isLocalFileReadable(uri)
        if (!readable) {
            markUriUnavailable(uri)
            return null
        }
        return uri
    }

    /**
     * Switches offline playback to [contentId], matching the live player queue by content ID and
     * rebuilding from the latest verified completed downloads if the queue drifted while Watch was open.
     */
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
                if (targetUri != null) {
                    markUriUnavailable(targetUri)
                }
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

            val readableTasks = filterReadableCompletedTasks(candidateTasks)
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

    /**
     * Enters batch download selection mode. When [initialContentId] refers to a playable episode
     * in the active edition, it is pre-selected immediately.
     */
    fun enterBatchMode(initialContentId: String? = null) {
        val current = localState.value
        if (current.isOfflineMode) {
            return
        }

        val initialSelection = if (initialContentId != null) {
            val target = current.contents.firstOrNull { it.id == initialContentId }
            if (target?.playable == true) setOf(target.id) else emptySet()
        } else {
            emptySet()
        }

        localState.update {
            it.copy(
                isBatchMode = true,
                selectedContentIds = initialSelection,
            )
        }
    }

    /** Toggles selection for a single episode, strictly ignoring `playable == false` items. */
    fun toggleBatchSelection(contentId: String) {
        val current = localState.value
        val item = current.contents.firstOrNull { it.id == contentId } ?: return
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

    /** Selects every playable episode in the current edition. */
    fun selectAllPlayable() {
        localState.update { state ->
            val playableIds = state.contents
                .filter { it.playable }
                .map { it.id }
                .toSet()
            state.copy(selectedContentIds = playableIds)
        }
    }

    /**
     * Toggles batch selection between selecting all playable episodes and clearing all selections
     * while remaining in batch selection mode.
     */
    fun toggleSelectAllPlayable() {
        localState.update { state ->
            val playableIds = state.contents
                .filter { it.playable }
                .map { it.id }
                .toSet()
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

    /** Enqueues the currently active online episode, or displays calm status feedback if already tracked. */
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

        val existingTask = snapshot.downloadTasksByContentId[activeContent.id]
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
        val programmeName = scopedItem?.programmeName
            ?.takeIf { it.isNotBlank() }
            ?: snapshot.programmeName.ifBlank { snapshot.programmeId }
        val broadcastDate = scopedItem?.broadcastDate
            ?: snapshot.activeCalendarDate

        viewModelScope.launch {
            if (existingTask?.status == DownloadStatus.COMPLETED) {
                val uri = existingTask.mediaStoreUri?.takeIf(String::isNotBlank)
                if (uri != null && downloadRepository.isLocalFileReadable(uri)) {
                    _snackbarMessages.send("该视频已下载，可在「下载」中查看")
                    return@launch
                }
                if (uri != null) {
                    markUriUnavailable(uri)
                }
            }

            val queued = downloadManager.enqueueSingle(
                programmeId = snapshot.programmeId,
                programmeName = programmeName,
                dateId = dateId,
                broadcastDate = broadcastDate,
                content = activeContent,
            )
            _snackbarMessages.send(
                if (queued) "已加入下载队列" else "当前视频暂不可下载",
            )
        }
    }

    /** Switches active playback stream quality while preserving position. */
    fun selectQuality(quality: DownloadQuality) {
        viewModelScope.launch {
            playbackController.switchQuality(quality)
        }
    }

    /** Updates active playback speed and persists it as the default preference. */
    fun selectSpeed(speed: Float) {
        viewModelScope.launch {
            playbackController.setSpeed(speed)
        }
    }

    /** Temporarily overrides speed during press-and-hold without mutating saved preferences. */
    fun setTemporarySpeed(speed: Float?) {
        playbackController.setTemporarySpeed(speed)
    }

    /** Updates auto-play-on-open preference and applies it to the active session. */
    fun setAutoPlay(enabled: Boolean) {
        viewModelScope.launch {
            playbackController.setAutoPlay(enabled)
        }
    }

    /** Updates auto-play-next preference and applies it to the active session. */
    fun setAutoPlayNext(enabled: Boolean) {
        viewModelScope.launch {
            playbackController.setAutoPlayNext(enabled)
        }
    }

    /** Toggles between play and pause. */
    fun togglePlayPause() {
        playbackController.togglePlayPause()
    }

    /** Seeks to an absolute timestamp in milliseconds. */
    fun seekTo(positionMs: Long) {
        playbackController.seekTo(positionMs)
    }

    /** Seeks relative to the active playback timestamp. */
    fun seekBy(deltaMs: Long) {
        playbackController.seekBy(deltaMs)
    }

    /** Advances to the next playable item in the queue. */
    fun playNext() {
        viewModelScope.launch {
            playbackController.playNext()
        }
    }

    /** Retries playback of the active stream after a playback error. */
    fun retryCurrent() {
        viewModelScope.launch {
            playbackController.retryCurrent()
        }
    }

    /** Dismisses the transient auto-resume snackbar trigger. */
    fun clearResumedNotice() {
        playbackController.clearResumedNotice()
    }

    /** Restarts the active episode from `00:00`. */
    fun restartFromBeginning() {
        playbackController.restartFromBeginning()
    }

    /** Dismisses any transient playback coordinator snackbar message. */
    fun clearTransientMessage() {
        playbackController.clearTransientMessage()
    }

    /** Pauses playback and immediately flushes watch history before leaving the Watch screen. */
    fun onNavigateBack() {
        playbackController.pauseAndPersist()
    }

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

            val readableTasks = filterReadableCompletedTasks(candidateTasks)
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
            val startIndex = queue
                .indexOfFirst { it.content.id == offlineContentId }
                .coerceAtLeast(0)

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

    private fun loadOnlineMode(
        args: WatchRouteArgs,
        forceRefresh: Boolean,
    ) {
        loadJob = viewModelScope.launch {
            var localPlaybackStarted = false

            // Start verified local playback immediately when resuming a downloaded clip so offline
            // or slow metadata calls never block viewing; skip reloading when retryOnlineLoad runs
            // while that same local item is already playing.
            if (args.videoId != null) {
                val activeItem = playbackController.playbackState.value.currentItem
                val alreadyPlayingSameItem = activeItem?.content?.id == args.videoId &&
                    activeItem.programmeId == args.programmeId &&
                    !activeItem.isOfflineOnly
                val localTask = downloadRepository.getTask(args.videoId)
                val resolvedLocal = if (localTask != null) {
                    mediaSourceResolver.resolveOfflineOnly(args.videoId)
                } else {
                    null
                }
                if (localTask != null && resolvedLocal != null) {
                    localPlaybackStarted = true
                    localState.update {
                        it.copy(
                            programmeName = it.programmeName.ifBlank { localTask.programmeName },
                            programmeCoverUrl = it.programmeCoverUrl ?: localTask.coverUrl,
                            activeDateId = args.dateId ?: localTask.dateId,
                            activeCalendarDate = localTask.broadcastDate,
                        )
                    }
                    if (!alreadyPlayingSameItem) {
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
                }
            }

            // Load programme display metadata in parallel without blocking dates or local playback.
            programmeMetaJob = viewModelScope.launch {
                val programme = try {
                    programmeRepository.getProgrammes(forceRefresh = false)
                        .firstOrNull { it.id == args.programmeId }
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

            val rawDates = try {
                programmeRepository.getDates(
                    programmeId = args.programmeId,
                    forceRefresh = forceRefresh,
                )
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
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
                return@launch
            }

            // Build the 10-year (3,400+ row) broadcast date index off the main thread so cache
            // hits never stall the Watch screen's entry transition animation.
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

            // Track initial contents fetch in contentsJob so edition switches cancel it cleanly.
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
        localState.update {
            it.copy(
                isContentsLoading = true,
                contentsError = null,
            )
        }

        val items = try {
            programmeRepository.getContents(
                programmeId = programmeId,
                dateId = dateId,
                forceRefresh = forceRefresh,
            )
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Throwable) {
            // Discard stale failures if the user already switched editions or modes.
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
                    state.copy(
                        isContentsLoading = false,
                        contentsError = message,
                    )
                }
            }
            return
        }

        // Discard stale responses if the user already switched editions or modes while loading.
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

        // Preserve smooth local-first resume without reusing a lingering offline-only queue item.
        val activeItem = playbackController.playbackState.value.currentItem
        if (
            keepExistingPlaybackIfSameVideo &&
            preferredVideoId != null &&
            activeItem != null &&
            !activeItem.isOfflineOnly &&
            activeItem.programmeId == programmeId &&
            activeItem.content.id == preferredVideoId
        ) {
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
        val verifiedTasksById = verifiedDownloadsFlow.value.first
        val completedIds = verifiedTasksById.values
            .filter { it.status == DownloadStatus.COMPLETED }
            .map { it.contentId }
            .toSet()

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

    private fun observeCompletedAvailability() {
        viewModelScope.launch {
            val completedUrisFlow = downloadTasksFlow
                .map { tasks ->
                    tasks
                        .asSequence()
                        .filter { it.status == DownloadStatus.COMPLETED }
                        .mapNotNull { it.mediaStoreUri?.takeIf(String::isNotBlank) }
                        .toSet()
                }
                .distinctUntilChanged()

            combine(completedUrisFlow, availabilityRecheckNonce) { uris, nonce ->
                uris to nonce
            }.collectLatest { (uris, nonce) ->
                val forceRecheck = nonce != lastHandledRecheckNonce
                lastHandledRecheckNonce = nonce

                if (forceRecheck) {
                    availabilityCache.clear()
                } else {
                    availabilityCache.keys.retainAll(uris)
                }

                val pendingUris = if (forceRecheck) {
                    uris
                } else {
                    uris.filterNot(availabilityCache::containsKey)
                }

                if (pendingUris.isEmpty()) {
                    availabilityMapFlow.value = availabilityCache.toMap()
                    return@collectLatest
                }

                for (uri in pendingUris) {
                    availabilityCache[uri] = downloadRepository.isLocalFileReadable(uri)
                }
                availabilityMapFlow.value = availabilityCache.toMap()
            }
        }
    }

    private suspend fun filterReadableCompletedTasks(
        tasks: List<DownloadTask>,
    ): List<DownloadTask> {
        var cacheChanged = false
        val readable = mutableListOf<DownloadTask>()
        for (task in tasks) {
            val uri = task.mediaStoreUri?.takeIf(String::isNotBlank)
            val isReadable = uri != null && downloadRepository.isLocalFileReadable(uri)
            if (uri != null && availabilityCache[uri] != isReadable) {
                availabilityCache[uri] = isReadable
                cacheChanged = true
            }
            if (isReadable) {
                readable += task
            }
        }
        if (cacheChanged) {
            availabilityMapFlow.value = availabilityCache.toMap()
        }
        return readable
    }

    private fun markUriUnavailable(uri: String) {
        if (availabilityCache[uri] != false) {
            availabilityCache[uri] = false
            availabilityMapFlow.value = availabilityCache.toMap()
        }
    }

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
}
