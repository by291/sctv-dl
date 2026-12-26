package com.sctv.dl.core.data.repository

import android.content.Context
import android.net.Uri
import com.sctv.dl.core.database.dao.DownloadTaskDao
import com.sctv.dl.core.database.entity.DownloadTaskEntity
import com.sctv.dl.core.database.entity.toDomain
import com.sctv.dl.core.model.DownloadTask
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.FileNotFoundException
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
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
 * Read-oriented repository exposing persisted download tasks, completed offline entries, and local
 * URI readability checks.
 */
interface DownloadRepository {

    /**
     * Streams all download tasks ordered newest-created first.
     */
    fun observeAllTasks(): Flow<List<DownloadTask>>

    /**
     * Streams completed download tasks ordered most-recently-updated first.
     */
    fun observeCompletedTasks(): Flow<List<DownloadTask>>

    /**
     * Streams the count of tasks currently queued or downloading.
     */
    fun observeActiveCount(): Flow<Int>

    /**
     * Streams the download task for [contentId], emitting `null` when absent.
     */
    fun observeTask(contentId: String): Flow<DownloadTask?>

    /**
     * Returns the download task for [contentId], or `null` when absent.
     */
    suspend fun getTask(contentId: String): DownloadTask?

    /**
     * Checks whether [uri] points to an existing, readable local file without crashing on deleted
     * MediaStore entries or revoked grants.
     */
    suspend fun isLocalFileReadable(uri: String?): Boolean
}

/**
 * Room-backed [DownloadRepository] delegating local URI probes onto [ioDispatcher].
 */
@Singleton
class DefaultDownloadRepository internal constructor(
    private val downloadTaskDao: DownloadTaskDao,
    private val uriAvailabilityChecker: LocalUriAvailabilityChecker,
    private val ioDispatcher: CoroutineDispatcher,
) : DownloadRepository {

    @Inject
    constructor(
        downloadTaskDao: DownloadTaskDao,
        uriAvailabilityChecker: LocalUriAvailabilityChecker,
    ) : this(
        downloadTaskDao = downloadTaskDao,
        uriAvailabilityChecker = uriAvailabilityChecker,
        ioDispatcher = Dispatchers.IO,
    )

    override fun observeAllTasks(): Flow<List<DownloadTask>> =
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
        downloadTaskDao.observeByContentId(contentId).map { entity ->
            entity?.toDomain()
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
