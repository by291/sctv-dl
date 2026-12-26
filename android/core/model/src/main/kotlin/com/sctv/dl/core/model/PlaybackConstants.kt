package com.sctv.dl.core.model

import java.util.Locale

/**
 * Shared watch-completion threshold (`95%`) used consistently across playback resume,
 * Home "Continue Watching", Bookmarks, and Watch History badges.
 */
const val WATCH_COMPLETION_RATIO = 0.95

/**
 * Supported playback speed presets shared across the player controls, playback settings sheet,
 * and global app settings.
 */
val SUPPORTED_PLAYBACK_SPEEDS: List<Float> = listOf(0.75f, 1.0f, 1.25f, 1.5f, 2.0f)

/**
 * Returns `true` when [positionMs] has reached at least [WATCH_COMPLETION_RATIO] of a valid
 * positive [durationMs].
 */
fun isWatchCompleted(positionMs: Long, durationMs: Long): Boolean {
    if (durationMs <= 0L || positionMs <= 0L) {
        return false
    }

    return positionMs.toDouble() / durationMs.toDouble() >= WATCH_COMPLETION_RATIO
}

/**
 * Formats a playback speed multiplier cleanly (e.g. `1.0f -> "1x"`, `1.25f -> "1.25x"`).
 */
fun formatPlaybackSpeed(speed: Float): String {
    val whole = speed.toInt()
    val isWhole = kotlin.math.abs(speed - whole) < 0.001f

    return if (isWhole) {
        "${whole}x"
    } else {
        String.format(Locale.US, "%.2f", speed).trimEnd('0').trimEnd('.') + "x"
    }
}
