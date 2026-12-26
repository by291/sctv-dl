package com.sctv.dl.feature.watch.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatBytes

/**
 * Right-side overlay drawer displayed during landscape fullscreen playback so users can switch
 * clips within the current edition or offline queue without leaving fullscreen.
 *
 * Uses [SctvTheme] in dark mode (`ThemeMode.DARK`) so surface, text, divider, and accent colors
 * always come from the Material 3 design tokens rather than hardcoded hex colors.
 */
@Composable
fun LandscapeEpisodesDrawer(
    visible: Boolean,
    isOfflineMode: Boolean,
    activeContentId: String?,
    contents: List<ProgrammeContent>,
    offlineTasks: List<DownloadTask>,
    downloadTasksByContentId: Map<String, DownloadTask>,
    onSelectOnlineEpisode: (ProgrammeContent) -> Unit,
    onSelectOfflineContent: (String) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()

    LaunchedEffect(visible, activeContentId, isOfflineMode) {
        if (!visible || activeContentId == null) return@LaunchedEffect
        val targetIndex = if (isOfflineMode) {
            offlineTasks.indexOfFirst { it.contentId == activeContentId }
        } else {
            contents.indexOfFirst { it.id == activeContentId }
        }
        if (targetIndex >= 0) {
            listState.scrollToItem(targetIndex)
        }
    }

    SctvTheme(themeMode = ThemeMode.DARK, useDynamicColor = false) {
        val colorScheme = MaterialTheme.colorScheme
        val cinemaStage = SctvTheme.extraColors.cinemaStage

        Box(modifier = modifier.fillMaxSize()) {
            AnimatedVisibility(
                visible = visible,
                enter = fadeIn(),
                exit = fadeOut(),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(cinemaStage.copy(alpha = 0.45f))
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            onClick = onDismiss,
                        ),
                )
            }

            AnimatedVisibility(
                visible = visible,
                enter = slideInHorizontally(initialOffsetX = { it }) + fadeIn(),
                exit = slideOutHorizontally(targetOffsetX = { it }) + fadeOut(),
                modifier = Modifier.align(Alignment.CenterEnd),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxHeight()
                        .fillMaxWidth(0.42f)
                        .widthIn(min = 260.dp, max = 380.dp)
                        .background(colorScheme.surfaceContainerLow.copy(alpha = 0.94f))
                        .windowInsetsPadding(WindowInsets.displayCutout)
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        val title = if (isOfflineMode) "已下载视频" else "选集"
                        val count = if (isOfflineMode) offlineTasks.size else contents.size
                        Text(
                            text = "$title ($count)",
                            style = MaterialTheme.typography.titleSmall.copy(
                                fontWeight = FontWeight.SemiBold,
                            ),
                            color = colorScheme.onSurface,
                        )
                        IconButton(onClick = onDismiss) {
                            Icon(
                                imageVector = Icons.Rounded.Close,
                                contentDescription = "关闭选集",
                                tint = colorScheme.onSurface,
                            )
                        }
                    }

                    HorizontalDivider(color = colorScheme.outlineVariant)

                    LazyColumn(
                        state = listState,
                        contentPadding = PaddingValues(vertical = 10.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        if (isOfflineMode) {
                            itemsIndexed(
                                items = offlineTasks,
                                key = { _, task -> task.contentId },
                            ) { index, task ->
                                val isActive = task.contentId == activeContentId
                                val bytes = task.totalBytes.takeIf { it > 0L } ?: task.downloadedBytes
                                DrawerItemCard(
                                    index = index + 1,
                                    title = task.title,
                                    subtitle = listOfNotNull(
                                        task.programmeName.takeIf { it.isNotBlank() },
                                        formatBytes(bytes),
                                    ).joinToString(" · "),
                                    isActive = isActive,
                                    enabled = true,
                                    onClick = {
                                        onSelectOfflineContent(task.contentId)
                                        onDismiss()
                                    },
                                )
                            }
                        } else {
                            itemsIndexed(
                                items = contents,
                                key = { _, content -> content.id },
                            ) { index, content ->
                                val isActive = content.id == activeContentId
                                val isDownloaded =
                                    downloadTasksByContentId[content.id]?.status == DownloadStatus.COMPLETED
                                val enabled = content.playable || isDownloaded
                                DrawerItemCard(
                                    index = index + 1,
                                    title = content.title,
                                    subtitle = when {
                                        isDownloaded -> "已下载"
                                        !content.playable -> "暂不可播放"
                                        else -> content.pubTime
                                    },
                                    isActive = isActive,
                                    enabled = enabled,
                                    onClick = {
                                        onSelectOnlineEpisode(content)
                                        onDismiss()
                                    },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DrawerItemCard(
    index: Int,
    title: String,
    subtitle: String?,
    isActive: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val colorScheme = MaterialTheme.colorScheme
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(10.dp),
        color = if (isActive) {
            colorScheme.primaryContainer.copy(alpha = 0.45f)
        } else {
            colorScheme.surfaceContainerHigh.copy(alpha = 0.72f)
        },
        modifier = Modifier
            .fillMaxWidth()
            .alpha(if (enabled) 1f else 0.48f),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (isActive) {
                Icon(
                    imageVector = Icons.Rounded.GraphicEq,
                    contentDescription = "播放中",
                    tint = colorScheme.primary,
                    modifier = Modifier.size(16.dp),
                )
            } else {
                Text(
                    text = index.toString().padStart(2, '0'),
                    style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"),
                    color = colorScheme.onSurfaceVariant,
                )
            }

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.bodySmall.copy(
                        fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Normal,
                    ),
                    color = if (isActive) colorScheme.primary else colorScheme.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (!subtitle.isNullOrBlank()) {
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.labelSmall,
                        color = colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}
