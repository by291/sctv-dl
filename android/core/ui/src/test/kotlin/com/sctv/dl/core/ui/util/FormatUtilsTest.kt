package com.sctv.dl.core.ui.util

import com.sctv.dl.core.ui.theme.posterGradientSeed
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class FormatUtilsTest {

    @Test
    fun `formatDurationMs formats sub-hour and multi-hour durations and clamps negatives`() {
        assertEquals("00:00", formatDurationMs(-5_000L))
        assertEquals("00:00", formatDurationMs(0L))
        assertEquals("12:34", formatDurationMs(754_000L))
        assertEquals("1:01:01", formatDurationMs(3_661_000L))
    }

    @Test
    fun `formatBytes and formatSpeed handle zero rollover and IEC units`() {
        assertEquals("0 B", formatBytes(-10L))
        assertEquals("0 B", formatBytes(0L))
        assertEquals("512 B", formatBytes(512L))
        assertEquals("1.0 KB", formatBytes(1_024L))
        assertEquals("1.0 MB", formatBytes(1_048_575L))
        assertEquals("513.1 MB", formatBytes(538_000_000L))
        assertEquals("0 B/s", formatSpeed(0L))
        assertEquals("8.0 MB/s", formatSpeed(8L * 1024L * 1024L))
    }

    @Test
    fun `watchProgressFraction clamps safely to unit interval`() {
        assertEquals(0f, watchProgressFraction(100L, 0L))
        assertEquals(0.5f, watchProgressFraction(50L, 100L))
        assertEquals(1f, watchProgressFraction(150L, 100L))
    }

    @Test
    fun `posterGradientSeed is deterministic and non-negative`() {
        val seed = posterGradientSeed("四川新闻联播")
        assertTrue(seed >= 0)
        assertEquals(seed, posterGradientSeed("四川新闻联播"))
    }
}
