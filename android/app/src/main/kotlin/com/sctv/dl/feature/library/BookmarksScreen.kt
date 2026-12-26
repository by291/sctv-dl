package com.sctv.dl.feature.library

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.isWatchCompleted
import com.sctv.dl.core.ui.component.MediaEntryCard
import com.sctv.dl.core.ui.component.SwipeToDeleteBox
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatDurationMs
import com.sctv.dl.core.ui.util.watchProgressFraction
import kotlinx.coroutines.flow.collectLatest

/**
 * Top-level Bookmarks (`我的收藏`) destination built on [LibraryListScaffold], [SwipeToDeleteBox],
 * and [MediaEntryCard] with unified `>= 95%` completion badges.
 */
@Composable
fun BookmarksScreen(
    onOpenBookmark: (SavedVideoEntry) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: BookmarksViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(viewModel) {
        viewModel.events.collectLatest { event ->
            snackbarHostState.currentSnackbarData?.dismiss()
            when (event) {
                is BookmarksEvent.EntryRemoved -> {
                    val result = snackbarHostState.showSnackbar(
                        message = "已取消收藏",
                        actionLabel = "撤销",
                        duration = SnackbarDuration.Short
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        viewModel.undoRemove(event.entry)
                    }
                }

                BookmarksEvent.Cleared -> {
                    snackbarHostState.showSnackbar(
                        message = "已清空我的收藏",
                        duration = SnackbarDuration.Short
                    )
                }
            }
        }
    }

    LibraryListScaffold(
        title = "我的收藏",
        isLoaded = uiState.isLoaded,
        items = uiState.items,
        itemKey = { item -> item.entry.contentId },
        emptyTitle = "暂无收藏视频",
        emptyDescription = "在播放页点击收藏按钮，即可保存视频方便随时回看。",
        emptyIcon = Icons.Rounded.BookmarkBorder,
        clearDialogTitle = "清空我的收藏",
        clearDialogMessage = "确定要清空全部收藏视频吗？此操作无法撤销。",
        snackbarHostState = snackbarHostState,
        onClearAll = viewModel::clearAll,
        modifier = modifier
    ) { item, itemModifier ->
        val entry = item.entry
        val history = item.watchHistory
        val progress = history?.let { watchProgressFraction(it.positionMs, it.durationMs) } ?: 0f
        val isCompleted = history != null && isWatchCompleted(history.positionMs, history.durationMs)
        val statusColor = if (isCompleted) {
            SctvTheme.extraColors.statusSuccess
        } else {
            MaterialTheme.colorScheme.primary
        }

        val metadataLine = listOfNotNull(
            entry.programmeName.takeIf(String::isNotBlank),
            entry.broadcastDate?.takeIf(String::isNotBlank)
        ).joinToString(" · ")

        val progressLabel = when {
            history == null -> null

            isCompleted -> "已看完"

            history.durationMs > 0L && history.positionMs > 0L ->
                "${formatDurationMs(history.positionMs)} / ${formatDurationMs(history.durationMs)}"

            history.positionMs > 0L -> "已观看 ${formatDurationMs(history.positionMs)}"

            else -> null
        }

        SwipeToDeleteBox(
            onDismiss = { viewModel.removeEntry(entry) },
            contentDescription = "取消收藏",
            modifier = itemModifier
        ) {
            MediaEntryCard(
                title = entry.title.ifBlank { entry.programmeName },
                coverUrl = entry.coverUrl,
                seedKey = entry.programmeId,
                metadata = metadataLine,
                onClick = { onOpenBookmark(entry) },
                progressFraction = progress.takeIf { it > 0f },
                progressColor = statusColor,
                statusLabel = progressLabel,
                statusColor = statusColor
            )
        }
    }
}
