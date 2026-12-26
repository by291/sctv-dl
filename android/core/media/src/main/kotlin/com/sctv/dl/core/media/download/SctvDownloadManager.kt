package com.sctv.dl.core.media.download

import android.content.Context
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkInfo
import androidx.work.WorkManager
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.data.media.LiveTransferProgressStore
import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.network.ENTITY_ID_PATTERN
import com.sctv.dl.core.data.network.isTrustedMediaUrl
import com.sctv.dl.core.data.repository.LocalUriAvailabilityChecker
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.sanitizeVideoFilename
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.security.MessageDigest
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext

/**
 * Coordinates enqueueing, pausing, resuming, canceling, retrying, re-downloading, and deleting
 * offline MP4 download tasks backed by Room and WorkManager.
 */
interface SctvDownloadManager {

    /**
     * Enqueues a single [content] item if playable, trusted, and not already queued, active,
     * paused, or completed with a readable local file. Returns `true` when a task was enqueued.
     */
    suspend fun enqueueSingle(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        content: ProgrammeContent,
    ): Boolean

    /**
     * Enqueues eligible items from [contents] in a single batch and returns how many new tasks
     * were queued.
     */
    suspend fun enqueueBatch(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        contents: List<ProgrammeContent>,
    ): Int

    /**
     * Pauses a queued or active download while preserving its staging `.part` file for resume.
     */
    suspend fun pause(contentId: String)

    /**
     * Re-queues a paused download so WorkManager resumes it from its existing `.part` file.
     */
    suspend fun resume(contentId: String)

    /**
     * Cancels a non-completed download atomically, clears resume metadata, and deletes its `.part`
     * file.
     */
    suspend fun cancel(contentId: String)

    /**
     * Cancels all queued, downloading, and paused downloads atomically and deletes their staging
     * `.part` files.
     */
    suspend fun cancelAll()

    /**
     * Re-queues a failed or canceled download, preserving partial bytes only when retrying a failed
     * task whose staging `.part` file still exists.
     */
    suspend fun retry(contentId: String)

    /**
     * Re-downloads a task (typically a completed item whose local MediaStore file was deleted
     * externally) by resolving fresh upstream stream URLs via [ProgrammeRepository] first and
     * falling back to the persisted trusted URL if upstream refresh fails.
     *
     * Returns `true` when the task was re-queued successfully.
     */
    suspend fun redownload(contentId: String): Boolean

    /**
     * Pauses all currently queued or actively downloading tasks atomically.
     */
    suspend fun pauseAll()

    /**
     * Re-queues all currently paused tasks atomically and schedules the queue worker when any are
     * resumed.
     */
    suspend fun resumeAll()

    /**
     * Deletes a completed download record and optionally removes its published MediaStore video.
     */
    suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean)
}

/**
 * Schedules the singleton WorkManager queue worker respecting the user's Wi-Fi-only preference.
 */
interface DownloadWorkScheduler {

    /**
     * Ensures [DownloadQueueWorker] is queued or running under the requested network constraint.
     */
    suspend fun ensureQueueScheduled(wifiOnly: Boolean)
}

/**
 * Resolves private on-device staging `.part` files for in-flight resumable downloads.
 */
interface DownloadStagingDirectory {

    /**
     * Returns the staging `.part` file path dedicated to [contentId].
     */
    fun stagingFileFor(contentId: String): File
}

/**
 * WorkManager-backed [DownloadWorkScheduler] that keeps network constraints synchronized with the
 * user's Wi-Fi-only preference even when a worker is already running, replacing any waiting
 * follow-up work whose constraint tag does not match [desiredConstraintTag].
 */
@Singleton
class WorkManagerDownloadWorkScheduler @Inject constructor(
    @ApplicationContext private val context: Context,
) : DownloadWorkScheduler {

    override suspend fun ensureQueueScheduled(wifiOnly: Boolean) {
        val workManager = WorkManager.getInstance(context)
        val desiredConstraintTag = if (wifiOnly) {
            DownloadQueueWorker.TAG_WIFI_ONLY
        } else {
            DownloadQueueWorker.TAG_ANY_NETWORK
        }

        val existingInfos = workManager
            .getWorkInfosForUniqueWorkFlow(DownloadQueueWorker.UNIQUE_WORK_NAME)
            .first()

        val isRunning = existingInfos.any { it.state == WorkInfo.State.RUNNING }
        val waitingWork = existingInfos.firstOrNull {
            it.state == WorkInfo.State.ENQUEUED || it.state == WorkInfo.State.BLOCKED
        }

        val policy = when {
            isRunning -> {
                if (waitingWork != null) {
                    if (desiredConstraintTag in waitingWork.tags) {
                        // Already have a follow-up request with matching constraints.
                        return
                    }
                    // Cancel the stale-constraint waiting request before appending the updated one.
                    workManager.cancelWorkById(waitingWork.id)
                }
                ExistingWorkPolicy.APPEND_OR_REPLACE
            }

            waitingWork != null && desiredConstraintTag in waitingWork.tags -> return

            else -> ExistingWorkPolicy.REPLACE
        }

        val constraints = Constraints.Builder()
            .setRequiredNetworkType(
                if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED,
            )
            .build()

        val request = OneTimeWorkRequestBuilder<DownloadQueueWorker>()
            .setConstraints(constraints)
            .addTag(DownloadQueueWorker.WORK_TAG)
            .addTag(desiredConstraintTag)
            .build()

        workManager.enqueueUniqueWork(
            DownloadQueueWorker.UNIQUE_WORK_NAME,
            policy,
            request,
        )
    }
}

/**
 * Stores staging `.part` files under `context.filesDir/downloads` so the OS does not evict
 * resumable partial transfers under cache pressure.
 */
@Singleton
class AppFilesStagingDirectory @Inject constructor(
    @ApplicationContext private val context: Context,
) : DownloadStagingDirectory {

    override fun stagingFileFor(contentId: String): File {
        val safeStem = if (ENTITY_ID_PATTERN.matches(contentId)) {
            contentId
        } else {
            sha256Hex(contentId)
        }
        return File(File(context.filesDir, STAGING_SUBDIRECTORY), "$safeStem.part")
    }

    private fun sha256Hex(value: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))
        return digest.joinToString(separator = "") { byte -> "%02x".format(byte) }
    }

    private companion object {
        const val STAGING_SUBDIRECTORY = "downloads"
    }
}

/**
 * Default Room- and WorkManager-backed [SctvDownloadManager] using atomic single-SQL transitions
 * and clearing [LiveTransferProgressStore] immediately on lifecycle changes.
 */
@Singleton
class DefaultSctvDownloadManager internal constructor(
    private val downloadTaskDao: DownloadTaskDao,
    private val preferencesRepository: PreferencesRepository,
    private val programmeRepository: ProgrammeRepository,
    private val workScheduler: DownloadWorkScheduler,
    private val videoPublisher: VideoPublisher,
    private val stagingDirectory: DownloadStagingDirectory,
    private val uriAvailabilityChecker: LocalUriAvailabilityChecker,
    private val liveProgressStore: LiveTransferProgressStore,
    private val availabilityStore: LocalDownloadAvailabilityStore?,
    private val nowMs: () -> Long,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : SctvDownloadManager {

    @Inject
    constructor(
        downloadTaskDao: DownloadTaskDao,
        preferencesRepository: PreferencesRepository,
        programmeRepository: ProgrammeRepository,
        workScheduler: DownloadWorkScheduler,
        videoPublisher: VideoPublisher,
        stagingDirectory: DownloadStagingDirectory,
        uriAvailabilityChecker: LocalUriAvailabilityChecker,
        liveProgressStore: LiveTransferProgressStore,
        availabilityStore: LocalDownloadAvailabilityStore,
    ) : this(
        downloadTaskDao = downloadTaskDao,
        preferencesRepository = preferencesRepository,
        programmeRepository = programmeRepository,
        workScheduler = workScheduler,
        videoPublisher = videoPublisher,
        stagingDirectory = stagingDirectory,
        uriAvailabilityChecker = uriAvailabilityChecker,
        liveProgressStore = liveProgressStore,
        availabilityStore = availabilityStore,
        nowMs = System::currentTimeMillis,
        ioDispatcher = Dispatchers.IO,
    )

    override suspend fun enqueueSingle(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        content: ProgrammeContent,
    ): Boolean {
        val prefs = preferencesRepository.preferences.first()
        val entity = buildEntityIfEligible(
            programmeId = programmeId,
            programmeName = programmeName,
            dateId = dateId,
            broadcastDate = broadcastDate,
            content = content,
            preferredQuality = prefs.defaultDownloadQuality,
            timestamp = nowMs(),
        ) ?: return false

        downloadTaskDao.upsert(entity)
        workScheduler.ensureQueueScheduled(wifiOnly = prefs.wifiOnlyDownloads)
        return true
    }

    override suspend fun enqueueBatch(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        contents: List<ProgrammeContent>,
    ): Int {
        if (contents.isEmpty()) {
            return 0
        }

        val prefs = preferencesRepository.preferences.first()
        val seenIds = mutableSetOf<String>()
        val toInsert = mutableListOf<DownloadTaskEntity>()

        for (content in contents) {
            if (seenIds.add(content.id)) {
                buildEntityIfEligible(
                    programmeId = programmeId,
                    programmeName = programmeName,
                    dateId = dateId,
                    broadcastDate = broadcastDate,
                    content = content,
                    preferredQuality = prefs.defaultDownloadQuality,
                    timestamp = nowMs(),
                )?.let(toInsert::add)
            }
        }

        if (toInsert.isEmpty()) {
            return 0
        }

        downloadTaskDao.upsertAll(toInsert)
        workScheduler.ensureQueueScheduled(wifiOnly = prefs.wifiOnlyDownloads)
        return toInsert.size
    }

    override suspend fun pause(contentId: String) {
        val existing = downloadTaskDao.getByContentId(contentId) ?: return
        if (existing.status == DownloadStatus.QUEUED.name ||
            existing.status == DownloadStatus.DOWNLOADING.name
        ) {
            downloadTaskDao.updateStatus(
                contentId = contentId,
                status = DownloadStatus.PAUSED.name,
                errorMessage = null,
                updatedAtEpochMs = nowMs(),
            )
            liveProgressStore.clear(contentId)
        }
    }

    override suspend fun resume(contentId: String) {
        val existing = downloadTaskDao.getByContentId(contentId) ?: return
        if (existing.status != DownloadStatus.PAUSED.name) {
            return
        }

        downloadTaskDao.updateStatus(
            contentId = contentId,
            status = DownloadStatus.QUEUED.name,
            errorMessage = null,
            updatedAtEpochMs = nowMs(),
        )
        val wifiOnly = preferencesRepository.preferences.first().wifiOnlyDownloads
        workScheduler.ensureQueueScheduled(wifiOnly = wifiOnly)
    }

    override suspend fun cancel(contentId: String) {
        val existing = downloadTaskDao.getByContentId(contentId)
        val defaultStagingFile = stagingDirectory.stagingFileFor(contentId)

        if (existing == null) {
            deleteStagingFile(defaultStagingFile)
            liveProgressStore.clear(contentId)
            return
        }

        if (existing.status == DownloadStatus.COMPLETED.name) {
            return
        }

        downloadTaskDao.cancelTaskAtomic(
            contentId = contentId,
            updatedAtEpochMs = nowMs(),
        )
        liveProgressStore.clear(contentId)

        existing.stagingPath?.takeIf { it.isNotBlank() }?.let { path ->
            deleteStagingFile(File(path))
        }
        deleteStagingFile(defaultStagingFile)
    }

    override suspend fun cancelAll() {
        val targets = downloadTaskDao.getInProgressOrPausedTasks()
        val updatedCount = downloadTaskDao.cancelAllActive(updatedAtEpochMs = nowMs())
        liveProgressStore.clearAll()

        if (targets.isEmpty() && updatedCount == 0) {
            return
        }

        for (task in targets) {
            task.stagingPath?.takeIf { it.isNotBlank() }?.let { path ->
                deleteStagingFile(File(path))
            }
            deleteStagingFile(stagingDirectory.stagingFileFor(task.contentId))
        }
    }

    override suspend fun retry(contentId: String) {
        val existing = downloadTaskDao.getByContentId(contentId) ?: return
        if (existing.status != DownloadStatus.FAILED.name &&
            existing.status != DownloadStatus.CANCELED.name
        ) {
            return
        }

        if (!isTrustedMediaUrl(existing.sourceUrl)) {
            return
        }

        val stagingFile = existing.stagingPath
            ?.takeIf { it.isNotBlank() }
            ?.let(::File)
            ?: stagingDirectory.stagingFileFor(contentId)

        val canResumePartial = existing.status == DownloadStatus.FAILED.name &&
            withContext(ioDispatcher) { stagingFile.exists() && stagingFile.length() > 0L }

        if (!canResumePartial) {
            deleteStagingFile(stagingFile)
        }

        downloadTaskDao.retryTaskAtomic(
            contentId = contentId,
            resetProgress = !canResumePartial,
            updatedAtEpochMs = nowMs(),
        )
        liveProgressStore.clear(contentId)

        val wifiOnly = preferencesRepository.preferences.first().wifiOnlyDownloads
        workScheduler.ensureQueueScheduled(wifiOnly = wifiOnly)
    }

    override suspend fun redownload(contentId: String): Boolean {
        val existing = downloadTaskDao.getByContentId(contentId) ?: return false
        val prefs = preferencesRepository.preferences.first()

        // Prefer freshly resolved upstream URLs so rotated/expired links succeed cleanly.
        val freshContent = runCatching {
            programmeRepository.getContents(
                programmeId = existing.programmeId,
                dateId = existing.dateId,
                forceRefresh = true,
            ).firstOrNull { it.id == contentId }
        }.getOrNull()

        val target = if (freshContent != null) {
            resolveDownloadTarget(freshContent, prefs.defaultDownloadQuality)
        } else {
            existing.sourceUrl
                .takeIf(::isTrustedMediaUrl)
                ?.let { trustedUrl ->
                    ResolvedDownloadTarget(
                        url = trustedUrl,
                        quality = parseQualityOrDefault(existing.quality, prefs.defaultDownloadQuality),
                    )
                }
        } ?: return false

        val stagingFile = stagingDirectory.stagingFileFor(contentId)
        existing.stagingPath?.takeIf { it.isNotBlank() }?.let { path ->
            deleteStagingFile(File(path))
        }
        deleteStagingFile(stagingFile)
        liveProgressStore.clear(contentId)

        val now = nowMs()
        val resolvedTitle = freshContent?.title ?: existing.title
        val updatedEntity = existing.copy(
            title = resolvedTitle,
            coverUrl = freshContent?.coverUrl ?: existing.coverUrl,
            sourceUrl = target.url,
            quality = target.quality.name,
            sanitizedFilename = sanitizeVideoFilename(
                title = resolvedTitle,
                date = existing.broadcastDate,
            ),
            status = DownloadStatus.QUEUED.name,
            downloadedBytes = 0L,
            totalBytes = -1L,
            speedBytesPerSec = 0L,
            eTag = null,
            lastModified = null,
            stagingPath = stagingFile.absolutePath,
            mediaStoreUri = null,
            errorMessage = null,
            createdAtEpochMs = now,
            updatedAtEpochMs = now,
        )

        downloadTaskDao.upsert(updatedEntity)
        workScheduler.ensureQueueScheduled(wifiOnly = prefs.wifiOnlyDownloads)
        return true
    }

    override suspend fun pauseAll() {
        downloadTaskDao.pauseAllActive(updatedAtEpochMs = nowMs())
        liveProgressStore.clearAll()
    }

    override suspend fun resumeAll() {
        val resumedCount = downloadTaskDao.resumeAllPaused(updatedAtEpochMs = nowMs())
        if (resumedCount <= 0) {
            return
        }

        val wifiOnly = preferencesRepository.preferences.first().wifiOnlyDownloads
        workScheduler.ensureQueueScheduled(wifiOnly = wifiOnly)
    }

    override suspend fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) {
        val existing = downloadTaskDao.getByContentId(contentId) ?: return
        if (existing.status != DownloadStatus.COMPLETED.name) {
            return
        }

        if (deleteLocalFile) {
            val uri = existing.mediaStoreUri?.takeIf { it.isNotBlank() }
            if (uri != null) {
                videoPublisher.deletePublished(uri)
                availabilityStore?.markUnavailable(uri)
            }
        }

        existing.stagingPath?.takeIf { it.isNotBlank() }?.let { path ->
            deleteStagingFile(File(path))
        }
        liveProgressStore.clear(contentId)
        downloadTaskDao.deleteByContentId(contentId)
    }

    private suspend fun buildEntityIfEligible(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        content: ProgrammeContent,
        preferredQuality: DownloadQuality,
        timestamp: Long,
    ): DownloadTaskEntity? {
        val target = resolveDownloadTarget(content, preferredQuality) ?: return null
        val existing = downloadTaskDao.getByContentId(content.id)

        if (shouldSkipExisting(existing)) {
            return null
        }

        val stagingFile = stagingDirectory.stagingFileFor(content.id)
        val preserveResumeState = existing != null &&
            existing.status == DownloadStatus.FAILED.name &&
            existing.sourceUrl == target.url &&
            existing.quality == target.quality.name &&
            withContext(ioDispatcher) { stagingFile.exists() && stagingFile.length() > 0L }

        if (!preserveResumeState) {
            existing?.stagingPath?.takeIf { it.isNotBlank() }?.let { path ->
                deleteStagingFile(File(path))
            }
            deleteStagingFile(stagingFile)
        }

        return DownloadTaskEntity(
            contentId = content.id,
            programmeId = programmeId,
            programmeName = programmeName,
            dateId = dateId,
            broadcastDate = broadcastDate,
            title = content.title,
            coverUrl = content.coverUrl,
            sourceUrl = target.url,
            quality = target.quality.name,
            sanitizedFilename = sanitizeVideoFilename(title = content.title, date = broadcastDate),
            status = DownloadStatus.QUEUED.name,
            downloadedBytes = if (preserveResumeState) existing.downloadedBytes else 0L,
            totalBytes = if (preserveResumeState) existing.totalBytes else -1L,
            speedBytesPerSec = 0L,
            eTag = if (preserveResumeState) existing.eTag else null,
            lastModified = if (preserveResumeState) existing.lastModified else null,
            stagingPath = stagingFile.absolutePath,
            mediaStoreUri = null,
            errorMessage = null,
            createdAtEpochMs = timestamp,
            updatedAtEpochMs = timestamp,
        )
    }

    private fun resolveDownloadTarget(
        content: ProgrammeContent,
        preferredQuality: DownloadQuality,
    ): ResolvedDownloadTarget? {
        if (!content.playable) {
            return null
        }

        val trustedOriginal = content.videoUrl?.takeIf(::isTrustedMediaUrl)
        val trustedStandard = content.standardVideoUrl?.takeIf(::isTrustedMediaUrl)

        return when (preferredQuality) {
            DownloadQuality.ORIGINAL -> when {
                trustedOriginal != null -> ResolvedDownloadTarget(trustedOriginal, DownloadQuality.ORIGINAL)
                trustedStandard != null -> ResolvedDownloadTarget(trustedStandard, DownloadQuality.STANDARD)
                else -> null
            }

            DownloadQuality.STANDARD -> when {
                trustedStandard != null -> ResolvedDownloadTarget(trustedStandard, DownloadQuality.STANDARD)
                trustedOriginal != null -> ResolvedDownloadTarget(trustedOriginal, DownloadQuality.ORIGINAL)
                else -> null
            }
        }
    }

    private fun parseQualityOrDefault(raw: String, fallback: DownloadQuality): DownloadQuality =
        DownloadQuality.entries.firstOrNull { it.name == raw } ?: fallback

    private suspend fun shouldSkipExisting(existing: DownloadTaskEntity?): Boolean {
        if (existing == null) {
            return false
        }

        return when (existing.status) {
            DownloadStatus.QUEUED.name,
            DownloadStatus.DOWNLOADING.name,
            DownloadStatus.PAUSED.name,
            -> true

            DownloadStatus.COMPLETED.name -> {
                val uri = existing.mediaStoreUri?.takeIf { it.isNotBlank() } ?: return false
                withContext(ioDispatcher) {
                    uriAvailabilityChecker.isReadable(uri)
                }
            }

            else -> false
        }
    }

    private suspend fun deleteStagingFile(file: File) {
        withContext(ioDispatcher) {
            runCatching {
                if (file.exists()) {
                    file.delete()
                }
            }
        }
    }

    private data class ResolvedDownloadTarget(
        val url: String,
        val quality: DownloadQuality,
    )
}
