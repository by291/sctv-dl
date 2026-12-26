package com.sctv.dl.core.designsystem.motion

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Constraints
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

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
 * Implemented as a [ModifierNodeElement] + [LayoutModifierNode] using `placeWithLayer` instead of
 * deprecated `Modifier.composed`, avoiding extra per-item composition allocations in scrolling
 * grids while updating scale strictly on the graphics layer with zero recomposition or relayout.
 */
fun Modifier.pressScale(
    interactionSource: InteractionSource,
    pressedScale: Float = 0.985f,
): Modifier = this then PressScaleElement(
    interactionSource = interactionSource,
    pressedScale = pressedScale,
)

private data class PressScaleElement(
    val interactionSource: InteractionSource,
    val pressedScale: Float,
) : ModifierNodeElement<PressScaleNode>() {

    override fun create(): PressScaleNode = PressScaleNode(
        interactionSource = interactionSource,
        pressedScale = pressedScale,
    )

    override fun update(node: PressScaleNode) {
        node.updateParams(
            interactionSource = interactionSource,
            pressedScale = pressedScale,
        )
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "pressScale"
        properties["interactionSource"] = interactionSource
        properties["pressedScale"] = pressedScale
    }
}

private class PressScaleNode(
    private var interactionSource: InteractionSource,
    private var pressedScale: Float,
) : Modifier.Node(), LayoutModifierNode {

    private val scaleAnimatable = Animatable(1f)
    private var collectJob: Job? = null
    private var animateJob: Job? = null
    private var isCurrentlyPressed = false

    override fun onAttach() {
        startCollectingInteractions()
    }

    override fun onDetach() {
        collectJob?.cancel()
        collectJob = null
        animateJob?.cancel()
        animateJob = null
        isCurrentlyPressed = false
    }

    fun updateParams(
        interactionSource: InteractionSource,
        pressedScale: Float,
    ) {
        val sourceChanged = this.interactionSource !== interactionSource
        val scaleChanged = this.pressedScale != pressedScale
        this.interactionSource = interactionSource
        this.pressedScale = pressedScale

        if (!isAttached) {
            return
        }

        if (sourceChanged) {
            isCurrentlyPressed = false
            startCollectingInteractions()
            animateScale(target = 1f)
        } else if (scaleChanged && isCurrentlyPressed) {
            animateScale(target = pressedScale)
        }
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) {
            placeable.placeWithLayer(0, 0) {
                val currentScale = scaleAnimatable.value
                scaleX = currentScale
                scaleY = currentScale
            }
        }
    }

    private fun startCollectingInteractions() {
        collectJob?.cancel()
        val source = interactionSource
        collectJob = coroutineScope.launch {
            val activePresses = mutableListOf<PressInteraction.Press>()
            source.interactions.collect { interaction ->
                when (interaction) {
                    is PressInteraction.Press -> activePresses.add(interaction)
                    is PressInteraction.Release -> activePresses.remove(interaction.press)
                    is PressInteraction.Cancel -> activePresses.remove(interaction.press)
                }
                val nowPressed = activePresses.isNotEmpty()
                if (nowPressed != isCurrentlyPressed) {
                    isCurrentlyPressed = nowPressed
                    animateScale(target = if (nowPressed) pressedScale else 1f)
                }
            }
        }
    }

    private fun animateScale(target: Float) {
        animateJob?.cancel()
        animateJob = coroutineScope.launch {
            scaleAnimatable.animateTo(
                targetValue = target,
                animationSpec = SctvMotion.effectsSpring(visibilityThreshold = 0.001f),
            )
        }
    }
}
