package com.sctv.dl.core.ui.util

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri

/**
 * Unwraps nested [ContextWrapper] layers to locate the hosting [Activity], or `null` if hosted
 * outside an Activity context.
 */
tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

/**
 * Shares either a local MediaStore MP4 file (`video/mp4` with read URI permission grant) or a
 * plain text summary / remote URL via the system chooser.
 *
 * Returns `true` when the chooser launched, or `false` when no target app was available or URI
 * permission was denied.
 */
fun shareVideo(
    context: Context,
    title: String,
    localMediaStoreUri: String? = null,
    remoteFallbackText: String? = null,
): Boolean {
    val shareIntent = if (!localMediaStoreUri.isNullOrBlank()) {
        val parsedUri = Uri.parse(localMediaStoreUri)
        Intent(Intent.ACTION_SEND).apply {
            type = "video/mp4"
            putExtra(Intent.EXTRA_STREAM, parsedUri)
            putExtra(Intent.EXTRA_SUBJECT, title)
            clipData = ClipData.newRawUri(title, parsedUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    } else if (!remoteFallbackText.isNullOrBlank()) {
        Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_SUBJECT, title)
            putExtra(Intent.EXTRA_TEXT, remoteFallbackText)
        }
    } else {
        return false
    }

    return try {
        val chooser = Intent.createChooser(shareIntent, "分享视频")
        if (context !is Activity) {
            chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(chooser)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}
