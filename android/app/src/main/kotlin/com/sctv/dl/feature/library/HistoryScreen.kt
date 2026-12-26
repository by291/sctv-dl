package com.sctv.dl.feature.library

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.History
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
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.isWatchCompleted
import com.sctv.dl.core.ui.component.MediaEntryCard
import com.sctv.dl.core.ui.component.SwipeToDeleteBox
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatDurationMs
import com.sctv.dl.core.ui.util.watchProgressFraction
import kotlinx.coroutines.flow.collectLatest

/**
 * Secondary detail Watch History (`观看历史`) screen built on [LibraryListScaffold],
 * [SwipeToDeleteBox], and [MediaEntryCard] with uniform `>= 95%` completion badges.
 */
@Composable
fun HistoryScreen(
    onResumeEntry: (WatchHistoryEntry) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: HistoryViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(viewModel) {
        viewModel.events.collectLatest { event ->
            snackbarHostState.currentSnackbarData?.dismiss()
            when (event) {
                is HistoryEvent.EntryDeleted -> {
                    val result = snackbarHostState.showSnackbar(
                        message = "已删除观看记录",
                        actionLabel = "撤销",
                        duration = SnackbarDuration.Short
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        viewModel.undoDelete(event.entry)
                    }
                }

                HistoryEvent.Cleared -> {
                    snackbarHostState.showSnackbar(
                        message = "已清空观看历史",
                        duration = SnackbarDuration.Short
                    )
                }
            }
        }
    }

    LibraryListScaffold(
        title = "观看历史",
        isLoaded = uiState.isLoaded,
        items = uiState.entries,
        itemKey = { entry -> entry.contentId },
        emptyTitle = "暂无观看记录",
        emptyDescription = "观看过的节目会按时间倒序保留在此，最多 100 条，方便随时续播。",
        emptyIcon = Icons.Rounded.History,
        clearDialogTitle = "清空观看历史",
        clearDialogMessage = "确定要清空全部观看历史记录吗？此操作无法撤销。",
        snackbarHostState = snackbarHostState,
        onClearAll = viewModel::clearAll,
        onBack = onBack,
        modifier = modifier
    ) { entry, itemModifier ->
        val progress = watchProgressFraction(entry.positionMs, entry.durationMs)
        val isCompleted = isWatchCompleted(entry.positionMs, entry.durationMs)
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
            isCompleted -> "已看完"

            entry.durationMs > 0L ->
                "${formatDurationMs(entry.positionMs)} / ${formatDurationMs(entry.durationMs)}"

            else -> "已观看 ${formatDurationMs(entry.positionMs)}"
        }

        SwipeToDeleteBox(
            onDismiss = { viewModel.deleteEntry(entry) },
            contentDescription = "删除记录",
            modifier = itemModifier
        ) {
            MediaEntryCard(
                title = entry.title.ifBlank { entry.programmeName },
                coverUrl = entry.coverUrl,
                seedKey = entry.programmeId,
                metadata = metadataLine,
                onClick = { onResumeEntry(entry) },
                progressFraction = progress.takeIf { it > 0f },
                progressColor = statusColor,
                statusLabel = progressLabel,
                statusColor = statusColor
            )
        }
    }
}
