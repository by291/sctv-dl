package com.sctv.dl.core.media.download

import android.app.ForegroundServiceStartNotAllowedException
import android.content.Context
import androidx.hilt.work.HiltWorker
import androidx.work.CoroutineWorker
import androidx.work.ForegroundInfo
import androidx.work.WorkerParameters
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.data.di.MonotonicClock
import com.sctv.dl.core.data.media.LiveTransferProgressStore
import com.sctv.dl.core.data.network.isTrustedMediaUrl
import com.sctv.dl.core.model.DownloadStatus
import dagger.assisted.Assisted
import dagger.assisted.AssistedInject
import java.io.File
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.withContext

/**
 * Background WorkManager worker draining queued offline MP4 downloads with at most **2 concurrent**
 * active transfers.
 *
 * Key hardening guarantees:
 * - Wraps `setForeground(...)` so Android 12+ [ForegroundServiceStartNotAllowedException] degrades
 *   gracefully to regular background execution instead of crashing the worker.
 * - Publishes high-frequency 500 ms byte/speed ticks into [LiveTransferProgressStore] while
 *   throttling Room `updateProgress()` SQLite writes to once every 3 seconds per transfer.
 * - Retries transient non-[DownloadException] [IOException]s once after a short backoff before
 *   marking a task `FAILED`, while preserving HTTP Range resume state across attempts.
 * - Reacts immediately to narrow `(contentId, status)` Room updates so Pause/Cancel cancels
 *   in-flight sockets promptly and commits completed `.part` files through [VideoPublisher].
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
    private val liveProgressStore: LiveTransferProgressStore,
    private val monotonicClock: MonotonicClock,
) : CoroutineWorker(appContext, workerParams) {

    override suspend fun getForegroundInfo(): ForegroundInfo =
        notifications.createForegroundInfo(emptyList())

    override suspend fun doWork(): Result {
        // Exit quietly when a follow-up chained worker wakes up after the queue already drained.
        val initialActive = downloadTaskDao.getActiveTasks()
        if (initialActive.isEmpty()) {
            return Result.success()
        }

        recoverStaleDownloadingTasks(initialActive)
        tryPromoteToForeground()
        drainQueue()

        return Result.success()
    }

    /**
     * Re-queues tasks left in `DOWNLOADING` after an earlier process death or forced worker stop.
     */
    private suspend fun recoverStaleDownloadingTasks(initialActive: List<DownloadTaskEntity>) {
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
    }

    /**
     * Promotes the worker to a `dataSync` foreground service when allowed by the OS, degrading
     * quietly when Android 12+ background-launch restrictions forbid foreground promotion.
     */
    private suspend fun tryPromoteToForeground() {
        try {
            setForeground(notifications.createForegroundInfo(emptyList()))
        } catch (_: ForegroundServiceStartNotAllowedException) {
            // Continue running within WorkManager's background budget instead of failing the queue.
        } catch (_: IllegalStateException) {
            // Guard against transient WorkManager foreground-service state races.
        }
    }

    private suspend fun drainQueue() {
        val inFlightJobs = ConcurrentHashMap<String, Job>()
        val activeSnapshots = ConcurrentHashMap<String, ActiveDownloadSnapshot>()
        val wakeSignal = Channel<Unit>(Channel.CONFLATED)

        supervisorScope {
            val observerJob = launch {
                // Observe only `(contentId, status)` with distinctUntilChanged() so progress writes
                // never deserialize full rows or spuriously wake the scheduling loop.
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
                var draining = true
                while (draining) {
                    val finishedIds = inFlightJobs.filterValues { !it.isActive }.keys.toList()
                    var notificationDirty = finishedIds.isNotEmpty()
                    finishedIds.forEach { id ->
                        inFlightJobs.remove(id)
                        activeSnapshots.remove(id)
                    }

                    val launchedAny = fillAvailableSlots(
                        inFlightJobs = inFlightJobs,
                        activeSnapshots = activeSnapshots,
                        wakeSignal = wakeSignal,
                    )
                    if (launchedAny) {
                        notificationDirty = true
                    }

                    if (inFlightJobs.isEmpty()) {
                        draining = downloadTaskDao.getQueuedTasks().isNotEmpty()
                    } else {
                        if (notificationDirty) {
                            notifications.updateNotification(activeSnapshots.values.toList())
                        }
                        wakeSignal.receive()
                    }
                }
            } finally {
                observerJob.cancel()
            }
        }
    }

    private suspend fun kotlinx.coroutines.CoroutineScope.fillAvailableSlots(
        inFlightJobs: ConcurrentHashMap<String, Job>,
        activeSnapshots: ConcurrentHashMap<String, ActiveDownloadSnapshot>,
        wakeSignal: Channel<Unit>,
    ): Boolean {
        val availableSlots = MAX_CONCURRENT_DOWNLOADS - inFlightJobs.size
        if (availableSlots <= 0) {
            return false
        }

        var launchedAny = false
        val queuedTasks = downloadTaskDao.getQueuedTasks()
            .filter { !inFlightJobs.containsKey(it.contentId) }
            .take(availableSlots)

        for (task in queuedTasks) {
            // Atomically claim QUEUED -> DOWNLOADING so a concurrent pause/cancel between
            // getQueuedTasks() and launch is never overwritten.
            if (downloadTaskDao.claimQueuedTask(task.contentId, System.currentTimeMillis()) != 1) {
                continue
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
            launchedAny = true
        }

        return launchedAny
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

        var latestProgress: DownloadProgress? = null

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

            val result = downloadWithSingleTransientRetry(
                task = currentTask,
                stagingFile = stagingFile,
                activeSnapshots = activeSnapshots,
                onLatestProgress = { latestProgress = it },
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
            handleTaskCancellation(
                contentId = contentId,
                stagingFile = stagingFile,
                latestProgress = latestProgress,
            )
            throw cancelled
        } catch (error: Exception) {
            handleTaskFailure(
                contentId = contentId,
                latestProgress = latestProgress,
                error = error,
            )
        } finally {
            liveProgressStore.clear(contentId)
        }
    }

    /**
     * Executes the HTTP download with one automatic retry for transient non-[DownloadException]
     * [IOException]s (such as temporary socket resets), resuming from bytes already written to
     * [stagingFile].
     */
    private suspend fun downloadWithSingleTransientRetry(
        task: DownloadTaskEntity,
        stagingFile: File,
        activeSnapshots: ConcurrentHashMap<String, ActiveDownloadSnapshot>,
        onLatestProgress: (DownloadProgress) -> Unit,
    ): DownloadResult {
        val lastDbPersistMonotonicMs = AtomicLong(0L)
        var currentETag = task.eTag
        var currentLastModified = task.lastModified
        var currentTotalBytesHint = task.totalBytes

        for (attempt in 0..MAX_TRANSIENT_RETRIES) {
            try {
                return downloader.download(
                    request = DownloadRequest(
                        url = task.sourceUrl,
                        stagingFile = stagingFile,
                        eTag = currentETag,
                        lastModified = currentLastModified,
                        totalBytesHint = currentTotalBytesHint,
                    ),
                    onHeaders = { headers ->
                        ensureStillDownloading(task.contentId)
                        currentETag = headers.eTag
                        currentLastModified = headers.lastModified
                        currentTotalBytesHint = headers.totalBytes
                        persistHeadersSnapshot(
                            task = task,
                            stagingFile = stagingFile,
                            headers = headers,
                            activeSnapshots = activeSnapshots,
                        )
                    },
                    onProgress = { progress ->
                        currentCoroutineContext().ensureActive()
                        onLatestProgress(progress)
                        handleProgressTick(
                            task = task,
                            progress = progress,
                            lastDbPersistMonotonicMs = lastDbPersistMonotonicMs,
                            activeSnapshots = activeSnapshots,
                        )
                    },
                )
            } catch (error: IOException) {
                currentCoroutineContext().ensureActive()
                val canRetry = error !is DownloadException && attempt < MAX_TRANSIENT_RETRIES
                if (!canRetry) {
                    throw error
                }
                delay(TRANSIENT_RETRY_DELAY_MS)
                ensureStillDownloading(task.contentId)
            }
        }

        error("Unreachable retry loop termination for ${task.contentId}")
    }

    private suspend fun persistHeadersSnapshot(
        task: DownloadTaskEntity,
        stagingFile: File,
        headers: ResumeHeaders,
        activeSnapshots: ConcurrentHashMap<String, ActiveDownloadSnapshot>,
    ) {
        val wallNow = System.currentTimeMillis()
        downloadTaskDao.updateResumeHeaders(
            contentId = task.contentId,
            eTag = headers.eTag,
            lastModified = headers.lastModified,
            stagingPath = stagingFile.absolutePath,
            updatedAtEpochMs = wallNow,
        )

        if (headers.totalBytes >= 0L || headers.startOffset == 0L) {
            downloadTaskDao.updateProgress(
                contentId = task.contentId,
                downloadedBytes = headers.startOffset,
                totalBytes = headers.totalBytes,
                speedBytesPerSec = 0L,
                updatedAtEpochMs = wallNow,
            )
            liveProgressStore.update(
                contentId = task.contentId,
                downloadedBytes = headers.startOffset,
                totalBytes = headers.totalBytes,
                speedBytesPerSec = 0L,
            )
            activeSnapshots[task.contentId] = ActiveDownloadSnapshot(
                contentId = task.contentId,
                title = task.title,
                downloadedBytes = headers.startOffset,
                totalBytes = headers.totalBytes,
                speedBytesPerSec = 0L,
            )
        }
    }

    private suspend fun handleProgressTick(
        task: DownloadTaskEntity,
        progress: DownloadProgress,
        lastDbPersistMonotonicMs: AtomicLong,
        activeSnapshots: ConcurrentHashMap<String, ActiveDownloadSnapshot>,
    ) {
        val monotonicNow = monotonicClock.elapsedMs()

        // Always update the in-memory live store so the UI reflects 500ms ticks immediately.
        liveProgressStore.update(
            contentId = task.contentId,
            downloadedBytes = progress.downloadedBytes,
            totalBytes = progress.totalBytes,
            speedBytesPerSec = progress.speedBytesPerSec,
        )

        activeSnapshots[task.contentId] = ActiveDownloadSnapshot(
            contentId = task.contentId,
            title = task.title,
            downloadedBytes = progress.downloadedBytes,
            totalBytes = progress.totalBytes,
            speedBytesPerSec = progress.speedBytesPerSec,
        )

        notifications.updateNotificationThrottled(
            activeDownloads = activeSnapshots.values.toList(),
            nowMs = monotonicNow,
        )

        // Throttle SQLite persistence to once every 3 seconds to avoid saturating Room queries.
        val previousPersist = lastDbPersistMonotonicMs.get()
        val isCompleteTick = progress.totalBytes > 0L && progress.downloadedBytes >= progress.totalBytes
        if (isCompleteTick || monotonicNow - previousPersist >= DB_PROGRESS_PERSIST_INTERVAL_MS) {
            lastDbPersistMonotonicMs.set(monotonicNow)
            downloadTaskDao.updateProgress(
                contentId = task.contentId,
                downloadedBytes = progress.downloadedBytes,
                totalBytes = progress.totalBytes,
                speedBytesPerSec = progress.speedBytesPerSec,
                updatedAtEpochMs = System.currentTimeMillis(),
            )
        }
    }

    private suspend fun handleTaskCancellation(
        contentId: String,
        stagingFile: File,
        latestProgress: DownloadProgress?,
    ) {
        withContext(NonCancellable) {
            val latest = downloadTaskDao.getByContentId(contentId)
            val wallNow = System.currentTimeMillis()
            when {
                latest == null || latest.status == DownloadStatus.CANCELED.name -> {
                    deleteFileQuietly(stagingFile)
                }

                // Flush the latest downloaded bytes so paused UI displays accurate resume progress.
                latest.status == DownloadStatus.PAUSED.name -> {
                    latestProgress?.let { progress ->
                        downloadTaskDao.updateProgress(
                            contentId = contentId,
                            downloadedBytes = progress.downloadedBytes,
                            totalBytes = progress.totalBytes,
                            speedBytesPerSec = 0L,
                            updatedAtEpochMs = wallNow,
                        )
                    }
                }

                // Worker was preempted externally (constraints/OS); re-queue so it resumes cleanly.
                latest.status == DownloadStatus.DOWNLOADING.name -> {
                    latestProgress?.let { progress ->
                        downloadTaskDao.updateProgress(
                            contentId = contentId,
                            downloadedBytes = progress.downloadedBytes,
                            totalBytes = progress.totalBytes,
                            speedBytesPerSec = 0L,
                            updatedAtEpochMs = wallNow,
                        )
                    }
                    downloadTaskDao.updateStatus(
                        contentId = contentId,
                        status = DownloadStatus.QUEUED.name,
                        errorMessage = null,
                        updatedAtEpochMs = wallNow,
                    )
                }
            }
        }
    }

    private suspend fun handleTaskFailure(
        contentId: String,
        latestProgress: DownloadProgress?,
        error: Exception,
    ) {
        withContext(NonCancellable) {
            val latest = downloadTaskDao.getByContentId(contentId)
            if (latest?.status == DownloadStatus.DOWNLOADING.name) {
                val wallNow = System.currentTimeMillis()
                latestProgress?.let { progress ->
                    downloadTaskDao.updateProgress(
                        contentId = contentId,
                        downloadedBytes = progress.downloadedBytes,
                        totalBytes = progress.totalBytes,
                        speedBytesPerSec = 0L,
                        updatedAtEpochMs = wallNow,
                    )
                }
                downloadTaskDao.updateStatus(
                    contentId = contentId,
                    status = DownloadStatus.FAILED.name,
                    errorMessage = error.message?.take(MAX_ERROR_MESSAGE_LENGTH) ?: "下载失败",
                    updatedAtEpochMs = wallNow,
                )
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

        private const val DB_PROGRESS_PERSIST_INTERVAL_MS = 3_000L
        private const val MAX_TRANSIENT_RETRIES = 1
        private const val TRANSIENT_RETRY_DELAY_MS = 1_500L
        private const val MAX_ERROR_MESSAGE_LENGTH = 200
    }
}
