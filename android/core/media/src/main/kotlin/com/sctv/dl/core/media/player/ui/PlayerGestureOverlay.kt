package com.sctv.dl.core.media.player.ui

import android.content.Context
import android.media.AudioManager
import android.provider.Settings
import android.view.WindowManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeOff
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.BrightnessHigh
import androidx.compose.material.icons.rounded.BrightnessLow
import androidx.compose.material.icons.rounded.FastForward
import androidx.compose.material.icons.rounded.FastRewind
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.ui.util.findActivity
import com.sctv.dl.core.ui.util.formatDurationMs
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val DOUBLE_TAP_SEEK_MS = 10_000L
private const val DOUBLE_TAP_WINDOW_MS = 260L
private const val LONG_PRESS_SPEED_THRESHOLD_MS = 450L
private const val HOLD_SPEED_MULTIPLIER = 2.0f
private const val MAX_HORIZONTAL_SEEK_MS = 90_000L
private const val DOUBLE_TAP_BADGE_DURATION_MS = 700L
private const val DRAG_SLOP_PX = 16f
private const val MIN_BRIGHTNESS = 0.01f
private const val MAX_BRIGHTNESS = 1.0f

private enum class ActiveDragMode {
    NONE,
    BRIGHTNESS,
    VOLUME,
    SEEK,
}

private data class DoubleTapBadge(
    val isForward: Boolean,
    val token: Long,
)

/**
 * Isolated mutable HUD holder so 60–120Hz pointer drag updates recompose only [GestureHudLayer]
 * rather than the entire [PlayerGestureOverlay] touch surface.
 */
@Stable
private class GestureHudState {
    var dragMode by mutableStateOf(ActiveDragMode.NONE)
    var brightnessFraction by mutableFloatStateOf(0.5f)
    var volumeFraction by mutableFloatStateOf(0.5f)
    var seekPreviewTargetMs by mutableLongStateOf(0L)
    var seekPreviewDeltaMs by mutableLongStateOf(0L)
    var isHoldingSpeedBoost by mutableStateOf(false)
    var doubleTapBadge by mutableStateOf<DoubleTapBadge?>(null)
}

/**
 * Fullscreen video gesture layer handling single tap, double-tap `±10s`, press-and-hold `2.0x`,
 * horizontal seek drag, left-half brightness drag, and right-half volume drag.
 *
 * Uses a single unified `awaitEachGesture` loop so dragging immediately cancels any pending
 * 450ms `2.0x` long-press timer (preventing simultaneous drag + speed boost races), caches
 * initial system brightness off the main thread, and isolates HUD updates into [GestureHudLayer].
 */
@Composable
internal fun PlayerGestureOverlay(
    positionProvider: () -> Long,
    durationProvider: () -> Long,
    isLocked: Boolean,
    onToggleControls: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onSeekBy: (Long) -> Unit,
    onTempSpeedChange: (Float?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val activity = remember(context) { context.findActivity() }
    val audioManager = remember(context) {
        context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    }
    val coroutineScope = rememberCoroutineScope()
    val hudState = remember { GestureHudState() }

    val positionProviderState by rememberUpdatedState(positionProvider)
    val durationProviderState by rememberUpdatedState(durationProvider)
    val isLockedState by rememberUpdatedState(isLocked)
    val onToggleControlsState by rememberUpdatedState(onToggleControls)
    val onSeekToState by rememberUpdatedState(onSeekTo)
    val onSeekByState by rememberUpdatedState(onSeekBy)
    val onTempSpeedChangeState by rememberUpdatedState(onTempSpeedChange)

    // Preload initial system brightness asynchronously so onDragStart never performs IPC on Main.
    var baselineSystemBrightness by remember { mutableFloatStateOf(0.5f) }
    LaunchedEffect(context) {
        baselineSystemBrightness = withContext(Dispatchers.IO) {
            runCatching {
                Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS) / 255f
            }.getOrDefault(0.5f).coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
        }
    }

    // Restore system brightness & temporary speed cleanly when leaving fullscreen.
    DisposableEffect(activity) {
        onDispose {
            if (hudState.isHoldingSpeedBoost) {
                hudState.isHoldingSpeedBoost = false
                onTempSpeedChangeState(null)
            }
            activity?.window?.let { window ->
                if (window.attributes.screenBrightness >= 0f) {
                    val params = window.attributes
                    params.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    window.attributes = params
                }
            }
        }
    }

    LaunchedEffect(isLocked) {
        if (isLocked) {
            if (hudState.isHoldingSpeedBoost) {
                hudState.isHoldingSpeedBoost = false
                onTempSpeedChangeState(null)
            }
            hudState.dragMode = ActiveDragMode.NONE
        }
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .pointerInput(activity, audioManager) {
                var pendingSingleTapJob: Job? = null
                var lastTapTimeMs = 0L

                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val downX = down.position.x
                    val downY = down.position.y
                    val widthPx = size.width.toFloat().coerceAtLeast(1f)
                    val heightPx = size.height.toFloat().coerceAtLeast(1f)
                    var totalDx = 0f
                    var totalDy = 0f
                    var activeDrag = ActiveDragMode.NONE
                    var startSeekPosMs = 0L
                    var startBrightness = baselineSystemBrightness
                    var startVolume = 0.5f
                    var holdBoostActivated = false

                    val holdTimerJob = if (!isLockedState) {
                        coroutineScope.launch {
                            delay(LONG_PRESS_SPEED_THRESHOLD_MS)
                            if (activeDrag == ActiveDragMode.NONE && !isLockedState) {
                                holdBoostActivated = true
                                hudState.isHoldingSpeedBoost = true
                                onTempSpeedChangeState(HOLD_SPEED_MULTIPLIER)
                            }
                        }
                    } else {
                        null
                    }

                    try {
                        var trackingPointer = true
                        while (trackingPointer) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id }
                            if (change == null || !change.pressed) {
                                trackingPointer = false
                                continue
                            }

                            val delta = change.positionChange()
                            totalDx += delta.x
                            totalDy += delta.y

                            val canStartDrag = activeDrag == ActiveDragMode.NONE &&
                                !holdBoostActivated &&
                                !isLockedState
                            val exceededSlop = abs(totalDx) > DRAG_SLOP_PX || abs(totalDy) > DRAG_SLOP_PX

                            if (canStartDrag && exceededSlop) {
                                holdTimerJob?.cancel()
                                pendingSingleTapJob?.cancel()
                                activeDrag = when {
                                    abs(totalDx) > abs(totalDy) -> {
                                        startSeekPosMs = positionProviderState()
                                        hudState.seekPreviewTargetMs = startSeekPosMs
                                        hudState.seekPreviewDeltaMs = 0L
                                        ActiveDragMode.SEEK
                                    }

                                    downX < widthPx / 2f -> {
                                        val windowBrightness = activity?.window?.attributes?.screenBrightness
                                        startBrightness = if (windowBrightness != null && windowBrightness >= 0f) {
                                            windowBrightness
                                        } else {
                                            baselineSystemBrightness
                                        }
                                        hudState.brightnessFraction = startBrightness
                                        ActiveDragMode.BRIGHTNESS
                                    }

                                    else -> {
                                        val maxVol = audioManager
                                            ?.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                                            ?.coerceAtLeast(1) ?: 15
                                        val curVol = audioManager
                                            ?.getStreamVolume(AudioManager.STREAM_MUSIC) ?: 0
                                        startVolume = (curVol.toFloat() / maxVol.toFloat()).coerceIn(0f, 1f)
                                        hudState.volumeFraction = startVolume
                                        ActiveDragMode.VOLUME
                                    }
                                }
                                hudState.dragMode = activeDrag
                            }

                            if (activeDrag != ActiveDragMode.NONE) {
                                change.consume()
                                when (activeDrag) {
                                    ActiveDragMode.SEEK -> {
                                        val duration = durationProviderState()
                                        val rawDelta = ((totalDx / widthPx) * MAX_HORIZONTAL_SEEK_MS).toLong()
                                        val target = if (duration > 0L) {
                                            (startSeekPosMs + rawDelta).coerceIn(0L, duration)
                                        } else {
                                            (startSeekPosMs + rawDelta).coerceAtLeast(0L)
                                        }
                                        hudState.seekPreviewTargetMs = target
                                        hudState.seekPreviewDeltaMs = target - startSeekPosMs
                                    }

                                    ActiveDragMode.BRIGHTNESS -> {
                                        val next = (startBrightness - totalDy / (heightPx * 0.7f))
                                            .coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
                                        hudState.brightnessFraction = next
                                        activity?.window?.let { window ->
                                            val params = window.attributes
                                            params.screenBrightness = next
                                            window.attributes = params
                                        }
                                    }

                                    ActiveDragMode.VOLUME -> {
                                        val next = (startVolume - totalDy / (heightPx * 0.7f))
                                            .coerceIn(0f, 1f)
                                        hudState.volumeFraction = next
                                        audioManager?.let { manager ->
                                            val maxVol = manager
                                                .getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                                                .coerceAtLeast(1)
                                            manager.setStreamVolume(
                                                AudioManager.STREAM_MUSIC,
                                                (next * maxVol).roundToInt().coerceIn(0, maxVol),
                                                0,
                                            )
                                        }
                                    }

                                    ActiveDragMode.NONE -> Unit
                                }
                            }
                        }

                        holdTimerJob?.cancel()

                        when {
                            holdBoostActivated -> {
                                hudState.isHoldingSpeedBoost = false
                                onTempSpeedChangeState(null)
                            }

                            activeDrag == ActiveDragMode.SEEK -> {
                                onSeekToState(hudState.seekPreviewTargetMs)
                                hudState.dragMode = ActiveDragMode.NONE
                            }

                            activeDrag != ActiveDragMode.NONE -> {
                                hudState.dragMode = ActiveDragMode.NONE
                            }

                            else -> {
                                // Handle single tap vs double tap without triggering both.
                                val now = System.nanoTime() / 1_000_000L
                                val isDoubleTap = !isLockedState && (now - lastTapTimeMs) <= DOUBLE_TAP_WINDOW_MS
                                if (isDoubleTap) {
                                    pendingSingleTapJob?.cancel()
                                    lastTapTimeMs = 0L
                                    val isRightHalf = downX >= widthPx / 2f
                                    onSeekByState(if (isRightHalf) DOUBLE_TAP_SEEK_MS else -DOUBLE_TAP_SEEK_MS)
                                    hudState.doubleTapBadge = DoubleTapBadge(isForward = isRightHalf, token = now)
                                } else {
                                    lastTapTimeMs = now
                                    if (isLockedState) {
                                        onToggleControlsState()
                                    } else {
                                        pendingSingleTapJob?.cancel()
                                        pendingSingleTapJob = coroutineScope.launch {
                                            delay(DOUBLE_TAP_WINDOW_MS)
                                            onToggleControlsState()
                                        }
                                    }
                                }
                            }
                        }
                    } finally {
                        holdTimerJob?.cancel()
                        if (holdBoostActivated && hudState.isHoldingSpeedBoost) {
                            hudState.isHoldingSpeedBoost = false
                            onTempSpeedChangeState(null)
                        }
                        if (hudState.dragMode != ActiveDragMode.NONE) {
                            hudState.dragMode = ActiveDragMode.NONE
                        }
                    }
                }
            },
    ) {
        GestureHudLayer(hudState = hudState)
    }
}

@Composable
private fun GestureHudLayer(hudState: GestureHudState) {
    LaunchedEffect(hudState.doubleTapBadge?.token) {
        if (hudState.doubleTapBadge != null) {
            delay(DOUBLE_TAP_BADGE_DURATION_MS)
            hudState.doubleTapBadge = null
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        // 2x press-and-hold pill
        AnimatedVisibility(
            visible = hudState.isHoldingSpeedBoost,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(999.dp),
                color = Color.Black.copy(alpha = 0.72f),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Speed,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(16.dp),
                    )
                    Text(
                        text = "2.0x 倍速播放中",
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = Color.White,
                    )
                }
            }
        }

        // Brightness / Volume / Seek HUD
        when (hudState.dragMode) {
            ActiveDragMode.BRIGHTNESS -> {
                MeterHudPill(
                    icon = if (hudState.brightnessFraction < 0.35f) {
                        Icons.Rounded.BrightnessLow
                    } else {
                        Icons.Rounded.BrightnessHigh
                    },
                    label = "亮度 ${(hudState.brightnessFraction * 100).roundToInt()}%",
                    fraction = hudState.brightnessFraction,
                    modifier = Modifier.align(Alignment.Center),
                )
            }

            ActiveDragMode.VOLUME -> {
                MeterHudPill(
                    icon = if (hudState.volumeFraction <= 0.01f) {
                        Icons.AutoMirrored.Rounded.VolumeOff
                    } else {
                        Icons.AutoMirrored.Rounded.VolumeUp
                    },
                    label = "音量 ${(hudState.volumeFraction * 100).roundToInt()}%",
                    fraction = hudState.volumeFraction,
                    modifier = Modifier.align(Alignment.Center),
                )
            }

            ActiveDragMode.SEEK -> {
                val deltaSeconds = hudState.seekPreviewDeltaMs / 1_000L
                val sign = if (deltaSeconds >= 0L) "+" else ""
                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = Color.Black.copy(alpha = 0.74f),
                    modifier = Modifier.align(Alignment.Center),
                ) {
                    Column(
                        modifier = Modifier.padding(horizontal = 18.dp, vertical = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            text = formatDurationMs(hudState.seekPreviewTargetMs),
                            style = MaterialTheme.typography.titleMedium.copy(
                                fontWeight = FontWeight.Bold,
                                fontFeatureSettings = "tnum",
                            ),
                            color = Color.White,
                        )
                        Text(
                            text = "${sign}${deltaSeconds}秒",
                            style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
                            color = Color.White.copy(alpha = 0.8f),
                        )
                    }
                }
            }

            ActiveDragMode.NONE -> Unit
        }

        // Double-tap ±10s badge
        val badge = hudState.doubleTapBadge
        AnimatedVisibility(
            visible = badge != null,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier
                .align(if (badge?.isForward == true) Alignment.CenterEnd else Alignment.CenterStart)
                .padding(horizontal = 32.dp),
        ) {
            if (badge != null) {
                Surface(
                    shape = RoundedCornerShape(999.dp),
                    color = Color.Black.copy(alpha = 0.68f),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Icon(
                            imageVector = if (badge.isForward) {
                                Icons.Rounded.FastForward
                            } else {
                                Icons.Rounded.FastRewind
                            },
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(18.dp),
                        )
                        Text(
                            text = if (badge.isForward) "+10s" else "-10s",
                            style = MaterialTheme.typography.labelLarge.copy(
                                fontWeight = FontWeight.SemiBold,
                                fontFeatureSettings = "tnum",
                            ),
                            color = Color.White,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun MeterHudPill(
    icon: ImageVector,
    label: String,
    fraction: Float,
    modifier: Modifier = Modifier,
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = Color.Black.copy(alpha = 0.74f),
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier
                .width(156.dp)
                .padding(horizontal = 16.dp, vertical = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelMedium.copy(
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                    ),
                    color = Color.White,
                )
            }
            Spacer(modifier = Modifier.height(8.dp))
            LinearProgressIndicator(
                progress = { fraction.coerceIn(0f, 1f) },
                color = MaterialTheme.colorScheme.primary,
                trackColor = Color.White.copy(alpha = 0.25f),
                gapSize = 0.dp,
                drawStopIndicator = {},
                modifier = Modifier
                    .width(124.dp)
                    .height(4.dp)
                    .clip(RoundedCornerShape(999.dp)),
            )
        }
    }
}
