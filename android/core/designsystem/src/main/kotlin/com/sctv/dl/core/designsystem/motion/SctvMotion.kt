package com.sctv.dl.core.designsystem.motion

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.graphics.graphicsLayer

/**
 * Shared, restrained critically-damped physics tokens (zero bounce) and lightweight draw-phase
 * micro-interaction modifiers used consistently across `:app` and `:feature:*` modules.
 */
object SctvMotion {

    /** Critically damped spatial spring for clean, zero-overshoot layout and drawer transitions. */
    fun <T> spatialSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = Spring.DampingRatioNoBouncy,
        stiffness = 480f,
        visibilityThreshold = visibilityThreshold,
    )

    /** Fast, critically damped spring for non-spatial properties (alpha, tint color, progress). */
    fun <T> effectsSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = Spring.DampingRatioNoBouncy,
        stiffness = 620f,
        visibilityThreshold = visibilityThreshold,
    )
}

/**
 * Applies a subtle, zero-bounce micro-compression while the target [interactionSource] is pressed.
 *
 * Uses [graphicsLayer] exclusively in the draw phase so pressing cards triggers zero relayout.
 */
fun Modifier.pressScale(
    interactionSource: InteractionSource,
    pressedScale: Float = 0.985f,
): Modifier = composed {
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) pressedScale else 1f,
        animationSpec = SctvMotion.effectsSpring(visibilityThreshold = 0.001f),
        label = "sctv_press_scale",
    )

    graphicsLayer {
        scaleX = scale
        scaleY = scale
    }
}
