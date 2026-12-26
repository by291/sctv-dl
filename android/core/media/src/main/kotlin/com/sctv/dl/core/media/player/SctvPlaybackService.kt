package com.sctv.dl.core.media.player

import android.app.PendingIntent
import android.content.Intent
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.sctv.dl.core.data.di.MediaOkHttp
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient

/**
 * Media3 [MediaSessionService] hosting the app's single [ExoPlayer] instance and publishing a
 * system [MediaSession] for background audio, lock-screen controls, and Bluetooth media keys.
 */
@AndroidEntryPoint
class SctvPlaybackService : MediaSessionService() {

    @Inject
    @MediaOkHttp
    lateinit var mediaOkHttpClient: OkHttpClient

    @Inject
    lateinit var serviceConnection: PlaybackServiceConnection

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
            // Let ExoPlayer manage Android audio focus automatically during playback.
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .build()

        val wrappedSessionPlayer = SctvSessionPlayer(
            player = player,
            hasNextProvider = { playbackCoordinator.playbackState.value.hasNext },
            onSeekToNext = {
                serviceScope.launch {
                    playbackCoordinator.playNext()
                }
            }
        )
        sessionPlayer = wrappedSessionPlayer

        val sessionBuilder = MediaSession.Builder(this, wrappedSessionPlayer)
        buildSessionActivityPendingIntent()?.let(sessionBuilder::setSessionActivity)
        val session = sessionBuilder.build()

        addSession(session)
        mediaSession = session

        val exoEngine = ExoPlayerEngine(player)
        engine = exoEngine
        serviceConnection.attach(exoEngine, player)

        serviceScope.launch {
            playbackCoordinator.playbackState
                .map { it.hasNext }
                .distinctUntilChanged()
                .collect {
                    wrappedSessionPlayer.notifyAvailableCommandsChanged()
                }
        }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = mediaSession

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        val isActivelyPlaying = player != null &&
            player.playWhenReady &&
            player.mediaItemCount > 0 &&
            player.playbackState != Player.STATE_ENDED

        if (!isActivelyPlaying) {
            playbackCoordinator.pauseAndPersist()
            // Release the in-process BIND_AUTO_CREATE connection so `stopSelf()` actually destroys
            // the idle service rather than keeping it alive for the process lifetime.
            serviceConnection.unbindIfBound()
            stopSelf()
        } else {
            playbackCoordinator.persistProgressNow()
        }
    }

    override fun onDestroy() {
        serviceScope.cancel()
        playbackCoordinator.persistProgressNow()

        engine?.let { activeEngine ->
            serviceConnection.detach(activeEngine)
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

    private fun buildSessionActivityPendingIntent(): PendingIntent? {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            putExtra(EXTRA_OPEN_ACTIVE_WATCH, true)
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        } ?: return null

        return PendingIntent.getActivity(
            this,
            SESSION_ACTIVITY_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private companion object {
        const val SESSION_ACTIVITY_REQUEST_CODE = 1001
    }
}
