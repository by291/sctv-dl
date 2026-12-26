package com.sctv.dl.core.media.player

import androidx.annotation.OptIn
import androidx.media3.common.ForwardingSimpleBasePlayer
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/**
 * Lightweight [ForwardingSimpleBasePlayer] wrapper published to Media3's `MediaSession`.
 *
 * Because SCTV resolves each episode's stream lazily (local-first offline vs online fallback),
 * `ExoPlayer` holds one active `MediaItem` at a time. Overriding [getState] and [handleSeek] on
 * Media3's built-in [ForwardingSimpleBasePlayer] exposes `COMMAND_SEEK_TO_NEXT` /
 * `COMMAND_SEEK_TO_NEXT_MEDIA_ITEM` to notification & Bluetooth controls in ~40 lines without
 * manually proxying 35 `Player.Listener` methods.
 */
@OptIn(UnstableApi::class)
internal class SctvSessionPlayer(
    player: Player,
    private val hasNextProvider: () -> Boolean,
    private val onSeekToNext: () -> Unit,
) : ForwardingSimpleBasePlayer(player) {

    override fun getState(): State {
        val baseState = super.getState()
        if (!hasNextProvider()) {
            return baseState
        }

        val augmentedCommands = baseState.availableCommands.buildUpon()
            .add(COMMAND_SEEK_TO_NEXT)
            .add(COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
            .build()

        return baseState.buildUpon()
            .setAvailableCommands(augmentedCommands)
            .build()
    }

    override fun handleSeek(
        mediaItemIndex: Int,
        positionMs: Long,
        seekCommand: Int,
    ): ListenableFuture<*> {
        val isNextCommand =
            seekCommand == COMMAND_SEEK_TO_NEXT || seekCommand == COMMAND_SEEK_TO_NEXT_MEDIA_ITEM

        if (isNextCommand && hasNextProvider()) {
            onSeekToNext()
            return Futures.immediateVoidFuture()
        }

        return super.handleSeek(mediaItemIndex, positionMs, seekCommand)
    }

    /** Notifies `MediaSession` whenever the queue's `hasNext` availability changes. */
    fun notifyAvailableCommandsChanged() {
        invalidateState()
    }
}
