package com.sctv.dl.core.download

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Handles Pause and Cancel action intents dispatched from the ongoing download notification.
 *
 * Registered with `android:exported="false"` in `core:download/src/main/AndroidManifest.xml`.
 */
@AndroidEntryPoint
class DownloadActionReceiver : BroadcastReceiver() {

    @Inject
    lateinit var downloadManager: SctvDownloadManager

    @Inject
    lateinit var downloadTaskDao: DownloadTaskDao

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val contentId = intent.getStringExtra(DownloadNotifications.EXTRA_CONTENT_ID)
        val pendingResult = goAsync()

        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                handleDownloadNotificationAction(
                    action = action,
                    contentId = contentId,
                    downloadManager = downloadManager,
                    downloadTaskDao = downloadTaskDao,
                )
            } finally {
                pendingResult.finish()
            }
        }
    }
}

/**
 * Dispatches a notification broadcast [action] against [downloadManager] and [downloadTaskDao],
 * catching transient IO/SQLite failures so background broadcast handling cannot crash the app
 * process while preserving cooperative coroutine cancellation.
 */
internal suspend fun handleDownloadNotificationAction(
    action: String,
    contentId: String?,
    downloadManager: SctvDownloadManager,
    downloadTaskDao: DownloadTaskDao,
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
                val activeTasks = downloadTaskDao.getActiveTasks()
                activeTasks.forEach { task ->
                    downloadManager.cancel(task.contentId)
                }
            }
        }
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        // Prevent process crashes on transient Room/IO errors from notification broadcasts.
    }
}
