package com.sctv.dl.core.player.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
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
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SliderState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.compose.PlayerSurface
import androidx.media3.ui.compose.SURFACE_TYPE_TEXTURE_VIEW
import androidx.media3.ui.compose.modifiers.resizeWithContentScale
import androidx.media3.ui.compose.state.rememberPresentationState
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.designsystem.util.formatDurationMs
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.player.ActivePlaybackState
import com.sctv.dl.core.player.PlaybackProgress
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow

private const val CONTROLS_AUTO_HIDE_MS = 3_500L
private val PLAYBACK_SPEED_OPTIONS = listOf(0.75f, 1.0f, 1.25f, 1.5f, 2.0f)

/**
 * Cinema-stage video player built on Media3 Compose [PlayerSurface] (`SURFACE_TYPE_TEXTURE_VIEW`)
 * with distinct overlays for PiP, portrait, and landscape fullscreen modes.
 *
 * - **PiP (`isInPipMode = true`)**: hides all chrome and gesture handlers so the system window
 *   shows pure video.
 * - **Portrait (`isLandscapeFullscreen = false`)**: minimal overlay (`返回`, `PiP`, `⋮`, center
 *   Play/Pause, bottom SeekBar + elapsed/total time + `全屏`).
 * - **Landscape Fullscreen (`isLandscapeFullscreen = true`)**: expanded top/bottom chrome with
 *   title + episode index, `PiP`, `下载`, `锁屏`, `下一集`, `连播`, `原画/标清`, `倍速`, `选集`,
 *   `退出全屏`, and [PlayerGestureOverlay] (all gestures gated when screen lock is active).
 */
@androidx.annotation.OptIn(UnstableApi::class)
@Composable
fun SctvVideoPlayer(
    player: Player?,
    state: ActivePlaybackState,
    progressFlow: StateFlow<PlaybackProgress>,
    isLandscapeFullscreen: Boolean,
    isInPipMode: Boolean,
    onBack: () -> Unit,
    onToggleFullscreen: () -> Unit,
    onEnterPip: () -> Unit,
    onOpenPortraitMenu: () -> Unit,
    onOpenEpisodesDrawer: () -> Unit,
    onDownloadCurrent: () -> Unit,
    onSelectQuality: (DownloadQuality) -> Unit,
    onSelectSpeed: (Float) -> Unit,
    onToggleAutoPlayNext: () -> Unit,
    onNext: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
    attachVideoSurface: Boolean = true,
    onTogglePlayPause: () -> Unit = {
        player?.let { if (it.isPlaying) it.pause() else it.play() }
    },
    onSeekTo: (Long) -> Unit = { positionMs ->
        player?.seekTo(positionMs.coerceAtLeast(0L))
    },
    onSeekBy: (Long) -> Unit = { deltaMs ->
        player?.let { p ->
            val duration = p.duration.takeIf { it > 0L } ?: Long.MAX_VALUE
            p.seekTo((p.currentPosition + deltaMs).coerceIn(0L, duration))
        }
    },
    onTempSpeedChange: ((Float?) -> Unit)? = null,
) {
    val cinemaStage = SctvTheme.extraColors.cinemaStage
    var controlsVisible by remember { mutableStateOf(true) }
    var isLocked by remember { mutableStateOf(false) }
    var isScrubbing by remember { mutableStateOf(false) }
    var openMenuCount by remember { mutableStateOf(0) }
    var preHoldSpeed by remember { mutableStateOf<Float?>(null) }

    val handleTempSpeedChange: (Float?) -> Unit = { overrideSpeed ->
        if (onTempSpeedChange != null) {
            onTempSpeedChange(overrideSpeed)
        } else if (overrideSpeed != null) {
            if (preHoldSpeed == null) {
                preHoldSpeed = state.speed
            }
            player?.setPlaybackSpeed(overrideSpeed)
        } else {
            val restoreSpeed = preHoldSpeed ?: state.speed
            preHoldSpeed = null
            player?.setPlaybackSpeed(restoreSpeed)
        }
    }

    LaunchedEffect(isLandscapeFullscreen) {
        if (!isLandscapeFullscreen) {
            isLocked = false
        }
        controlsVisible = true
    }

    // Prevent stale menu/scrub flags from disabling auto-hide after mode, lock, or error transitions.
    LaunchedEffect(isLandscapeFullscreen, isLocked, state.errorMessage != null) {
        openMenuCount = 0
        isScrubbing = false
    }

    // Auto-hide chrome during uninterrupted playback while keeping it visible on pause/error/menus.
    LaunchedEffect(
        controlsVisible,
        state.isPlaying,
        state.isBuffering,
        state.errorMessage,
        isScrubbing,
        openMenuCount,
        isInPipMode,
    ) {
        if (
            !isInPipMode &&
            controlsVisible &&
            state.isPlaying &&
            !state.isBuffering &&
            state.errorMessage == null &&
            !isScrubbing &&
            openMenuCount == 0
        ) {
            delay(CONTROLS_AUTO_HIDE_MS)
            controlsVisible = false
        }
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(cinemaStage),
    ) {
        VideoSurfaceLayer(
            player = player,
            backdropColor = cinemaStage,
            attachVideoSurface = attachVideoSurface,
            modifier = Modifier.fillMaxSize(),
        )

        if (isInPipMode) {
            return@Box
        }

        // Layer gesture / tap handling behind interactive overlay controls.
        if (isLandscapeFullscreen && state.errorMessage == null) {
            PlayerGestureOverlay(
                positionProvider = { progressFlow.value.positionMs },
                durationProvider = { progressFlow.value.durationMs },
                isLocked = isLocked,
                onToggleControls = { controlsVisible = !controlsVisible },
                onSeekTo = onSeekTo,
                onSeekBy = onSeekBy,
                onTempSpeedChange = handleTempSpeedChange,
                modifier = Modifier.fillMaxSize(),
            )
        } else if (state.errorMessage == null) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = { controlsVisible = !controlsVisible },
                    ),
            )
        }

        // Centered buffering spinner when overlays are hidden or loading.
        if (state.isBuffering && state.errorMessage == null && (!controlsVisible || isLocked)) {
            CircularProgressIndicator(
                color = MaterialTheme.colorScheme.primary,
                strokeWidth = 3.dp,
                modifier = Modifier
                    .align(Alignment.Center)
                    .size(40.dp),
            )
        }

        if (state.errorMessage != null) {
            ErrorRecoveryOverlay(
                errorMessage = state.errorMessage,
                hasNext = state.hasNext,
                isLandscapeFullscreen = isLandscapeFullscreen,
                onBack = if (isLandscapeFullscreen) onToggleFullscreen else onBack,
                onRetry = onRetry,
                onNext = onNext,
                modifier = Modifier.fillMaxSize(),
            )
        } else if (isLandscapeFullscreen) {
            LandscapeControlsOverlay(
                state = state,
                progressFlow = progressFlow,
                visible = controlsVisible,
                isLocked = isLocked,
                onToggleLock = {
                    isLocked = !isLocked
                    controlsVisible = true
                },
                onToggleFullscreen = onToggleFullscreen,
                onEnterPip = onEnterPip,
                onDownloadCurrent = onDownloadCurrent,
                onOpenEpisodesDrawer = onOpenEpisodesDrawer,
                onSelectQuality = onSelectQuality,
                onSelectSpeed = onSelectSpeed,
                onToggleAutoPlayNext = onToggleAutoPlayNext,
                onTogglePlayPause = onTogglePlayPause,
                onSeekTo = onSeekTo,
                onNext = onNext,
                onScrubbingChanged = { isScrubbing = it },
                onMenuOpenChanged = { open ->
                    openMenuCount = (openMenuCount + if (open) 1 else -1).coerceAtLeast(0)
                },
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            PortraitControlsOverlay(
                state = state,
                progressFlow = progressFlow,
                visible = controlsVisible,
                onBack = onBack,
                onEnterPip = onEnterPip,
                onOpenPortraitMenu = onOpenPortraitMenu,
                onToggleFullscreen = onToggleFullscreen,
                onTogglePlayPause = onTogglePlayPause,
                onSeekTo = onSeekTo,
                onScrubbingChanged = { isScrubbing = it },
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

@androidx.annotation.OptIn(UnstableApi::class)
@Composable
private fun VideoSurfaceLayer(
    player: Player?,
    backdropColor: Color,
    attachVideoSurface: Boolean,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier.background(backdropColor),
        contentAlignment = Alignment.Center,
    ) {
        if (player != null && attachVideoSurface) {
            val presentationState = rememberPresentationState(player)
            // Use TextureView instead of SurfaceView so the video surface participates in Compose
            // HWUI compositing (alpha, translation, scale, and Predictive Back) during NavDisplay
            // exit transitions rather than lingering as a detached hardware layer until disposal.
            PlayerSurface(
                player = player,
                surfaceType = SURFACE_TYPE_TEXTURE_VIEW,
                modifier = Modifier.resizeWithContentScale(
                    contentScale = ContentScale.Fit,
                    sourceSizeDp = presentationState.videoSizeDp,
                ),
            )
            // Dissolve the dark cinema veil smoothly as the first video frame renders instead of
            // snapping abruptly from solid black to live video.
            AnimatedVisibility(
                visible = presentationState.coverSurface,
                enter = EnterTransition.None,
                exit = fadeOut(
                    animationSpec = tween(
                        durationMillis = 180,
                        easing = LinearOutSlowInEasing,
                    ),
                ),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(backdropColor),
                )
            }
        }
    }
}

@Composable
private fun PortraitControlsOverlay(
    state: ActivePlaybackState,
    progressFlow: StateFlow<PlaybackProgress>,
    visible: Boolean,
    onBack: () -> Unit,
    onEnterPip: () -> Unit,
    onOpenPortraitMenu: () -> Unit,
    onToggleFullscreen: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onScrubbingChanged: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    AnimatedVisibility(
        visible = visible,
        enter = fadeIn(
            animationSpec = tween(
                durationMillis = 200,
                easing = SctvMotion.EmphasizedDecelerate,
            ),
        ),
        exit = fadeOut(
            animationSpec = tween(
                durationMillis = 160,
                easing = FastOutLinearInEasing,
            ),
        ),
        modifier = modifier,
    ) {
        Box(modifier = Modifier.fillMaxSize()) {
            TopScrim(modifier = Modifier.align(Alignment.TopCenter))
            BottomScrim(modifier = Modifier.align(Alignment.BottomCenter))

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.TopCenter)
                    .padding(horizontal = 4.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = onBack) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                        contentDescription = "返回",
                        tint = Color.White,
                    )
                }
                Spacer(modifier = Modifier.weight(1f))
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
                        contentDescription = "更多选项",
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

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.BottomCenter)
                    .padding(start = 12.dp, end = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                PlayerTimelineRow(
                    progressFlow = progressFlow,
                    onSeekTo = onSeekTo,
                    onScrubbingChanged = onScrubbingChanged,
                    spacingDp = 8,
                    modifier = Modifier.weight(1f),
                )
                IconButton(onClick = onToggleFullscreen) {
                    Icon(
                        imageVector = Icons.Rounded.Fullscreen,
                        contentDescription = "全屏",
                        tint = Color.White,
                    )
                }
            }
        }
    }
}

@Composable
private fun LandscapeControlsOverlay(
    state: ActivePlaybackState,
    progressFlow: StateFlow<PlaybackProgress>,
    visible: Boolean,
    isLocked: Boolean,
    onToggleLock: () -> Unit,
    onToggleFullscreen: () -> Unit,
    onEnterPip: () -> Unit,
    onDownloadCurrent: () -> Unit,
    onOpenEpisodesDrawer: () -> Unit,
    onSelectQuality: (DownloadQuality) -> Unit,
    onSelectSpeed: (Float) -> Unit,
    onToggleAutoPlayNext: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onNext: () -> Unit,
    onScrubbingChanged: (Boolean) -> Unit,
    onMenuOpenChanged: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val safeModifier = modifier.windowInsetsPadding(WindowInsets.displayCutout)

    // When screen lock is enabled, render only the floating lock/unlock affordance.
    if (isLocked) {
        AnimatedVisibility(
            visible = visible,
            enter = fadeIn(
                animationSpec = tween(
                    durationMillis = 200,
                    easing = SctvMotion.EmphasizedDecelerate,
                ),
            ),
            exit = fadeOut(
                animationSpec = tween(
                    durationMillis = 160,
                    easing = FastOutLinearInEasing,
                ),
            ),
            modifier = safeModifier,
        ) {
            Box(modifier = Modifier.fillMaxSize()) {
                Surface(
                    shape = CircleShape,
                    color = Color.Black.copy(alpha = 0.56f),
                    modifier = Modifier
                        .align(Alignment.CenterStart)
                        .padding(start = 24.dp),
                ) {
                    IconButton(onClick = onToggleLock) {
                        Icon(
                            imageVector = Icons.Rounded.Lock,
                            contentDescription = "解锁屏幕",
                            tint = Color.White,
                        )
                    }
                }
            }
        }
        return
    }

    var qualityMenuExpanded by remember { mutableStateOf(false) }
    var speedMenuExpanded by remember { mutableStateOf(false) }

    AnimatedVisibility(
        visible = visible,
        enter = fadeIn(
            animationSpec = tween(
                durationMillis = 200,
                easing = SctvMotion.EmphasizedDecelerate,
            ),
        ),
        exit = fadeOut(
            animationSpec = tween(
                durationMillis = 160,
                easing = FastOutLinearInEasing,
            ),
        ),
        modifier = safeModifier,
    ) {
        Box(modifier = Modifier.fillMaxSize()) {
            TopScrim(
                heightDp = 88,
                modifier = Modifier.align(Alignment.TopCenter),
            )
            BottomScrim(
                heightDp = 128,
                modifier = Modifier.align(Alignment.BottomCenter),
            )

            // Expanded fullscreen top bar.
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.TopCenter)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = onToggleFullscreen) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                        contentDescription = "返回竖屏",
                        tint = Color.White,
                    )
                }

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .padding(horizontal = 4.dp),
                ) {
                    Text(
                        text = state.currentItem?.content?.title.orEmpty(),
                        style = MaterialTheme.typography.titleSmall,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (state.currentIndex >= 0 && state.queue.isNotEmpty()) {
                        Text(
                            text = "第 ${state.currentIndex + 1}/${state.queue.size} 集",
                            style = MaterialTheme.typography.labelSmall,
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
                IconButton(onClick = onDownloadCurrent) {
                    Icon(
                        imageVector = Icons.Rounded.Download,
                        contentDescription = "下载",
                        tint = Color.White,
                    )
                }
                IconButton(onClick = onToggleLock) {
                    Icon(
                        imageVector = Icons.Rounded.LockOpen,
                        contentDescription = "锁屏",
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

            // Expanded fullscreen bottom bar.
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.BottomCenter)
                    .padding(horizontal = 16.dp, vertical = 10.dp),
            ) {
                PlayerTimelineRow(
                    progressFlow = progressFlow,
                    onSeekTo = onSeekTo,
                    onScrubbingChanged = onScrubbingChanged,
                    spacingDp = 10,
                    modifier = Modifier.fillMaxWidth(),
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    IconButton(onClick = onTogglePlayPause) {
                        Icon(
                            imageVector = if (state.isPlaying) {
                                Icons.Rounded.Pause
                            } else {
                                Icons.Rounded.PlayArrow
                            },
                            contentDescription = if (state.isPlaying) "暂停" else "播放",
                            tint = Color.White,
                        )
                    }

                    IconButton(
                        onClick = onNext,
                        enabled = state.hasNext,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.SkipNext,
                            contentDescription = "下一集",
                            tint = if (state.hasNext) Color.White else Color.White.copy(alpha = 0.35f),
                        )
                    }

                    Spacer(modifier = Modifier.weight(1f))

                    OverlayChipButton(
                        label = "连播",
                        isActive = state.autoPlayNext,
                        onClick = onToggleAutoPlayNext,
                    )

                    if (state.hasStandardQuality) {
                        Box {
                            OverlayChipButton(
                                label = if (state.activeQuality == DownloadQuality.ORIGINAL) "原画" else "标清",
                                isActive = false,
                                onClick = {
                                    qualityMenuExpanded = true
                                    onMenuOpenChanged(true)
                                },
                            )
                            DropdownMenu(
                                expanded = qualityMenuExpanded,
                                onDismissRequest = {
                                    qualityMenuExpanded = false
                                    onMenuOpenChanged(false)
                                },
                            ) {
                                listOf(
                                    DownloadQuality.ORIGINAL to "原画",
                                    DownloadQuality.STANDARD to "标清",
                                ).forEach { (quality, label) ->
                                    DropdownMenuItem(
                                        text = {
                                            Text(
                                                text = label,
                                                fontWeight = if (state.activeQuality == quality) {
                                                    FontWeight.SemiBold
                                                } else {
                                                    FontWeight.Normal
                                                },
                                                color = if (state.activeQuality == quality) {
                                                    MaterialTheme.colorScheme.primary
                                                } else {
                                                    MaterialTheme.colorScheme.onSurface
                                                },
                                            )
                                        },
                                        onClick = {
                                            qualityMenuExpanded = false
                                            onMenuOpenChanged(false)
                                            onSelectQuality(quality)
                                        },
                                    )
                                }
                            }
                        }
                    }

                    Box {
                        OverlayChipButton(
                            label = formatSpeedLabel(state.speed),
                            isActive = false,
                            onClick = {
                                speedMenuExpanded = true
                                onMenuOpenChanged(true)
                            },
                        )
                        DropdownMenu(
                            expanded = speedMenuExpanded,
                            onDismissRequest = {
                                speedMenuExpanded = false
                                onMenuOpenChanged(false)
                            },
                        ) {
                            PLAYBACK_SPEED_OPTIONS.forEach { option ->
                                val selected = option == state.speed
                                DropdownMenuItem(
                                    text = {
                                        Text(
                                            text = formatSpeedLabel(option),
                                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                            color = if (selected) {
                                                MaterialTheme.colorScheme.primary
                                            } else {
                                                MaterialTheme.colorScheme.onSurface
                                            },
                                        )
                                    },
                                    onClick = {
                                        speedMenuExpanded = false
                                        onMenuOpenChanged(false)
                                        onSelectSpeed(option)
                                    },
                                )
                            }
                        }
                    }

                    OverlayChipButton(
                        label = "选集",
                        isActive = false,
                        onClick = onOpenEpisodesDrawer,
                    )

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
private fun ErrorRecoveryOverlay(
    errorMessage: String,
    hasNext: Boolean,
    isLandscapeFullscreen: Boolean,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onNext: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .background(Color.Black.copy(alpha = 0.82f))
            .then(
                if (isLandscapeFullscreen) {
                    Modifier.windowInsetsPadding(WindowInsets.displayCutout)
                } else {
                    Modifier
                },
            ),
    ) {
        IconButton(
            onClick = onBack,
            modifier = Modifier
                .align(Alignment.TopStart)
                .padding(4.dp),
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                contentDescription = if (isLandscapeFullscreen) "返回竖屏" else "返回",
                tint = Color.White,
            )
        }

        Column(
            modifier = Modifier
                .align(Alignment.Center)
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.ErrorOutline,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.error,
                modifier = Modifier.size(40.dp),
            )
            Text(
                text = errorMessage,
                style = MaterialTheme.typography.bodyMedium,
                color = Color.White,
                textAlign = TextAlign.Center,
            )
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Button(onClick = onRetry) {
                    Text(text = "重试")
                }
                if (hasNext) {
                    FilledTonalButton(onClick = onNext) {
                        Text(text = "播放下一集")
                    }
                }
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
    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        if (isBuffering) {
            CircularProgressIndicator(
                color = MaterialTheme.colorScheme.primary,
                strokeWidth = 3.dp,
                modifier = Modifier.size(48.dp),
            )
        } else {
            Surface(
                shape = CircleShape,
                color = Color.Black.copy(alpha = 0.52f),
                modifier = Modifier.size(56.dp),
            ) {
                IconButton(onClick = onTogglePlayPause) {
                    Icon(
                        imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (isPlaying) "暂停" else "播放",
                        tint = Color.White,
                        modifier = Modifier.size(32.dp),
                    )
                }
            }
        }
    }
}

/**
 * Isolated timeline bar that collects [progressFlow] strictly while the enclosing player chrome
 * is visible, so 500ms playback ticks cause zero recompositions when controls are hidden and
 * recompose only the seekbar + timestamps when controls are shown.
 */
@Composable
private fun PlayerTimelineRow(
    progressFlow: StateFlow<PlaybackProgress>,
    onSeekTo: (Long) -> Unit,
    onScrubbingChanged: (Boolean) -> Unit,
    spacingDp: Int,
    modifier: Modifier = Modifier,
) {
    val progress by progressFlow.collectAsStateWithLifecycle()

    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(spacingDp.dp),
    ) {
        TimeLabel(ms = progress.positionMs)
        PlayerSeekBar(
            positionMs = progress.positionMs,
            durationMs = progress.durationMs,
            bufferedPositionMs = progress.bufferedPositionMs,
            onSeekTo = onSeekTo,
            onScrubbingChanged = onScrubbingChanged,
            modifier = Modifier.weight(1f),
        )
        TimeLabel(ms = progress.durationMs)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlayerSeekBar(
    positionMs: Long,
    durationMs: Long,
    bufferedPositionMs: Long,
    onSeekTo: (Long) -> Unit,
    onScrubbingChanged: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val safeDuration = durationMs.coerceAtLeast(1L)
    val liveFraction = (positionMs.toFloat() / safeDuration.toFloat()).coerceIn(0f, 1f)
    var isDragging by remember { mutableStateOf(false) }
    var dragFraction by remember { mutableFloatStateOf(liveFraction) }
    val interactionSource = remember { MutableInteractionSource() }
    val sliderState = remember {
        SliderState(value = liveFraction)
    }

    // Sync slider position outside composition so Compose snapshot state is never mutated mid-frame.
    LaunchedEffect(liveFraction, isDragging) {
        if (!isDragging && sliderState.value != liveFraction) {
            sliderState.value = liveFraction
        }
    }

    val enabled = durationMs > 0L
    val sliderColors = SliderDefaults.colors(
        thumbColor = MaterialTheme.colorScheme.primary,
        activeTrackColor = MaterialTheme.colorScheme.primary,
        inactiveTrackColor = if (bufferedPositionMs > positionMs && durationMs > 0L) {
            Color.White.copy(alpha = 0.45f)
        } else {
            Color.White.copy(alpha = 0.25f)
        },
        disabledThumbColor = Color.White.copy(alpha = 0.4f),
        disabledActiveTrackColor = Color.White.copy(alpha = 0.3f),
        disabledInactiveTrackColor = Color.White.copy(alpha = 0.16f),
    )

    // Use a slim 5dp track, compact 3x16dp thumb pill, tight 3dp thumb gap, and no trailing stop
    // dot so the cinema seekbar feels refined rather than Material 3's bulky 16dp form slider.
    Slider(
        state = sliderState,
        enabled = enabled,
        interactionSource = interactionSource,
        colors = sliderColors,
        onValueChange = { fraction ->
            if (!isDragging) {
                isDragging = true
                onScrubbingChanged(true)
            }
            dragFraction = fraction
            sliderState.value = fraction
        },
        onValueChangeFinished = {
            val targetMs = (dragFraction * safeDuration).toLong()
            isDragging = false
            onScrubbingChanged(false)
            onSeekTo(targetMs)
        },
        thumb = {
            SliderDefaults.Thumb(
                interactionSource = interactionSource,
                colors = sliderColors,
                enabled = enabled,
                thumbSize = DpSize(width = 3.dp, height = 16.dp),
            )
        },
        track = { state ->
            SliderDefaults.Track(
                sliderState = state,
                enabled = enabled,
                colors = sliderColors,
                drawStopIndicator = null,
                thumbTrackGapSize = 3.dp,
                trackInsideCornerSize = 2.dp,
                modifier = Modifier.height(5.dp),
            )
        },
        modifier = modifier.height(28.dp),
    )
}

@Composable
private fun OverlayChipButton(
    label: String,
    isActive: Boolean,
    onClick: () -> Unit,
) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(8.dp),
        color = if (isActive) {
            MaterialTheme.colorScheme.primary.copy(alpha = 0.28f)
        } else {
            Color.Transparent
        },
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelLarge,
            color = if (isActive) MaterialTheme.colorScheme.primary else Color.White,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
        )
    }
}

@Composable
private fun TimeLabel(ms: Long) {
    Text(
        text = formatDurationMs(ms),
        style = MaterialTheme.typography.labelSmall,
        color = Color.White.copy(alpha = 0.92f),
        modifier = Modifier.width(42.dp),
        textAlign = TextAlign.Center,
    )
}

@Composable
private fun TopScrim(
    heightDp: Int = 64,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(heightDp.dp)
            .background(
                Brush.verticalGradient(
                    colors = listOf(Color.Black.copy(alpha = 0.72f), Color.Transparent),
                ),
            ),
    )
}

@Composable
private fun BottomScrim(
    heightDp: Int = 72,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(heightDp.dp)
            .background(
                Brush.verticalGradient(
                    colors = listOf(Color.Transparent, Color.Black.copy(alpha = 0.78f)),
                ),
            ),
    )
}

private fun formatSpeedLabel(speed: Float): String {
    val formatted = if (speed == speed.toInt().toFloat()) {
        String.format(Locale.US, "%.1f", speed)
    } else {
        speed.toString().trimEnd('0').trimEnd('.')
    }
    return "${formatted}x"
}
