package com.sctv.dl.core.designsystem.util

import com.sctv.dl.core.designsystem.theme.StudioPosterPalettes
import com.sctv.dl.core.designsystem.theme.posterGradientColors
import com.sctv.dl.core.designsystem.theme.posterGradientSeed
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class FormatUtilsTest {

    @Test
    fun `formatDurationMs formats zero, negative, minutes, and hours`() {
        assertEquals("00:00", formatDurationMs(0L))
        assertEquals("00:00", formatDurationMs(-5_000L))
        assertEquals("00:00", formatDurationMs(999L))
        assertEquals("00:05", formatDurationMs(5_000L))
        assertEquals("01:00", formatDurationMs(60_000L))
        assertEquals("12:34", formatDurationMs(754_000L))
        assertEquals("1:01:01", formatDurationMs(3_661_000L))
        assertEquals("10:00:00", formatDurationMs(36_000_000L))
    }

    @Test
    fun `formatBytes uses 1024-based IEC thresholds and rounds cleanly`() {
        assertEquals("0 B", formatBytes(0L))
        assertEquals("0 B", formatBytes(-1024L))
        assertEquals("512 B", formatBytes(512L))
        assertEquals("1.0 KB", formatBytes(1_024L))
        assertEquals("1.5 KB", formatBytes(1_536L))
        assertEquals("1.0 MB", formatBytes(1_048_575L))
        assertEquals("513.1 MB", formatBytes(538_000_000L))
        assertEquals("1.0 GB", formatBytes(1_073_741_824L))
        assertEquals("1.0 TB", formatBytes(1_099_511_627_776L))
    }

    @Test
    fun `formatSpeed appends per-second suffix and clamps non-positive values`() {
        assertEquals("0 B/s", formatSpeed(0L))
        assertEquals("0 B/s", formatSpeed(-100L))
        assertEquals("512 B/s", formatSpeed(512L))
        assertEquals("8.4 MB/s", formatSpeed(8_808_038L))
    }

    @Test
    fun `watchProgressFraction clamps safely to unit interval`() {
        assertEquals(0f, watchProgressFraction(positionMs = 10_000L, durationMs = 0L))
        assertEquals(0f, watchProgressFraction(positionMs = 10_000L, durationMs = -1L))
        assertEquals(0f, watchProgressFraction(positionMs = -500L, durationMs = 10_000L))
        assertEquals(0f, watchProgressFraction(positionMs = 0L, durationMs = 10_000L))
        assertEquals(0.25f, watchProgressFraction(positionMs = 2_500L, durationMs = 10_000L), 0.0001f)
        assertEquals(1f, watchProgressFraction(positionMs = 15_000L, durationMs = 10_000L))
    }

    @Test
    fun `posterGradientSeed is deterministic, bounded, and covers multiple palettes`() {
        val sampleKeys = listOf(
            "1811314262040326146",
            "1811314262040326147",
            "1811314262040326148",
            "1811314262040326149",
            "四川新闻联播",
            "黄金三十分",
            "新闻现场",
            "今日视线",
            "吃八方",
            "廉洁四川",
            "",
        )

        val seeds = sampleKeys.map { key ->
            val first = posterGradientSeed(key)
            val second = posterGradientSeed(key)

            assertEquals(first, second, "Seed must be deterministic for key=$key")
            assertTrue(first in StudioPosterPalettes.indices, "Seed $first out of range for key=$key")
            first
        }

        assertTrue(seeds.toSet().size >= 3, "Expected varied keys to span at least 3 studio palettes")
    }

    @Test
    fun `posterGradientColors returns deterministic distinct pair matching selected palette`() {
        val seedKey = "1811314262040326146"
        val palette = StudioPosterPalettes[posterGradientSeed(seedKey)]
        val firstPair = posterGradientColors(seedKey)
        val secondPair = posterGradientColors(seedKey)

        assertEquals(firstPair, secondPair)
        assertNotEquals(firstPair.first, firstPair.second)
        assertEquals(palette.startColor, firstPair.first)
        assertEquals(palette.midColor, firstPair.second)
        assertEquals(
            posterGradientColors(""),
            posterGradientColors(""),
        )
    }
}
