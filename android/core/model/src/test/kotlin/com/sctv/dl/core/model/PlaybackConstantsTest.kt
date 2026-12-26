package com.sctv.dl.core.model

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PlaybackConstantsTest {

    @Test
    fun `isWatchCompleted enforces 95 percent threshold and guards non-positive duration`() {
        assertTrue(isWatchCompleted(positionMs = 95_000L, durationMs = 100_000L))
        assertTrue(isWatchCompleted(positionMs = 100_000L, durationMs = 100_000L))
        assertFalse(isWatchCompleted(positionMs = 94_999L, durationMs = 100_000L))
        assertFalse(isWatchCompleted(positionMs = 0L, durationMs = 100_000L))
        assertFalse(isWatchCompleted(positionMs = 10_000L, durationMs = 0L))
    }

    @Test
    fun `formatPlaybackSpeed trims redundant trailing decimals cleanly`() {
        assertEquals("0.75x", formatPlaybackSpeed(0.75f))
        assertEquals("1x", formatPlaybackSpeed(1.0f))
        assertEquals("1.25x", formatPlaybackSpeed(1.25f))
        assertEquals("1.5x", formatPlaybackSpeed(1.5f))
        assertEquals("2x", formatPlaybackSpeed(2.0f))
    }
}
