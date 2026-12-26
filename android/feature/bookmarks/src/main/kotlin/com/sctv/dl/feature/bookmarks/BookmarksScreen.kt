package com.sctv.dl.feature.bookmarks

import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.BookmarkRemove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.designsystem.util.formatDurationMs
import com.sctv.dl.core.designsystem.util.watchProgressFraction
import com.sctv.dl.core.model.SavedVideoEntry
import kotlinx.coroutines.flow.collectLatest

private const val WATCH_COMPLETION_RATIO = 0.95f

/**
 * Top-level Bookmarks (`我的收藏`) destination displaying saved videos in reverse chronological
 * order with linked watch progress overlays, swipe-to-unbookmark with `撤销` snackbar recovery,
 * and confirmed bulk clearing.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookmarksScreen(
    onOpenBookmark: (SavedVideoEntry) -> Unit,
    isVisible: Boolean = true,
    modifier: Modifier = Modifier,
    viewModel: BookmarksViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    var showClearDialog by remember { mutableStateOf(false) }

    LaunchedEffect(viewModel, isVisible) {
        viewModel.setVisible(isVisible)
    }

    LaunchedEffect(viewModel) {
        viewModel.events.collectLatest { event ->
            // Dismiss any active snackbar so rapid swipes always offer Undo for the newest removal.
            snackbarHostState.currentSnackbarData?.dismiss()
            when (event) {
                is BookmarksEvent.EntryRemoved -> {
                    val result = snackbarHostState.showSnackbar(
                        message = "已取消收藏",
                        actionLabel = "撤销",
                        duration = SnackbarDuration.Short,
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        viewModel.undoRemove(event.entry)
                    }
                }

                BookmarksEvent.Cleared -> {
                    snackbarHostState.showSnackbar(
                        message = "已清空我的收藏",
                        duration = SnackbarDuration.Short,
                    )
                }
            }
        }
    }

    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text(text = "我的收藏") },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background,
                ),
                actions = {
                    if (uiState.items.isNotEmpty()) {
                        TextButton(onClick = { showClearDialog = true }) {
                            Text(text = "清空")
                        }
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
            when {
                !uiState.isLoaded -> Unit

                uiState.items.isEmpty() -> {
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center,
                    ) {
                        StateMessageView(
                            title = "暂无收藏视频",
                            description = "在播放页点击收藏按钮，即可保存视频方便随时回看。",
                            icon = Icons.Rounded.BookmarkBorder,
                        )
                    }
                }

                else -> {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxSize()
                            .widthIn(max = 840.dp),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        items(
                            items = uiState.items,
                            key = { item -> item.entry.contentId },
                        ) { item ->
                            SwipeableBookmarkItem(
                                item = item,
                                onOpen = { onOpenBookmark(item.entry) },
                                onDismiss = { viewModel.removeEntry(item.entry) },
                                modifier = Modifier.animateItem(
                                    fadeInSpec = tween(
                                        durationMillis = 180,
                                        easing = LinearOutSlowInEasing,
                                    ),
                                    fadeOutSpec = tween(
                                        durationMillis = 120,
                                        easing = FastOutLinearInEasing,
                                    ),
                                    placementSpec = SctvMotion.spatialSpring(),
                                ),
                            )
                        }
                    }
                }
            }
        }
    }

    if (showClearDialog) {
        AlertDialog(
            onDismissRequest = { showClearDialog = false },
            title = { Text(text = "清空我的收藏") },
            text = {
                Text(text = "确定要清空全部收藏视频吗？此操作无法撤销。")
            },
            dismissButton = {
                TextButton(onClick = { showClearDialog = false }) {
                    Text(text = "取消")
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        showClearDialog = false
                        viewModel.clearAll()
                    },
                ) {
                    Text(
                        text = "清空",
                        color = SctvTheme.extraColors.statusDanger,
                    )
                }
            },
        )
    }
}

@Composable
private fun SwipeableBookmarkItem(
    item: BookmarkListItem,
    onOpen: () -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val dismissState = rememberSwipeToDismissBoxState()

    // Trigger removal only once the swipe settles into EndToStart to avoid mutating DB mid-drag.
    LaunchedEffect(dismissState.currentValue) {
        if (dismissState.currentValue == SwipeToDismissBoxValue.EndToStart) {
            onDismiss()
        }
    }

    SwipeToDismissBox(
        state = dismissState,
        enableDismissFromStartToEnd = false,
        enableDismissFromEndToStart = true,
        modifier = modifier,
        backgroundContent = {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clip(MaterialTheme.shapes.large)
                    .background(MaterialTheme.colorScheme.errorContainer)
                    .padding(horizontal = 20.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                Icon(
                    imageVector = Icons.Rounded.BookmarkRemove,
                    contentDescription = "取消收藏",
                    tint = MaterialTheme.colorScheme.onErrorContainer,
                )
            }
        },
        content = {
            BookmarkEntryCard(
                item = item,
                onClick = onOpen,
            )
        },
    )
}

@Composable
private fun BookmarkEntryCard(
    item: BookmarkListItem,
    onClick: () -> Unit,
) {
    val entry = item.entry
    val history = item.watchHistory
    val progress = history?.let { watchProgressFraction(it.positionMs, it.durationMs) } ?: 0f
    val isCompleted = history != null && history.durationMs > 0L && progress >= WATCH_COMPLETION_RATIO

    val metadataLine = listOfNotNull(
        entry.programmeName.takeIf(String::isNotBlank),
        entry.broadcastDate?.takeIf(String::isNotBlank),
    ).joinToString(" · ")

    val progressLabel = when {
        history == null -> null
        isCompleted -> "已看完"
        history.durationMs > 0L && history.positionMs > 0L ->
            "${formatDurationMs(history.positionMs)} / ${formatDurationMs(history.durationMs)}"
        history.positionMs > 0L -> "已观看 ${formatDurationMs(history.positionMs)}"
        else -> null
    }

    Surface(
        onClick = onClick,
        shape = MaterialTheme.shapes.large,
        color = MaterialTheme.colorScheme.surfaceContainer,
        border = BorderStroke(1.dp, SctvTheme.extraColors.borderSubtle),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(
                modifier = Modifier
                    .width(128.dp)
                    .clip(MaterialTheme.shapes.medium),
            ) {
                PosterImage(
                    url = entry.coverUrl,
                    title = entry.title.ifBlank { entry.programmeName },
                    seedKey = entry.programmeId,
                    cornerRadius = 10.dp,
                    aspectRatio = 16f / 9f,
                    compact = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                if (progress > 0f) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.BottomStart)
                            .fillMaxWidth()
                            .height(3.dp)
                            .background(Color.Black.copy(alpha = 0.45f)),
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth(progress)
                                .fillMaxHeight()
                                .background(
                                    if (isCompleted) {
                                        SctvTheme.extraColors.statusSuccess
                                    } else {
                                        MaterialTheme.colorScheme.primary
                                    },
                                ),
                        )
                    }
                }
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = entry.title.ifBlank { entry.programmeName },
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )

                if (metadataLine.isNotBlank()) {
                    Text(
                        text = metadataLine,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                if (progressLabel != null) {
                    Text(
                        text = progressLabel,
                        style = MaterialTheme.typography.labelMedium.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = if (isCompleted) {
                            SctvTheme.extraColors.statusSuccess
                        } else {
                            MaterialTheme.colorScheme.primary
                        },
                        maxLines = 1,
                    )
                }
            }
        }
    }
}
