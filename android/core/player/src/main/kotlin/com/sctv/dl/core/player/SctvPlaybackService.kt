package com.sctv.dl.core.player

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.net.Uri
import android.os.IBinder
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.DeviceInfo
import androidx.media3.common.FlagSet
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Metadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.common.TrackSelectionParameters
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.text.Cue
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.di.MediaOkHttp
import dagger.hilt.android.AndroidEntryPoint
import dagger.hilt.android.qualifiers.ApplicationContext
import java.net.HttpURLConnection
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import okhttp3.OkHttpClient

/**
 * Process-level bridge between [PlaybackCoordinator] and the live [SctvPlaybackService].
 *
 * Binds to [SctvPlaybackService] on demand using [MediaSessionService.SERVICE_INTERFACE] so the
 * service is created safely under Android 12+ background-start rules, exposes the in-process
 * [Player] directly for zero-IPC `PlayerSurface` rendering, and allows `ExoPlayerEngine` to
 * attach/detach cleanly across service restarts.
 */
@Singleton
class AndroidPlaybackServiceBridge @Inject constructor(
    @ApplicationContext private val context: Context,
) {

    private val _playerFlow = MutableStateFlow<Player?>(null)
    val playerFlow: StateFlow<Player?> = _playerFlow.asStateFlow()

    private val engineFlow = MutableStateFlow<PlaybackEngine?>(null)
    private val bindRequested = AtomicBoolean(false)

    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) = Unit

        override fun onServiceDisconnected(name: ComponentName?) {
            // Do not blindly clear when the service restarts in-process unless detach runs,
            // as Android may briefly disconnect on unexpected process teardown.
            bindRequested.set(false)
        }
    }

    internal suspend fun obtainEngine(): PlaybackEngine {
        engineFlow.value?.let { return it }

        if (bindRequested.compareAndSet(false, true)) {
            val intent = Intent(context, SctvPlaybackService::class.java).apply {
                action = MediaSessionService.SERVICE_INTERFACE
            }
            val bound = runCatching {
                context.bindService(intent, serviceConnection, Context.BIND_AUTO_CREATE)
            }.getOrDefault(false)
            if (!bound) {
                bindRequested.set(false)
            }
            // Start the service cleanly when invoked from foreground so playback survives unbind.
            try {
                context.startService(intent)
            } catch (_: IllegalStateException) {
                // Binding above still keeps the service alive when foreground start is restricted.
            } catch (_: SecurityException) {
                // Ignore if restricted by OEM policy; bound connection still hosts the engine.
            }
        }

        return withTimeout(SERVICE_BIND_TIMEOUT_MS) {
            engineFlow.filterNotNull().first()
        }
    }

    internal fun attach(engine: PlaybackEngine, player: Player) {
        engineFlow.value = engine
        _playerFlow.value = player
    }

    internal fun detach(engine: PlaybackEngine) {
        if (engineFlow.value === engine) {
            engineFlow.value = null
            _playerFlow.value = null
            bindRequested.set(false)
        }
    }

    private companion object {
        const val SERVICE_BIND_TIMEOUT_MS = 10_000L
    }
}

/**
 * Media3 [MediaSessionService] hosting the app's single [ExoPlayer] instance and publishing a
 * system [MediaSession] for background audio, lock-screen controls, and Bluetooth media keys.
 *
 * Uses `@MediaOkHttp OkHttpClient` via `OkHttpDataSource.Factory` wrapped in `DefaultDataSource`
 * so trusted remote hosts receive the required `Referer` header while local `content://` gallery
 * downloads play natively offline.
 */
@AndroidEntryPoint
class SctvPlaybackService : MediaSessionService() {

    @Inject
    @MediaOkHttp
    lateinit var mediaOkHttpClient: OkHttpClient

    @Inject
    lateinit var serviceBridge: AndroidPlaybackServiceBridge

    @Inject
    lateinit var playbackCoordinator: PlaybackCoordinator

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var mediaSession: MediaSession? = null
    private var sessionPlayer: SctvSessionPlayer? = null
    private var engine: ExoPlayerEngine? = null

    @OptIn(UnstableApi::class)
    override fun onCreate() {
        super.onCreate()

        val okHttpDataSourceFactory = OkHttpDataSource.Factory(mediaOkHttpClient)
        val dataSourceFactory = DefaultDataSource.Factory(this, okHttpDataSourceFactory)
        val mediaSourceFactory = DefaultMediaSourceFactory(dataSourceFactory)

        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
            .build()

        val player = ExoPlayer.Builder(this)
            .setMediaSourceFactory(mediaSourceFactory)
            .setAudioAttributes(audioAttributes, /* handleAudioFocus = */ true)
            .setHandleAudioBecomingNoisy(true)
            .build()

        val wrappedSessionPlayer = SctvSessionPlayer(
            player = player,
            hasNextProvider = { playbackCoordinator.playbackState.value.hasNext },
            onSeekToNext = {
                serviceScope.launch {
                    playbackCoordinator.playNext()
                }
            },
        )
        sessionPlayer = wrappedSessionPlayer

        val sessionBuilder = MediaSession.Builder(this, wrappedSessionPlayer)
        buildSessionActivityPendingIntent()?.let(sessionBuilder::setSessionActivity)
        val session = sessionBuilder.build()

        addSession(session)
        mediaSession = session

        val exoEngine = ExoPlayerEngine(player)
        engine = exoEngine
        serviceBridge.attach(exoEngine, player)

        serviceScope.launch {
            playbackCoordinator.playbackState
                .map { it.hasNext }
                .distinctUntilChanged()
                .collect {
                    wrappedSessionPlayer.notifyAvailableCommandsChanged()
                }
        }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? =
        mediaSession

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        val isActivelyPlaying = player != null &&
            player.playWhenReady &&
            player.mediaItemCount > 0 &&
            player.playbackState != Player.STATE_ENDED

        if (!isActivelyPlaying) {
            playbackCoordinator.pauseAndPersist()
            stopSelf()
        } else {
            playbackCoordinator.persistProgressNow()
        }
    }

    override fun onDestroy() {
        serviceScope.cancel()
        playbackCoordinator.persistProgressNow()

        engine?.let { activeEngine ->
            serviceBridge.detach(activeEngine)
            activeEngine.release()
        }
        engine = null

        mediaSession?.run {
            player.release()
            release()
        }
        mediaSession = null
        sessionPlayer = null

        super.onDestroy()
    }

    /**
     * Resolves the host launcher activity via [android.content.pm.PackageManager] so `:core:player`
     * never takes a compile-time dependency on `:app`'s `MainActivity`.
     */
    private fun buildSessionActivityPendingIntent(): PendingIntent? {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            putExtra(EXTRA_OPEN_ACTIVE_WATCH, true)
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        } ?: return null

        return PendingIntent.getActivity(
            this,
            SESSION_ACTIVITY_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private companion object {
        const val SESSION_ACTIVITY_REQUEST_CODE = 1001
    }
}

/**
 * [ForwardingPlayer] exposed strictly to [MediaSession] so lock-screen, notification, and
 * Bluetooth `Next` controls reflect and advance [PlaybackCoordinator]'s queue even though
 * [ExoPlayerEngine] loads one [MediaItem] at a time.
 *
 * Wraps registered [Player.Listener]s so `onAvailableCommandsChanged` emitted directly by the
 * underlying [ExoPlayer] never strips `COMMAND_SEEK_TO_NEXT` / `COMMAND_SEEK_TO_NEXT_MEDIA_ITEM`
 * while [hasNextProvider] returns `true`.
 */
@OptIn(UnstableApi::class)
internal class SctvSessionPlayer(
    player: Player,
    private val hasNextProvider: () -> Boolean,
    private val onSeekToNext: () -> Unit,
) : ForwardingPlayer(player) {

    private val listenerWrappers = LinkedHashMap<Player.Listener, Player.Listener>()
    private var lastNotifiedHasNext: Boolean? = null

    override fun addListener(listener: Player.Listener) {
        if (listener in listenerWrappers) {
            return
        }
        val wrapper = CommandsInterceptingListener(
            owner = this,
            delegate = listener,
            hasNextProvider = hasNextProvider,
        )
        listenerWrappers[listener] = wrapper
        wrappedPlayer.addListener(wrapper)
    }

    override fun removeListener(listener: Player.Listener) {
        val wrapper = listenerWrappers.remove(listener) ?: return
        wrappedPlayer.removeListener(wrapper)
    }

    override fun getAvailableCommands(): Player.Commands =
        adjustAvailableCommands(super.getAvailableCommands(), hasNextProvider())

    override fun isCommandAvailable(command: Int): Boolean = when (command) {
        COMMAND_SEEK_TO_NEXT,
        COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
        -> hasNextProvider()

        else -> super.isCommandAvailable(command)
    }

    override fun hasNextMediaItem(): Boolean = hasNextProvider()

    override fun seekToNext() {
        if (hasNextProvider()) {
            onSeekToNext()
        }
    }

    override fun seekToNextMediaItem() {
        if (hasNextProvider()) {
            onSeekToNext()
        }
    }

    /**
     * Pushes updated available commands to all registered [MediaSession] listeners whenever
     * [hasNextProvider] transitions between `true` and `false`.
     */
    fun notifyAvailableCommandsChanged() {
        val currentHasNext = hasNextProvider()
        if (lastNotifiedHasNext == currentHasNext) {
            return
        }
        lastNotifiedHasNext = currentHasNext

        val listenersSnapshot = listenerWrappers.keys.toList()
        if (listenersSnapshot.isEmpty()) {
            return
        }

        val updatedCommands = availableCommands
        val events = Player.Events(
            FlagSet.Builder().add(EVENT_AVAILABLE_COMMANDS_CHANGED).build(),
        )
        listenersSnapshot.forEach { listener ->
            listener.onAvailableCommandsChanged(updatedCommands)
            listener.onEvents(this, events)
        }
    }

    private companion object {
        fun adjustAvailableCommands(baseCommands: Player.Commands, hasNext: Boolean): Player.Commands =
            baseCommands.buildUpon().apply {
                if (hasNext) {
                    add(COMMAND_SEEK_TO_NEXT)
                    add(COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
                } else {
                    remove(COMMAND_SEEK_TO_NEXT)
                    remove(COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
                }
            }.build()
    }

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    private class CommandsInterceptingListener(
        private val owner: Player,
        private val delegate: Player.Listener,
        private val hasNextProvider: () -> Boolean,
    ) : Player.Listener {

        override fun onEvents(player: Player, events: Player.Events) {
            delegate.onEvents(owner, events)
        }

        override fun onTimelineChanged(timeline: Timeline, reason: Int) {
            delegate.onTimelineChanged(timeline, reason)
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            delegate.onMediaItemTransition(mediaItem, reason)
        }

        override fun onTracksChanged(tracks: Tracks) {
            delegate.onTracksChanged(tracks)
        }

        override fun onMediaMetadataChanged(mediaMetadata: MediaMetadata) {
            delegate.onMediaMetadataChanged(mediaMetadata)
        }

        override fun onPlaylistMetadataChanged(mediaMetadata: MediaMetadata) {
            delegate.onPlaylistMetadataChanged(mediaMetadata)
        }

        override fun onIsLoadingChanged(isLoading: Boolean) {
            delegate.onIsLoadingChanged(isLoading)
        }

        override fun onLoadingChanged(isLoading: Boolean) {
            delegate.onLoadingChanged(isLoading)
        }

        override fun onAvailableCommandsChanged(availableCommands: Player.Commands) {
            delegate.onAvailableCommandsChanged(
                adjustAvailableCommands(availableCommands, hasNextProvider()),
            )
        }

        override fun onTrackSelectionParametersChanged(parameters: TrackSelectionParameters) {
            delegate.onTrackSelectionParametersChanged(parameters)
        }

        override fun onPlayerStateChanged(playWhenReady: Boolean, playbackState: Int) {
            delegate.onPlayerStateChanged(playWhenReady, playbackState)
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            delegate.onPlaybackStateChanged(playbackState)
        }

        override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
            delegate.onPlayWhenReadyChanged(playWhenReady, reason)
        }

        override fun onPlaybackSuppressionReasonChanged(playbackSuppressionReason: Int) {
            delegate.onPlaybackSuppressionReasonChanged(playbackSuppressionReason)
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            delegate.onIsPlayingChanged(isPlaying)
        }

        override fun onRepeatModeChanged(repeatMode: Int) {
            delegate.onRepeatModeChanged(repeatMode)
        }

        override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) {
            delegate.onShuffleModeEnabledChanged(shuffleModeEnabled)
        }

        override fun onPlayerError(error: PlaybackException) {
            delegate.onPlayerError(error)
        }

        override fun onPlayerErrorChanged(error: PlaybackException?) {
            delegate.onPlayerErrorChanged(error)
        }

        override fun onPositionDiscontinuity(reason: Int) {
            delegate.onPositionDiscontinuity(reason)
        }

        override fun onPositionDiscontinuity(
            oldPosition: Player.PositionInfo,
            newPosition: Player.PositionInfo,
            reason: Int,
        ) {
            delegate.onPositionDiscontinuity(oldPosition, newPosition, reason)
        }

        override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
            delegate.onPlaybackParametersChanged(playbackParameters)
        }

        override fun onSeekBackIncrementChanged(seekBackIncrementMs: Long) {
            delegate.onSeekBackIncrementChanged(seekBackIncrementMs)
        }

        override fun onSeekForwardIncrementChanged(seekForwardIncrementMs: Long) {
            delegate.onSeekForwardIncrementChanged(seekForwardIncrementMs)
        }

        override fun onMaxSeekToPreviousPositionChanged(maxSeekToPreviousPositionMs: Long) {
            delegate.onMaxSeekToPreviousPositionChanged(maxSeekToPreviousPositionMs)
        }

        override fun onAudioSessionIdChanged(audioSessionId: Int) {
            delegate.onAudioSessionIdChanged(audioSessionId)
        }

        override fun onAudioAttributesChanged(audioAttributes: AudioAttributes) {
            delegate.onAudioAttributesChanged(audioAttributes)
        }

        override fun onVolumeChanged(volume: Float) {
            delegate.onVolumeChanged(volume)
        }

        override fun onSkipSilenceEnabledChanged(skipSilenceEnabled: Boolean) {
            delegate.onSkipSilenceEnabledChanged(skipSilenceEnabled)
        }

        override fun onDeviceInfoChanged(deviceInfo: DeviceInfo) {
            delegate.onDeviceInfoChanged(deviceInfo)
        }

        override fun onDeviceVolumeChanged(volume: Int, muted: Boolean) {
            delegate.onDeviceVolumeChanged(volume, muted)
        }

        override fun onVideoSizeChanged(videoSize: VideoSize) {
            delegate.onVideoSizeChanged(videoSize)
        }

        override fun onSurfaceSizeChanged(width: Int, height: Int) {
            delegate.onSurfaceSizeChanged(width, height)
        }

        override fun onRenderedFirstFrame() {
            delegate.onRenderedFirstFrame()
        }

        override fun onCues(cues: MutableList<Cue>) {
            delegate.onCues(cues)
        }

        override fun onCues(cueGroup: CueGroup) {
            delegate.onCues(cueGroup)
        }

        override fun onMetadata(metadata: Metadata) {
            delegate.onMetadata(metadata)
        }
    }
}

/**
 * [PlaybackEngine] adapter wrapping the live [ExoPlayer] hosted by [SctvPlaybackService].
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
