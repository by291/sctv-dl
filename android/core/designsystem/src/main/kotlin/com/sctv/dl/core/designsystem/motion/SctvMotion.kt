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
 * Shared Material 3 Expressive physics tokens and lightweight draw-phase micro-interaction
 * modifiers used consistently across `:app` and `:feature:*` modules.
 */
object SctvMotion {

    /** Standard spatial spring for page slides, drawer transitions, and card scale changes. */
    fun <T> spatialSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = 0.86f,
        stiffness = 380f,
        visibilityThreshold = visibilityThreshold,
    )

    /** Snappier expressive spring for tactile badges, pin icons, and selection checkboxes. */
    fun <T> bouncySpatialSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = 0.65f,
        stiffness = 460f,
        visibilityThreshold = visibilityThreshold,
    )

    /** Critically damped spring for non-spatial properties (alpha, tint color, progress). */
    fun <T> effectsSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = Spring.DampingRatioNoBouncy,
        stiffness = 520f,
        visibilityThreshold = visibilityThreshold,
    )
}

/**
 * Applies a subtle spring-driven micro-compression while the target [interactionSource] is pressed.
 *
 * Uses [graphicsLayer] exclusively in the draw phase so pressing cards triggers zero relayout.
 */
fun Modifier.pressScale(
    interactionSource: InteractionSource,
    pressedScale: Float = 0.97f,
): Modifier = composed {
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) pressedScale else 1f,
        animationSpec = SctvMotion.bouncySpatialSpring(visibilityThreshold = 0.001f),
        label = "sctv_press_scale",
    )

    graphicsLayer {
        scaleX = scale
        scaleY = scale
    }
}
