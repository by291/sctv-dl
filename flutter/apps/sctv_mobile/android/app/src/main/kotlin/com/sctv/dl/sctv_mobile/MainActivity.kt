package com.sctv.dl.sctv_mobile

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.util.Rational
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val PIP_CHANNEL = "com.sctv.dl/pip"
        private const val MIN_PIP_RATIO = 0.42f
        private const val MAX_PIP_RATIO = 2.39f
    }

    private var pipChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
        pipChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> {
                    val supported = packageManager.hasSystemFeature(
                        PackageManager.FEATURE_PICTURE_IN_PICTURE
                    )
                    result.success(supported)
                }

                "enterPip" -> {
                    if (!packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val width = (call.argument<Number>("width")?.toInt() ?: 16).coerceAtLeast(1)
                    val height = (call.argument<Number>("height")?.toInt() ?: 9).coerceAtLeast(1)
                    val ratio = clampAspectRatio(width, height)
                    val params = PictureInPictureParams.Builder()
                        .setAspectRatio(ratio)
                        .build()
                    val entered = try {
                        enterPictureInPictureMode(params)
                    } catch (_: IllegalStateException) {
                        false
                    }
                    result.success(entered)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("onPipModeChanged", isInPictureInPictureMode)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        pipChannel?.setMethodCallHandler(null)
        pipChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun clampAspectRatio(width: Int, height: Int): Rational {
        val raw = width.toFloat() / height.toFloat()
        return when {
            raw < MIN_PIP_RATIO -> Rational(42, 100)
            raw > MAX_PIP_RATIO -> Rational(239, 100)
            else -> Rational(width, height)
        }
    }
}
