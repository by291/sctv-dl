package com.sctv.dl.core.media.player

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import java.net.HttpURLConnection

/**
 * [PlaybackEngine] implementation backed by a Media3 [ExoPlayer] instance.
 */
internal class ExoPlayerEngine(
    private val player: ExoPlayer,
) : PlaybackEngine {

    private var listener: PlaybackEngineListener? = null

    private val playerListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            listener?.onIsPlayingChanged(isPlaying)
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            when (playbackState) {
                Player.STATE_BUFFERING -> listener?.onBufferingChanged(true)
                Player.STATE_READY -> {
                    listener?.onBufferingChanged(false)
                    val duration = player.duration
                    if (duration != C.TIME_UNSET && duration > 0L) {
                        listener?.onDurationKnown(duration)
                    }
                    listener?.onPositionChanged(
                        player.currentPosition.coerceAtLeast(0L),
                        player.bufferedPosition.coerceAtLeast(0L),
                    )
                }

                Player.STATE_ENDED -> {
                    listener?.onBufferingChanged(false)
                    listener?.onPlaybackEnded()
                }

                Player.STATE_IDLE -> listener?.onBufferingChanged(false)
            }
        }

        override fun onPositionDiscontinuity(
            oldPosition: Player.PositionInfo,
            newPosition: Player.PositionInfo,
            reason: Int,
        ) {
            listener?.onPositionChanged(
                newPosition.positionMs.coerceAtLeast(0L),
                player.bufferedPosition.coerceAtLeast(0L),
            )
        }

        override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
            listener?.onSpeedChanged(playbackParameters.speed)
        }

        override fun onPlayerError(error: PlaybackException) {
            listener?.onBufferingChanged(false)
            listener?.onPlayerError(mapPlaybackError(error))
        }
    }

    init {
        player.addListener(playerListener)
    }

    override val currentPositionMs: Long
        get() = player.currentPosition.coerceAtLeast(0L)

    override val durationMs: Long
        get() = player.duration.takeIf { it != C.TIME_UNSET && it > 0L } ?: 0L

    override val bufferedPositionMs: Long
        get() = player.bufferedPosition.coerceAtLeast(0L)

    override val isPlaying: Boolean
        get() = player.isPlaying

    override val playWhenReady: Boolean
        get() = player.playWhenReady

    override val playbackSpeed: Float
        get() = player.playbackParameters.speed

    override fun setListener(listener: PlaybackEngineListener?) {
        this.listener = listener
    }

    override fun setMediaSource(
        item: PlaybackQueueItem,
        source: ResolvedPlaybackSource,
        startPositionMs: Long,
        playWhenReady: Boolean,
    ) {
        val metadataBuilder = MediaMetadata.Builder()
            .setTitle(item.content.title)
            .setArtist(item.programmeName)
        item.broadcastDate?.let(metadataBuilder::setSubtitle)
        item.content.coverUrl
            ?.takeIf { it.isNotBlank() }
            ?.let { metadataBuilder.setArtworkUri(Uri.parse(it)) }

        val mediaItem = MediaItem.Builder()
            .setMediaId(item.content.id)
            .setUri(source.uri)
            .setMediaMetadata(metadataBuilder.build())
            .build()

        player.setMediaItem(mediaItem, startPositionMs.coerceAtLeast(0L))
        player.prepare()
        player.playWhenReady = playWhenReady
    }

    override fun play() {
        player.play()
    }

    override fun pause() {
        player.pause()
    }

    override fun seekTo(positionMs: Long) {
        player.seekTo(positionMs.coerceAtLeast(0L))
    }

    override fun setPlaybackSpeed(speed: Float) {
        player.setPlaybackSpeed(speed)
    }

    override fun stop() {
        player.stop()
    }

    fun release() {
        listener = null
        player.removeListener(playerListener)
    }

    @OptIn(UnstableApi::class)
    private fun mapPlaybackError(error: PlaybackException): String {
        val cause = error.cause
        if (cause is HttpDataSource.InvalidResponseCodeException) {
            return when (cause.responseCode) {
                HttpURLConnection.HTTP_NOT_FOUND -> "视频资源不存在 (HTTP 404)"
                HttpURLConnection.HTTP_FORBIDDEN -> "视频访问受限 (HTTP 403)"
                else -> "视频加载失败 (HTTP ${cause.responseCode})"
            }
        }

        return when (error.errorCode) {
            PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND -> "本地视频文件不存在或已被移除"
            PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
            PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT,
            -> "网络连接失败，请检查网络后重试"

            else -> "播放出错，请重试"
        }
    }
}
