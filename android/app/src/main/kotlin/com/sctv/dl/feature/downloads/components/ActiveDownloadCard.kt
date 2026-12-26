package com.sctv.dl.feature.downloads.components

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.ui.component.PosterImage
import com.sctv.dl.core.ui.component.SctvCard
import com.sctv.dl.core.ui.component.StatusBadge
import com.sctv.dl.core.ui.component.toBadgeStyle
import com.sctv.dl.core.ui.motion.SctvMotion
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatBytes
import com.sctv.dl.core.ui.util.formatSpeed

/**
 * Active download transfer card rendered inside the `正在下载` segment with live byte progress,
 * smoothed speed metrics, shared [StatusBadge], and pause/resume/cancel/retry controls.
 */
@Composable
fun ActiveDownloadCard(
    task: DownloadTask,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onCancel: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier
) {
    val extraColors = SctvTheme.extraColors
    val badgeStyle = task.status.toBadgeStyle(
        extraColors = extraColors,
        neutralContent = MaterialTheme.colorScheme.onSurfaceVariant,
        neutralContainer = MaterialTheme.colorScheme.surfaceContainerHigh
    )

    val totalKnown = task.totalBytes > 0L
    val progressFraction = if (totalKnown) {
        (task.downloadedBytes.toDouble() / task.totalBytes.toDouble()).toFloat().coerceIn(0f, 1f)
    } else {
        0f
    }
    val transferText = buildTransferMetricsText(task)

    SctvCard(modifier = modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                PosterImage(
                    url = task.coverUrl,
                    title = task.title,
                    seedKey = task.programmeId,
                    cornerRadius = 10.dp,
                    aspectRatio = 16f / 9f,
                    compact = true,
                    modifier = Modifier.width(104.dp)
                )

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = task.title,
                        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        StatusBadge(
                            label = badgeStyle.label,
                            contentColor = badgeStyle.contentColor,
                            containerColor = badgeStyle.containerColor
                        )
                        Text(
                            text = task.programmeName,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }

            if (task.status == DownloadStatus.DOWNLOADING && !totalKnown) {
                LinearProgressIndicator(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(6.dp)
                        .clip(CircleShape)
                )
            } else {
                val animatedProgress by animateFloatAsState(
                    targetValue = progressFraction,
                    animationSpec = SctvMotion.effectsSpring(visibilityThreshold = 0.001f),
                    label = "download_progress"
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
                        .clip(CircleShape)
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = transferText,
                        style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    val errorText = task.errorMessage?.takeIf(String::isNotBlank)
                    if (task.status == DownloadStatus.FAILED && errorText != null) {
                        Text(
                            text = errorText,
                            style = MaterialTheme.typography.bodySmall,
                            color = extraColors.statusDanger,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }

                ActiveDownloadActions(
                    status = task.status,
                    onPause = onPause,
                    onResume = onResume,
                    onCancel = onCancel,
                    onRetry = onRetry
                )
            }
        }
    }
}

@Composable
private fun ActiveDownloadActions(
    status: DownloadStatus,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onCancel: () -> Unit,
    onRetry: () -> Unit
) {
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        when (status) {
            DownloadStatus.DOWNLOADING,
            DownloadStatus.QUEUED
            -> {
                IconButton(onClick = onPause) {
                    Icon(imageVector = Icons.Rounded.Pause, contentDescription = "暂停下载")
                }
                IconButton(onClick = onCancel) {
                    Icon(imageVector = Icons.Rounded.Close, contentDescription = "取消下载")
                }
            }

            DownloadStatus.PAUSED -> {
                IconButton(onClick = onResume) {
                    Icon(imageVector = Icons.Rounded.PlayArrow, contentDescription = "继续下载")
                }
                IconButton(onClick = onCancel) {
                    Icon(imageVector = Icons.Rounded.Close, contentDescription = "取消下载")
                }
            }

            DownloadStatus.FAILED -> {
                IconButton(onClick = onRetry) {
                    Icon(imageVector = Icons.Rounded.Refresh, contentDescription = "重试下载")
                }
                IconButton(onClick = onCancel) {
                    Icon(imageVector = Icons.Rounded.Close, contentDescription = "取消下载")
                }
            }

            DownloadStatus.CANCELED -> {
                IconButton(onClick = onRetry) {
                    Icon(imageVector = Icons.Rounded.Refresh, contentDescription = "重新下载")
                }
            }

            DownloadStatus.COMPLETED -> Unit
        }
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
