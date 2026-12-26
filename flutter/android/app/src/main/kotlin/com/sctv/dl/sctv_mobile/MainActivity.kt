package com.sctv.dl.sctv_mobile

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.util.Rational
import androidx.lifecycle.Lifecycle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Host Android activity bridging Picture-in-Picture lifecycle (including API 31+ auto-enter and
 * explicit dismissal detection) and MediaStore `content://` readability checks to Flutter.
 */
class MainActivity : AudioServiceActivity() {
    companion object {
        private const val PIP_CHANNEL = "com.sctv.dl/pip"
        private const val MEDIA_STORE_CHANNEL = "com.sctv.dl/media_store"
        private const val MIN_PIP_RATIO = 0.42f
        private const val MAX_PIP_RATIO = 2.39f
    }

    private var pipChannel: MethodChannel? = null
    private var mediaStoreChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configurePipChannel(flutterEngine)
        configureMediaStoreChannel(flutterEngine)
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("onPipModeChanged", isInPictureInPictureMode)

        // When exiting PiP while the activity is already stopped (CREATED), the user explicitly
        // dismissed the floating PiP window to close it rather than expanding back into the app.
        if (!isInPictureInPictureMode && lifecycle.currentState == Lifecycle.State.CREATED) {
            pipChannel?.invokeMethod("onPipDismissed", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        pipChannel?.setMethodCallHandler(null)
        pipChannel = null
        mediaStoreChannel?.setMethodCallHandler(null)
        mediaStoreChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun configurePipChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
        pipChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> {
                    result.success(hasPipFeature())
                }

                "enterPip" -> {
                    if (!hasPipFeature()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    val params = buildPipParams(
                        width = call.argument<Number>("width")?.toInt() ?: 16,
                        height = call.argument<Number>("height")?.toInt() ?: 9,
                        autoEnterEnabled = call.argument<Boolean>("autoEnterEnabled") ?: false
                    )
                    val entered = try {
                        enterPictureInPictureMode(params)
                    } catch (_: IllegalStateException) {
                        false
                    }
                    result.success(entered)
                }

                "setAutoEnterEnabled" -> {
                    if (!hasPipFeature()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val params = buildPipParams(
                        width = call.argument<Number>("width")?.toInt() ?: 16,
                        height = call.argument<Number>("height")?.toInt() ?: 9,
                        autoEnterEnabled = enabled
                    )
                    val updated = try {
                        setPictureInPictureParams(params)
                        true
                    } catch (_: IllegalStateException) {
                        false
                    }
                    result.success(updated)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun configureMediaStoreChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_STORE_CHANNEL)
        mediaStoreChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "contentUriExists" -> {
                    val rawUri = call.argument<String>("uri")?.trim().orEmpty()
                    if (!rawUri.startsWith("content://")) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    val exists = try {
                        contentResolver.openAssetFileDescriptor(Uri.parse(rawUri), "r")?.use {
                            true
                        } ?: false
                    } catch (_: Exception) {
                        false
                    }
                    result.success(exists)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun hasPipFeature(): Boolean =
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun buildPipParams(
        width: Int,
        height: Int,
        autoEnterEnabled: Boolean
    ): PictureInPictureParams = PictureInPictureParams.Builder()
        .setAspectRatio(clampAspectRatio(width.coerceAtLeast(1), height.coerceAtLeast(1)))
        .setAutoEnterEnabled(autoEnterEnabled)
        .build()

    private fun clampAspectRatio(width: Int, height: Int): Rational {
        val raw = width.toFloat() / height.toFloat()
        return when {
            raw < MIN_PIP_RATIO -> Rational(42, 100)
            raw > MAX_PIP_RATIO -> Rational(239, 100)
            else -> Rational(width, height)
        }
    }
}
