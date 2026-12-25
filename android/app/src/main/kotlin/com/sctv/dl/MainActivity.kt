package com.sctv.dl

import android.Manifest
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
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
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.designsystem.theme.SctvTheme
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.player.EXTRA_OPEN_ACTIVE_WATCH
import com.sctv.dl.core.player.PlaybackCoordinator
import com.sctv.dl.feature.watch.WatchPipState
import com.sctv.dl.navigation.SctvAppShell
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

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

    // Downloads continue gracefully even if the user declines the notification permission prompt.
    private val notificationPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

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
            val playbackState by playbackCoordinator.playbackState.collectAsStateWithLifecycle()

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

            SctvTheme(
                themeMode = preferences.themeMode,
                useDynamicColor = preferences.useDynamicColor,
            ) {
                SctvAppShell(
                    activeDownloadCount = activeDownloadCount,
                    activePlaybackItem = playbackState.currentItem,
                    pendingOpenActiveWatch = pendingOpenActiveWatch,
                    onOpenActiveWatchConsumed = { pendingOpenActiveWatch = false },
                    isInPipMode = isInPipMode,
                    onRequestFullscreen = ::requestFullscreen,
                    onUpdatePipState = ::updatePipParams,
                    onEnsureNotificationPermission = ::ensureNotificationPermission,
                    onWatchRouteActiveChanged = { active -> isWatchRouteActive = active },
                    onExitApp = ::finish,
                )
            }
        }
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

    private fun updatePipParams(pipState: WatchPipState) {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
            .setAutoEnterEnabled(pipState.isAutoPipEnabled)
            .setSeamlessResizeEnabled(true)

        pipState.videoSourceRect?.let { rect ->
            if (!rect.isEmpty) {
                builder.setSourceRectHint(rect)
            }
        }

        try {
            setPictureInPictureParams(builder.build())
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
    }
}
