package com.sctv.dl.feature.downloads

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.Downloading
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.media.download.MediaStoreVideoPublisher
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.ui.component.SctvConfirmDialog
import com.sctv.dl.core.ui.component.SctvTopAppBar
import com.sctv.dl.core.ui.component.SectionHeader
import com.sctv.dl.core.ui.component.StateMessageView
import com.sctv.dl.core.ui.util.shareVideo
import com.sctv.dl.feature.downloads.components.ActiveDownloadCard
import com.sctv.dl.feature.downloads.components.CompletedDownloadCard

private const val TAB_ACTIVE = 0
private const val TAB_COMPLETED = 1

/**
 * Offline downloads management screen segmented into `正在下载` and `已完成`.
 */
@Composable
fun DownloadsScreen(
    onOpenOfflineVideo: (DownloadTask) -> Unit,
    onEnsureNotificationPermission: () -> Unit = {},
    modifier: Modifier = Modifier,
    viewModel: DownloadsViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val snackbarHostState = remember { SnackbarHostState() }
    var selectedTab by rememberSaveable { mutableIntStateOf(TAB_ACTIVE) }
    var pendingDeleteItem by remember { mutableStateOf<CompletedDownloadItem?>(null) }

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
            SctvTopAppBar(
                title = "下载管理",
                actions = {
                    IconButton(onClick = viewModel::refreshAvailability) {
                        Icon(
                            imageVector = Icons.Rounded.Refresh,
                            contentDescription = "刷新本地文件状态"
                        )
                    }
                }
            )
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 840.dp)
            ) {
                DownloadsSegmentedHeader(
                    selectedTab = selectedTab,
                    activeCount = uiState.activeTasks.size,
                    completedCount = uiState.completedTasks.size,
                    onSelectTab = { selectedTab = it },
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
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
                                    easing = LinearOutSlowInEasing
                                )
                            ) togetherWith fadeOut(
                                animationSpec = tween(
                                    durationMillis = 80,
                                    easing = FastOutLinearInEasing
                                )
                            )
                        },
                        modifier = Modifier.weight(1f),
                        label = "downloads_tab_transition"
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
                                }
                            )
                        } else {
                            CompletedDownloadsTab(
                                items = uiState.completedTasks,
                                onOpenVideo = onOpenOfflineVideo,
                                onShare = { task ->
                                    val launched = shareVideo(
                                        context = context,
                                        title = task.sanitizedFilename,
                                        localMediaStoreUri = task.mediaStoreUri
                                    )
                                    if (!launched) {
                                        viewModel.notifyMessage("无法打开分享面板")
                                    }
                                },
                                onRequestDelete = { item -> pendingDeleteItem = item },
                                onRedownload = { task ->
                                    onEnsureNotificationPermission()
                                    viewModel.redownload(task)
                                }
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
                    deleteLocalFile = deleteLocalFile
                )
            }
        )
    }
}

@Composable
private fun DownloadsSegmentedHeader(
    selectedTab: Int,
    activeCount: Int,
    completedCount: Int,
    onSelectTab: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val labels = listOf(
        if (activeCount > 0) "正在下载 ($activeCount)" else "正在下载",
        if (completedCount > 0) "已完成 ($completedCount)" else "已完成"
    )

    SingleChoiceSegmentedButtonRow(modifier = modifier.fillMaxWidth()) {
        labels.forEachIndexed { index, label ->
            SegmentedButton(
                selected = selectedTab == index,
                onClick = { onSelectTab(index) },
                shape = SegmentedButtonDefaults.itemShape(index = index, count = labels.size),
                label = {
                    Text(text = label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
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
    onRetry: (String) -> Unit
) {
    if (tasks.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            StateMessageView(
                title = "暂无进行中的下载",
                description = "在播放页点击下载单集或批量下载，任务会在这里按队列执行。",
                icon = Icons.Rounded.Downloading
            )
        }
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item(key = "active_controls", contentType = "section_header") {
            SectionHeader(
                title = "下载队列",
                count = tasks.size,
                trailingContent = {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (canPauseAll) {
                            TextButton(onClick = onPauseAll) { Text(text = "全部暂停") }
                        }
                        if (canResumeAll) {
                            TextButton(onClick = onResumeAll) { Text(text = "全部继续") }
                        }
                    }
                }
            )
        }

        items(
            items = tasks,
            key = { task -> task.contentId },
            contentType = { "active_download_card" }
        ) { task ->
            ActiveDownloadCard(
                task = task,
                onPause = { onPause(task.contentId) },
                onResume = { onResume(task.contentId) },
                onCancel = { onCancel(task.contentId) },
                onRetry = { onRetry(task.contentId) },
                modifier = Modifier.animateItem()
            )
        }
    }
}

@Composable
private fun CompletedDownloadsTab(
    items: List<CompletedDownloadItem>,
    onOpenVideo: (DownloadTask) -> Unit,
    onShare: (DownloadTask) -> Unit,
    onRequestDelete: (CompletedDownloadItem) -> Unit,
    onRedownload: (DownloadTask) -> Unit
) {
    if (items.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            StateMessageView(
                title = "暂无已完成的下载",
                description = "完成的 MP4 视频会自动保存至 ${MediaStoreVideoPublisher.RELATIVE_DIRECTORY}，离线随时播放。",
                icon = Icons.Rounded.DownloadDone
            )
        }
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item(key = "completed_header", contentType = "section_header") {
            SectionHeader(
                title = "离线视频",
                count = items.size,
                trailingContent = {
                    Text(
                        text = MediaStoreVideoPublisher.RELATIVE_DIRECTORY,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            )
        }

        items(
            items = items,
            key = { item -> item.task.contentId },
            contentType = { "completed_download_card" }
        ) { item ->
            CompletedDownloadCard(
                item = item,
                onOpen = {
                    if (item.isFileMissing) onRedownload(item.task) else onOpenVideo(item.task)
                },
                onShare = { onShare(item.task) },
                onDelete = { onRequestDelete(item) },
                onRedownload = { onRedownload(item.task) },
                modifier = Modifier.animateItem()
            )
        }
    }
}

@Composable
private fun DeleteCompletedDialog(
    item: CompletedDownloadItem,
    onDismiss: () -> Unit,
    onConfirmDelete: (deleteLocalFile: Boolean) -> Unit
) {
    // Default unchecked so users explicitly opt in before permanently removing a gallery MP4.
    var deleteLocalFile by remember(item.task.contentId) { mutableStateOf(false) }

    SctvConfirmDialog(
        title = "删除下载记录",
        message = item.task.title,
        confirmLabel = "删除",
        onConfirm = { onConfirmDelete(deleteLocalFile && !item.isFileMissing) },
        onDismiss = onDismiss,
        bodyContent = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = item.task.title,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )

                if (!item.isFileMissing) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(MaterialTheme.shapes.small)
                            .toggleable(
                                value = deleteLocalFile,
                                role = Role.Checkbox,
                                onValueChange = { deleteLocalFile = it }
                            )
                            .padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Checkbox(checked = deleteLocalFile, onCheckedChange = null)
                        Text(
                            text = "同时删除本地视频文件",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurface
                        )
                    }
                }
            }
        }
    )
}
