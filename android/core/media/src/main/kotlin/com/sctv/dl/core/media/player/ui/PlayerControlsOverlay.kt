package com.sctv.dl.core.media.player.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Autorenew
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.Fullscreen
import androidx.compose.material.icons.rounded.FullscreenExit
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.LockOpen
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PictureInPictureAlt
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.media.player.ActivePlaybackState
import com.sctv.dl.core.media.player.PlaybackProgress
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.SUPPORTED_PLAYBACK_SPEEDS
import com.sctv.dl.core.model.formatPlaybackSpeed
import kotlinx.coroutines.flow.StateFlow

@Composable
internal fun PortraitControlsOverlay(
    state: ActivePlaybackState,
    progressFlow: StateFlow<PlaybackProgress>,
    onBack: () -> Unit,
    onEnterPip: () -> Unit,
    onOpenPortraitMenu: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onToggleFullscreen: () -> Unit,
    onScrubbingChange: (Boolean) -> Unit,
) {
    Box(modifier = Modifier.fillMaxSize()) {
        TopScrim(modifier = Modifier.align(Alignment.TopCenter))
        BottomScrim(modifier = Modifier.align(Alignment.BottomCenter))

        Row(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 4.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = Color.White,
                )
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onEnterPip) {
                    Icon(
                        imageVector = Icons.Rounded.PictureInPictureAlt,
                        contentDescription = "画中画",
                        tint = Color.White,
                    )
                }
                IconButton(onClick = onOpenPortraitMenu) {
                    Icon(
                        imageVector = Icons.Rounded.MoreVert,
                        contentDescription = "播放设置",
                        tint = Color.White,
                    )
                }
            }
        }

        CenterPlaybackControl(
            isPlaying = state.isPlaying,
            isBuffering = state.isBuffering,
            onTogglePlayPause = onTogglePlayPause,
            modifier = Modifier.align(Alignment.Center),
        )

        PlayerTimelineRow(
            progressFlow = progressFlow,
            onSeekTo = onSeekTo,
            onScrubbingChange = onScrubbingChange,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(horizontal = 12.dp, vertical = 6.dp),
            trailing = {
                IconButton(
                    onClick = onToggleFullscreen,
                    modifier = Modifier.size(36.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Fullscreen,
                        contentDescription = "全屏播放",
                        tint = Color.White,
                    )
                }
            },
        )
    }
}

@Composable
internal fun LandscapeControlsOverlay(
    state: ActivePlaybackState,
    progressFlow: StateFlow<PlaybackProgress>,
    isLocked: Boolean,
    onToggleLock: () -> Unit,
    onBack: () -> Unit,
    onEnterPip: () -> Unit,
    onDownloadCurrent: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onNext: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onSelectQuality: (DownloadQuality) -> Unit,
    onSelectSpeed: (Float) -> Unit,
    onToggleAutoPlayNext: () -> Unit,
    onOpenEpisodesDrawer: () -> Unit,
    onToggleFullscreen: () -> Unit,
    onScrubbingChange: (Boolean) -> Unit,
    onMenuOpenCountChange: (Int) -> Unit,
) {
    var qualityMenuOpen by remember { mutableStateOf(false) }
    var speedMenuOpen by remember { mutableStateOf(false) }

    Box(modifier = Modifier.fillMaxSize()) {
        if (isLocked) {
            IconButton(
                onClick = onToggleLock,
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .displayCutoutPadding()
                    .padding(start = 16.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.58f)),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Lock,
                    contentDescription = "解锁屏幕",
                    tint = Color.White,
                )
            }
            return
        }

        TopScrim(modifier = Modifier.align(Alignment.TopCenter))
        BottomScrim(modifier = Modifier.align(Alignment.BottomCenter))

        // Top bar
        Row(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .displayCutoutPadding()
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "退出全屏",
                    tint = Color.White,
                )
            }

            Column(modifier = Modifier.weight(1f)) {
                val title = state.currentItem?.content?.title.orEmpty()
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (state.queue.size > 1 && state.currentIndex >= 0) {
                    Text(
                        text = "${state.currentIndex + 1} / ${state.queue.size}",
                        style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
                        color = Color.White.copy(alpha = 0.78f),
                    )
                }
            }

            IconButton(onClick = onEnterPip) {
                Icon(
                    imageVector = Icons.Rounded.PictureInPictureAlt,
                    contentDescription = "画中画",
                    tint = Color.White,
                )
            }

            if (state.currentItem?.isOfflineOnly != true) {
                IconButton(onClick = onDownloadCurrent) {
                    Icon(
                        imageVector = Icons.Rounded.Download,
                        contentDescription = "下载当前视频",
                        tint = Color.White,
                    )
                }
            }

            IconButton(onClick = onToggleLock) {
                Icon(
                    imageVector = Icons.Rounded.LockOpen,
                    contentDescription = "锁定屏幕",
                    tint = Color.White,
                )
            }
        }

        CenterPlaybackControl(
            isPlaying = state.isPlaying,
            isBuffering = state.isBuffering,
            onTogglePlayPause = onTogglePlayPause,
            modifier = Modifier.align(Alignment.Center),
        )

        // Bottom controls & timeline
        Column(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .displayCutoutPadding()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            PlayerTimelineRow(
                progressFlow = progressFlow,
                onSeekTo = onSeekTo,
                onScrubbingChange = onScrubbingChange,
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    IconButton(onClick = onTogglePlayPause) {
                        Icon(
                            imageVector = if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                            contentDescription = if (state.isPlaying) "暂停" else "播放",
                            tint = Color.White,
                        )
                    }

                    if (state.hasNext) {
                        IconButton(onClick = onNext) {
                            Icon(
                                imageVector = Icons.Rounded.SkipNext,
                                contentDescription = "下一集",
                                tint = Color.White,
                            )
                        }
                    }

                    OverlayChipButton(
                        label = if (state.autoPlayNext) "连播开" else "连播关",
                        highlighted = state.autoPlayNext,
                        onClick = onToggleAutoPlayNext,
                    )
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (state.hasStandardQuality) {
                        Box {
                            OverlayChipButton(
                                label = if (state.activeQuality == DownloadQuality.ORIGINAL) "原画" else "标清",
                                highlighted = false,
                                onClick = {
                                    qualityMenuOpen = true
                                    onMenuOpenCountChange(1)
                                },
                            )
                            DropdownMenu(
                                expanded = qualityMenuOpen,
                                onDismissRequest = {
                                    qualityMenuOpen = false
                                    onMenuOpenCountChange(-1)
                                },
                            ) {
                                DropdownMenuItem(
                                    text = { Text("原画") },
                                    onClick = {
                                        qualityMenuOpen = false
                                        onMenuOpenCountChange(-1)
                                        onSelectQuality(DownloadQuality.ORIGINAL)
                                    },
                                )
                                DropdownMenuItem(
                                    text = { Text("标清") },
                                    onClick = {
                                        qualityMenuOpen = false
                                        onMenuOpenCountChange(-1)
                                        onSelectQuality(DownloadQuality.STANDARD)
                                    },
                                )
                            }
                        }
                    }

                    Box {
                        OverlayChipButton(
                            label = formatPlaybackSpeed(state.speed),
                            highlighted = state.speed != 1.0f,
                            onClick = {
                                speedMenuOpen = true
                                onMenuOpenCountChange(1)
                            },
                        )
                        DropdownMenu(
                            expanded = speedMenuOpen,
                            onDismissRequest = {
                                speedMenuOpen = false
                                onMenuOpenCountChange(-1)
                            },
                        ) {
                            SUPPORTED_PLAYBACK_SPEEDS.forEach { preset ->
                                DropdownMenuItem(
                                    text = { Text(formatPlaybackSpeed(preset)) },
                                    onClick = {
                                        speedMenuOpen = false
                                        onMenuOpenCountChange(-1)
                                        onSelectSpeed(preset)
                                    },
                                )
                            }
                        }
                    }

                    if (state.queue.size > 1) {
                        OverlayChipButton(
                            label = "选集",
                            highlighted = false,
                            onClick = onOpenEpisodesDrawer,
                        )
                    }

                    IconButton(onClick = onToggleFullscreen) {
                        Icon(
                            imageVector = Icons.Rounded.FullscreenExit,
                            contentDescription = "退出全屏",
                            tint = Color.White,
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun ErrorRecoveryOverlay(
    message: String,
    onRetry: () -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.78f)),
    ) {
        IconButton(
            onClick = onBack,
            modifier = Modifier
                .align(Alignment.TopStart)
                .statusBarsPadding()
                .padding(4.dp),
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                contentDescription = "返回",
                tint = Color.White,
            )
        }

        Column(
            modifier = Modifier
                .align(Alignment.Center)
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.ErrorOutline,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.error,
                modifier = Modifier.size(36.dp),
            )
            Text(
                text = message,
                style = MaterialTheme.typography.bodyMedium,
                color = Color.White,
                textAlign = TextAlign.Center,
            )
            Spacer(modifier = Modifier.height(2.dp))
            Button(onClick = onRetry) {
                Icon(
                    imageVector = Icons.Rounded.Refresh,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
                Text(text = "重新加载", modifier = Modifier.padding(start = 6.dp))
            }
        }
    }
}

@Composable
private fun CenterPlaybackControl(
    isPlaying: Boolean,
    isBuffering: Boolean,
    onTogglePlayPause: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .size(56.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.52f))
            .clickable(enabled = !isBuffering, onClick = onTogglePlayPause),
        contentAlignment = Alignment.Center,
    ) {
        if (isBuffering) {
            CircularProgressIndicator(
                color = Color.White,
                strokeWidth = 2.5.dp,
                modifier = Modifier.size(26.dp),
            )
        } else {
            Icon(
                imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                contentDescription = if (isPlaying) "暂停" else "播放",
                tint = Color.White,
                modifier = Modifier.size(32.dp),
            )
        }
    }
}

@Composable
private fun OverlayChipButton(
    label: String,
    highlighted: Boolean,
    onClick: () -> Unit,
) {
    val container = if (highlighted) {
        MaterialTheme.colorScheme.primary.copy(alpha = 0.85f)
    } else {
        Color.White.copy(alpha = 0.16f)
    }

    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(999.dp),
        color = container,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelMedium.copy(
                fontWeight = FontWeight.Medium,
                fontFeatureSettings = "tnum",
            ),
            color = Color.White,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
        )
    }
}

@Composable
private fun TopScrim(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(92.dp)
            .background(
                Brush.verticalGradient(
                    colors = listOf(Color.Black.copy(alpha = 0.68f), Color.Transparent),
                ),
            ),
    )
}

@Composable
private fun BottomScrim(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(104.dp)
            .background(
                Brush.verticalGradient(
                    colors = listOf(Color.Transparent, Color.Black.copy(alpha = 0.74f)),
                ),
            ),
    )
}
