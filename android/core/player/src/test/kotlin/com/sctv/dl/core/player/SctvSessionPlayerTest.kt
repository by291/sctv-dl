package com.sctv.dl.core.player

import androidx.media3.common.Player
import java.lang.reflect.InvocationHandler
import java.lang.reflect.Proxy
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertSame
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SctvSessionPlayerTest {

    @Test
    fun `hasNextMediaItem and next command availability mirror hasNextProvider dynamically`() {
        var hasNext = false
        val fakePlayer = FakeUnderlyingPlayer(
            availableCommandsSet = setOf(Player.COMMAND_PLAY_PAUSE),
        )
        val sessionPlayer = SctvSessionPlayer(
            player = fakePlayer.asPlayer(),
            hasNextProvider = { hasNext },
            onSeekToNext = {},
        )

        assertFalse(sessionPlayer.hasNextMediaItem())
        assertFalse(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT))
        assertFalse(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM))
        assertTrue(sessionPlayer.isCommandAvailable(Player.COMMAND_PLAY_PAUSE))
        assertFalse(sessionPlayer.isCommandAvailable(Player.COMMAND_SET_SPEED_AND_PITCH))

        hasNext = true
        assertTrue(sessionPlayer.hasNextMediaItem())
        assertTrue(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT))
        assertTrue(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM))
        assertTrue(sessionPlayer.isCommandAvailable(Player.COMMAND_PLAY_PAUSE))

        hasNext = false
        assertFalse(sessionPlayer.hasNextMediaItem())
        assertFalse(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT))
        assertFalse(sessionPlayer.isCommandAvailable(Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM))
    }

    @Test
    fun `seekToNext and seekToNextMediaItem delegate to coordinator only when hasNext is true`() {
        var hasNext = false
        var coordinatorNextCalls = 0
        val fakePlayer = FakeUnderlyingPlayer()
        val sessionPlayer = SctvSessionPlayer(
            player = fakePlayer.asPlayer(),
            hasNextProvider = { hasNext },
            onSeekToNext = { coordinatorNextCalls += 1 },
        )

        sessionPlayer.seekToNext()
        sessionPlayer.seekToNextMediaItem()
        assertEquals(0, coordinatorNextCalls)
        assertEquals(0, fakePlayer.seekToNextCalls)
        assertEquals(0, fakePlayer.seekToNextMediaItemCalls)

        hasNext = true
        sessionPlayer.seekToNext()
        sessionPlayer.seekToNextMediaItem()
        assertEquals(2, coordinatorNextCalls)
        assertEquals(0, fakePlayer.seekToNextCalls)
        assertEquals(0, fakePlayer.seekToNextMediaItemCalls)
    }

    @Test
    fun `addListener wraps listeners deduplicates registration and forwards callbacks cleanly`() {
        val fakePlayer = FakeUnderlyingPlayer()
        val sessionPlayer = SctvSessionPlayer(
            player = fakePlayer.asPlayer(),
            hasNextProvider = { true },
            onSeekToNext = {},
        )

        val playingEvents = mutableListOf<Boolean>()
        var eventsPlayer: Player? = null
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                playingEvents += isPlaying
            }

            override fun onEvents(player: Player, events: Player.Events) {
                eventsPlayer = player
            }
        }

        sessionPlayer.addListener(listener)
        sessionPlayer.addListener(listener)
        assertEquals(1, fakePlayer.listeners.size)

        fakePlayer.listeners.single().onIsPlayingChanged(true)
        assertEquals(listOf(true), playingEvents)

        fakePlayer.listeners.single().onEvents(
            fakePlayer.asPlayer(),
            @Suppress("UNCHECKED_CAST")
            Player.Events::class.java.constructors.single().newInstance(null) as Player.Events,
        )
        assertSame(sessionPlayer, eventsPlayer)

        sessionPlayer.removeListener(listener)
        assertTrue(fakePlayer.listeners.isEmpty())
    }

    @Test
    fun `notifyAvailableCommandsChanged is a no-op without registered listeners`() {
        var hasNext = false
        val sessionPlayer = SctvSessionPlayer(
            player = FakeUnderlyingPlayer().asPlayer(),
            hasNextProvider = { hasNext },
            onSeekToNext = {},
        )

        sessionPlayer.notifyAvailableCommandsChanged()
        hasNext = true
        sessionPlayer.notifyAvailableCommandsChanged()
    }

    private class FakeUnderlyingPlayer(
        private val availableCommandsSet: Set<Int> = emptySet(),
    ) {
        val listeners = mutableListOf<Player.Listener>()
        var seekToNextCalls = 0
        var seekToNextMediaItemCalls = 0

        private val proxy: Player by lazy {
            Proxy.newProxyInstance(
                Player::class.java.classLoader,
                arrayOf(Player::class.java),
                InvocationHandler { _, method, args ->
                    when (method.name) {
                        "addListener" -> {
                            listeners += args[0] as Player.Listener
                            null
                        }

                        "removeListener" -> {
                            listeners -= args[0] as Player.Listener
                            null
                        }

                        "isCommandAvailable" -> (args[0] as Int) in availableCommandsSet

                        "seekToNext" -> {
                            seekToNextCalls += 1
                            null
                        }

                        "seekToNextMediaItem" -> {
                            seekToNextMediaItemCalls += 1
                            null
                        }

                        "equals" -> proxy === args?.get(0)
                        "hashCode" -> System.identityHashCode(proxy)
                        "toString" -> "FakeUnderlyingPlayer"
                        else -> defaultValue(method.returnType)
                    }
                },
            ) as Player
        }

        fun asPlayer(): Player = proxy

        private fun defaultValue(returnType: Class<*>): Any? = when (returnType) {
            Boolean::class.javaPrimitiveType -> false
            Byte::class.javaPrimitiveType -> 0.toByte()
            Short::class.javaPrimitiveType -> 0.toShort()
            Int::class.javaPrimitiveType -> 0
            Long::class.javaPrimitiveType -> 0L
            Float::class.javaPrimitiveType -> 0f
            Double::class.javaPrimitiveType -> 0.0
            Char::class.javaPrimitiveType -> '\u0000'
            else -> null
        }
    }
}
