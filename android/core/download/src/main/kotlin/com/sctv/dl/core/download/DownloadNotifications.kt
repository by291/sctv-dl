package com.sctv.dl.core.download

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import androidx.core.app.NotificationCompat
import androidx.work.ForegroundInfo
import dagger.hilt.android.qualifiers.ApplicationContext
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import javax.inject.Inject
import javax.inject.Singleton

/**
 * In-memory snapshot describing an actively transferring episode for notification rendering.
 */
data class ActiveDownloadSnapshot(
    val contentId: String,
    val title: String,
    val downloadedBytes: Long,
    val totalBytes: Long,
    val speedBytesPerSec: Long,
)

/**
 * Builds and posts the ongoing foreground download notification with Pause and Cancel actions.
 */
@Singleton
class DownloadNotifications @Inject constructor(
    @ApplicationContext private val context: Context,
) {

    private val notificationManager: NotificationManager =
        context.getSystemService(NotificationManager::class.java)

    // Guard channel registration so NotificationManager.createNotificationChannel() Binder IPC
    // executes once per process instead of twice on every progress tick.
    private val channelEnsured = AtomicBoolean(false)

    // Shared atomic throttle timestamp coordinates concurrent downloads so 2 parallel transfers
    // emit at most one combined notification update per THROTTLE_INTERVAL_MS window.
    private val lastNotificationMs = AtomicLong(0L)

    // Cache static PendingIntents to avoid repeated PackageManager queries and ActivityManager
    // Binder IPCs on every 500ms progress update.
    private val cachedContentIntent: PendingIntent? by lazy(LazyThreadSafetyMode.PUBLICATION) {
        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: return@lazy null

        PendingIntent.getActivity(
            context,
            REQUEST_CONTENT,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private val pauseAllIntent: PendingIntent by lazy(LazyThreadSafetyMode.PUBLICATION) {
        createActionIntent(ACTION_PAUSE_ALL, null, REQUEST_PAUSE_ALL)
    }

    private val cancelAllIntent: PendingIntent by lazy(LazyThreadSafetyMode.PUBLICATION) {
        createActionIntent(ACTION_CANCEL_ALL, null, REQUEST_CANCEL_ALL)
    }

    @Volatile
    private var cachedSingleActions: SingleItemActions? = null

    /**
     * Ensures the low-importance download notification channel exists once per process.
     */
    fun ensureChannel() {
        if (!channelEnsured.compareAndSet(false, true)) {
            return
        }

        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = CHANNEL_DESCRIPTION
            setShowBadge(false)
        }
        notificationManager.createNotificationChannel(channel)
    }

    /**
     * Creates the WorkManager [ForegroundInfo] typed as `FOREGROUND_SERVICE_TYPE_DATA_SYNC`.
     */
    fun createForegroundInfo(activeDownloads: List<ActiveDownloadSnapshot>): ForegroundInfo =
        ForegroundInfo(
            NOTIFICATION_ID,
            buildNotification(activeDownloads),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
        )

    /**
     * Updates the ongoing notification immediately for lifecycle transitions (start/finish) and
     * resets the shared throttle window.
     */
    fun updateNotification(
        activeDownloads: List<ActiveDownloadSnapshot>,
        nowMs: Long = System.currentTimeMillis(),
    ) {
        ensureChannel()
        lastNotificationMs.set(nowMs)
        notificationManager.notify(NOTIFICATION_ID, buildNotification(activeDownloads))
    }

    /**
     * Posts a progress notification update only if at least [THROTTLE_INTERVAL_MS] has elapsed
     * since the previous notification across all concurrent download jobs.
     */
    fun updateNotificationThrottled(
        activeDownloads: List<ActiveDownloadSnapshot>,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean {
        while (true) {
            val previous = lastNotificationMs.get()
            if (nowMs - previous < THROTTLE_INTERVAL_MS) {
                return false
            }
            if (lastNotificationMs.compareAndSet(previous, nowMs)) {
                ensureChannel()
                notificationManager.notify(NOTIFICATION_ID, buildNotification(activeDownloads))
                return true
            }
        }
    }

    /**
     * Constructs the ongoing notification for [activeDownloads], targeting individual or bulk
     * Pause/Cancel broadcasts depending on how many transfers are currently active.
     */
    fun buildNotification(activeDownloads: List<ActiveDownloadSnapshot>): Notification {
        ensureChannel()

        val totalDownloaded = activeDownloads.sumOf { it.downloadedBytes.coerceAtLeast(0L) }
        val allTotalsKnown = activeDownloads.isNotEmpty() && activeDownloads.all { it.totalBytes > 0L }
        val totalSize = if (allTotalsKnown) activeDownloads.sumOf { it.totalBytes } else -1L
        val totalSpeed = activeDownloads.sumOf { it.speedBytesPerSec.coerceAtLeast(0L) }

        val title = when (activeDownloads.size) {
            0 -> "正在准备下载"
            1 -> activeDownloads.single().title
            else -> "正在下载 ${activeDownloads.size} 个视频"
        }

        val percent = if (totalSize > 0L) {
            ((totalDownloaded * 100L) / totalSize).toInt().coerceIn(0, 100)
        } else {
            0
        }

        val subtitle = buildSubtitle(
            activeCount = activeDownloads.size,
            downloadedBytes = totalDownloaded,
            totalBytes = totalSize,
            percent = percent,
            speedBytesPerSec = totalSpeed,
        )

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setProgress(100, percent, totalSize <= 0L)

        cachedContentIntent?.let(builder::setContentIntent)

        val singleContentId = activeDownloads.singleOrNull()?.contentId
        if (singleContentId != null) {
            val actions = getOrCreateSingleItemActions(singleContentId)
            builder.addAction(
                android.R.drawable.ic_media_pause,
                "暂停",
                actions.pauseIntent,
            )
            builder.addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "取消",
                actions.cancelIntent,
            )
        } else if (activeDownloads.isNotEmpty()) {
            builder.addAction(
                android.R.drawable.ic_media_pause,
                "全部暂停",
                pauseAllIntent,
            )
            builder.addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "全部取消",
                cancelAllIntent,
            )
        }

        return builder.build()
    }

    private fun buildSubtitle(
        activeCount: Int,
        downloadedBytes: Long,
        totalBytes: Long,
        percent: Int,
        speedBytesPerSec: Long,
    ): String {
        if (activeCount == 0) {
            return "准备下载…"
        }

        val sizePart = if (totalBytes > 0L) {
            "$percent% · ${formatBytes(downloadedBytes)} / ${formatBytes(totalBytes)}"
        } else {
            formatBytes(downloadedBytes)
        }

        return if (speedBytesPerSec > 0L) {
            "$sizePart · ${formatSpeed(speedBytesPerSec)}"
        } else {
            sizePart
        }
    }

    private fun getOrCreateSingleItemActions(contentId: String): SingleItemActions {
        cachedSingleActions?.takeIf { it.contentId == contentId }?.let { return it }

        val created = SingleItemActions(
            contentId = contentId,
            pauseIntent = createActionIntent(ACTION_PAUSE, contentId, REQUEST_PAUSE),
            cancelIntent = createActionIntent(ACTION_CANCEL, contentId, REQUEST_CANCEL),
        )
        cachedSingleActions = created
        return created
    }

    private fun createActionIntent(
        action: String,
        contentId: String?,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, DownloadActionReceiver::class.java).apply {
            this.action = action
            if (contentId != null) {
                putExtra(EXTRA_CONTENT_ID, contentId)
            }
        }

        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun formatBytes(bytes: Long): String {
        val value = bytes.coerceAtLeast(0L).toDouble()
        return when {
            value >= ONE_GIB -> String.format(Locale.US, "%.2f GB", value / ONE_GIB)
            value >= ONE_MIB -> String.format(Locale.US, "%.1f MB", value / ONE_MIB)
            value >= ONE_KIB -> String.format(Locale.US, "%.0f KB", value / ONE_KIB)
            else -> "$bytes B"
        }
    }

    private fun formatSpeed(bytesPerSec: Long): String = "${formatBytes(bytesPerSec)}/s"

    private data class SingleItemActions(
        val contentId: String,
        val pauseIntent: PendingIntent,
        val cancelIntent: PendingIntent,
    )

    companion object {
        const val CHANNEL_ID = "sctv_downloads"
        const val NOTIFICATION_ID = 4100

        const val ACTION_PAUSE = "com.sctv.dl.core.download.ACTION_PAUSE"
        const val ACTION_CANCEL = "com.sctv.dl.core.download.ACTION_CANCEL"
        const val ACTION_PAUSE_ALL = "com.sctv.dl.core.download.ACTION_PAUSE_ALL"
        const val ACTION_CANCEL_ALL = "com.sctv.dl.core.download.ACTION_CANCEL_ALL"
        const val EXTRA_CONTENT_ID = "com.sctv.dl.core.download.EXTRA_CONTENT_ID"

        private const val THROTTLE_INTERVAL_MS = 600L

        private const val CHANNEL_NAME = "视频下载"
        private const val CHANNEL_DESCRIPTION = "观察四川离线视频下载进度与控制"

        private const val REQUEST_CONTENT = 4101
        private const val REQUEST_PAUSE = 4102
        private const val REQUEST_CANCEL = 4103
        private const val REQUEST_PAUSE_ALL = 4104
        private const val REQUEST_CANCEL_ALL = 4105

        private const val ONE_KIB = 1_024.0
        private const val ONE_MIB = 1_024.0 * 1_024.0
        private const val ONE_GIB = 1_024.0 * 1_024.0 * 1_024.0
    }
}
