package com.sctv.dl

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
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
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.media.player.EXTRA_OPEN_ACTIVE_WATCH
import com.sctv.dl.core.media.player.PlaybackCoordinator
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.navigation.SctvAppShell
import com.sctv.dl.system.PipController
import com.sctv.dl.system.SystemBarsController
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map

private data class MainPlaybackSummary(
    val currentItem: PlaybackQueueItem? = null,
    val isPlaying: Boolean = false,
    val hasNext: Boolean = false,
)

/**
 * Thin single-activity host coordinating splash handoff, media-notification return intents,
 * contextual notification permission prompts, and the [SctvAppShell].
 *
 * Picture-in-Picture and system-bar/orientation state are delegated to [PipController] and
 * [SystemBarsController] so the Activity stays concise and decoupled from individual features.
 */
@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject
    lateinit var playbackCoordinator: PlaybackCoordinator

    @Inject
    lateinit var downloadRepository: DownloadRepository

    @Inject
    lateinit var preferencesRepository: PreferencesRepository

    private lateinit var pipController: PipController
    private lateinit var systemBarsController: SystemBarsController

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

        pipController = PipController(activity = this, playbackCoordinator = playbackCoordinator)
        systemBarsController = SystemBarsController(activity = this)
        pipController.register()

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

            LaunchedEffect(darkTheme, isWatchRouteActive) {
                systemBarsController.updateAppearance(
                    darkTheme = darkTheme,
                    isWatchRouteActive = isWatchRouteActive,
                )
            }

            LaunchedEffect(
                playbackSummary.isPlaying,
                playbackSummary.hasNext,
                isWatchRouteActive,
                pipController.isInPipMode,
            ) {
                pipController.syncPlaybackActions(
                    isPlaying = playbackSummary.isPlaying,
                    hasNext = playbackSummary.hasNext,
                    isWatchRouteActive = isWatchRouteActive,
                )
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
                    isInPipMode = pipController.isInPipMode,
                    onRequestFullscreen = systemBarsController::setLandscapeFullscreen,
                    onSetImmersiveBars = systemBarsController::setImmersive,
                    onUpdatePipState = pipController::reportPipState,
                    onEnterPip = pipController::enterPipMode,
                    onPausePlayback = playbackCoordinator::pauseAndPersist,
                    onEnsureNotificationPermission = ::ensureNotificationPermission,
                    onWatchRouteActiveChanged = { active -> isWatchRouteActive = active },
                    onExitApp = ::finish,
                )
            }
        }
    }

    override fun onDestroy() {
        pipController.unregister()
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
        pipController.onPictureInPictureModeChanged(isInPictureInPictureMode)
    }

    private fun consumeOpenActiveWatchIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_OPEN_ACTIVE_WATCH, false) == true) {
            intent.removeExtra(EXTRA_OPEN_ACTIVE_WATCH)
            pendingOpenActiveWatch = true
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
