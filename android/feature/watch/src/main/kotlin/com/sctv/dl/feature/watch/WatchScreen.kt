package com.sctv.dl.feature.watch

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.graphics.Rect
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.PauseCircleOutline
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.component.ShimmerBox
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.designsystem.util.formatBytes
import com.sctv.dl.core.designsystem.util.formatDurationMs
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.player.ui.SctvVideoPlayer
import com.sctv.dl.feature.watch.components.DateNavigatorBar
import com.sctv.dl.feature.watch.components.EpisodeListRow
import com.sctv.dl.feature.watch.components.EpisodesSectionHeader
import com.sctv.dl.feature.watch.components.HistoricalCalendarSheet
import com.sctv.dl.feature.watch.components.LandscapeEpisodesDrawer
import com.sctv.dl.feature.watch.components.OfflineQueueRow
import com.sctv.dl.feature.watch.components.PlaybackSettingsSheet
import com.sctv.dl.feature.watch.components.downloadProgressPercent

private val EXPANDED_LAYOUT_MIN_WIDTH = 840.dp
private const val ENTRY_TRANSITION_SETTLE_MS = 340L
private const val PIP_BOUNDS_DEBOUNCE_MS = 250L

/**
 * Adaptive native Watch screen supporting portrait single-column, expanded 2-pane tablet/foldable
 * layout, immersive landscape fullscreen with side episodes drawer, auto-PiP bounds reporting,
 * 10-year historical calendar jumps, and dedicated zero-network offline playback.
 */
@Composable
fun WatchScreen(
    args: WatchRouteArgs,
    isInPipMode: Boolean,
    onBack: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    onRequestFullscreen: (Boolean) -> Unit,
    onUpdatePipState: (WatchPipState) -> Unit,
    onEnterPip: () -> Unit = {},
    onEnsureNotificationPermission: () -> Unit = {},
    modifier: Modifier = Modifier,
    viewModel: WatchViewModel = hiltViewModel(),
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val player by viewModel.playerFlow.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    var isFullscreen by rememberSaveable { mutableStateOf(false) }
    var isEntryTransitionSettled by rememberSaveable { mutableStateOf(false) }
    val videoSourceRectFlow = remember { MutableStateFlow<Rect?>(null) }

    val latestOnUpdatePipState by rememberUpdatedState(onUpdatePipState)
    val latestOnRequestFullscreen by rememberUpdatedState(onRequestFullscreen)
    val latestIsFullscreen by rememberUpdatedState(isFullscreen)

    // Defer TextureView inflation until the 220ms entry glide settles so Frame 1 stays jank-free.
    LaunchedEffect(Unit) {
        if (!isEntryTransitionSettled) {
            delay(ENTRY_TRANSITION_SETTLE_MS)
            isEntryTransitionSettled = true
        }
    }

    // Re-check published MediaStore URIs whenever the user returns from Gallery/Files.
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        viewModel.refreshDownloadAvailability()
    }

    // Subscribe before bindArgs so buffered snackbars from synchronous cache hits render immediately.
    LaunchedEffect(viewModel) {
        viewModel.snackbarMessages.collect { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    // Idempotent bind keeps playback uninterrupted across rotation and recomposition.
    LaunchedEffect(args) {
        viewModel.bindArgs(args)
    }

    LaunchedEffect(uiState.playbackState.resumedFromMs) {
        val resumedMs = uiState.playbackState.resumedFromMs ?: return@LaunchedEffect
        val result = snackbarHostState.showSnackbar(
            message = "已从 ${formatDurationMs(resumedMs)} 恢复播放",
            actionLabel = "从头播放",
            duration = SnackbarDuration.Long,
        )
        if (result == SnackbarResult.ActionPerformed) {
            viewModel.restartFromBeginning()
        }
        viewModel.clearResumedNotice()
    }

    LaunchedEffect(uiState.playbackState.transientMessage) {
        val message = uiState.playbackState.transientMessage ?: return@LaunchedEffect
        snackbarHostState.showSnackbar(message)
        viewModel.clearTransientMessage()
    }

    // Close the fullscreen drawer automatically when exiting fullscreen or entering PiP.
    LaunchedEffect(isFullscreen, isInPipMode) {
        if ((!isFullscreen || isInPipMode) && uiState.isEpisodesDrawerOpen) {
            viewModel.closeEpisodesDrawer()
        }
    }

    // Hide system bars immersively only in landscape fullscreen or PiP, avoiding redundant
    // WindowInsetsController dispatches during normal portrait entry transitions.
    val shouldHideSystemBars = isFullscreen || isInPipMode
    DisposableEffect(context, shouldHideSystemBars) {
        if (!shouldHideSystemBars) {
            return@DisposableEffect onDispose {}
        }

        val activity = context.findActivity()
        val controller = activity?.window?.let { window ->
            WindowInsetsControllerCompat(window, window.decorView)
        }
        controller?.systemBarsBehavior =
            WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        controller?.hide(WindowInsetsCompat.Type.systemBars())

        onDispose {
            if (activity?.isChangingConfigurations != true) {
                controller?.show(WindowInsetsCompat.Type.systemBars())
            }
        }
    }

    // Report auto-PiP eligibility immediately when playback state flips, while debouncing
    // player window bounds so entry/exit horizontal slide transitions never spam PiP IPCs.
    val isAutoPipEnabled = uiState.playbackState.isPlaying && uiState.playbackState.currentItem != null
    val latestIsAutoPipEnabled by rememberUpdatedState(isAutoPipEnabled)
    LaunchedEffect(isAutoPipEnabled) {
        if (isEntryTransitionSettled || isAutoPipEnabled) {
            latestOnUpdatePipState(
                WatchPipState(
                    isAutoPipEnabled = isAutoPipEnabled,
                    videoSourceRect = videoSourceRectFlow.value,
                ),
            )
        }
    }
    LaunchedEffect(videoSourceRectFlow) {
        videoSourceRectFlow.collectLatest { rect ->
            if (rect == null) return@collectLatest
            delay(PIP_BOUNDS_DEBOUNCE_MS)
            latestOnUpdatePipState(
                WatchPipState(
                    isAutoPipEnabled = latestIsAutoPipEnabled,
                    videoSourceRect = rect,
                ),
            )
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            latestOnUpdatePipState(WatchPipState(isAutoPipEnabled = false, videoSourceRect = null))
            // Unlock orientation if WatchScreen leaves the back stack externally while fullscreen.
            if (latestIsFullscreen && context.findActivity()?.isChangingConfigurations != true) {
                latestOnRequestFullscreen(false)
            }
        }
    }

    val exitWatch: () -> Unit = {
        if (isFullscreen) {
            isFullscreen = false
            onRequestFullscreen(false)
        }
        viewModel.onNavigateBack()
        onBack()
    }

    val toggleFullscreen: () -> Unit = {
        val next = !isFullscreen
        isFullscreen = next
        onRequestFullscreen(next)
    }

    // Intercept Back only for in-screen modes (fullscreen, drawer, batch selection) so normal
    // portrait Back and edge-swipe Predictive Back flow directly to NavDisplay's pop transition.
    BackHandler(
        enabled = !isInPipMode &&
            (isFullscreen || uiState.isEpisodesDrawerOpen || uiState.isBatchMode),
    ) {
        when {
            isFullscreen -> {
                isFullscreen = false
                onRequestFullscreen(false)
            }

            uiState.isEpisodesDrawerOpen -> viewModel.closeEpisodesDrawer()
            uiState.isBatchMode -> viewModel.exitBatchMode()
        }
    }

    val shareCurrent: () -> Unit = {
        coroutineScope.launch {
            val title = uiState.activeTitle.ifBlank { uiState.programmeName }
            val localUri = viewModel.resolveShareableLocalUri()
            val launched = shareEpisode(
                context = context,
                title = title,
                programmeName = uiState.programmeName,
                broadcastDate = uiState.activeCalendarDate,
                localMediaStoreUri = localUri,
            )
            if (!launched) {
                snackbarHostState.showSnackbar("无法分享该视频")
            }
        }
    }

    val triggerDownloadCurrent: () -> Unit = {
        val status = uiState.currentDownloadTask?.status
        if (status == null || status == DownloadStatus.FAILED || status == DownloadStatus.CANCELED) {
            onEnsureNotificationPermission()
        }
        viewModel.downloadCurrent()
    }

    val triggerEnterPip: () -> Unit = {
        latestOnUpdatePipState(
            WatchPipState(
                isAutoPipEnabled = uiState.playbackState.currentItem != null,
                videoSourceRect = videoSourceRectFlow.value,
            ),
        )
        onEnterPip()
    }

    val playerBoundsModifier = Modifier.onGloballyPositioned { coordinates ->
        val bounds = coordinates.boundsInWindow()
        val rect = Rect(
            bounds.left.toInt(),
            bounds.top.toInt(),
            bounds.right.toInt(),
            bounds.bottom.toInt(),
        )
        if (!rect.isEmpty && rect != videoSourceRectFlow.value) {
            videoSourceRectFlow.value = rect
        }
    }

    val renderPlayer: @Composable (Modifier) -> Unit = { playerModifier ->
        SctvVideoPlayer(
            player = player,
            state = uiState.playbackState,
            progressFlow = viewModel.playbackProgress,
            isLandscapeFullscreen = isFullscreen,
            isInPipMode = isInPipMode,
            attachVideoSurface = isEntryTransitionSettled || isInPipMode,
            onBack = exitWatch,
            onToggleFullscreen = toggleFullscreen,
            onEnterPip = triggerEnterPip,
            onOpenPortraitMenu = viewModel::openSettingsSheet,
            onOpenEpisodesDrawer = viewModel::openEpisodesDrawer,
            onDownloadCurrent = triggerDownloadCurrent,
            onSelectQuality = viewModel::selectQuality,
            onSelectSpeed = viewModel::selectSpeed,
            onToggleAutoPlayNext = { viewModel.setAutoPlayNext(!uiState.playbackState.autoPlayNext) },
            onNext = viewModel::playNext,
            onRetry = viewModel::retryCurrent,
            onTogglePlayPause = viewModel::togglePlayPause,
            onSeekTo = viewModel::seekTo,
            onSeekBy = viewModel::seekBy,
            onTempSpeedChange = viewModel::setTemporarySpeed,
            modifier = playerModifier.then(playerBoundsModifier),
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
                .background(SctvTheme.extraColors.cinemaStage),
        ) {
            renderPlayer(Modifier.fillMaxSize())
            LandscapeEpisodesDrawer(
                visible = uiState.isEpisodesDrawerOpen,
                isOfflineMode = uiState.isOfflineMode,
                activeContentId = uiState.scopedCurrentItem?.content?.id,
                contents = uiState.contents,
                offlineTasks = uiState.offlineTasks,
                downloadTasksByContentId = uiState.downloadTasksByContentId,
                onSelectOnlineEpisode = viewModel::selectEpisode,
                onSelectOfflineContent = viewModel::playOfflineContent,
                onDismiss = viewModel::closeEpisodesDrawer,
            )
        }
        return
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        modifier = modifier.fillMaxSize(),
    ) { innerPadding ->
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .padding(bottom = innerPadding.calculateBottomPadding()),
        ) {
            val isExpanded = maxWidth >= EXPANDED_LAYOUT_MIN_WIDTH

            if (isExpanded) {
                ExpandedWatchContent(
                    uiState = uiState,
                    renderPlayer = renderPlayer,
                    onDownloadCurrent = triggerDownloadCurrent,
                    onToggleBookmarkCurrent = viewModel::toggleBookmarkCurrent,
                    onShareCurrent = shareCurrent,
                    onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    viewModel = viewModel,
                )
            } else {
                CompactWatchContent(
                    uiState = uiState,
                    renderPlayer = renderPlayer,
                    onDownloadCurrent = triggerDownloadCurrent,
                    onToggleBookmarkCurrent = viewModel::toggleBookmarkCurrent,
                    onShareCurrent = shareCurrent,
                    onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    viewModel = viewModel,
                )
            }

            // Floating Material 3 batch-download confirmation pill; bottom inset comes from Scaffold.
            AnimatedVisibility(
                visible = uiState.isBatchMode && !uiState.isOfflineMode,
                enter = slideInVertically(initialOffsetY = { it }) + fadeIn(),
                exit = slideOutVertically(targetOffsetY = { it }) + fadeOut(),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(horizontal = 20.dp, vertical = 16.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    shadowElevation = 6.dp,
                    color = MaterialTheme.colorScheme.surfaceContainerHighest,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        TextButton(onClick = viewModel::exitBatchMode) {
                            Text(text = "取消")
                        }
                        Button(
                            onClick = {
                                onEnsureNotificationPermission()
                                viewModel.downloadSelected()
                            },
                            enabled = uiState.batchSelectedCount > 0,
                            shape = CircleShape,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Download,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "加入下载队列 (${uiState.batchSelectedCount})",
                                style = MaterialTheme.typography.labelLarge,
                            )
                        }
                    }
                }
            }
        }
    }

    if (uiState.isCalendarOpen && !uiState.isOfflineMode) {
        HistoricalCalendarSheet(
            dateIndex = uiState.dateIndex,
            activeDateId = uiState.activeDateId,
            activeCalendarDate = uiState.activeCalendarDate,
            onSelectEdition = viewModel::selectEdition,
            onDismiss = viewModel::closeCalendar,
        )
    }

    if (uiState.isSettingsSheetOpen) {
        PlaybackSettingsSheet(
            playbackState = uiState.playbackState,
            isOfflineMode = uiState.isOfflineMode,
            onSelectQuality = viewModel::selectQuality,
            onSelectSpeed = viewModel::selectSpeed,
            onToggleAutoPlay = viewModel::setAutoPlay,
            onToggleAutoPlayNext = viewModel::setAutoPlayNext,
            onDismiss = viewModel::closeSettingsSheet,
        )
    }
}

@Composable
private fun CompactWatchContent(
    uiState: WatchUiState,
    renderPlayer: @Composable (Modifier) -> Unit,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    viewModel: WatchViewModel,
) {
    Column(modifier = Modifier.fillMaxSize()) {
        // Extend the dark cinema stage behind the status bar for seamless edge-to-edge playback.
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(SctvTheme.extraColors.cinemaStage)
                .statusBarsPadding(),
        ) {
            renderPlayer(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(16f / 9f),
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
                bottom = if (uiState.isBatchMode) 96.dp else 28.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (uiState.isOfflineMode) {
                item(key = "offline_meta", contentType = "offline_meta") {
                    OfflineClipMetadataSection(
                        task = uiState.activeOfflineTask,
                        onShare = onShareCurrent,
                        onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    )
                }

                item(key = "offline_divider", contentType = "divider") {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                }

                item(key = "offline_header", contentType = "section_header") {
                    SectionHeader(
                        title = "已下载视频",
                        count = uiState.offlineTasks.size,
                    )
                }

                if (uiState.offlineTasks.isEmpty()) {
                    item(key = "offline_empty", contentType = "state_message") {
                        StateMessageView(
                            title = uiState.contentsError ?: "暂无已下载视频",
                            icon = Icons.Rounded.CloudOff,
                            compact = true,
                        )
                    }
                } else {
                    itemsIndexed(
                        items = uiState.offlineTasks,
                        key = { _, task -> task.contentId },
                        contentType = { _, _ -> "offline_queue_row" },
                    ) { _, task ->
                        OfflineQueueRow(
                            task = task,
                            isActive = task.contentId == uiState.scopedCurrentItem?.content?.id,
                            onClick = { viewModel.playOfflineContent(task.contentId) },
                        )
                    }
                }
            } else {
                uiState.offlineNotice?.let { notice ->
                    item(key = "offline_notice", contentType = "offline_notice") {
                        OfflineNoticeBanner(
                            message = notice,
                            onRetry = viewModel::retryOnlineLoad,
                        )
                    }
                }

                item(key = "title_and_actions", contentType = "online_meta") {
                    OnlineEpisodeHeaderAndActions(
                        uiState = uiState,
                        onDownloadCurrent = onDownloadCurrent,
                        onToggleBookmarkCurrent = onToggleBookmarkCurrent,
                        onShareCurrent = onShareCurrent,
                    )
                }

                item(key = "online_divider", contentType = "divider") {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                }

                item(key = "date_navigator", contentType = "date_navigator") {
                    OnlineDateNavigatorBlock(
                        uiState = uiState,
                        viewModel = viewModel,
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
                        onExitBatchMode = viewModel::exitBatchMode,
                    )
                }

                onlineEpisodeListItems(
                    uiState = uiState,
                    viewModel = viewModel,
                )
            }
        }
    }
}

@Composable
private fun ExpandedWatchContent(
    uiState: WatchUiState,
    renderPlayer: @Composable (Modifier) -> Unit,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    viewModel: WatchViewModel,
) {
    Row(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .padding(horizontal = 20.dp, vertical = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        // Primary pane: video stage plus calm title/actions or offline clip metadata.
        LazyColumn(
            modifier = Modifier
                .weight(1.35f)
                .fillMaxHeight(),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            item(key = "expanded_player", contentType = "expanded_player") {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .aspectRatio(16f / 9f)
                        .clip(RoundedCornerShape(16.dp))
                        .background(SctvTheme.extraColors.cinemaStage),
                ) {
                    renderPlayer(Modifier.fillMaxSize())
                }
            }

            if (uiState.isOfflineMode) {
                item(key = "expanded_offline_meta", contentType = "offline_meta") {
                    OfflineClipMetadataSection(
                        task = uiState.activeOfflineTask,
                        onShare = onShareCurrent,
                        onSwitchToOnlineProgramme = onSwitchToOnlineProgramme,
                    )
                }
            } else {
                uiState.offlineNotice?.let { notice ->
                    item(key = "expanded_offline_notice", contentType = "offline_notice") {
                        OfflineNoticeBanner(
                            message = notice,
                            onRetry = viewModel::retryOnlineLoad,
                        )
                    }
                }

                item(key = "expanded_online_meta", contentType = "online_meta") {
                    OnlineEpisodeHeaderAndActions(
                        uiState = uiState,
                        onDownloadCurrent = onDownloadCurrent,
                        onToggleBookmarkCurrent = onToggleBookmarkCurrent,
                        onShareCurrent = onShareCurrent,
                    )
                }
            }
        }

        // Secondary pane: date navigator + episodes (or offline downloads queue).
        LazyColumn(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(bottom = if (uiState.isBatchMode) 96.dp else 24.dp),
        ) {
            if (uiState.isOfflineMode) {
                item(key = "expanded_offline_header", contentType = "section_header") {
                    SectionHeader(
                        title = "已下载视频",
                        count = uiState.offlineTasks.size,
                    )
                }

                if (uiState.offlineTasks.isEmpty()) {
                    item(key = "expanded_offline_empty", contentType = "state_message") {
                        StateMessageView(
                            title = uiState.contentsError ?: "暂无已下载视频",
                            icon = Icons.Rounded.CloudOff,
                            compact = true,
                        )
                    }
                } else {
                    itemsIndexed(
                        items = uiState.offlineTasks,
                        key = { _, task -> task.contentId },
                        contentType = { _, _ -> "offline_queue_row" },
                    ) { _, task ->
                        OfflineQueueRow(
                            task = task,
                            isActive = task.contentId == uiState.scopedCurrentItem?.content?.id,
                            onClick = { viewModel.playOfflineContent(task.contentId) },
                        )
                    }
                }
            } else {
                item(key = "expanded_date_nav", contentType = "date_navigator") {
                    OnlineDateNavigatorBlock(
                        uiState = uiState,
                        viewModel = viewModel,
                    )
                }

                item(key = "expanded_episodes_header", contentType = "episodes_header") {
                    EpisodesSectionHeader(
                        episodeCount = uiState.contents.size,
                        hasPlayableEpisodes = uiState.hasPlayableEpisodes,
                        isBatchMode = uiState.isBatchMode,
                        isAllPlayableSelected = uiState.isAllPlayableSelected,
                        onEnterBatchMode = { viewModel.enterBatchMode() },
                        onToggleSelectAllPlayable = viewModel::toggleSelectAllPlayable,
                        onExitBatchMode = viewModel::exitBatchMode,
                    )
                }

                onlineEpisodeListItems(
                    uiState = uiState,
                    viewModel = viewModel,
                )
            }
        }
    }
}

@Composable
private fun OnlineEpisodeHeaderAndActions(
    uiState: WatchUiState,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
) {
    val hapticFeedback = LocalHapticFeedback.current

    Column(modifier = Modifier.fillMaxWidth()) {
        ExpandableWatchTitle(
            title = uiState.activeTitle.ifBlank { "加载中..." },
        )

        val subtitle = listOfNotNull(
            uiState.programmeName.takeIf { it.isNotBlank() },
            uiState.activeCalendarDate?.takeIf { it.isNotBlank() },
            if (uiState.editionsForActiveDay.size > 1) {
                "第 ${uiState.activeEditionNumber} 档"
            } else {
                null
            },
        ).joinToString(" · ")

        if (subtitle.isNotBlank()) {
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall.copy(
                    fontFeatureSettings = "tnum",
                ),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }

        Spacer(modifier = Modifier.height(14.dp))

        // Equal-width three-button action bar (`下载` / `收藏` / `分享`) ensures toggling
        // `收藏` <-> `已收藏` never shifts neighboring buttons horizontally.
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DownloadActionButton(
                task = uiState.currentDownloadTask,
                onClick = onDownloadCurrent,
                modifier = Modifier.weight(1f),
            )

            BookmarkActionButton(
                isSaved = uiState.isCurrentSaved,
                enabled = uiState.canBookmarkCurrent,
                onClick = {
                    hapticFeedback.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onToggleBookmarkCurrent()
                },
                modifier = Modifier.weight(1f),
            )

            Surface(
                onClick = onShareCurrent,
                shape = CircleShape,
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
                modifier = Modifier.weight(1f),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Share,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(5.dp))
                    Text(
                        text = "分享",
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun BookmarkActionButton(
    isSaved: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val containerColor = if (isSaved) {
        MaterialTheme.colorScheme.primaryContainer
    } else {
        MaterialTheme.colorScheme.surfaceContainerHigh
    }
    val contentColor = if (isSaved) {
        MaterialTheme.colorScheme.onPrimaryContainer
    } else {
        MaterialTheme.colorScheme.onSurface
    }

    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = CircleShape,
        color = containerColor,
        modifier = modifier.alpha(if (enabled) 1f else 0.52f),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                imageVector = if (isSaved) {
                    Icons.Rounded.Bookmark
                } else {
                    Icons.Rounded.BookmarkBorder
                },
                contentDescription = null,
                tint = contentColor,
                modifier = Modifier.size(18.dp),
            )
            Spacer(modifier = Modifier.width(5.dp))
            Text(
                text = if (isSaved) "已收藏" else "收藏",
                style = MaterialTheme.typography.labelLarge,
                color = contentColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun DownloadActionButton(
    task: DownloadTask?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val extraColors = SctvTheme.extraColors
    val containerColor = when (task?.status) {
        DownloadStatus.COMPLETED -> extraColors.statusSuccessContainer
        DownloadStatus.DOWNLOADING, DownloadStatus.QUEUED -> extraColors.statusInfoContainer
        DownloadStatus.PAUSED -> extraColors.statusWarningContainer
        else -> MaterialTheme.colorScheme.surfaceContainerHigh
    }
    val contentColor = when (task?.status) {
        DownloadStatus.COMPLETED -> extraColors.statusSuccess
        DownloadStatus.DOWNLOADING, DownloadStatus.QUEUED -> extraColors.statusInfo
        DownloadStatus.PAUSED -> extraColors.statusWarning
        else -> MaterialTheme.colorScheme.onSurface
    }
    val label = when (task?.status) {
        DownloadStatus.COMPLETED -> "已下载"
        DownloadStatus.DOWNLOADING -> {
            val pct = downloadProgressPercent(task)
            if (pct != null) "下载中 $pct%" else "下载中"
        }

        DownloadStatus.QUEUED -> "等待中"
        DownloadStatus.PAUSED -> "已暂停"
        else -> "下载"
    }

    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = containerColor,
        modifier = modifier,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            when (task?.status) {
                DownloadStatus.DOWNLOADING -> {
                    val pct = downloadProgressPercent(task)
                    if (pct != null) {
                        CircularProgressIndicator(
                            progress = { pct / 100f },
                            strokeWidth = 2.dp,
                            color = contentColor,
                            modifier = Modifier.size(16.dp),
                        )
                    } else {
                        CircularProgressIndicator(
                            strokeWidth = 2.dp,
                            color = contentColor,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }

                DownloadStatus.COMPLETED -> Icon(
                    imageVector = Icons.Rounded.CheckCircle,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(18.dp),
                )

                DownloadStatus.PAUSED -> Icon(
                    imageVector = Icons.Rounded.PauseCircleOutline,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(18.dp),
                )

                else -> Icon(
                    imageVector = Icons.Rounded.Download,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(18.dp),
                )
            }

            Spacer(modifier = Modifier.width(6.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge.copy(
                    fontFeatureSettings = "tnum",
                ),
                color = contentColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun OfflineClipMetadataSection(
    task: DownloadTask?,
    onShare: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
) {
    val extraColors = SctvTheme.extraColors
    val displayBytes = task?.let { it.totalBytes.takeIf { size -> size > 0L } ?: it.downloadedBytes } ?: 0L

    Column(modifier = Modifier.fillMaxWidth()) {
        ExpandableWatchTitle(
            title = task?.title ?: "离线视频",
        )

        if (task != null) {
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = listOfNotNull(
                    task.programmeName.takeIf { it.isNotBlank() },
                    task.broadcastDate?.takeIf { it.isNotBlank() },
                ).joinToString(" · "),
                style = MaterialTheme.typography.bodySmall.copy(
                    fontFeatureSettings = "tnum",
                ),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            Spacer(modifier = Modifier.height(10.dp))

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    color = extraColors.statusSuccessContainer,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.DownloadDone,
                            contentDescription = null,
                            tint = extraColors.statusSuccess,
                            modifier = Modifier.size(15.dp),
                        )
                        Text(
                            text = "已离线 · ${formatBytes(displayBytes)}",
                            style = MaterialTheme.typography.labelMedium.copy(
                                fontFeatureSettings = "tnum",
                            ),
                            color = extraColors.statusSuccess,
                        )
                    }
                }

                Surface(
                    onClick = onShare,
                    shape = CircleShape,
                    color = MaterialTheme.colorScheme.surfaceContainerHigh,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Share,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.size(16.dp),
                        )
                        Text(
                            text = "分享",
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.onSurface,
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(8.dp))

            TextButton(
                onClick = {
                    onSwitchToOnlineProgramme(task.programmeId, task.dateId, task.contentId)
                },
                contentPadding = PaddingValues(horizontal = 4.dp, vertical = 2.dp),
            ) {
                Text(
                    text = "在线查看该节目",
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Icon(
                    imageVector = Icons.Rounded.ChevronRight,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
}

@Composable
private fun ExpandableWatchTitle(
    title: String,
    modifier: Modifier = Modifier,
) {
    var isExpanded by remember(title) { mutableStateOf(false) }
    var isOverflowing by remember(title) { mutableStateOf(false) }
    val canExpand = isExpanded || isOverflowing
    val arrowRotation by animateFloatAsState(
        targetValue = if (isExpanded) 180f else 0f,
        animationSpec = SctvMotion.effectsSpring(),
        label = "watch_title_expand_arrow",
    )

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(6.dp))
            .clickable(enabled = canExpand) { isExpanded = !isExpanded }
            .animateContentSize(animationSpec = SctvMotion.effectsSpring()),
        verticalAlignment = Alignment.Top,
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = if (isExpanded) Int.MAX_VALUE else 1,
            overflow = TextOverflow.Ellipsis,
            onTextLayout = { result ->
                if (!isExpanded) {
                    isOverflowing = result.hasVisualOverflow
                }
            },
            modifier = Modifier.weight(1f),
        )

        if (canExpand) {
            Spacer(modifier = Modifier.width(4.dp))
            Icon(
                imageVector = Icons.Rounded.KeyboardArrowDown,
                contentDescription = if (isExpanded) "收起标题" else "展开标题",
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier
                    .padding(top = 1.dp)
                    .size(20.dp)
                    .rotate(arrowRotation),
            )
        }
    }
}

@Composable
private fun OfflineNoticeBanner(
    message: String,
    onRetry: () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier.padding(start = 12.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.CloudOff,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp),
            )
            Text(
                text = message,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            TextButton(onClick = onRetry) {
                Text(
                    text = "重试",
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }
    }
}

@Composable
private fun OnlineDateNavigatorBlock(
    uiState: WatchUiState,
    viewModel: WatchViewModel,
) {
    when {
        uiState.isDatesLoading -> ShimmerBox(
            modifier = Modifier
                .fillMaxWidth()
                .height(42.dp),
            cornerRadius = 21.dp,
        )

        uiState.datesError != null -> StateMessageView(
            title = uiState.datesError,
            icon = Icons.Rounded.CloudOff,
            actionLabel = "重试",
            onAction = viewModel::retryOnlineLoad,
            compact = true,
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
            onOpenCalendar = viewModel::openCalendar,
            onSelectEdition = viewModel::selectEdition,
        )
    }
}

private fun androidx.compose.foundation.lazy.LazyListScope.onlineEpisodeListItems(
    uiState: WatchUiState,
    viewModel: WatchViewModel,
) {
    when {
        uiState.isContentsLoading -> {
            items(
                count = 4,
                key = { index -> "shimmer_ep_$index" },
                contentType = { "episode_shimmer" },
            ) {
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(78.dp)
                        .animateItem(
                            fadeInSpec = tween(durationMillis = 160, easing = LinearOutSlowInEasing),
                            fadeOutSpec = tween(durationMillis = 120, easing = FastOutLinearInEasing),
                            placementSpec = SctvMotion.spatialSpring(),
                        ),
                    cornerRadius = 12.dp,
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
                    compact = true,
                )
            }
        }

        uiState.contents.isEmpty() && !uiState.isDatesLoading && uiState.datesError == null && uiState.offlineNotice == null -> {
            item(key = "contents_empty", contentType = "state_message") {
                StateMessageView(
                    title = "该期暂无节目内容",
                    compact = true,
                )
            }
        }

        else -> {
            itemsIndexed(
                items = uiState.contents,
                key = { _, content -> content.id },
                contentType = { _, _ -> "episode_row" },
            ) { _, content ->
                EpisodeListRow(
                    content = content,
                    isActive = content.id == uiState.scopedCurrentItem?.content?.id,
                    isBatchMode = uiState.isBatchMode,
                    isSelected = content.id in uiState.selectedContentIds,
                    downloadTask = uiState.downloadTasksByContentId[content.id],
                    onPlay = { viewModel.selectEpisode(content) },
                    onLongPressBatch = { viewModel.enterBatchMode(content.id) },
                    onToggleSelect = { viewModel.toggleBatchSelection(content.id) },
                    modifier = Modifier.animateItem(
                        fadeInSpec = tween(durationMillis = 220, easing = LinearOutSlowInEasing),
                        fadeOutSpec = tween(durationMillis = 140, easing = FastOutLinearInEasing),
                        placementSpec = SctvMotion.spatialSpring(),
                    ),
                )
            }
        }
    }
}

private fun shareEpisode(
    context: Context,
    title: String,
    programmeName: String,
    broadcastDate: String?,
    localMediaStoreUri: String?,
): Boolean {
    val shareIntent = if (!localMediaStoreUri.isNullOrBlank() && localMediaStoreUri.startsWith("content://")) {
        val parsedUri = Uri.parse(localMediaStoreUri)
        Intent(Intent.ACTION_SEND).apply {
            type = "video/mp4"
            putExtra(Intent.EXTRA_STREAM, parsedUri)
            putExtra(Intent.EXTRA_TITLE, title)
            // Attach ClipData so Android 12+ consistently grants temporary read access through Chooser.
            clipData = ClipData.newRawUri(title, parsedUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    } else {
        val text = buildString {
            if (programmeName.isNotBlank()) {
                append(programmeName)
                append(" · ")
            }
            append(title)
            if (!broadcastDate.isNullOrBlank()) {
                append("（")
                append(broadcastDate)
                append("）")
            }
        }
        Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
    }

    return try {
        context.startActivity(Intent.createChooser(shareIntent, "分享视频"))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
