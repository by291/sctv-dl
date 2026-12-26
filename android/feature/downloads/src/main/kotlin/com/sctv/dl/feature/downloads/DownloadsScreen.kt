package com.sctv.dl.feature.downloads

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BrokenImage
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.Downloading
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.designsystem.util.formatBytes
import com.sctv.dl.core.designsystem.util.formatSpeed
import com.sctv.dl.core.download.MediaStoreVideoPublisher
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask

private const val TAB_ACTIVE = 0
private const val TAB_COMPLETED = 1

/**
 * Offline downloads management screen segmented into `正在下载` and `已完成`.
 *
 * Supports bulk pause/resume, per-item transfer controls with live speed and byte progress,
 * offline playback handoff, `ACTION_SEND` sharing via `MediaStore` content URIs, delete
 * confirmation with optional local file removal, and recovery when exported MP4 files are deleted
 * outside the app.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DownloadsScreen(
    onOpenOfflineVideo: (DownloadTask) -> Unit,
    onEnsureNotificationPermission: () -> Unit = {},
    modifier: Modifier = Modifier,
    viewModel: DownloadsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val snackbarHostState = remember { SnackbarHostState() }
    var selectedTab by rememberSaveable { mutableIntStateOf(TAB_ACTIVE) }
    var pendingDeleteItem by remember { mutableStateOf<CompletedDownloadItem?>(null) }

    // Re-check published MediaStore URIs whenever the user returns to the app.
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        viewModel.refreshAvailability()
    }

    LaunchedEffect(viewModel) {
        viewModel.snackbarMessages.collect { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text(text = "下载管理") },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background,
                ),
                actions = {
                    IconButton(onClick = viewModel::refreshAvailability) {
                        Icon(
                            imageVector = Icons.Rounded.Refresh,
                            contentDescription = "刷新本地文件状态",
                        )
                    }
                },
            )
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 840.dp),
            ) {
                DownloadsSegmentedHeader(
                    selectedTab = selectedTab,
                    activeCount = uiState.activeTasks.size,
                    completedCount = uiState.completedTasks.size,
                    onSelectTab = { selectedTab = it },
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                )

                if (!uiState.isLoaded) {
                    Spacer(modifier = Modifier.weight(1f))
                } else {
                    AnimatedContent(
                        targetState = selectedTab,
                        transitionSpec = {
                            fadeIn(
                                animationSpec = tween(
                                    durationMillis = 190,
                                    delayMillis = 60,
                                    easing = LinearOutSlowInEasing,
                                ),
                            ) togetherWith fadeOut(
                                animationSpec = tween(
                                    durationMillis = 80,
                                    easing = FastOutLinearInEasing,
                                ),
                            )
                        },
                        modifier = Modifier.weight(1f),
                        label = "downloads_tab_transition",
                    ) { tab ->
                        if (tab == TAB_ACTIVE) {
                            ActiveDownloadsTab(
                                tasks = uiState.activeTasks,
                                canPauseAll = uiState.canPauseAll,
                                canResumeAll = uiState.canResumeAll,
                                onPauseAll = viewModel::pauseAll,
                                onResumeAll = {
                                    onEnsureNotificationPermission()
                                    viewModel.resumeAll()
                                },
                                onPause = viewModel::pause,
                                onResume = { contentId ->
                                    onEnsureNotificationPermission()
                                    viewModel.resume(contentId)
                                },
                                onCancel = viewModel::cancel,
                                onRetry = { contentId ->
                                    onEnsureNotificationPermission()
                                    viewModel.retry(contentId)
                                },
                            )
                        } else {
                            CompletedDownloadsTab(
                                items = uiState.completedTasks,
                                onOpenVideo = onOpenOfflineVideo,
                                onShare = { task ->
                                    if (!shareDownloadedVideo(context, task)) {
                                        viewModel.notifyMessage("无法打开分享面板")
                                    }
                                },
                                onRequestDelete = { item -> pendingDeleteItem = item },
                                onRedownload = { task ->
                                    onEnsureNotificationPermission()
                                    viewModel.redownload(task)
                                },
                            )
                        }
                    }
                }
            }
        }
    }

    pendingDeleteItem?.let { item ->
        DeleteCompletedDialog(
            item = item,
            onDismiss = { pendingDeleteItem = null },
            onConfirmDelete = { deleteLocalFile ->
                pendingDeleteItem = null
                viewModel.deleteCompleted(
                    contentId = item.task.contentId,
                    deleteLocalFile = deleteLocalFile,
                )
            },
        )
    }
}

@Composable
private fun DownloadsSegmentedHeader(
    selectedTab: Int,
    activeCount: Int,
    completedCount: Int,
    onSelectTab: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val labels = listOf(
        if (activeCount > 0) "正在下载 ($activeCount)" else "正在下载",
        if (completedCount > 0) "已完成 ($completedCount)" else "已完成",
    )

    SingleChoiceSegmentedButtonRow(modifier = modifier.fillMaxWidth()) {
        labels.forEachIndexed { index, label ->
            SegmentedButton(
                selected = selectedTab == index,
                onClick = { onSelectTab(index) },
                shape = SegmentedButtonDefaults.itemShape(index = index, count = labels.size),
                label = {
                    Text(
                        text = label,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
            )
        }
    }
}

@Composable
private fun ActiveDownloadsTab(
    tasks: List<DownloadTask>,
    canPauseAll: Boolean,
    canResumeAll: Boolean,
    onPauseAll: () -> Unit,
    onResumeAll: () -> Unit,
    onPause: (String) -> Unit,
    onResume: (String) -> Unit,
    onCancel: (String) -> Unit,
    onRetry: (String) -> Unit,
) {
    if (tasks.isEmpty()) {
        Box(
            modifier = Modifier.fillMaxSize(),
            contentAlignment = Alignment.Center,
        ) {
            StateMessageView(
                title = "暂无进行中的下载",
                description = "在播放页点击下载单集或批量下载，任务会在这里按队列执行。",
                icon = Icons.Rounded.Downloading,
            )
        }
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item(key = "active_controls", contentType = "section_header") {
            SectionHeader(
                title = "下载队列",
                count = tasks.size,
                trailingContent = {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (canPauseAll) {
                            TextButton(onClick = onPauseAll) {
                                Text(text = "全部暂停")
                            }
                        }
                        if (canResumeAll) {
                            TextButton(onClick = onResumeAll) {
                                Text(text = "全部继续")
                            }
                        }
                    }
                },
            )
        }

        items(
            items = tasks,
            key = { task -> task.contentId },
            contentType = { "active_download_card" },
        ) { task ->
            ActiveDownloadCard(
                task = task,
                onPause = { onPause(task.contentId) },
                onResume = { onResume(task.contentId) },
                onCancel = { onCancel(task.contentId) },
                onRetry = { onRetry(task.contentId) },
            )
        }
    }
}

@Composable
private fun ActiveDownloadCard(
    task: DownloadTask,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onCancel: () -> Unit,
    onRetry: () -> Unit,
) {
    val extraColors = SctvTheme.extraColors
    val (statusLabel, statusColor, statusContainer) = when (task.status) {
        DownloadStatus.DOWNLOADING -> Triple("下载中", extraColors.statusInfo, extraColors.statusInfoContainer)
        DownloadStatus.QUEUED -> Triple("排队中", MaterialTheme.colorScheme.onSurfaceVariant, MaterialTheme.colorScheme.surfaceContainerHigh)
        DownloadStatus.PAUSED -> Triple("已暂停", extraColors.statusWarning, extraColors.statusWarningContainer)
        DownloadStatus.FAILED -> Triple("下载失败", extraColors.statusDanger, extraColors.statusDangerContainer)
        DownloadStatus.CANCELED -> Triple("已取消", MaterialTheme.colorScheme.onSurfaceVariant, MaterialTheme.colorScheme.surfaceContainerHigh)
        DownloadStatus.COMPLETED -> Triple("已完成", extraColors.statusSuccess, extraColors.statusSuccessContainer)
    }

    val totalKnown = task.totalBytes > 0L
    val progressFraction = if (totalKnown) {
        (task.downloadedBytes.toDouble() / task.totalBytes.toDouble()).toFloat().coerceIn(0f, 1f)
    } else {
        0f
    }
    val transferText = buildTransferMetricsText(task)

    Surface(
        shape = MaterialTheme.shapes.large,
        color = MaterialTheme.colorScheme.surfaceContainer,
        border = BorderStroke(1.dp, extraColors.borderSubtle),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                PosterImage(
                    url = task.coverUrl,
                    title = task.title,
                    seedKey = task.programmeId,
                    cornerRadius = 10.dp,
                    aspectRatio = 16f / 9f,
                    compact = true,
                    modifier = Modifier.width(104.dp),
                )

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = task.title,
                        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        StatusPill(
                            text = statusLabel,
                            textColor = statusColor,
                            containerColor = statusContainer,
                        )
                        Text(
                            text = task.programmeName,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            if (task.status == DownloadStatus.DOWNLOADING && !totalKnown) {
                LinearProgressIndicator(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(6.dp)
                        .clip(CircleShape),
                )
            } else {
                val animatedProgress by animateFloatAsState(
                    targetValue = progressFraction,
                    animationSpec = SctvMotion.effectsSpring(visibilityThreshold = 0.001f),
                    label = "download_progress",
                )
                LinearProgressIndicator(
                    progress = { animatedProgress },
                    color = if (task.status == DownloadStatus.FAILED) {
                        extraColors.statusDanger
                    } else {
                        MaterialTheme.colorScheme.primary
                    },
                    trackColor = MaterialTheme.colorScheme.surfaceContainerHighest,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(6.dp)
                        .clip(CircleShape),
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = transferText,
                        style = MaterialTheme.typography.bodySmall.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val errorText = task.errorMessage?.takeIf(String::isNotBlank)
                    if (task.status == DownloadStatus.FAILED && errorText != null) {
                        Text(
                            text = errorText,
                            style = MaterialTheme.typography.bodySmall,
                            color = extraColors.statusDanger,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    when (task.status) {
                        DownloadStatus.DOWNLOADING,
                        DownloadStatus.QUEUED,
                        -> {
                            IconButton(onClick = onPause) {
                                Icon(
                                    imageVector = Icons.Rounded.Pause,
                                    contentDescription = "暂停下载",
                                )
                            }
                            IconButton(onClick = onCancel) {
                                Icon(
                                    imageVector = Icons.Rounded.Close,
                                    contentDescription = "取消下载",
                                )
                            }
                        }

                        DownloadStatus.PAUSED -> {
                            IconButton(onClick = onResume) {
                                Icon(
                                    imageVector = Icons.Rounded.PlayArrow,
                                    contentDescription = "继续下载",
                                )
                            }
                            IconButton(onClick = onCancel) {
                                Icon(
                                    imageVector = Icons.Rounded.Close,
                                    contentDescription = "取消下载",
                                )
                            }
                        }

                        DownloadStatus.FAILED -> {
                            IconButton(onClick = onRetry) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = "重试下载",
                                )
                            }
                            IconButton(onClick = onCancel) {
                                Icon(
                                    imageVector = Icons.Rounded.Close,
                                    contentDescription = "取消下载",
                                )
                            }
                        }

                        DownloadStatus.CANCELED -> {
                            IconButton(onClick = onRetry) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = "重新下载",
                                )
                            }
                        }

                        DownloadStatus.COMPLETED -> Unit
                    }
                }
            }
        }
    }
}

@Composable
private fun CompletedDownloadsTab(
    items: List<CompletedDownloadItem>,
    onOpenVideo: (DownloadTask) -> Unit,
    onShare: (DownloadTask) -> Unit,
    onRequestDelete: (CompletedDownloadItem) -> Unit,
    onRedownload: (DownloadTask) -> Unit,
) {
    if (items.isEmpty()) {
        Box(
            modifier = Modifier.fillMaxSize(),
            contentAlignment = Alignment.Center,
        ) {
            StateMessageView(
                title = "暂无已完成的下载",
                description = "完成的 MP4 视频会自动保存至 ${MediaStoreVideoPublisher.RELATIVE_DIRECTORY}，离线随时播放。",
                icon = Icons.Rounded.DownloadDone,
            )
        }
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item(key = "completed_header", contentType = "section_header") {
            SectionHeader(
                title = "离线视频",
                count = items.size,
                trailingContent = {
                    Text(
                        text = MediaStoreVideoPublisher.RELATIVE_DIRECTORY,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                },
            )
        }

        items(
            items = items,
            key = { item -> item.task.contentId },
            contentType = { "completed_download_card" },
        ) { item ->
            CompletedDownloadCard(
                item = item,
                onOpen = {
                    if (item.isFileMissing) {
                        onRedownload(item.task)
                    } else {
                        onOpenVideo(item.task)
                    }
                },
                onShare = { onShare(item.task) },
                onDelete = { onRequestDelete(item) },
                onRedownload = { onRedownload(item.task) },
            )
        }
    }
}

@Composable
private fun CompletedDownloadCard(
    item: CompletedDownloadItem,
    onOpen: () -> Unit,
    onShare: () -> Unit,
    onDelete: () -> Unit,
    onRedownload: () -> Unit,
) {
    val task = item.task
    val extraColors = SctvTheme.extraColors
    val displayBytes = if (task.totalBytes > 0L) task.totalBytes else task.downloadedBytes
    val qualityLabel = when (task.quality) {
        DownloadQuality.ORIGINAL -> "原画"
        DownloadQuality.STANDARD -> "标清"
    }

    val metadataLine = listOfNotNull(
        task.programmeName.takeIf(String::isNotBlank),
        task.broadcastDate?.takeIf(String::isNotBlank),
    ).joinToString(" · ")

    Surface(
        onClick = onOpen,
        shape = MaterialTheme.shapes.large,
        color = MaterialTheme.colorScheme.surfaceContainer,
        border = BorderStroke(1.dp, extraColors.borderSubtle),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(modifier = Modifier.width(124.dp)) {
                PosterImage(
                    url = task.coverUrl,
                    title = task.title,
                    seedKey = task.programmeId,
                    cornerRadius = 10.dp,
                    aspectRatio = 16f / 9f,
                    compact = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Box(
                    modifier = Modifier
                        .align(Alignment.Center)
                        .size(28.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.56f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = if (item.isFileMissing) {
                            Icons.Rounded.BrokenImage
                        } else {
                            Icons.Rounded.PlayArrow
                        },
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(16.dp),
                    )
                }

                if (!item.isFileMissing && displayBytes > 0L) {
                    Text(
                        text = formatBytes(displayBytes),
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = Color.White,
                        modifier = Modifier
                            .align(Alignment.BottomEnd)
                            .padding(5.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(Color.Black.copy(alpha = 0.68f))
                            .padding(horizontal = 5.dp, vertical = 1.dp),
                    )
                }
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = task.title,
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )

                if (metadataLine.isNotBlank()) {
                    Text(
                        text = metadataLine,
                        style = MaterialTheme.typography.bodySmall.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    if (item.isFileMissing) {
                        StatusPill(
                            text = "文件已移除",
                            textColor = extraColors.statusDanger,
                            containerColor = extraColors.statusDangerContainer,
                        )
                    } else {
                        Surface(
                            shape = CircleShape,
                            color = extraColors.statusSuccessContainer,
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.CheckCircle,
                                    contentDescription = null,
                                    tint = extraColors.statusSuccess,
                                    modifier = Modifier.size(12.dp),
                                )
                                Text(
                                    text = qualityLabel,
                                    style = MaterialTheme.typography.labelSmall.copy(
                                        fontWeight = FontWeight.Medium,
                                    ),
                                    color = extraColors.statusSuccess,
                                )
                            }
                        }
                    }

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        if (item.isFileMissing) {
                            IconButton(
                                onClick = onRedownload,
                                modifier = Modifier.size(32.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = "重新下载",
                                    tint = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        } else {
                            IconButton(
                                onClick = onShare,
                                modifier = Modifier.size(32.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Share,
                                    contentDescription = "分享视频",
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }

                        IconButton(
                            onClick = onDelete,
                            modifier = Modifier.size(32.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.DeleteOutline,
                                contentDescription = "删除下载记录",
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DeleteCompletedDialog(
    item: CompletedDownloadItem,
    onDismiss: () -> Unit,
    onConfirmDelete: (deleteLocalFile: Boolean) -> Unit,
) {
    // Default unchecked so users explicitly opt in before permanently removing a gallery MP4.
    var deleteLocalFile by remember(item.task.contentId) { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(text = "删除下载记录") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = item.task.title,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )

                if (!item.isFileMissing) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(MaterialTheme.shapes.small)
                            .toggleable(
                                value = deleteLocalFile,
                                role = Role.Checkbox,
                                onValueChange = { deleteLocalFile = it },
                            )
                            .padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Checkbox(
                            checked = deleteLocalFile,
                            onCheckedChange = null,
                        )
                        Text(
                            text = "同时删除本地视频文件",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurface,
                        )
                    }
                }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(text = "取消")
            }
        },
        confirmButton = {
            TextButton(onClick = { onConfirmDelete(deleteLocalFile && !item.isFileMissing) }) {
                Text(
                    text = "删除",
                    color = SctvTheme.extraColors.statusDanger,
                )
            }
        },
    )
}

@Composable
private fun StatusPill(
    text: String,
    textColor: Color,
    containerColor: Color,
) {
    Surface(
        shape = CircleShape,
        color = containerColor,
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold),
            color = textColor,
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
        )
    }
}

private fun buildTransferMetricsText(task: DownloadTask): String {
    val downloadedText = formatBytes(task.downloadedBytes)
    val totalText = if (task.totalBytes > 0L) formatBytes(task.totalBytes) else "未知大小"
    val base = "$downloadedText / $totalText"

    return if (task.status == DownloadStatus.DOWNLOADING && task.speedBytesPerSec > 0L) {
        "$base · ${formatSpeed(task.speedBytesPerSec)}"
    } else {
        base
    }
}

private fun shareDownloadedVideo(context: Context, task: DownloadTask): Boolean {
    val rawUri = task.mediaStoreUri?.takeIf(String::isNotBlank) ?: return false
    val videoUri = Uri.parse(rawUri)

    val shareIntent = Intent(Intent.ACTION_SEND).apply {
        type = MediaStoreVideoPublisher.VIDEO_MIME_TYPE
        putExtra(Intent.EXTRA_STREAM, videoUri)
        putExtra(Intent.EXTRA_TITLE, task.sanitizedFilename)
        // Attach ClipData so Android 12+ consistently grants temporary read access through Chooser.
        clipData = ClipData.newRawUri(task.sanitizedFilename, videoUri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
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
