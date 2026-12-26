package com.sctv.dl.core.media.player

import androidx.media3.common.Player
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ProgrammeContent
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow

/**
 * Intent extra set on the notification `sessionActivity` [android.app.PendingIntent] so the host
 * activity can navigate directly to the currently active Watch screen without `:core:media`
 * depending on `:app`.
 */
const val EXTRA_OPEN_ACTIVE_WATCH = "com.sctv.dl.extra.OPEN_ACTIVE_WATCH"

/**
 * Single playable entry within an active playback queue.
 *
 * When [isOfflineOnly] is `true`, source resolution strictly uses verified local downloads and
 * never touches the network (nor exposes online quality switching).
 */
data class PlaybackQueueItem(
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val content: ProgrammeContent,
    val isOfflineOnly: Boolean = false,
)

/**
 * High-frequency playback timeline snapshot updated every 500ms while playing and on seeks.
 *
 * Kept strictly separate from [ActivePlaybackState] so low-frequency UI consumers never recompose
 * on every playback tick.
 */
data class PlaybackProgress(
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val bufferedPositionMs: Long = 0L,
)

/**
 * One-shot playback notifications emitted over a buffered channel rather than sticky state fields.
 */
sealed interface PlaybackEvent {
    /** Emitted when playback automatically resumed from a previously watched timestamp. */
    data class ResumedFrom(val positionMs: Long) : PlaybackEvent

    /** Emitted for non-blocking feedback (e.g. unavailable quality switch or end of queue). */
    data class TransientMessage(val message: String) : PlaybackEvent
}

/**
 * Immutable low-frequency UI snapshot of active playback exposed by [PlaybackCoordinator].
 *
 * High-frequency position and buffer ticks live exclusively in [PlaybackCoordinator.playbackProgress].
 */
data class ActivePlaybackState(
    val currentItem: PlaybackQueueItem? = null,
    val queue: List<PlaybackQueueItem> = emptyList(),
    val currentIndex: Int = -1,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val durationMs: Long = 0L,
    val speed: Float = 1.0f,
    val autoPlay: Boolean = true,
    val autoPlayNext: Boolean = true,
    val activeQuality: DownloadQuality = DownloadQuality.ORIGINAL,
    val hasStandardQuality: Boolean = false,
    val isLocalPlayback: Boolean = false,
    val hasNext: Boolean = false,
    val errorMessage: String? = null,
)

/**
 * Public playback command and state contract implemented directly by [PlaybackCoordinator].
 *
 * Allows feature ViewModels (such as `WatchViewModel`) to depend on [PlaybackController] for
 * clean JVM unit testing without maintaining a manual forwarding proxy wrapper.
 */
interface PlaybackController {
    val playbackState: StateFlow<ActivePlaybackState>
    val playbackProgress: StateFlow<PlaybackProgress>
    val playbackEvents: Flow<PlaybackEvent>
    val playerFlow: StateFlow<Player?>

    suspend fun loadQueue(
        items: List<PlaybackQueueItem>,
        startIndex: Int,
        resumePositionMs: Long? = null,
    )

    suspend fun upgradeQueueKeepingCurrent(items: List<PlaybackQueueItem>): Boolean
    suspend fun switchQuality(quality: DownloadQuality)
    suspend fun setSpeed(speed: Float)
    fun setTemporarySpeed(speed: Float?)
    suspend fun setAutoPlay(enabled: Boolean)
    suspend fun setAutoPlayNext(enabled: Boolean)
    fun togglePlayPause()
    fun seekTo(positionMs: Long)
    fun seekBy(deltaMs: Long)
    suspend fun playIndex(index: Int)
    suspend fun playNext()
    suspend fun retryCurrent()
    fun pauseAndPersist()
    fun restartFromBeginning()
}

/**
 * Listener invoked by [PlaybackEngine] implementations whenever player state changes (including
 * changes initiated externally via MediaSession notifications or Bluetooth media buttons).
 */
internal interface PlaybackEngineListener {
    fun onIsPlayingChanged(isPlaying: Boolean)
    fun onBufferingChanged(isBuffering: Boolean)
    fun onDurationKnown(durationMs: Long)
    fun onPositionChanged(positionMs: Long, bufferedPositionMs: Long)
    fun onSpeedChanged(speed: Float)
    fun onPlaybackEnded()
    fun onPlayerError(message: String)
}

/**
 * Narrow playback engine contract decoupling [PlaybackCoordinator] from Android/ExoPlayer so all
 * queue, resume, persistence, quality-switching, and error-recovery logic runs deterministically
 * in JVM unit tests.
 */
internal interface PlaybackEngine {
    val currentPositionMs: Long
    val durationMs: Long
    val bufferedPositionMs: Long
    val isPlaying: Boolean
    val playWhenReady: Boolean
    val playbackSpeed: Float

    fun setListener(listener: PlaybackEngineListener?)

    fun setMediaSource(
        item: PlaybackQueueItem,
        source: ResolvedPlaybackSource,
        startPositionMs: Long,
        playWhenReady: Boolean,
    )

    fun play()
    fun pause()
    fun seekTo(positionMs: Long)
    fun setPlaybackSpeed(speed: Float)
    fun stop()
}

/**
 * Bridges [PlaybackCoordinator] to the process's [SctvPlaybackService] so playback starts the
 * MediaSession foreground service and exposes the live in-process [Player] to Compose surfaces.
 */
internal interface PlaybackServiceBridge {
    val playerFlow: StateFlow<Player?>

    suspend fun obtainEngine(): PlaybackEngine

    fun releaseBindingIfIdle() = Unit
}
