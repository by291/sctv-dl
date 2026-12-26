package com.sctv.dl.core.media.player.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.media.player.PlaybackProgress
import com.sctv.dl.core.ui.util.formatDurationMs
import kotlinx.coroutines.flow.StateFlow

/**
 * Isolated timeline row collecting [progressFlow] strictly inside this composable so 500ms
 * playback ticks never recompose the surrounding player chrome.
 *
 * Updates the left elapsed clock live while the user scrubs [PlayerSeekBar], and sizes time
 * labels with `widthIn(min = 42.dp)` so multi-hour `H:MM:SS` labels never clip.
 */
@Composable
internal fun PlayerTimelineRow(
    progressFlow: StateFlow<PlaybackProgress>,
    onSeekTo: (Long) -> Unit,
    onScrubbingChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
) {
    val progress by progressFlow.collectAsStateWithLifecycle()
    var scrubPreviewMs by remember { mutableStateOf<Long?>(null) }
    val displayedPositionMs = scrubPreviewMs ?: progress.positionMs

    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        TimeLabel(timeMs = displayedPositionMs)

        PlayerSeekBar(
            positionMs = progress.positionMs,
            bufferedPositionMs = progress.bufferedPositionMs,
            durationMs = progress.durationMs,
            onPreviewPositionChange = { previewMs ->
                scrubPreviewMs = previewMs
                onScrubbingChange(previewMs != null)
            },
            onSeekCommit = { targetMs ->
                scrubPreviewMs = null
                onScrubbingChange(false)
                onSeekTo(targetMs)
            },
            modifier = Modifier.weight(1f),
        )

        TimeLabel(timeMs = progress.durationMs)

        trailing?.invoke()
    }
}

/**
 * Custom lightweight Canvas seekbar displaying distinct played, actual buffered, and remaining
 * track segments plus a smooth scrub thumb.
 */
@Composable
internal fun PlayerSeekBar(
    positionMs: Long,
    bufferedPositionMs: Long,
    durationMs: Long,
    onPreviewPositionChange: (Long?) -> Unit,
    onSeekCommit: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    val primaryColor = MaterialTheme.colorScheme.primary
    var trackWidthPx by remember { mutableFloatStateOf(1f) }
    var draggingFraction by remember { mutableStateOf<Float?>(null) }

    val latestDurationMs by rememberUpdatedState(durationMs)
    val latestOnPreview by rememberUpdatedState(onPreviewPositionChange)
    val latestOnCommit by rememberUpdatedState(onSeekCommit)

    val playedFraction = draggingFraction ?: if (durationMs > 0L) {
        (positionMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f)
    } else {
        0f
    }
    val bufferedFraction = if (durationMs > 0L) {
        (bufferedPositionMs.toFloat() / durationMs.toFloat()).coerceIn(playedFraction, 1f)
    } else {
        0f
    }

    val isScrubbing = draggingFraction != null

    Box(
        modifier = modifier
            .height(32.dp)
            .onSizeChanged { size ->
                trackWidthPx = size.width.toFloat().coerceAtLeast(1f)
            }
            .semantics {
                stateDescription = "${formatDurationMs(positionMs)} / ${formatDurationMs(durationMs)}"
            }
            .pointerInput(Unit) {
                detectTapGestures { offset ->
                    val duration = latestDurationMs
                    if (duration > 0L) {
                        val fraction = (offset.x / trackWidthPx).coerceIn(0f, 1f)
                        latestOnCommit((fraction * duration).toLong())
                    }
                }
            }
            .pointerInput(Unit) {
                detectHorizontalDragGestures(
                    onDragStart = { offset ->
                        val duration = latestDurationMs
                        if (duration > 0L) {
                            val fraction = (offset.x / trackWidthPx).coerceIn(0f, 1f)
                            draggingFraction = fraction
                            latestOnPreview((fraction * duration).toLong())
                        }
                    },
                    onDragEnd = {
                        val fraction = draggingFraction
                        draggingFraction = null
                        val duration = latestDurationMs
                        if (fraction != null && duration > 0L) {
                            latestOnCommit((fraction * duration).toLong())
                        } else {
                            latestOnPreview(null)
                        }
                    },
                    onDragCancel = {
                        draggingFraction = null
                        latestOnPreview(null)
                    },
                    onHorizontalDrag = { change, _ ->
                        val duration = latestDurationMs
                        if (duration > 0L) {
                            change.consume()
                            val fraction = (change.position.x / trackWidthPx).coerceIn(0f, 1f)
                            draggingFraction = fraction
                            latestOnPreview((fraction * duration).toLong())
                        }
                    },
                )
            },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(20.dp),
        ) {
            val trackHeight = if (isScrubbing) 4.dp.toPx() else 3.dp.toPx()
            val trackTop = (size.height - trackHeight) / 2f
            val corner = CornerRadius(trackHeight / 2f, trackHeight / 2f)

            // Unplayed background track
            drawRoundRect(
                color = Color.White.copy(alpha = 0.25f),
                topLeft = Offset(0f, trackTop),
                size = Size(size.width, trackHeight),
                cornerRadius = corner,
            )

            // Actual buffered range
            if (bufferedFraction > 0f) {
                drawRoundRect(
                    color = Color.White.copy(alpha = 0.48f),
                    topLeft = Offset(0f, trackTop),
                    size = Size(size.width * bufferedFraction, trackHeight),
                    cornerRadius = corner,
                )
            }

            // Played progress range
            if (playedFraction > 0f) {
                drawRoundRect(
                    color = primaryColor,
                    topLeft = Offset(0f, trackTop),
                    size = Size(size.width * playedFraction, trackHeight),
                    cornerRadius = corner,
                )
            }

            // Scrub thumb
            val thumbRadius = if (isScrubbing) 7.5.dp.toPx() else 5.5.dp.toPx()
            val thumbX = (size.width * playedFraction).coerceIn(thumbRadius, size.width - thumbRadius)
            drawCircle(
                color = Color.White,
                radius = thumbRadius,
                center = Offset(thumbX, size.height / 2f),
            )
        }
    }
}

@Composable
private fun TimeLabel(timeMs: Long) {
    Text(
        text = formatDurationMs(timeMs),
        style = MaterialTheme.typography.labelSmall.copy(
            fontWeight = FontWeight.Medium,
            fontFeatureSettings = "tnum",
        ),
        color = Color.White.copy(alpha = 0.92f),
        maxLines = 1,
        modifier = Modifier.widthIn(min = 42.dp),
    )
}
