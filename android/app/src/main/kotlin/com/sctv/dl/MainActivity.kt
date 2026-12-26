package com.sctv.dl

import android.Manifest
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.player.EXTRA_OPEN_ACTIVE_WATCH
import com.sctv.dl.core.player.PlaybackCoordinator
import com.sctv.dl.core.player.PlaybackQueueItem
import com.sctv.dl.feature.watch.WatchPipState
import com.sctv.dl.navigation.SctvAppShell
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

private data class MainPlaybackSummary(
    val currentItem: PlaybackQueueItem? = null,
    val isPlaying: Boolean = false,
    val hasNext: Boolean = false,
)

private data class PipParamsSignature(
    val isAutoPipEnabled: Boolean,
    val videoSourceRect: Rect?,
    val isPlaying: Boolean,
    val hasNext: Boolean,
)

/**
 * Single-activity host managing splash screen handoff, edge-to-edge system bar polarity,
 * Android 12+ auto-PiP and dismiss-to-pause lifecycle, landscape fullscreen orientation locking,
 * contextual notification permission prompts, and media-notification return intents.
 */
@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject
    lateinit var playbackCoordinator: PlaybackCoordinator

    @Inject
    lateinit var downloadRepository: DownloadRepository

    @Inject
    lateinit var preferencesRepository: PreferencesRepository

    private var isInPipMode by mutableStateOf(false)
    private var pendingOpenActiveWatch by mutableStateOf(false)
    private var isWatchRouteActive by mutableStateOf(false)
    private var latestPipState = WatchPipState(isAutoPipEnabled = false)
    private var lastAppliedPipSignature: PipParamsSignature? = null
    private var isPipReceiverRegistered = false

    private val pipActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                ACTION_PIP_PLAY_PAUSE -> playbackCoordinator.togglePlayPause()
                ACTION_PIP_NEXT -> lifecycleScope.launch {
                    playbackCoordinator.playNext()
                }
            }
        }
    }

    // Downloads continue gracefully even if the user declines the notification permission prompt.
    private val notificationPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        registerPipActionReceiver()

        pendingOpenActiveWatch =
            savedInstanceState?.getBoolean(KEY_PENDING_OPEN_ACTIVE_WATCH, false) ?: false
        if (savedInstanceState == null) {
            consumeOpenActiveWatchIntent(intent)
        }

        setContent {
            val preferences by preferencesRepository.preferences.collectAsStateWithLifecycle(
                initialValue = UserPreferences(),
            )
            val activeDownloadCount by downloadRepository.observeActiveCount()
                .collectAsStateWithLifecycle(initialValue = 0)
            // Observe only low-frequency playback fields so 250ms position ticks never recompose
            // the root theme or Navigation 3 shell.
            val playbackSummaryFlow = remember(playbackCoordinator) {
                playbackCoordinator.playbackState
                    .map { state ->
                        MainPlaybackSummary(
                            currentItem = state.currentItem,
                            isPlaying = state.isPlaying,
                            hasNext = state.hasNext,
                        )
                    }
                    .distinctUntilChanged()
            }
            val playbackSummary by playbackSummaryFlow.collectAsStateWithLifecycle(
                initialValue = MainPlaybackSummary(),
            )

            val systemDark = isSystemInDarkTheme()
            val darkTheme = when (preferences.themeMode) {
                ThemeMode.SYSTEM -> systemDark
                ThemeMode.LIGHT -> false
                ThemeMode.DARK -> true
            }

            // Watch renders a dark cinema stage behind the status bar even in light appearance mode.
            LaunchedEffect(darkTheme, isWatchRouteActive) {
                val statusBarStyle = if (darkTheme || isWatchRouteActive) {
                    SystemBarStyle.dark(Color.TRANSPARENT)
                } else {
                    SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                }
                val navigationBarStyle = if (darkTheme) {
                    SystemBarStyle.dark(Color.TRANSPARENT)
                } else {
                    SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                }
                enableEdgeToEdge(
                    statusBarStyle = statusBarStyle,
                    navigationBarStyle = navigationBarStyle,
                )
            }

            // Keep PiP Play/Pause icon and Next action visibility live-updated while on Watch or in PiP.
            LaunchedEffect(
                playbackSummary.isPlaying,
                playbackSummary.hasNext,
                isWatchRouteActive,
                isInPipMode,
            ) {
                if (isWatchRouteActive || isInPipMode || latestPipState.isAutoPipEnabled) {
                    updatePipParams(
                        pipState = latestPipState,
                        isPlaying = playbackSummary.isPlaying,
                        hasNext = playbackSummary.hasNext,
                    )
                }
            }

            SctvTheme(
                themeMode = preferences.themeMode,
                useDynamicColor = preferences.useDynamicColor,
            ) {
                SctvAppShell(
                    activeDownloadCount = activeDownloadCount,
                    activePlaybackItem = playbackSummary.currentItem,
                    pendingOpenActiveWatch = pendingOpenActiveWatch,
                    onOpenActiveWatchConsumed = { pendingOpenActiveWatch = false },
                    isInPipMode = isInPipMode,
                    onRequestFullscreen = ::requestFullscreen,
                    onUpdatePipState = ::onPipStateReported,
                    onEnterPip = ::enterPipMode,
                    onEnsureNotificationPermission = ::ensureNotificationPermission,
                    onWatchRouteActiveChanged = { active -> isWatchRouteActive = active },
                    onExitApp = ::finish,
                )
            }
        }
    }

    override fun onDestroy() {
        if (isPipReceiverRegistered) {
            unregisterReceiver(pipActionReceiver)
            isPipReceiverRegistered = false
        }
        super.onDestroy()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(KEY_PENDING_OPEN_ACTIVE_WATCH, pendingOpenActiveWatch)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeOpenActiveWatchIntent(intent)
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        isInPipMode = isInPictureInPictureMode

        // Exiting PiP while CREATED (rather than STARTED/RESUMED) means the user clicked '×'.
        if (!isInPictureInPictureMode && lifecycle.currentState == Lifecycle.State.CREATED) {
            playbackCoordinator.pauseAndPersist()
        }
    }

    private fun consumeOpenActiveWatchIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_OPEN_ACTIVE_WATCH, false) == true) {
            intent.removeExtra(EXTRA_OPEN_ACTIVE_WATCH)
            pendingOpenActiveWatch = true
        }
    }

    private fun registerPipActionReceiver() {
        val filter = IntentFilter().apply {
            addAction(ACTION_PIP_PLAY_PAUSE)
            addAction(ACTION_PIP_NEXT)
        }
        ContextCompat.registerReceiver(
            this,
            pipActionReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        isPipReceiverRegistered = true
    }

    private fun onPipStateReported(pipState: WatchPipState) {
        latestPipState = pipState
        val state = playbackCoordinator.playbackState.value
        updatePipParams(
            pipState = pipState,
            isPlaying = state.isPlaying,
            hasNext = state.hasNext,
        )
    }

    private fun enterPipMode() {
        val state = playbackCoordinator.playbackState.value
        val pipState = latestPipState.copy(isAutoPipEnabled = state.currentItem != null)
        latestPipState = pipState
        val params = buildPipParams(
            pipState = pipState,
            isPlaying = state.isPlaying,
            hasNext = state.hasNext,
        )
        try {
            enterPictureInPictureMode(params)
        } catch (_: IllegalStateException) {
            // Ignore when the window is not eligible to enter Picture-in-Picture.
        } catch (_: UnsupportedOperationException) {
            // Ignore on devices without Picture-in-Picture support.
        }
    }

    private fun buildPipParams(
        pipState: WatchPipState,
        isPlaying: Boolean,
        hasNext: Boolean,
    ): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
            .setAutoEnterEnabled(pipState.isAutoPipEnabled)
            .setSeamlessResizeEnabled(true)
            .setActions(buildPipActions(isPlaying = isPlaying, hasNext = hasNext))

        pipState.videoSourceRect?.let { rect ->
            if (!rect.isEmpty) {
                builder.setSourceRectHint(rect)
            }
        }

        return builder.build()
    }

    private fun buildPipActions(
        isPlaying: Boolean,
        hasNext: Boolean,
    ): List<RemoteAction> {
        val actions = mutableListOf<RemoteAction>()

        val playPauseAction = if (isPlaying) {
            RemoteAction(
                Icon.createWithResource(this, android.R.drawable.ic_media_pause),
                "暂停",
                "暂停播放",
                buildPipPendingIntent(ACTION_PIP_PLAY_PAUSE, REQUEST_PIP_PLAY_PAUSE),
            )
        } else {
            RemoteAction(
                Icon.createWithResource(this, android.R.drawable.ic_media_play),
                "播放",
                "继续播放",
                buildPipPendingIntent(ACTION_PIP_PLAY_PAUSE, REQUEST_PIP_PLAY_PAUSE),
            )
        }
        actions += playPauseAction

        if (hasNext) {
            actions += RemoteAction(
                Icon.createWithResource(this, android.R.drawable.ic_media_next),
                "下一集",
                "播放下一集",
                buildPipPendingIntent(ACTION_PIP_NEXT, REQUEST_PIP_NEXT),
            )
        }

        return actions
    }

    private fun buildPipPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(action).setPackage(packageName)
        return PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun updatePipParams(
        pipState: WatchPipState,
        isPlaying: Boolean,
        hasNext: Boolean,
    ) {
        val signature = PipParamsSignature(
            isAutoPipEnabled = pipState.isAutoPipEnabled,
            videoSourceRect = pipState.videoSourceRect?.let(::Rect),
            isPlaying = isPlaying,
            hasNext = hasNext,
        )
        if (signature == lastAppliedPipSignature) {
            return
        }

        val params = buildPipParams(
            pipState = pipState,
            isPlaying = isPlaying,
            hasNext = hasNext,
        )

        try {
            setPictureInPictureParams(params)
            lastAppliedPipSignature = signature
        } catch (_: IllegalStateException) {
            // Ignore when the window cannot update PiP params in its current lifecycle state.
        } catch (_: UnsupportedOperationException) {
            // Ignore on devices without Picture-in-Picture support.
        }
    }

    private fun requestFullscreen(fullscreen: Boolean) {
        requestedOrientation = if (fullscreen) {
            ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }

    private fun ensureNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    private companion object {
        const val KEY_PENDING_OPEN_ACTIVE_WATCH = "pending_open_active_watch"
        const val ACTION_PIP_PLAY_PAUSE = "com.sctv.dl.action.PIP_PLAY_PAUSE"
        const val ACTION_PIP_NEXT = "com.sctv.dl.action.PIP_NEXT"
        const val REQUEST_PIP_PLAY_PAUSE = 2001
        const val REQUEST_PIP_NEXT = 2002
    }
}
