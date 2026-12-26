package com.sctv.dl.system

import android.content.pm.ActivityInfo
import androidx.activity.ComponentActivity
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

/**
 * Single owner of system bar appearance polarity, immersive fullscreen/PiP bar hiding, and
 * landscape orientation locking for [ComponentActivity].
 *
 * Centralizing all [WindowInsetsControllerCompat] calls here prevents conflicting status-bar
 * toggles between `MainActivity` and feature screens during route transitions or rotation.
 */
class SystemBarsController(
    private val activity: ComponentActivity,
) {

    private var isImmersiveApplied: Boolean = false

    private val insetsController: WindowInsetsControllerCompat
        get() = WindowInsetsControllerCompat(activity.window, activity.window.decorView)

    /**
     * Updates status and navigation bar icon polarity without re-invoking `enableEdgeToEdge()`.
     *
     * Watch renders a dark cinema stage behind the status bar even in light theme mode, so status
     * bar icons always remain light whenever [isWatchRouteActive] is `true`.
     */
    fun updateAppearance(
        darkTheme: Boolean,
        isWatchRouteActive: Boolean,
    ) {
        val controller = insetsController
        controller.isAppearanceLightStatusBars = !darkTheme && !isWatchRouteActive
        controller.isAppearanceLightNavigationBars = !darkTheme
    }

    /**
     * Hides or restores system bars for landscape fullscreen and Picture-in-Picture modes.
     */
    fun setImmersive(immersive: Boolean) {
        if (immersive == isImmersiveApplied) {
            return
        }

        val controller = insetsController
        if (immersive) {
            controller.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            controller.hide(WindowInsetsCompat.Type.systemBars())
        } else {
            controller.show(WindowInsetsCompat.Type.systemBars())
        }
        isImmersiveApplied = immersive
    }

    /**
     * Locks sensor-landscape orientation during fullscreen playback and unlocks back to system
     * rotation when exiting fullscreen.
     */
    fun setLandscapeFullscreen(fullscreen: Boolean) {
        activity.requestedOrientation = if (fullscreen) {
            ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }
}
