package com.sctv.dl.feature.watch

import android.graphics.Rect
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfoV2
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.core.layout.WindowSizeClass
import com.sctv.dl.core.media.player.PlaybackEvent
import com.sctv.dl.core.media.player.ui.SctvVideoPlayer
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.ui.component.SectionHeader
import com.sctv.dl.core.ui.component.ShimmerBox
import com.sctv.dl.core.ui.component.StateMessageView
import com.sctv.dl.core.ui.motion.SctvMotion
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatDurationMs
import com.sctv.dl.core.ui.util.shareVideo
import com.sctv.dl.feature.watch.components.BatchSelectionBar
import com.sctv.dl.feature.watch.components.DateNavigatorBar
import com.sctv.dl.feature.watch.components.EpisodeListRow
import com.sctv.dl.feature.watch.components.EpisodesSectionHeader
import com.sctv.dl.feature.watch.components.HistoricalCalendarSheet
import com.sctv.dl.feature.watch.components.LandscapeEpisodesDrawer
import com.sctv.dl.feature.watch.components.OfflineClipMetadataSection
import com.sctv.dl.feature.watch.components.OfflineNoticeBanner
import com.sctv.dl.feature.watch.components.OfflineQueueRow
import com.sctv.dl.feature.watch.components.OnlineEpisodeHeaderAndActions
import com.sctv.dl.feature.watch.components.PlaybackSettingsSheet
import com.sctv.dl.system.PipState
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

private const val PIP_BOUNDS_DEBOUNCE_MS = 250L

/**
 * Adaptive native Watch screen supporting portrait single-column, expanded 2-pane tablet/foldable
 * layout (`currentWindowAdaptiveInfoV2()`), immersive landscape fullscreen with side episodes
 * drawer, auto-PiP bounds reporting, swipeable 10-year historical calendar, and offline playback.
 */
@Composable
fun WatchScreen(
    args: WatchRouteArgs,
    isInPipMode: Boolean,
    onBack: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    onRequestFullscreen: (Boolean) -> Unit,
    onSetImmersiveBars: (Boolean) -> Unit = {},
    onUpdatePipState: (PipState) -> Unit,
    onEnterPip: () -> Unit = {},
    onEnsureNotificationPermission: () -> Unit = {},
    modifier: Modifier = Modifier,
    viewModel: WatchViewModel = hiltViewModel()
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val downloadTasksByContentId by viewModel.downloadTasksByContentId.collectAsStateWithLifecycle()
    val player by viewModel.playback.playerFlow.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }

    // Pure UI presentation toggles stay scoped locally to WatchScreen instead of WatchViewModel.
    var isFullscreen by rememberSaveable { mutableStateOf(false) }
    var isCalendarOpen by rememberSaveable { mutableStateOf(false) }
    var isSettingsSheetOpen by rememberSaveable { mutableStateOf(false) }
    var isEpisodesDrawerOpen by rememberSaveable { mutableStateOf(false) }
    val videoSourceRectFlow = remember { MutableStateFlow<Rect?>(null) }

    val latestOnUpdatePipState by rememberUpdatedState(onUpdatePipState)
    val latestOnRequestFullscreen by rememberUpdatedState(onRequestFullscreen)
    val latestOnSetImmersiveBars by rememberUpdatedState(onSetImmersiveBars)
    val latestIsFullscreen by rememberUpdatedState(isFullscreen)

    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        viewModel.refreshDownloadAvailability()
    }

    LaunchedEffect(viewModel) {
        viewModel.snackbarMessages.collect { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    LaunchedEffect(args) {
        viewModel.bindArgs(args)
    }

    LaunchedEffect(viewModel) {
        viewModel.playback.playbackEvents.collect { event ->
            when (event) {
                is PlaybackEvent.ResumedFrom -> {
                    val result = snackbarHostState.showSnackbar(
                        message = "已从 ${formatDurationMs(event.positionMs)} 恢复播放",
                        actionLabel = "从头播放",
                        duration = SnackbarDuration.Long
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        viewModel.playback.restartFromBeginning()
                    }
                }

                is PlaybackEvent.TransientMessage -> {
                    snackbarHostState.showSnackbar(event.message)
                }
            }
        }
    }

    LaunchedEffect(isFullscreen, isInPipMode) {
        if ((!isFullscreen || isInPipMode) && isEpisodesDrawerOpen) {
            isEpisodesDrawerOpen = false
        }
    }

    val shouldHideSystemBars = isFullscreen || isInPipMode
    DisposableEffect(shouldHideSystemBars) {
        latestOnSetImmersiveBars(shouldHideSystemBars)
        onDispose {
            latestOnSetImmersiveBars(false)
        }
    }

    val isAutoPipEnabled = uiState.playbackState.isPlaying && uiState.playbackState.currentItem != null
    val latestIsAutoPipEnabled by rememberUpdatedState(isAutoPipEnabled)
    LaunchedEffect(isAutoPipEnabled) {
        latestOnUpdatePipState(
            PipState(
                isAutoPipEnabled = isAutoPipEnabled,
                videoSourceRect = videoSourceRectFlow.value
            )
        )
    }
    LaunchedEffect(videoSourceRectFlow) {
        videoSourceRectFlow.collectLatest { rect ->
            if (rect == null) return@collectLatest
            delay(PIP_BOUNDS_DEBOUNCE_MS)
            latestOnUpdatePipState(
                PipState(
                    isAutoPipEnabled = latestIsAutoPipEnabled,
                    videoSourceRect = rect
                )
            )
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            latestOnUpdatePipState(PipState(isAutoPipEnabled = false, videoSourceRect = null))
            if (latestIsFullscreen) {
                latestOnRequestFullscreen(false)
            }
        }
    }

    val exitWatch: () -> Unit = {
        if (isFullscreen) {
            isFullscreen = false
            onRequestFullscreen(false)
        }
        onBack()
    }

    val toggleFullscreen: () -> Unit = {
        val next = !isFullscreen
        isFullscreen = next
        onRequestFullscreen(next)
    }

    BackHandler(
        enabled = !isInPipMode && (isFullscreen || isEpisodesDrawerOpen || uiState.isBatchMode)
    ) {
        when {
            isFullscreen -> {
                isFullscreen = false
                onRequestFullscreen(false)
            }

            isEpisodesDrawerOpen -> isEpisodesDrawerOpen = false

            uiState.isBatchMode -> viewModel.exitBatchMode()
        }
    }

    val currentDownloadTask = if (uiState.isOfflineMode) {
        uiState.activeOfflineTask
    } else {
        uiState.activeOnlineContent?.id?.let { downloadTasksByContentId[it] }
    }

    val shareCurrent: () -> Unit = {
        coroutineScope.launch {
            val title = uiState.activeTitle.ifBlank { uiState.programmeName }
            val localUri = viewModel.resolveShareableLocalUri()
            val fallbackText = buildString {
                if (uiState.programmeName.isNotBlank()) {
                    append(uiState.programmeName)
                    append(" · ")
                }
                append(title)
                if (!uiState.activeCalendarDate.isNullOrBlank()) {
                    append("（")
                    append(uiState.activeCalendarDate)
                    append("）")
                }
            }
            val launched = shareVideo(
                context = context,
                title = title,
                localMediaStoreUri = localUri,
                remoteFallbackText = fallbackText
            )
            if (!launched) {
                snackbarHostState.showSnackbar("无法分享该视频")
            }
        }
    }

    val triggerDownloadCurrent: () -> Unit = {
        val status = currentDownloadTask?.status
        if (status == null || status == DownloadStatus.FAILED || status == DownloadStatus.CANCELED) {
            onEnsureNotificationPermission()
        }
        viewModel.downloadCurrent()
    }

    val triggerEnterPip: () -> Unit = {
        latestOnUpdatePipState(
            PipState(
                isAutoPipEnabled = uiState.playbackState.currentItem != null,
                videoSourceRect = videoSourceRectFlow.value
            )
        )
        onEnterPip()
    }

    val playerBoundsModifier = Modifier.onGloballyPositioned { coordinates ->
        val bounds = coordinates.boundsInWindow()
        val rect = Rect(
            bounds.left.toInt(),
            bounds.top.toInt(),
            bounds.right.toInt(),
            bounds.bottom.toInt()
        )
        if (!rect.isEmpty && rect != videoSourceRectFlow.value) {
            videoSourceRectFlow.value = rect
        }
    }

    val renderPlayer: @Composable (Modifier) -> Unit = { playerModifier ->
        SctvVideoPlayer(
            player = player,
            state = uiState.playbackState,
            progressFlow = viewModel.playback.playbackProgress,
            isLandscapeFullscreen = isFullscreen,
            isInPipMode = isInPipMode,
            onBack = exitWatch,
            onToggleFullscreen = toggleFullscreen,
            onEnterPip = triggerEnterPip,
            onOpenPortraitMenu = { isSettingsSheetOpen = true },
            onOpenEpisodesDrawer = { isEpisodesDrawerOpen = true },
            onDownloadCurrent = triggerDownloadCurrent,
            onSelectQuality = { quality -> viewModel.launchPlayback { switchQuality(quality) } },
            onSelectSpeed = { speed -> viewModel.launchPlayback { setSpeed(speed) } },
            onToggleAutoPlayNext = {
                val next = !uiState.playbackState.autoPlayNext
                viewModel.launchPlayback { setAutoPlayNext(next) }
            },
            onNext = { viewModel.launchPlayback { playNext() } },
            onRetry = { viewModel.launchPlayback { retryCurrent() } },
            onTogglePlayPause = viewModel.playback::togglePlayPause,
            onSeekTo = viewModel.playback::seekTo,
            onSeekBy = viewModel.playback::seekBy,
            onTempSpeedChange = viewModel.playback::setTemporarySpeed,
            modifier = playerModifier.then(playerBoundsModifier)
        )
    }

    if (isInPipMode) {
        renderPlayer(Modifier.fillMaxSize())
        return
    }

    if (isFullscreen) {
        Box(
            modifier = modifier
                .fillMaxSize()
                .background(SctvTheme.extraColors.cinemaStage)
        ) {
            renderPlayer(Modifier.fillMaxSize())
            LandscapeEpisodesDrawer(
                visible = isEpisodesDrawerOpen,
                isOfflineMode = uiState.isOfflineMode,
                activeContentId = uiState.scopedCurrentItem?.content?.id,
                contents = uiState.contents,
                offlineTasks = uiState.offlineTasks,
                downloadTasksByContentId = downloadTasksByContentId,
                onSelectOnlineEpisode = viewModel::selectEpisode,
                onSelectOfflineContent = viewModel::playOfflineContent,
                onDismiss = { isEpisodesDrawerOpen = false }
            )
        }
        return
    }

    val isExpanded = currentWindowAdaptiveInfoV2()
        .windowSizeClass
        .isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND)

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        modifier = modifier.fillMaxSize()
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(bottom = innerPadding.calculateBottomPadding())
        ) {
            WatchAdaptiveBody(
                isExpanded = isExpanded,
                uiState = uiState,
                currentDownloadTask = currentDownloadTask,
                downloadTasksByContentId = downloadTasksByContentId,
                renderPlayer = renderPlayer,
                onDownloadCurrent = triggerDownloadCurrent,
                onToggleBookmarkCurrent = viewModel::toggleBookmarkCurrent,
                onShareCurrent = shareCurrent,
                onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                onOpenCalendar = { isCalendarOpen = true },
                viewModel = viewModel
            )

            BatchSelectionBar(
                visible = uiState.isBatchMode && !uiState.isOfflineMode,
                selectedCount = uiState.batchSelectedCount,
                onCancel = viewModel::exitBatchMode,
                onConfirmDownload = {
                    onEnsureNotificationPermission()
                    viewModel.downloadSelected()
                },
                modifier = Modifier.align(Alignment.BottomCenter)
            )
        }
    }

    if (isCalendarOpen && !uiState.isOfflineMode) {
        HistoricalCalendarSheet(
            dateIndex = uiState.dateIndex,
            activeDateId = uiState.activeDateId,
            activeCalendarDate = uiState.activeCalendarDate,
            onSelectEdition = { dateId ->
                viewModel.selectDate(dateId)
                isCalendarOpen = false
            },
            onDismiss = { isCalendarOpen = false }
        )
    }

    if (isSettingsSheetOpen) {
        PlaybackSettingsSheet(
            playbackState = uiState.playbackState,
            isOfflineMode = uiState.isOfflineMode,
            onSelectQuality = { quality -> viewModel.launchPlayback { switchQuality(quality) } },
            onSelectSpeed = { speed -> viewModel.launchPlayback { setSpeed(speed) } },
            onToggleAutoPlay = { enabled -> viewModel.launchPlayback { setAutoPlay(enabled) } },
            onToggleAutoPlayNext = { enabled -> viewModel.launchPlayback { setAutoPlayNext(enabled) } },
            onDismiss = { isSettingsSheetOpen = false }
        )
    }
}

/**
 * Renders either the 2-pane expanded tablet layout or compact single-column layout while sharing
 * the exact same list item builders (`watchSecondaryListItems` and metadata sections).
 */
@Composable
private fun WatchAdaptiveBody(
    isExpanded: Boolean,
    uiState: WatchUiState,
    currentDownloadTask: DownloadTask?,
    downloadTasksByContentId: Map<String, DownloadTask>,
    renderPlayer: @Composable (Modifier) -> Unit,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    onOpenCalendar: () -> Unit,
    viewModel: WatchViewModel
) {
    if (isExpanded) {
        Row(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(horizontal = 20.dp, vertical = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            LazyColumn(
                modifier = Modifier
                    .weight(1.35f)
                    .fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                contentPadding = PaddingValues(bottom = 24.dp)
            ) {
                item(key = "expanded_player", contentType = "expanded_player") {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .aspectRatio(16f / 9f)
                            .clip(RoundedCornerShape(16.dp))
                            .background(SctvTheme.extraColors.cinemaStage)
                    ) {
                        renderPlayer(Modifier.fillMaxSize())
                    }
                }

                watchMetadataItems(
                    uiState = uiState,
                    currentDownloadTask = currentDownloadTask,
                    onDownloadCurrent = onDownloadCurrent,
                    onToggleBookmarkCurrent = onToggleBookmarkCurrent,
                    onShareCurrent = onShareCurrent,
                    onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    onRetryOnline = viewModel::retryOnlineLoad
                )
            }

            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                contentPadding = PaddingValues(bottom = if (uiState.isBatchMode) 96.dp else 24.dp)
            ) {
                watchSecondaryListItems(
                    uiState = uiState,
                    downloadTasksByContentId = downloadTasksByContentId,
                    onOpenCalendar = onOpenCalendar,
                    viewModel = viewModel
                )
            }
        }
    } else {
        Column(modifier = Modifier.fillMaxSize()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(SctvTheme.extraColors.cinemaStage)
                    .statusBarsPadding()
            ) {
                renderPlayer(
                    Modifier
                        .fillMaxWidth()
                        .aspectRatio(16f / 9f)
                )
            }

            LazyColumn(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                contentPadding = PaddingValues(
                    start = 16.dp,
                    end = 16.dp,
                    top = 14.dp,
                    bottom = if (uiState.isBatchMode) 96.dp else 28.dp
                ),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                watchMetadataItems(
                    uiState = uiState,
                    currentDownloadTask = currentDownloadTask,
                    onDownloadCurrent = onDownloadCurrent,
                    onToggleBookmarkCurrent = onToggleBookmarkCurrent,
                    onShareCurrent = onShareCurrent,
                    onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    onRetryOnline = viewModel::retryOnlineLoad
                )

                item(key = "compact_divider", contentType = "divider") {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                }

                watchSecondaryListItems(
                    uiState = uiState,
                    downloadTasksByContentId = downloadTasksByContentId,
                    onOpenCalendar = onOpenCalendar,
                    viewModel = viewModel
                )
            }
        }
    }
}

private fun LazyListScope.watchMetadataItems(
    uiState: WatchUiState,
    currentDownloadTask: DownloadTask?,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    onRetryOnline: () -> Unit
) {
    if (uiState.isOfflineMode) {
        item(key = "offline_meta", contentType = "offline_meta") {
            OfflineClipMetadataSection(
                task = uiState.activeOfflineTask,
                onShare = onShareCurrent,
                onSwitchToOnlineProgramme = onSwitchToOnlineProgramme
            )
        }
    } else {
        uiState.offlineNotice?.let { notice ->
            item(key = "offline_notice", contentType = "offline_notice") {
                OfflineNoticeBanner(message = notice, onRetry = onRetryOnline)
            }
        }

        item(key = "online_meta", contentType = "online_meta") {
            OnlineEpisodeHeaderAndActions(
                uiState = uiState,
                currentDownloadTask = currentDownloadTask,
                onDownloadCurrent = onDownloadCurrent,
                onToggleBookmarkCurrent = onToggleBookmarkCurrent,
                onShareCurrent = onShareCurrent
            )
        }
    }
}

private fun LazyListScope.watchSecondaryListItems(
    uiState: WatchUiState,
    downloadTasksByContentId: Map<String, DownloadTask>,
    onOpenCalendar: () -> Unit,
    viewModel: WatchViewModel
) {
    if (uiState.isOfflineMode) {
        item(key = "offline_header", contentType = "section_header") {
            SectionHeader(title = "已下载视频", count = uiState.offlineTasks.size)
        }

        if (uiState.offlineTasks.isEmpty()) {
            item(key = "offline_empty", contentType = "state_message") {
                StateMessageView(
                    title = uiState.contentsError ?: "暂无已下载视频",
                    icon = Icons.Rounded.CloudOff,
                    compact = true
                )
            }
        } else {
            itemsIndexed(
                items = uiState.offlineTasks,
                key = { _, task -> task.contentId },
                contentType = { _, _ -> "offline_queue_row" }
            ) { _, task ->
                OfflineQueueRow(
                    task = task,
                    isActive = task.contentId == uiState.scopedCurrentItem?.content?.id,
                    onClick = { viewModel.playOfflineContent(task.contentId) }
                )
            }
        }
    } else {
        item(key = "date_navigator", contentType = "date_navigator") {
            OnlineDateNavigatorBlock(
                uiState = uiState,
                onOpenCalendar = onOpenCalendar,
                viewModel = viewModel
            )
        }

        item(key = "episodes_header", contentType = "episodes_header") {
            EpisodesSectionHeader(
                episodeCount = uiState.contents.size,
                hasPlayableEpisodes = uiState.hasPlayableEpisodes,
                isBatchMode = uiState.isBatchMode,
                isAllPlayableSelected = uiState.isAllPlayableSelected,
                onEnterBatchMode = { viewModel.enterBatchMode() },
                onToggleSelectAllPlayable = viewModel::toggleSelectAllPlayable,
                onExitBatchMode = viewModel::exitBatchMode
            )
        }

        onlineEpisodeListItems(
            uiState = uiState,
            downloadTasksByContentId = downloadTasksByContentId,
            viewModel = viewModel
        )
    }
}

@Composable
private fun OnlineDateNavigatorBlock(uiState: WatchUiState, onOpenCalendar: () -> Unit, viewModel: WatchViewModel) {
    when {
        uiState.isDatesLoading -> ShimmerBox(
            modifier = Modifier
                .fillMaxWidth()
                .height(42.dp),
            cornerRadius = 21.dp
        )

        uiState.datesError != null -> StateMessageView(
            title = uiState.datesError,
            icon = Icons.Rounded.CloudOff,
            actionLabel = "重试",
            onAction = viewModel::retryOnlineLoad,
            compact = true
        )

        else -> DateNavigatorBar(
            activeCalendarDate = uiState.activeCalendarDate,
            activeDateId = uiState.activeDateId,
            editionsForActiveDay = uiState.editionsForActiveDay,
            activeEditionNumber = uiState.activeEditionNumber,
            canGoPrevious = uiState.previousDateId != null,
            canGoNext = uiState.nextDateId != null,
            onPreviousClick = viewModel::stepToPreviousDate,
            onNextClick = viewModel::stepToNextDate,
            onOpenCalendar = onOpenCalendar,
            onSelectEdition = viewModel::selectDate
        )
    }
}

private fun LazyListScope.onlineEpisodeListItems(
    uiState: WatchUiState,
    downloadTasksByContentId: Map<String, DownloadTask>,
    viewModel: WatchViewModel
) {
    when {
        uiState.isContentsLoading -> {
            items(
                count = 4,
                key = { index -> "shimmer_ep_$index" },
                contentType = { "episode_shimmer" }
            ) {
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(78.dp)
                        .animateItem(
                            fadeInSpec = tween(durationMillis = 160, easing = LinearOutSlowInEasing),
                            fadeOutSpec = tween(durationMillis = 120, easing = FastOutLinearInEasing),
                            placementSpec = SctvMotion.spatialSpring()
                        ),
                    cornerRadius = 12.dp
                )
            }
        }

        uiState.contentsError != null -> {
            item(key = "contents_error", contentType = "state_message") {
                StateMessageView(
                    title = uiState.contentsError,
                    icon = Icons.Rounded.CloudOff,
                    actionLabel = "重试",
                    onAction = viewModel::retryContents,
                    compact = true
                )
            }
        }

        uiState.contents.isEmpty() && !uiState.isDatesLoading && uiState.datesError == null &&
            uiState.offlineNotice == null -> {
            item(key = "contents_empty", contentType = "state_message") {
                StateMessageView(title = "该期暂无节目内容", compact = true)
            }
        }

        else -> {
            itemsIndexed(
                items = uiState.contents,
                key = { _, content -> content.id },
                contentType = { _, _ -> "episode_row" }
            ) { _, content ->
                EpisodeListRow(
                    content = content,
                    isActive = content.id == uiState.scopedCurrentItem?.content?.id,
                    isBatchMode = uiState.isBatchMode,
                    isSelected = content.id in uiState.selectedContentIds,
                    downloadTask = downloadTasksByContentId[content.id],
                    onPlay = { viewModel.selectEpisode(content) },
                    onLongPressBatch = { viewModel.enterBatchMode(content.id) },
                    onToggleSelect = { viewModel.toggleBatchSelection(content.id) },
                    modifier = Modifier.animateItem(
                        fadeInSpec = tween(durationMillis = 220, easing = LinearOutSlowInEasing),
                        fadeOutSpec = tween(durationMillis = 140, easing = FastOutLinearInEasing),
                        placementSpec = SctvMotion.spatialSpring()
                    )
                )
            }
        }
    }
}
