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
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.network.MediaOkHttp
import dagger.hilt.android.AndroidEntryPoint
import dagger.hilt.android.qualifiers.ApplicationContext
import java.net.HttpURLConnection
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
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

    private var mediaSession: MediaSession? = null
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

        val sessionBuilder = MediaSession.Builder(this, player)
        buildSessionActivityPendingIntent()?.let(sessionBuilder::setSessionActivity)
        val session = sessionBuilder.build()

        addSession(session)
        mediaSession = session

        val exoEngine = ExoPlayerEngine(player)
        engine = exoEngine
        serviceBridge.attach(exoEngine, player)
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
