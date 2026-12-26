package com.sctv.dl.core.download

import android.content.Context
import androidx.hilt.work.HiltWorker
import androidx.work.CoroutineWorker
import androidx.work.ForegroundInfo
import androidx.work.WorkerParameters
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.data.network.isTrustedMediaUrl
import dagger.assisted.Assisted
import dagger.assisted.AssistedInject
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.withContext

/**
 * Background WorkManager worker draining queued offline MP4 downloads with at most **2 concurrent**
 * active transfers.
 *
 * Uses `FOREGROUND_SERVICE_TYPE_DATA_SYNC`, recovers stale `DOWNLOADING` rows on process restart,
 * reacts immediately to Room status updates (so Pause/Cancel stop in-flight sockets promptly), and
 * commits completed `.part` files through [VideoPublisher].
 */
@HiltWorker
class DownloadQueueWorker @AssistedInject constructor(
    @Assisted appContext: Context,
    @Assisted workerParams: WorkerParameters,
    private val downloadTaskDao: DownloadTaskDao,
    private val downloader: ResumableHttpDownloader,
    private val videoPublisher: VideoPublisher,
    private val notifications: DownloadNotifications,
    private val stagingDirectory: DownloadStagingDirectory,
) : CoroutineWorker(appContext, workerParams) {

    override suspend fun getForegroundInfo(): ForegroundInfo =
        notifications.createForegroundInfo(emptyList())

    override suspend fun doWork(): Result {
        // Exit quietly when a follow-up chained worker wakes up after the queue already drained.
        val initialActive = downloadTaskDao.getActiveTasks()
        if (initialActive.isEmpty()) {
            return Result.success()
        }

        // Recover tasks left in DOWNLOADING after a process death or forced worker stop.
        val recoverTimestamp = System.currentTimeMillis()
        initialActive
            .filter { it.status == DownloadStatus.DOWNLOADING.name }
            .forEach { staleTask ->
                downloadTaskDao.updateStatus(
                    contentId = staleTask.contentId,
                    status = DownloadStatus.QUEUED.name,
                    errorMessage = null,
                    updatedAtEpochMs = recoverTimestamp,
                )
            }

        setForeground(notifications.createForegroundInfo(emptyList()))

        val inFlightJobs = ConcurrentHashMap<String, Job>()
        val activeSnapshots = ConcurrentHashMap<String, ActiveDownloadSnapshot>()
        val wakeSignal = Channel<Unit>(Channel.CONFLATED)

        supervisorScope {
            val observerJob = launch {
                // Observe only `(contentId, status)` with distinctUntilChanged() so 500ms progress
                // byte updates never deserialize full rows or spuriously wake the scheduling loop.
                downloadTaskDao.observeStatuses()
                    .distinctUntilChanged()
                    .collect { rows ->
                        val statusById = rows.associate { it.contentId to it.status }
                        inFlightJobs.entries.forEach { (contentId, job) ->
                            val status = statusById[contentId]
                            if (status == null ||
                                (status != DownloadStatus.DOWNLOADING.name && status != DownloadStatus.QUEUED.name)
                            ) {
                                job.cancel()
                            }
                        }
                        wakeSignal.trySend(Unit)
                    }
            }

            try {
                while (true) {
                    val finishedIds = inFlightJobs.filterValues { !it.isActive }.keys.toList()
                    var notificationDirty = finishedIds.isNotEmpty()
                    finishedIds.forEach { id ->
                        inFlightJobs.remove(id)
                        activeSnapshots.remove(id)
                    }

                    val availableSlots = MAX_CONCURRENT_DOWNLOADS - inFlightJobs.size
                    if (availableSlots > 0) {
                        val queuedTasks = downloadTaskDao.getQueuedTasks()
                            .filter { !inFlightJobs.containsKey(it.contentId) }
                            .take(availableSlots)

                        queuedTasks.forEach { task ->
                            val startTime = System.currentTimeMillis()
                            // Atomically claim QUEUED -> DOWNLOADING so a concurrent pause/cancel
                            // between getQueuedTasks() and launch is never overwritten.
                            if (downloadTaskDao.claimQueuedTask(task.contentId, startTime) != 1) {
                                return@forEach
                            }

                            activeSnapshots[task.contentId] = ActiveDownloadSnapshot(
                                contentId = task.contentId,
                                title = task.title,
                                downloadedBytes = task.downloadedBytes,
                                totalBytes = task.totalBytes,
                                speedBytesPerSec = 0L,
                            )

                            val job = launch {
                                executeTask(
                                    initialTask = task,
                                    activeSnapshots = activeSnapshots,
                                )
                            }
                            job.invokeOnCompletion {
                                wakeSignal.trySend(Unit)
                            }
                            inFlightJobs[task.contentId] = job
                            notificationDirty = true
                        }
                    }

                    if (inFlightJobs.isEmpty()) {
                        if (downloadTaskDao.getQueuedTasks().isEmpty()) {
                            break
                        }
                        continue
                    }

                    if (notificationDirty) {
                        notifications.updateNotification(activeSnapshots.values.toList())
                    }

                    wakeSignal.receive()
                }
            } finally {
                observerJob.cancel()
            }
        }

        return Result.success()
    }

    private suspend fun executeTask(
        initialTask: DownloadTaskEntity,
        activeSnapshots: ConcurrentHashMap<String, ActiveDownloadSnapshot>,
    ) {
        val contentId = initialTask.contentId
        val stagingFile = initialTask.stagingPath
            ?.takeIf { it.isNotBlank() }
            ?.let(::File)
            ?: stagingDirectory.stagingFileFor(contentId)

        try {
            val currentTask = downloadTaskDao.getByContentId(contentId) ?: return
            if (currentTask.status != DownloadStatus.DOWNLOADING.name) {
                return
            }

            if (!isTrustedMediaUrl(currentTask.sourceUrl)) {
                downloadTaskDao.updateStatus(
                    contentId = contentId,
                    status = DownloadStatus.FAILED.name,
                    errorMessage = "不受信任的媒体地址",
                    updatedAtEpochMs = System.currentTimeMillis(),
                )
                return
            }

            downloadTaskDao.updateResumeHeaders(
                contentId = contentId,
                eTag = currentTask.eTag,
                lastModified = currentTask.lastModified,
                stagingPath = stagingFile.absolutePath,
                updatedAtEpochMs = System.currentTimeMillis(),
            )

            val result = downloader.download(
                request = DownloadRequest(
                    url = currentTask.sourceUrl,
                    stagingFile = stagingFile,
                    eTag = currentTask.eTag,
                    lastModified = currentTask.lastModified,
                    totalBytesHint = currentTask.totalBytes,
                ),
                onHeaders = { headers ->
                    ensureStillDownloading(contentId)
                    val now = System.currentTimeMillis()
                    downloadTaskDao.updateResumeHeaders(
                        contentId = contentId,
                        eTag = headers.eTag,
                        lastModified = headers.lastModified,
                        stagingPath = stagingFile.absolutePath,
                        updatedAtEpochMs = now,
                    )
                    if (headers.totalBytes >= 0L || headers.startOffset == 0L) {
                        downloadTaskDao.updateProgress(
                            contentId = contentId,
                            downloadedBytes = headers.startOffset,
                            totalBytes = headers.totalBytes,
                            speedBytesPerSec = 0L,
                            updatedAtEpochMs = now,
                        )
                        activeSnapshots[contentId] = ActiveDownloadSnapshot(
                            contentId = contentId,
                            title = currentTask.title,
                            downloadedBytes = headers.startOffset,
                            totalBytes = headers.totalBytes,
                            speedBytesPerSec = 0L,
                        )
                    }
                },
                onProgress = { progress ->
                    // Rely on immediate coroutine cancellation from observerJob when paused/canceled
                    // instead of issuing a redundant SQLite SELECT on every progress tick.
                    currentCoroutineContext().ensureActive()
                    val now = System.currentTimeMillis()
                    downloadTaskDao.updateProgress(
                        contentId = contentId,
                        downloadedBytes = progress.downloadedBytes,
                        totalBytes = progress.totalBytes,
                        speedBytesPerSec = progress.speedBytesPerSec,
                        updatedAtEpochMs = now,
                    )
                    activeSnapshots[contentId] = ActiveDownloadSnapshot(
                        contentId = contentId,
                        title = currentTask.title,
                        downloadedBytes = progress.downloadedBytes,
                        totalBytes = progress.totalBytes,
                        speedBytesPerSec = progress.speedBytesPerSec,
                    )
                    notifications.updateNotificationThrottled(
                        activeDownloads = activeSnapshots.values.toList(),
                        nowMs = now,
                    )
                },
            )

            ensureStillDownloading(contentId)

            val mediaStoreUri = videoPublisher.publish(
                stagingFile = result.file,
                sanitizedFilename = currentTask.sanitizedFilename,
            )

            val latestBeforeComplete = downloadTaskDao.getByContentId(contentId)
            if (latestBeforeComplete == null || latestBeforeComplete.status == DownloadStatus.CANCELED.name) {
                withContext(NonCancellable) {
                    videoPublisher.deletePublished(mediaStoreUri)
                    deleteFileQuietly(stagingFile)
                }
                return
            }

            downloadTaskDao.markCompleted(
                contentId = contentId,
                mediaStoreUri = mediaStoreUri,
                totalBytes = result.totalBytes,
                updatedAtEpochMs = System.currentTimeMillis(),
            )
        } catch (cancelled: CancellationException) {
            withContext(NonCancellable) {
                val latest = downloadTaskDao.getByContentId(contentId)
                when {
                    latest == null || latest.status == DownloadStatus.CANCELED.name -> {
                        deleteFileQuietly(stagingFile)
                    }

                    // Worker was preempted externally (constraints/OS); re-queue so it resumes cleanly.
                    latest.status == DownloadStatus.DOWNLOADING.name -> {
                        downloadTaskDao.updateStatus(
                            contentId = contentId,
                            status = DownloadStatus.QUEUED.name,
                            errorMessage = null,
                            updatedAtEpochMs = System.currentTimeMillis(),
                        )
                    }
                }
            }
            throw cancelled
        } catch (error: Exception) {
            withContext(NonCancellable) {
                val latest = downloadTaskDao.getByContentId(contentId)
                if (latest?.status == DownloadStatus.DOWNLOADING.name) {
                    downloadTaskDao.updateStatus(
                        contentId = contentId,
                        status = DownloadStatus.FAILED.name,
                        errorMessage = error.message?.take(MAX_ERROR_MESSAGE_LENGTH) ?: "下载失败",
                        updatedAtEpochMs = System.currentTimeMillis(),
                    )
                }
            }
        }
    }

    private suspend fun ensureStillDownloading(contentId: String) {
        val status = downloadTaskDao.getByContentId(contentId)?.status
        if (status != DownloadStatus.DOWNLOADING.name) {
            throw CancellationException("Download $contentId is no longer active (status=$status)")
        }
    }

    private suspend fun deleteFileQuietly(file: File) {
        withContext(Dispatchers.IO) {
            runCatching {
                if (file.exists()) {
                    file.delete()
                }
            }
        }
    }

    companion object {
        const val MAX_CONCURRENT_DOWNLOADS = 2
        const val UNIQUE_WORK_NAME = "sctv_download_queue"
        const val WORK_TAG = "sctv_downloads"
        const val TAG_WIFI_ONLY = "sctv_downloads_wifi_only"
        const val TAG_ANY_NETWORK = "sctv_downloads_any_network"

        private const val MAX_ERROR_MESSAGE_LENGTH = 200
    }
}
