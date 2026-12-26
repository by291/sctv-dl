package com.sctv.dl.core.media.download

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.sctv.dl.core.data.di.ApplicationScope
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout

/**
 * Handles Pause and Cancel action intents dispatched from the ongoing download notification.
 *
 * Uses the shared [@ApplicationScope] with an 8-second [withTimeout] guard around `goAsync()`
 * so broadcast work finishes cleanly well within Android's 10-second ANR window without leaking
 * ad-hoc scopes or reaching directly into Room DAOs.
 *
 * Registered with `android:exported="false"` in `core:media/src/main/AndroidManifest.xml`.
 */
@AndroidEntryPoint
class DownloadActionReceiver : BroadcastReceiver() {

    @Inject
    @ApplicationScope
    lateinit var applicationScope: CoroutineScope

    @Inject
    lateinit var downloadManager: SctvDownloadManager

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val contentId = intent.getStringExtra(DownloadNotifications.EXTRA_CONTENT_ID)
        val pendingResult = goAsync()

        applicationScope.launch(Dispatchers.IO) {
            try {
                withTimeout(BROADCAST_TIMEOUT_MS) {
                    handleDownloadNotificationAction(
                        action = action,
                        contentId = contentId,
                        downloadManager = downloadManager,
                    )
                }
            } catch (_: TimeoutCancellationException) {
                // Release BroadcastReceiver before Android's 10s ANR deadline if I/O stalls.
            } finally {
                pendingResult.finish()
            }
        }
    }

    private companion object {
        const val BROADCAST_TIMEOUT_MS = 8_000L
    }
}

/**
 * Dispatches a notification broadcast [action] against [downloadManager], catching transient
 * IO/SQLite failures so background broadcast handling cannot crash the app process while
 * preserving cooperative coroutine cancellation.
 */
internal suspend fun handleDownloadNotificationAction(
    action: String,
    contentId: String?,
    downloadManager: SctvDownloadManager,
) {
    try {
        when (action) {
            DownloadNotifications.ACTION_PAUSE -> {
                if (!contentId.isNullOrBlank()) {
                    downloadManager.pause(contentId)
                }
            }

            DownloadNotifications.ACTION_CANCEL -> {
                if (!contentId.isNullOrBlank()) {
                    downloadManager.cancel(contentId)
                }
            }

            DownloadNotifications.ACTION_PAUSE_ALL -> {
                downloadManager.pauseAll()
            }

            DownloadNotifications.ACTION_CANCEL_ALL -> {
                downloadManager.cancelAll()
            }
        }
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        // Prevent process crashes on transient Room/IO errors from notification broadcasts.
    }
}
