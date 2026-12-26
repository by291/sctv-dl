package com.sctv.dl.core.designsystem.motion

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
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
 * Shared Android 14–16 / Material 3 `MotionScheme.standard()` motion tokens and lightweight
 * draw-phase micro-interaction modifiers used consistently across `:app` and `:feature:*`.
 */
object SctvMotion {

    /**
     * Material 3 Emphasized Decelerate curve (`0.05, 0.7, 0.1, 1.0`): zero-latency takeoff with
     * an extended, velvety landing used for full-screen solid-sheet push and pop transitions.
     */
    val EmphasizedDecelerate: Easing = CubicBezierEasing(0.05f, 0.7f, 0.1f, 1.0f)

    /**
     * Android SystemUI predictive-back progress curve (`0.1, 0.1, 0.0, 1.0`) matching system
     * gesture navigation feedback.
     */
    val SystemTransitionEasing: Easing = CubicBezierEasing(0.1f, 0.1f, 0.0f, 1.0f)

    /** Material 3 Emphasized Accelerate curve (`0.3, 0.0, 0.8, 0.15`) for crisp, decisive exits. */
    val EmphasizedAccelerate: Easing = CubicBezierEasing(0.3f, 0.0f, 0.8f, 0.15f)

    /**
     * Matches Material 3 `MotionScheme.standard().defaultSpatialSpec()` (`damping = 0.9f`,
     * `stiffness = 700f`): organic physical settling without visible bounce.
     */
    fun <T> spatialSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = 0.9f,
        stiffness = 700f,
        visibilityThreshold = visibilityThreshold,
    )

    /**
     * Matches Material 3 `MotionScheme.standard().defaultEffectsSpec()` (`damping = 1.0f`,
     * `stiffness = 1600f`): critically damped with zero overshoot for alpha, color, and press scale.
     */
    fun <T> effectsSpring(visibilityThreshold: T? = null) = spring(
        dampingRatio = Spring.DampingRatioNoBouncy,
        stiffness = 1600f,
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
