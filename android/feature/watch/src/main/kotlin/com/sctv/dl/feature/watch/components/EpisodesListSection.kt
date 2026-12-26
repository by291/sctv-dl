package com.sctv.dl.feature.watch.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Block
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.Downloading
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.PauseCircleOutline
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.designsystem.util.formatBytes
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent

/**
 * Header row for the `本期节目` list exposing batch-download entry (`批量下载`) in normal mode
 * and `全选` / `取消全选` + `取消` actions while contextual multi-select is active.
 */
@Composable
fun EpisodesSectionHeader(
    episodeCount: Int,
    hasPlayableEpisodes: Boolean,
    isBatchMode: Boolean,
    isAllPlayableSelected: Boolean,
    onEnterBatchMode: () -> Unit,
    onToggleSelectAllPlayable: () -> Unit,
    onExitBatchMode: () -> Unit,
    modifier: Modifier = Modifier,
) {
    SectionHeader(
        title = "本期节目",
        count = episodeCount,
        actionLabel = if (!isBatchMode && hasPlayableEpisodes) "批量下载" else null,
        onActionClick = if (!isBatchMode && hasPlayableEpisodes) onEnterBatchMode else null,
        trailingContent = if (isBatchMode) {
            {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    TextButton(
                        onClick = onToggleSelectAllPlayable,
                        enabled = hasPlayableEpisodes,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp),
                    ) {
                        Text(
                            text = if (isAllPlayableSelected) "取消全选" else "全选",
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                    TextButton(
                        onClick = onExitBatchMode,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp),
                    ) {
                        Text(
                            text = "取消",
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                }
            }
        } else {
            null
        },
        modifier = modifier,
    )
}

/**
 * Single episode row supporting playback selection, live download status badges, disabled styling
 * for unplayable historical entries, and haptic long-press entry into contextual batch selection.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun EpisodeListRow(
    content: ProgrammeContent,
    isActive: Boolean,
    isBatchMode: Boolean,
    isSelected: Boolean,
    downloadTask: DownloadTask?,
    onPlay: () -> Unit,
    onLongPressBatch: () -> Unit,
    onToggleSelect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val haptics = LocalHapticFeedback.current
    val extraColors = SctvTheme.extraColors
    val isLocallyCompleted = downloadTask?.status == DownloadStatus.COMPLETED
    val canPlay = content.playable || isLocallyCompleted
    val canSelectForBatch = content.playable

    val containerColor by animateColorAsState(
        targetValue = when {
            isBatchMode && isSelected -> MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f)
            isActive -> MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.35f)
            else -> MaterialTheme.colorScheme.surfaceContainerLow
        },
        animationSpec = SctvMotion.effectsSpring(),
        label = "episode_row_container",
    )
    val titleColor by animateColorAsState(
        targetValue = if (isActive) {
            MaterialTheme.colorScheme.primary
        } else {
            MaterialTheme.colorScheme.onSurface
        },
        animationSpec = SctvMotion.effectsSpring(),
        label = "episode_row_title",
    )

    Surface(
        shape = RoundedCornerShape(12.dp),
        color = containerColor,
        modifier = modifier
            .fillMaxWidth()
            .alpha(if (canPlay) 1f else 0.52f),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(
                    enabled = if (isBatchMode) canSelectForBatch else canPlay,
                    onClick = {
                        if (isBatchMode) {
                            onToggleSelect()
                        } else {
                            onPlay()
                        }
                    },
                    onLongClick = {
                        if (canSelectForBatch && !isBatchMode) {
                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                            onLongPressBatch()
                        }
                    },
                )
                .padding(horizontal = 10.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AnimatedVisibility(
                visible = isBatchMode,
                enter = expandHorizontally(animationSpec = SctvMotion.spatialSpring()) +
                    fadeIn(animationSpec = SctvMotion.effectsSpring()),
                exit = shrinkHorizontally(animationSpec = SctvMotion.spatialSpring()) +
                    fadeOut(animationSpec = SctvMotion.effectsSpring()),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(
                        checked = isSelected,
                        enabled = canSelectForBatch,
                        onCheckedChange = { if (canSelectForBatch) onToggleSelect() },
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                }
            }

            Box {
                PosterImage(
                    url = content.coverUrl,
                    title = content.title,
                    seedKey = content.id,
                    cornerRadius = 8.dp,
                    aspectRatio = 16f / 9f,
                    compact = true,
                    modifier = Modifier.width(104.dp),
                )
            }

            Spacer(modifier = Modifier.width(12.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = content.title,
                    style = MaterialTheme.typography.bodyMedium.copy(
                        fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Medium,
                    ),
                    color = titleColor,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )

                Spacer(modifier = Modifier.height(6.dp))

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (isActive) {
                        StatusChip(
                            label = "播放中",
                            icon = Icons.Rounded.GraphicEq,
                            tint = MaterialTheme.colorScheme.primary,
                            container = MaterialTheme.colorScheme.primaryContainer,
                        )
                    }

                    when {
                        !content.playable && !isLocallyCompleted -> StatusChip(
                            label = "不可播放",
                            icon = Icons.Rounded.Block,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            container = MaterialTheme.colorScheme.surfaceContainerHigh,
                        )

                        downloadTask?.status == DownloadStatus.COMPLETED -> StatusChip(
                            label = "已下载",
                            icon = Icons.Rounded.CheckCircle,
                            tint = extraColors.statusSuccess,
                            container = extraColors.statusSuccessContainer,
                        )

                        downloadTask?.status == DownloadStatus.DOWNLOADING -> {
                            val pct = downloadProgressPercent(downloadTask)
                            StatusChip(
                                label = if (pct != null) "下载中 $pct%" else "下载中",
                                icon = Icons.Rounded.Downloading,
                                tint = extraColors.statusInfo,
                                container = extraColors.statusInfoContainer,
                            )
                        }

                        downloadTask?.status == DownloadStatus.QUEUED -> StatusChip(
                            label = "等待中",
                            icon = Icons.Rounded.Downloading,
                            tint = extraColors.statusInfo,
                            container = extraColors.statusInfoContainer,
                        )

                        downloadTask?.status == DownloadStatus.PAUSED -> StatusChip(
                            label = "已暂停",
                            icon = Icons.Rounded.PauseCircleOutline,
                            tint = extraColors.statusWarning,
                            container = extraColors.statusWarningContainer,
                        )
                    }

                    content.pubTime?.takeIf { it.isNotBlank() }?.let { pubTime ->
                        Text(
                            text = pubTime,
                            style = MaterialTheme.typography.labelSmall.copy(
                                fontFeatureSettings = "tnum",
                            ),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

/**
 * Queue row shown in dedicated offline mode (`已下载视频`).
 */
@Composable
fun OfflineQueueRow(
    task: DownloadTask,
    isActive: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val extraColors = SctvTheme.extraColors
    val displayBytes = task.totalBytes.takeIf { it > 0L } ?: task.downloadedBytes

    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(12.dp),
        color = if (isActive) {
            MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.35f)
        } else {
            MaterialTheme.colorScheme.surfaceContainerLow
        },
        modifier = modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PosterImage(
                url = task.coverUrl,
                title = task.title,
                seedKey = task.contentId,
                cornerRadius = 8.dp,
                aspectRatio = 16f / 9f,
                compact = true,
                modifier = Modifier.width(104.dp),
            )

            Spacer(modifier = Modifier.width(12.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = task.title,
                    style = MaterialTheme.typography.bodyMedium.copy(
                        fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Medium,
                    ),
                    color = if (isActive) {
                        MaterialTheme.colorScheme.primary
                    } else {
                        MaterialTheme.colorScheme.onSurface
                    },
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )

                Spacer(modifier = Modifier.height(6.dp))

                Text(
                    text = listOfNotNull(
                        task.programmeName.takeIf { it.isNotBlank() },
                        task.broadcastDate?.takeIf { it.isNotBlank() },
                    ).joinToString(" · "),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                Spacer(modifier = Modifier.height(4.dp))

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (isActive) {
                        StatusChip(
                            label = "播放中",
                            icon = Icons.Rounded.GraphicEq,
                            tint = MaterialTheme.colorScheme.primary,
                            container = MaterialTheme.colorScheme.primaryContainer,
                        )
                    }
                    StatusChip(
                        label = "已离线 · ${formatBytes(displayBytes)}",
                        icon = Icons.Rounded.DownloadDone,
                        tint = extraColors.statusSuccess,
                        container = extraColors.statusSuccessContainer,
                    )
                }
            }
        }
    }
}

@Composable
private fun StatusChip(
    label: String,
    icon: ImageVector,
    tint: Color,
    container: Color,
) {
    Surface(
        shape = RoundedCornerShape(6.dp),
        color = container,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = tint,
                modifier = Modifier.size(12.dp),
            )
            Text(
                text = label,
                style = MaterialTheme.typography.labelSmall.copy(
                    fontFeatureSettings = "tnum",
                ),
                color = tint,
                maxLines = 1,
            )
        }
    }
}

/** Computes a safe integer download percentage in `0..100`, or `null` when length is unknown. */
internal fun downloadProgressPercent(task: DownloadTask): Int? {
    if (task.totalBytes <= 0L) {
        return null
    }
    return ((task.downloadedBytes.toDouble() / task.totalBytes.toDouble()) * 100.0)
        .toInt()
        .coerceIn(0, 100)
}
