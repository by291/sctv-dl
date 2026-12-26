package com.sctv.dl.feature.watch.components

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.PauseCircleOutline
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.ui.component.StatusBadge
import com.sctv.dl.core.ui.motion.SctvMotion
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatBytes
import com.sctv.dl.feature.watch.WatchUiState

/**
 * Online episode title, broadcast edition metadata, and equal-width three-button action bar
 * (`下载` / `收藏` / `分享`) rendered directly beneath the video player.
 */
@Composable
fun OnlineEpisodeHeaderAndActions(
    uiState: WatchUiState,
    currentDownloadTask: DownloadTask?,
    onDownloadCurrent: () -> Unit,
    onToggleBookmarkCurrent: () -> Unit,
    onShareCurrent: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val hapticFeedback = LocalHapticFeedback.current

    Column(modifier = modifier.fillMaxWidth()) {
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
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }

        Spacer(modifier = Modifier.height(14.dp))

        // Equal-width buttons guarantee toggling `收藏` <-> `已收藏` never shifts neighboring controls.
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DownloadActionButton(
                task = currentDownloadTask,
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

/**
 * Offline clip headline, file size pill, share trigger, and link to switch into online programme
 * browsing when viewing a downloaded video in zero-network offline mode.
 */
@Composable
fun OfflineClipMetadataSection(
    task: DownloadTask?,
    onShare: () -> Unit,
    onSwitchToOnlineProgramme: (programmeId: String, dateId: String?, videoId: String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val extraColors = SctvTheme.extraColors
    val displayBytes = task?.let { it.totalBytes.takeIf { size -> size > 0L } ?: it.downloadedBytes } ?: 0L

    Column(modifier = modifier.fillMaxWidth()) {
        ExpandableWatchTitle(title = task?.title ?: "离线视频")

        if (task != null) {
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = listOfNotNull(
                    task.programmeName.takeIf { it.isNotBlank() },
                    task.broadcastDate?.takeIf { it.isNotBlank() },
                ).joinToString(" · "),
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            Spacer(modifier = Modifier.height(10.dp))

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                StatusBadge(
                    label = "已离线 · ${formatBytes(displayBytes)}",
                    icon = Icons.Rounded.DownloadDone,
                    contentColor = extraColors.statusSuccess,
                    containerColor = extraColors.statusSuccessContainer,
                )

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
                imageVector = if (isSaved) Icons.Rounded.Bookmark else Icons.Rounded.BookmarkBorder,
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
                style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = "tnum"),
                color = contentColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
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
