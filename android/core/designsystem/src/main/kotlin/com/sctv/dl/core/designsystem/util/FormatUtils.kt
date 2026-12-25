package com.sctv.dl.core.designsystem.util

import java.util.Locale

private val BYTE_UNITS = arrayOf("B", "KB", "MB", "GB", "TB")
private const val IEC_STEP = 1024.0

/**
 * Formats a playback duration in milliseconds into a clock string:
 * - Less than 1 hour: `MM:SS` (for example, `0` -> `"00:00"`, `754_000` -> `"12:34"`)
 * - 1 hour or longer: `H:MM:SS` (for example, `3_661_000` -> `"1:01:01"`)
 *
 * Negative inputs are clamped to `00:00`.
 */
fun formatDurationMs(durationMs: Long): String {
    val totalSeconds = durationMs.coerceAtLeast(0L) / 1_000L
    val hours = totalSeconds / 3_600L
    val minutes = (totalSeconds % 3_600L) / 60L
    val seconds = totalSeconds % 60L

    val paddedMinutes = minutes.toString().padStart(2, '0')
    val paddedSeconds = seconds.toString().padStart(2, '0')

    return if (hours > 0L) {
        "$hours:$paddedMinutes:$paddedSeconds"
    } else {
        "$paddedMinutes:$paddedSeconds"
    }
}

/**
 * Formats a byte count using 1024-based IEC thresholds with human-readable unit suffixes
 * (`B`, `KB`, `MB`, `GB`, `TB`), for example `538_000_000` -> `"513.1 MB"`.
 *
 * Non-positive inputs return `"0 B"`. Rounding rollover at unit boundaries is promoted
 * so values like `1_048_575` render as `"1.0 MB"` rather than `"1024.0 KB"`.
 */
fun formatBytes(bytes: Long): String {
    if (bytes <= 0L) {
        return "0 B"
    }

    if (bytes < 1_024L) {
        return "$bytes B"
    }

    var value = bytes.toDouble()
    var unitIndex = 0

    while (value >= IEC_STEP && unitIndex < BYTE_UNITS.lastIndex) {
        value /= IEC_STEP
        unitIndex += 1
    }

    // Promote when 1-decimal rounding would otherwise emit "1024.0 <unit>".
    var formatted = String.format(Locale.US, "%.1f", value)
    if (formatted == "1024.0" && unitIndex < BYTE_UNITS.lastIndex) {
        value /= IEC_STEP
        unitIndex += 1
        formatted = String.format(Locale.US, "%.1f", value)
    }

    return "$formatted ${BYTE_UNITS[unitIndex]}"
}

/**
 * Formats a transfer rate in bytes per second (for example, `"8.4 MB/s"`).
 */
fun formatSpeed(bytesPerSec: Long): String {
    if (bytesPerSec <= 0L) {
        return "0 B/s"
    }

    return "${formatBytes(bytesPerSec)}/s"
}

/**
 * Computes a safe watch-progress fraction in `[0f, 1f]` for progress bars and resume pills.
 */
fun watchProgressFraction(positionMs: Long, durationMs: Long): Float {
    if (durationMs <= 0L || positionMs <= 0L) {
        return 0f
    }

    return (positionMs.toDouble() / durationMs.toDouble()).toFloat().coerceIn(0f, 1f)
}
