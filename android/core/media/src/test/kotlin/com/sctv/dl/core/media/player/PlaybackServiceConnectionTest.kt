package com.sctv.dl.core.media.player

import androidx.media3.common.Player
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertSame
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test

class PlaybackServiceConnectionTest {

    @Test
    fun `resets bindRequested after timeout so subsequent obtainEngine retries cleanly`() = runTest {
        val bindCalls = AtomicInteger(0)
        val unbindCalls = AtomicInteger(0)
        val dummyEngine = DummyEngine()
        lateinit var connection: PlaybackServiceConnection

        connection = PlaybackServiceConnection(
            bindServiceAction = {
                val attempt = bindCalls.incrementAndGet()
                if (attempt == 2) {
                    // Simulate successful attachment on second attempt.
                    connection.attach(dummyEngine, dummyPlayerProxy())
                }
                true
            },
            startServiceAction = {},
            unbindServiceAction = { unbindCalls.incrementAndGet() },
            bindTimeoutMs = 50L,
        )

        var timedOut = false
        try {
            connection.obtainEngine()
        } catch (_: TimeoutCancellationException) {
            timedOut = true
        }
        assertEquals(true, timedOut)
        assertEquals(1, bindCalls.get())
        assertEquals(1, unbindCalls.get())

        val obtained = connection.obtainEngine()
        assertSame(dummyEngine, obtained)
        assertEquals(2, bindCalls.get())

        connection.unbindIfBound()
        assertEquals(2, unbindCalls.get())
    }

    private fun dummyPlayerProxy(): Player = java.lang.reflect.Proxy.newProxyInstance(
        Player::class.java.classLoader,
        arrayOf(Player::class.java),
    ) { _, _, _ -> null } as Player

    private class DummyEngine : PlaybackEngine {
        override val currentPositionMs: Long = 0L
        override val durationMs: Long = 0L
        override val bufferedPositionMs: Long = 0L
        override val isPlaying: Boolean = false
        override val playWhenReady: Boolean = false
        override val playbackSpeed: Float = 1.0f
        override fun setListener(listener: PlaybackEngineListener?) = Unit
        override fun setMediaSource(
            item: PlaybackQueueItem,
            source: ResolvedPlaybackSource,
            startPositionMs: Long,
            playWhenReady: Boolean,
        ) = Unit
        override fun play() = Unit
        override fun pause() = Unit
        override fun seekTo(positionMs: Long) = Unit
        override fun setPlaybackSpeed(speed: Float) = Unit
        override fun stop() = Unit
    }
}
