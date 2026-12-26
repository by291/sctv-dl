package com.sctv.dl.system

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import com.sctv.dl.core.media.player.PlaybackCoordinator
import kotlinx.coroutines.launch

/**
 * Picture-in-Picture configuration reported by the active video player stage.
 */
data class PipState(
    val isAutoPipEnabled: Boolean = false,
    val videoSourceRect: Rect? = null,
)

/**
 * Single owner of Android 12+ Picture-in-Picture parameters, signature-deduplicated updates,
 * remote action broadcasts (`Play/Pause` and `Next`), and dismiss-to-pause lifecycle handling.
 *
 * Kept decoupled from any individual feature package so [com.sctv.dl.MainActivity] remains thin
 * and free of feature-specific imports.
 */
class PipController(
    private val activity: ComponentActivity,
    private val playbackCoordinator: PlaybackCoordinator,
) {

    /** Compose-observable flag indicating whether the activity is currently in PiP mode. */
    var isInPipMode: Boolean by mutableStateOf(false)
        private set

    private var latestPipState = PipState(isAutoPipEnabled = false)
    private var lastAppliedSignature: PipParamsSignature? = null
    private var isReceiverRegistered = false

    private val pipActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                ACTION_PIP_PLAY_PAUSE -> playbackCoordinator.togglePlayPause()
                ACTION_PIP_NEXT -> activity.lifecycleScope.launch {
                    playbackCoordinator.playNext()
                }
            }
        }
    }

    /** Registers the non-exported PiP remote-action broadcast receiver. */
    fun register() {
        if (isReceiverRegistered) {
            return
        }

        val filter = IntentFilter().apply {
            addAction(ACTION_PIP_PLAY_PAUSE)
            addAction(ACTION_PIP_NEXT)
        }
        ContextCompat.registerReceiver(
            activity,
            pipActionReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        isReceiverRegistered = true
    }

    /** Unregisters the PiP remote-action broadcast receiver on Activity destruction. */
    fun unregister() {
        if (!isReceiverRegistered) {
            return
        }

        activity.unregisterReceiver(pipActionReceiver)
        isReceiverRegistered = false
    }

    /** Updates auto-PiP eligibility and source rect reported by the active player surface. */
    fun reportPipState(pipState: PipState) {
        latestPipState = pipState
        val playbackState = playbackCoordinator.playbackState.value
        applyPipParamsIfChanged(
            pipState = pipState,
            isPlaying = playbackState.isPlaying,
            hasNext = playbackState.hasNext,
        )
    }

    /** Synchronizes PiP remote actions when playback play/pause or queue-next state changes. */
    fun syncPlaybackActions(
        isPlaying: Boolean,
        hasNext: Boolean,
        isWatchRouteActive: Boolean,
    ) {
        if (!isWatchRouteActive && !isInPipMode) {
            return
        }

        applyPipParamsIfChanged(
            pipState = latestPipState,
            isPlaying = isPlaying,
            hasNext = hasNext,
        )
    }

    /** Explicitly enters Picture-in-Picture mode using the latest player geometry and actions. */
    fun enterPipMode() {
        val state = playbackCoordinator.playbackState.value
        val pipState = latestPipState.copy(isAutoPipEnabled = state.currentItem != null)
        latestPipState = pipState

        val params = buildPipParams(
            pipState = pipState,
            isPlaying = state.isPlaying,
            hasNext = state.hasNext,
        )

        try {
            activity.enterPictureInPictureMode(params)
        } catch (_: IllegalStateException) {
            // Ignore when the window is not eligible to enter Picture-in-Picture.
        } catch (_: UnsupportedOperationException) {
            // Ignore on devices without Picture-in-Picture support.
        }
    }

    /**
     * Handles [ComponentActivity.onPictureInPictureModeChanged], pausing playback when the user
     * dismisses the PiP floating window (indicated by leaving PiP while in [Lifecycle.State.CREATED]).
     */
    fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean) {
        isInPipMode = isInPictureInPictureMode

        if (!isInPictureInPictureMode && activity.lifecycle.currentState == Lifecycle.State.CREATED) {
            playbackCoordinator.pauseAndPersist()
        }
    }

    private fun applyPipParamsIfChanged(
        pipState: PipState,
        isPlaying: Boolean,
        hasNext: Boolean,
    ) {
        val signature = PipParamsSignature(
            isAutoPipEnabled = pipState.isAutoPipEnabled,
            videoSourceRect = pipState.videoSourceRect?.let(::Rect),
            isPlaying = isPlaying,
            hasNext = hasNext,
        )
        if (signature == lastAppliedSignature) {
            return
        }

        val params = buildPipParams(
            pipState = pipState,
            isPlaying = isPlaying,
            hasNext = hasNext,
        )

        try {
            activity.setPictureInPictureParams(params)
            lastAppliedSignature = signature
        } catch (_: IllegalStateException) {
            // Ignore when the window cannot update PiP params in its current lifecycle state.
        } catch (_: UnsupportedOperationException) {
            // Ignore on devices without Picture-in-Picture support.
        }
    }

    private fun buildPipParams(
        pipState: PipState,
        isPlaying: Boolean,
        hasNext: Boolean,
    ): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(PIP_ASPECT_WIDTH, PIP_ASPECT_HEIGHT))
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
    ): List<RemoteAction> = buildList {
        add(
            if (isPlaying) {
                RemoteAction(
                    Icon.createWithResource(activity, android.R.drawable.ic_media_pause),
                    "暂停",
                    "暂停播放",
                    buildPipPendingIntent(ACTION_PIP_PLAY_PAUSE, REQUEST_PIP_PLAY_PAUSE),
                )
            } else {
                RemoteAction(
                    Icon.createWithResource(activity, android.R.drawable.ic_media_play),
                    "播放",
                    "继续播放",
                    buildPipPendingIntent(ACTION_PIP_PLAY_PAUSE, REQUEST_PIP_PLAY_PAUSE),
                )
            },
        )

        if (hasNext) {
            add(
                RemoteAction(
                    Icon.createWithResource(activity, android.R.drawable.ic_media_next),
                    "下一集",
                    "播放下一集",
                    buildPipPendingIntent(ACTION_PIP_NEXT, REQUEST_PIP_NEXT),
                ),
            )
        }
    }

    private fun buildPipPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(action).setPackage(activity.packageName)
        return PendingIntent.getBroadcast(
            activity,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private data class PipParamsSignature(
        val isAutoPipEnabled: Boolean,
        val videoSourceRect: Rect?,
        val isPlaying: Boolean,
        val hasNext: Boolean,
    )

    private companion object {
        const val PIP_ASPECT_WIDTH = 16
        const val PIP_ASPECT_HEIGHT = 9
        const val ACTION_PIP_PLAY_PAUSE = "com.sctv.dl.action.PIP_PLAY_PAUSE"
        const val ACTION_PIP_NEXT = "com.sctv.dl.action.PIP_NEXT"
        const val REQUEST_PIP_PLAY_PAUSE = 2001
        const val REQUEST_PIP_NEXT = 2002
    }
}
