package com.sctv.dl.core.designsystem.component

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.theme.SctvTheme

private const val SHIMMER_DURATION_MS = 1_350

/**
 * Animated horizontal loading skeleton sized by [modifier] and clipped to [cornerRadius].
 *
 * The animated fraction is read strictly inside [drawBehind] so frames update in the
 * draw phase without triggering recomposition or relayout.
 */
@Composable
fun ShimmerBox(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 12.dp,
) {
    val extraColors = SctvTheme.extraColors
    val transition = rememberInfiniteTransition(label = "sctv_shimmer")
    val shimmerProgress by transition.animateFloat(
        initialValue = -1f,
        targetValue = 2f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = SHIMMER_DURATION_MS, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "sctv_shimmer_progress",
    )

    Spacer(
        modifier = modifier
            .clip(RoundedCornerShape(cornerRadius))
            .drawBehind {
                val bandWidth = size.width.coerceAtLeast(1f) * 0.75f
                val startX = shimmerProgress * size.width
                val brush = Brush.linearGradient(
                    colors = listOf(
                        extraColors.shimmerBase,
                        extraColors.shimmerHighlight,
                        extraColors.shimmerBase,
                    ),
                    start = Offset(x = startX, y = 0f),
                    end = Offset(x = startX + bandWidth, y = size.height * 0.25f),
                )

                drawRect(brush = brush)
            },
    )
}
