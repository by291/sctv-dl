package com.sctv.dl.core.data.repository

import android.content.Context
import android.net.Uri
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.data.database.entity.toDomain
import com.sctv.dl.core.data.media.LiveTransferProgressStore
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.FileNotFoundException
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext

/**
 * Verifies whether a persisted local media URI (for example a MediaStore `content://` URI) still
 * exists and remains readable by the application.
 */
interface LocalUriAvailabilityChecker {

    /**
     * Returns `true` when [uri] can be opened for read access, or `false` if deleted, revoked, or
     * malformed.
     */
    fun isReadable(uri: String): Boolean
}

/**
 * Android [LocalUriAvailabilityChecker] probing URIs via [android.content.ContentResolver].
 */
@Singleton
class ContentResolverUriAvailabilityChecker @Inject constructor(
    @ApplicationContext private val context: Context,
) : LocalUriAvailabilityChecker {

    override fun isReadable(uri: String): Boolean {
        if (uri.isBlank()) {
            return false
        }

        val parsed = try {
            Uri.parse(uri)
        } catch (_: IllegalArgumentException) {
            return false
        }

        // Only probe local content/file URIs so unexpected remote schemes never hit ContentResolver.
        if (parsed.scheme != CONTENT_SCHEME && parsed.scheme != FILE_SCHEME) {
            return false
        }

        return try {
            context.contentResolver.openAssetFileDescriptor(parsed, READ_MODE)?.use {
                true
            } ?: false
        } catch (_: SecurityException) {
            false
        } catch (_: FileNotFoundException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        } catch (_: IOException) {
            false
        }
    }

    private companion object {
        const val CONTENT_SCHEME = "content"
        const val FILE_SCHEME = "file"
        const val READ_MODE = "r"
    }
}

/**
 * Read-oriented repository exposing persisted download tasks, live transfer progress overlays,
 * completed offline entries, and local URI readability checks.
 */
interface DownloadRepository {

    /**
     * Streams all download tasks ordered newest-created first, overlaid with in-memory live
     * transfer progress for active downloads.
     */
    fun observeAllTasks(): Flow<List<DownloadTask>>

    /**
     * Streams all download tasks directly from Room without high-frequency in-memory byte ticks
     * (used by screens such as Watch that only care about status/completion transitions).
     */
    fun observePersistedTasks(): Flow<List<DownloadTask>> = observeAllTasks()

    /** Streams completed download tasks ordered most-recently-updated first. */
    fun observeCompletedTasks(): Flow<List<DownloadTask>>

    /** Streams the count of tasks currently queued or downloading. */
    fun observeActiveCount(): Flow<Int>

    /** Streams the download task for [contentId], emitting `null` when absent. */
    fun observeTask(contentId: String): Flow<DownloadTask?>

    /** Returns the download task for [contentId], or `null` when absent. */
    suspend fun getTask(contentId: String): DownloadTask?

    /** Checks whether [uri] points to an existing, readable local file without crashing. */
    suspend fun isLocalFileReadable(uri: String?): Boolean
}

/**
 * Room-backed [DownloadRepository] merging persisted rows with [LiveTransferProgressStore].
 */
@Singleton
class DefaultDownloadRepository internal constructor(
    private val downloadTaskDao: DownloadTaskDao,
    private val uriAvailabilityChecker: LocalUriAvailabilityChecker,
    private val liveProgressStore: LiveTransferProgressStore,
    private val ioDispatcher: CoroutineDispatcher,
) : DownloadRepository {

    @Inject
    constructor(
        downloadTaskDao: DownloadTaskDao,
        uriAvailabilityChecker: LocalUriAvailabilityChecker,
        liveProgressStore: LiveTransferProgressStore,
    ) : this(
        downloadTaskDao = downloadTaskDao,
        uriAvailabilityChecker = uriAvailabilityChecker,
        liveProgressStore = liveProgressStore,
        ioDispatcher = Dispatchers.IO,
    )

    override fun observeAllTasks(): Flow<List<DownloadTask>> =
        combine(
            observePersistedTasks(),
            liveProgressStore.progressByContentId,
        ) { tasks, liveMap ->
            if (liveMap.isEmpty()) {
                tasks
            } else {
                tasks.map { task ->
                    val live = liveMap[task.contentId]
                    if (task.status == DownloadStatus.DOWNLOADING && live != null) {
                        task.copy(
                            downloadedBytes = live.downloadedBytes,
                            totalBytes = live.totalBytes,
                            speedBytesPerSec = live.speedBytesPerSec,
                        )
                    } else {
                        task
                    }
                }
            }
        }

    override fun observePersistedTasks(): Flow<List<DownloadTask>> =
        downloadTaskDao.observeAll().map { entities ->
            entities.map(DownloadTaskEntity::toDomain)
        }

    override fun observeCompletedTasks(): Flow<List<DownloadTask>> =
        downloadTaskDao.observeCompleted().map { entities ->
            entities.map(DownloadTaskEntity::toDomain)
        }

    override fun observeActiveCount(): Flow<Int> =
        downloadTaskDao.observeActiveCount().distinctUntilChanged()

    override fun observeTask(contentId: String): Flow<DownloadTask?> =
        combine(
            downloadTaskDao.observeByContentId(contentId).map { it?.toDomain() },
            liveProgressStore.progressByContentId.map { it[contentId] }.distinctUntilChanged(),
        ) { task, live ->
            if (task != null && task.status == DownloadStatus.DOWNLOADING && live != null) {
                task.copy(
                    downloadedBytes = live.downloadedBytes,
                    totalBytes = live.totalBytes,
                    speedBytesPerSec = live.speedBytesPerSec,
                )
            } else {
                task
            }
        }

    override suspend fun getTask(contentId: String): DownloadTask? =
        downloadTaskDao.getByContentId(contentId)?.toDomain()

    override suspend fun isLocalFileReadable(uri: String?): Boolean {
        if (uri.isNullOrBlank()) {
            return false
        }

        return withContext(ioDispatcher) {
            uriAvailabilityChecker.isReadable(uri)
        }
    }
}
