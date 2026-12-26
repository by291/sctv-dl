package com.sctv.dl.core.player.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.media.AudioManager
import android.provider.Settings
import android.view.WindowManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.util.formatDurationMs
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private const val DOUBLE_TAP_SEEK_MS = 10_000L
private const val LONG_PRESS_SPEED_THRESHOLD_MS = 450L
private const val HOLD_SPEED_MULTIPLIER = 2.0f
private const val MAX_HORIZONTAL_SEEK_MS = 90_000L
private const val DOUBLE_TAP_BADGE_DURATION_MS = 700L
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
 * Fullscreen video gesture layer handling:
 * - Single tap to toggle chrome visibility (or reveal the unlock button when locked)
 * - Double tap on left/right half to seek `-10s` / `+10s`
 * - Vertical drag on left half to adjust window screen brightness
 * - Vertical drag on right half to adjust media stream volume
 * - Horizontal drag to preview and commit seek offset
 * - Press-and-hold anywhere to temporarily boost playback speed to `2.0x`
 *
 * Accepts lazy [positionProvider] and [durationProvider] lambdas instead of raw `Long` values so
 * 500ms playback timeline ticks never force recomposition of this gesture overlay.
 *
 * All playback-altering gestures are disabled while [isLocked] is `true`.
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

    val positionProviderState by rememberUpdatedState(positionProvider)
    val durationProviderState by rememberUpdatedState(durationProvider)
    val isLockedState by rememberUpdatedState(isLocked)
    val onToggleControlsState by rememberUpdatedState(onToggleControls)
    val onSeekToState by rememberUpdatedState(onSeekTo)
    val onSeekByState by rememberUpdatedState(onSeekBy)
    val onTempSpeedChangeState by rememberUpdatedState(onTempSpeedChange)

    var dragMode by remember { mutableStateOf(ActiveDragMode.NONE) }
    var brightnessFraction by remember { mutableFloatStateOf(0.5f) }
    var volumeFraction by remember { mutableFloatStateOf(0.5f) }
    var seekPreviewTargetMs by remember { mutableLongStateOf(0L) }
    var seekPreviewDeltaMs by remember { mutableLongStateOf(0L) }
    var seekPreviewDurationMs by remember { mutableLongStateOf(0L) }
    var isSpeedBoostActive by remember { mutableStateOf(false) }
    var hasAdjustedBrightness by rememberSaveable { mutableStateOf(false) }
    var doubleTapBadge by remember { mutableStateOf<DoubleTapBadge?>(null) }

    // Ensure temporary 2x speed and any window brightness override are cleared on exit
    // (skipping brightness reset during configuration changes so rotation does not flicker).
    DisposableEffect(activity) {
        onDispose {
            if (isSpeedBoostActive) {
                onTempSpeedChangeState(null)
            }
            if (hasAdjustedBrightness && activity?.isChangingConfigurations != true) {
                restoreWindowBrightness(activity)
            }
        }
    }

    LaunchedEffect(isLocked) {
        if (isLocked && isSpeedBoostActive) {
            isSpeedBoostActive = false
            onTempSpeedChangeState(null)
        }
        if (isLocked) {
            dragMode = ActiveDragMode.NONE
            doubleTapBadge = null
        }
    }

    LaunchedEffect(doubleTapBadge?.token) {
        if (doubleTapBadge != null) {
            delay(DOUBLE_TAP_BADGE_DURATION_MS)
            doubleTapBadge = null
        }
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                detectTapGestures(
                    onTap = { onToggleControlsState() },
                    onDoubleTap = { offset ->
                        if (isLockedState) {
                            onToggleControlsState()
                            return@detectTapGestures
                        }
                        val isForward = offset.x >= size.width / 2f
                        onSeekByState(if (isForward) DOUBLE_TAP_SEEK_MS else -DOUBLE_TAP_SEEK_MS)
                        doubleTapBadge = DoubleTapBadge(
                            isForward = isForward,
                            token = System.nanoTime(),
                        )
                    },
                    onPress = {
                        if (isLockedState) {
                            tryAwaitRelease()
                            return@detectTapGestures
                        }
                        var activatedBoost = false
                        val holdTimer = coroutineScope.launch {
                            delay(LONG_PRESS_SPEED_THRESHOLD_MS)
                            if (dragMode == ActiveDragMode.NONE && !isLockedState) {
                                activatedBoost = true
                                isSpeedBoostActive = true
                                onTempSpeedChangeState(HOLD_SPEED_MULTIPLIER)
                            }
                        }
                        try {
                            tryAwaitRelease()
                        } finally {
                            holdTimer.cancel()
                            if (activatedBoost) {
                                isSpeedBoostActive = false
                                onTempSpeedChangeState(null)
                            }
                        }
                    },
                )
            }
            .pointerInput(activity, audioManager) {
                var totalDragX = 0f
                var totalDragY = 0f
                var startX = 0f
                var startPositionMs = 0L
                var dragBrightness = 0.5f
                var dragVolumeFloat = 0.5f
                var maxVolume = 1

                detectDragGestures(
                    onDragStart = { startOffset ->
                        if (isLockedState) {
                            dragMode = ActiveDragMode.NONE
                            return@detectDragGestures
                        }
                        totalDragX = 0f
                        totalDragY = 0f
                        startX = startOffset.x
                        startPositionMs = positionProviderState()
                        seekPreviewDurationMs = durationProviderState()
                        dragBrightness = readCurrentBrightness(activity, context)
                        maxVolume = audioManager?.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            ?.coerceAtLeast(1) ?: 1
                        dragVolumeFloat = audioManager?.let {
                            it.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() / maxVolume.toFloat()
                        } ?: 0.5f
                        dragMode = ActiveDragMode.NONE
                    },
                    onDragEnd = {
                        if (dragMode == ActiveDragMode.SEEK && !isLockedState) {
                            onSeekToState(seekPreviewTargetMs)
                        }
                        dragMode = ActiveDragMode.NONE
                    },
                    onDragCancel = {
                        dragMode = ActiveDragMode.NONE
                    },
                    onDrag = { change, dragAmount ->
                        if (isLockedState) {
                            dragMode = ActiveDragMode.NONE
                            return@detectDragGestures
                        }
                        change.consume()

                        totalDragX += dragAmount.x
                        totalDragY += dragAmount.y

                        if (dragMode == ActiveDragMode.NONE) {
                            if (abs(totalDragX) > abs(totalDragY) && abs(totalDragX) > 12f) {
                                dragMode = ActiveDragMode.SEEK
                            } else if (abs(totalDragY) > 12f) {
                                dragMode = if (startX < size.width / 2f) {
                                    ActiveDragMode.BRIGHTNESS
                                } else {
                                    ActiveDragMode.VOLUME
                                }
                            } else {
                                return@detectDragGestures
                            }
                        }

                        val viewHeight = size.height.coerceAtLeast(1).toFloat()
                        val viewWidth = size.width.coerceAtLeast(1).toFloat()

                        when (dragMode) {
                            ActiveDragMode.BRIGHTNESS -> {
                                val deltaFraction = -dragAmount.y / (viewHeight * 0.7f)
                                dragBrightness = (dragBrightness + deltaFraction)
                                    .coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
                                applyWindowBrightness(activity, dragBrightness)
                                hasAdjustedBrightness = true
                                brightnessFraction = dragBrightness
                            }

                            ActiveDragMode.VOLUME -> {
                                val deltaFraction = -dragAmount.y / (viewHeight * 0.7f)
                                dragVolumeFloat = (dragVolumeFloat + deltaFraction).coerceIn(0f, 1f)
                                volumeFraction = dragVolumeFloat
                                audioManager?.setStreamVolume(
                                    AudioManager.STREAM_MUSIC,
                                    (dragVolumeFloat * maxVolume).roundToInt(),
                                    0,
                                )
                            }

                            ActiveDragMode.SEEK -> {
                                val fraction = (totalDragX / viewWidth).coerceIn(-1f, 1f)
                                val deltaMs = (fraction * MAX_HORIZONTAL_SEEK_MS).toLong()
                                val currentDuration = durationProviderState()
                                seekPreviewDurationMs = currentDuration
                                val maxDuration = currentDuration.takeIf { it > 0L } ?: Long.MAX_VALUE
                                seekPreviewTargetMs = (startPositionMs + deltaMs).coerceIn(0L, maxDuration)
                                seekPreviewDeltaMs = seekPreviewTargetMs - startPositionMs
                            }

                            ActiveDragMode.NONE -> Unit
                        }
                    },
                )
            },
    ) {
        // Temporary 2.0x speed hold indicator pill at top center.
        AnimatedVisibility(
            visible = isSpeedBoostActive,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 24.dp),
        ) {
            GestureHudPill {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Speed,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(18.dp),
                    )
                    Text(
                        text = "2.0x 倍速播放中",
                        style = MaterialTheme.typography.labelLarge,
                        color = Color.White,
                    )
                }
            }
        }

        // Double-tap ±10s feedback badges anchored to left/right halves.
        doubleTapBadge?.let { badge ->
            Box(
                modifier = Modifier
                    .align(if (badge.isForward) Alignment.CenterEnd else Alignment.CenterStart)
                    .padding(horizontal = 48.dp),
            ) {
                GestureHudPill {
                    Row(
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
                            modifier = Modifier.size(20.dp),
                        )
                        Text(
                            text = if (badge.isForward) "+10 秒" else "-10 秒",
                            style = MaterialTheme.typography.labelLarge,
                            color = Color.White,
                        )
                    }
                }
            }
        }

        // Active drag HUD overlay (brightness, volume, or seek preview).
        AnimatedVisibility(
            visible = dragMode != ActiveDragMode.NONE,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.align(Alignment.Center),
        ) {
            when (dragMode) {
                ActiveDragMode.BRIGHTNESS -> LevelGestureHud(
                    icon = if (brightnessFraction < 0.35f) {
                        Icons.Rounded.BrightnessLow
                    } else {
                        Icons.Rounded.BrightnessHigh
                    },
                    label = "亮度",
                    fraction = brightnessFraction,
                )

                ActiveDragMode.VOLUME -> LevelGestureHud(
                    icon = if (volumeFraction <= 0.01f) {
                        Icons.AutoMirrored.Rounded.VolumeOff
                    } else {
                        Icons.AutoMirrored.Rounded.VolumeUp
                    },
                    label = "音量",
                    fraction = volumeFraction,
                )

                ActiveDragMode.SEEK -> {
                    val sign = if (seekPreviewDeltaMs >= 0L) "+" else "-"
                    val deltaSeconds = abs(seekPreviewDeltaMs) / 1_000L
                    GestureHudPill {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(
                                text = "${formatDurationMs(seekPreviewTargetMs)} / ${formatDurationMs(seekPreviewDurationMs)}",
                                style = MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.SemiBold,
                                ),
                                color = Color.White,
                            )
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = "$sign${deltaSeconds} 秒",
                                style = MaterialTheme.typography.labelMedium,
                                color = Color.White.copy(alpha = 0.8f),
                            )
                        }
                    }
                }

                ActiveDragMode.NONE -> Unit
            }
        }
    }
}

@Composable
private fun LevelGestureHud(
    icon: ImageVector,
    label: String,
    fraction: Float,
) {
    GestureHudPill {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.width(168.dp),
        ) {
            Icon(
                imageVector = icon,
                contentDescription = label,
                tint = Color.White,
                modifier = Modifier.size(20.dp),
            )
            LinearProgressIndicator(
                progress = { fraction.coerceIn(0f, 1f) },
                modifier = Modifier
                    .weight(1f)
                    .height(4.dp)
                    .clip(RoundedCornerShape(2.dp)),
                color = MaterialTheme.colorScheme.primary,
                trackColor = Color.White.copy(alpha = 0.3f),
            )
            Text(
                text = "${(fraction * 100f).roundToInt()}%",
                style = MaterialTheme.typography.labelMedium,
                color = Color.White,
            )
        }
    }
}

@Composable
private fun GestureHudPill(
    content: @Composable () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = Color.Black.copy(alpha = 0.72f),
    ) {
        Box(modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
            content()
        }
    }
}

private fun readCurrentBrightness(activity: Activity?, context: Context): Float {
    val windowValue = activity?.window?.attributes?.screenBrightness ?: -1f
    if (windowValue >= 0f) {
        return windowValue.coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
    }

    val systemValue = runCatching {
        Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS)
    }.getOrDefault(128)
    return (systemValue / 255f).coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
}

private fun applyWindowBrightness(activity: Activity?, brightness: Float) {
    val window = activity?.window ?: return
    val layoutParams = window.attributes
    layoutParams.screenBrightness = brightness.coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
    window.attributes = layoutParams
}

private fun restoreWindowBrightness(activity: Activity?) {
    val window = activity?.window ?: return
    val layoutParams = window.attributes
    layoutParams.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
    window.attributes = layoutParams
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
