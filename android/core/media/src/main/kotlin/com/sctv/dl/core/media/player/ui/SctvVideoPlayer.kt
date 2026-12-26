package com.sctv.dl.core.media.player.ui

import androidx.annotation.OptIn
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.compose.PlayerSurface
import androidx.media3.ui.compose.SURFACE_TYPE_TEXTURE_VIEW
import com.sctv.dl.core.media.player.ActivePlaybackState
import com.sctv.dl.core.media.player.PlaybackProgress
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.ui.theme.SctvTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow

private const val CONTROLS_AUTO_HIDE_DELAY_MS = 3_500L

/**
 * Modular Compose video theater built on Media3 [PlayerSurface] (`SURFACE_TYPE_TEXTURE_VIEW`),
 * hosting distinct overlays for PiP, portrait, and landscape fullscreen modes.
 *
 * `PlayerSurface` stays attached whenever [player] is non-null so `onRenderedFirstFrame` is never
 * missed, and every playback mutation routes explicitly through the caller's coordinator callbacks.
 */
@OptIn(UnstableApi::class)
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
    onTogglePlayPause: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onSeekBy: (Long) -> Unit,
    onTempSpeedChange: (Float?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val cinemaStage = SctvTheme.extraColors.cinemaStage
    var controlsVisible by remember { mutableStateOf(true) }
    var isLocked by remember { mutableStateOf(false) }
    var isScrubbing by remember { mutableStateOf(false) }
    var openMenuCount by remember { mutableIntStateOf(0) }

    LaunchedEffect(isLandscapeFullscreen) {
        if (!isLandscapeFullscreen) {
            isLocked = false
        }
        controlsVisible = true
    }

    LaunchedEffect(isLandscapeFullscreen, isLocked, state.errorMessage != null) {
        isScrubbing = false
        openMenuCount = 0
    }

    // Auto-hide controls after inactivity while actively playing and no menu/scrub is open.
    LaunchedEffect(
        controlsVisible,
        state.isPlaying,
        isScrubbing,
        openMenuCount,
        isInPipMode,
        state.errorMessage,
    ) {
        val shouldAutoHide = controlsVisible &&
            state.isPlaying &&
            !isScrubbing &&
            openMenuCount == 0 &&
            !isInPipMode &&
            state.errorMessage == null

        if (shouldAutoHide) {
            delay(CONTROLS_AUTO_HIDE_DELAY_MS)
            controlsVisible = false
        }
    }

    Box(
        modifier = modifier
            .background(cinemaStage),
    ) {
        if (player != null) {
            PlayerSurface(
                player = player,
                surfaceType = SURFACE_TYPE_TEXTURE_VIEW,
                modifier = Modifier.fillMaxSize(),
            )
        }

        if (isInPipMode) {
            return@Box
        }

        if (state.errorMessage != null) {
            ErrorRecoveryOverlay(
                message = state.errorMessage,
                onRetry = onRetry,
                onBack = onBack,
            )
            return@Box
        }

        // Gesture capture layer
        if (isLandscapeFullscreen) {
            PlayerGestureOverlay(
                positionProvider = { progressFlow.value.positionMs },
                durationProvider = { progressFlow.value.durationMs },
                isLocked = isLocked,
                onToggleControls = { controlsVisible = !controlsVisible },
                onSeekTo = onSeekTo,
                onSeekBy = onSeekBy,
                onTempSpeedChange = onTempSpeedChange,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            val tapInteraction = remember { MutableInteractionSource() }
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clickable(
                        interactionSource = tapInteraction,
                        indication = null,
                        onClick = { controlsVisible = !controlsVisible },
                    ),
            )
        }

        // Subtle buffering indicator when chrome is hidden
        if (!controlsVisible && state.isBuffering) {
            CircularProgressIndicator(
                color = Color.White,
                strokeWidth = 2.5.dp,
                modifier = Modifier
                    .align(Alignment.Center)
                    .size(32.dp),
            )
        }

        AnimatedVisibility(
            visible = controlsVisible,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.fillMaxSize(),
        ) {
            if (isLandscapeFullscreen) {
                LandscapeControlsOverlay(
                    state = state,
                    progressFlow = progressFlow,
                    isLocked = isLocked,
                    onToggleLock = { isLocked = !isLocked },
                    onBack = onToggleFullscreen,
                    onEnterPip = onEnterPip,
                    onDownloadCurrent = onDownloadCurrent,
                    onTogglePlayPause = onTogglePlayPause,
                    onNext = onNext,
                    onSeekTo = onSeekTo,
                    onSelectQuality = onSelectQuality,
                    onSelectSpeed = onSelectSpeed,
                    onToggleAutoPlayNext = onToggleAutoPlayNext,
                    onOpenEpisodesDrawer = onOpenEpisodesDrawer,
                    onToggleFullscreen = onToggleFullscreen,
                    onScrubbingChange = { scrubbing -> isScrubbing = scrubbing },
                    onMenuOpenCountChange = { delta -> openMenuCount = (openMenuCount + delta).coerceAtLeast(0) },
                )
            } else {
                PortraitControlsOverlay(
                    state = state,
                    progressFlow = progressFlow,
                    onBack = onBack,
                    onEnterPip = onEnterPip,
                    onOpenPortraitMenu = onOpenPortraitMenu,
                    onTogglePlayPause = onTogglePlayPause,
                    onSeekTo = onSeekTo,
                    onToggleFullscreen = onToggleFullscreen,
                    onScrubbingChange = { scrubbing -> isScrubbing = scrubbing },
                )
            }
        }
    }
}
