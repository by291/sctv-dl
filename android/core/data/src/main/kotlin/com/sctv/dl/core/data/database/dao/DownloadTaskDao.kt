package com.sctv.dl.core.data.database.dao

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Query
import androidx.room.Upsert
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import kotlinx.coroutines.flow.Flow

/**
 * Lightweight projection containing only task identity and lifecycle status.
 *
 * Observed by `DownloadQueueWorker` with `distinctUntilChanged()` so progress writes do not
 * deserialize full entity rows or wake the scheduling loop when statuses are unchanged.
 */
data class DownloadTaskStatusRow(
    @ColumnInfo(name = "content_id")
    val contentId: String,
    @ColumnInfo(name = "status")
    val status: String,
)

/**
 * Data access object for resumable offline MP4 download tasks with atomic single-statement
 * lifecycle transitions to prevent intermediate Room emissions and race windows.
 */
@Dao
interface DownloadTaskDao {

    /** Streams all download tasks ordered newest-created first. */
    @Query("SELECT * FROM download_tasks ORDER BY created_at_epoch_ms DESC, content_id ASC")
    fun observeAll(): Flow<List<DownloadTaskEntity>>

    /** Streams narrow `(contentId, status)` pairs for worker scheduling. */
    @Query("SELECT content_id, status FROM download_tasks ORDER BY content_id ASC")
    fun observeStatuses(): Flow<List<DownloadTaskStatusRow>>

    /** Streams completed download tasks ordered most-recently-updated first. */
    @Query(
        """
        SELECT * FROM download_tasks
        WHERE status = 'COMPLETED'
        ORDER BY updated_at_epoch_ms DESC, content_id ASC
        """,
    )
    fun observeCompleted(): Flow<List<DownloadTaskEntity>>

    /** Streams the number of tasks currently queued or actively downloading. */
    @Query("SELECT COUNT(*) FROM download_tasks WHERE status IN ('QUEUED', 'DOWNLOADING')")
    fun observeActiveCount(): Flow<Int>

    /** Streams the download task for [contentId], emitting `null` when absent. */
    @Query("SELECT * FROM download_tasks WHERE content_id = :contentId")
    fun observeByContentId(contentId: String): Flow<DownloadTaskEntity?>

    /** Fetches the download task for [contentId], or `null` when absent. */
    @Query("SELECT * FROM download_tasks WHERE content_id = :contentId")
    suspend fun getByContentId(contentId: String): DownloadTaskEntity?

    /** Returns queued tasks in FIFO creation order for worker scheduling. */
    @Query(
        """
        SELECT * FROM download_tasks
        WHERE status = 'QUEUED'
        ORDER BY created_at_epoch_ms ASC, content_id ASC
        """,
    )
    suspend fun getQueuedTasks(): List<DownloadTaskEntity>

    /** Returns all tasks currently in `QUEUED` or `DOWNLOADING` state in FIFO order. */
    @Query(
        """
        SELECT * FROM download_tasks
        WHERE status IN ('QUEUED', 'DOWNLOADING')
        ORDER BY created_at_epoch_ms ASC, content_id ASC
        """,
    )
    suspend fun getActiveTasks(): List<DownloadTaskEntity>

    /** Returns all tasks in `QUEUED`, `DOWNLOADING`, or `PAUSED` state (for staging cleanup). */
    @Query(
        """
        SELECT * FROM download_tasks
        WHERE status IN ('QUEUED', 'DOWNLOADING', 'PAUSED')
        ORDER BY created_at_epoch_ms ASC, content_id ASC
        """,
    )
    suspend fun getInProgressOrPausedTasks(): List<DownloadTaskEntity>

    /** Inserts or updates a single download task row. */
    @Upsert
    suspend fun upsert(task: DownloadTaskEntity)

    /** Inserts or updates multiple download task rows in a single database call. */
    @Upsert
    suspend fun upsertAll(tasks: List<DownloadTaskEntity>)

    /** Updates byte progress and transfer speed for an in-flight download task. */
    @Query(
        """
        UPDATE download_tasks
        SET downloaded_bytes = :downloadedBytes,
            total_bytes = :totalBytes,
            speed_bytes_per_sec = :speedBytesPerSec,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun updateProgress(
        contentId: String,
        downloadedBytes: Long,
        totalBytes: Long,
        speedBytesPerSec: Long,
        updatedAtEpochMs: Long,
    )

    /** Persists HTTP validator headers and the staging `.part` path used for HTTP Range resume. */
    @Query(
        """
        UPDATE download_tasks
        SET e_tag = :eTag,
            last_modified = :lastModified,
            staging_path = :stagingPath,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun updateResumeHeaders(
        contentId: String,
        eTag: String?,
        lastModified: String?,
        stagingPath: String?,
        updatedAtEpochMs: Long,
    )

    /** Transitions [contentId] to [status] with an optional [errorMessage] and clears speed. */
    @Query(
        """
        UPDATE download_tasks
        SET status = :status,
            error_message = :errorMessage,
            speed_bytes_per_sec = 0,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun updateStatus(
        contentId: String,
        status: String,
        errorMessage: String?,
        updatedAtEpochMs: Long,
    )

    /**
     * Atomically cancels [contentId] in one SQL statement, clearing progress, resume headers,
     * staging path, and error text without intermediate Room emissions.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'CANCELED',
            downloaded_bytes = 0,
            total_bytes = -1,
            speed_bytes_per_sec = 0,
            e_tag = NULL,
            last_modified = NULL,
            staging_path = NULL,
            error_message = NULL,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun cancelTaskAtomic(
        contentId: String,
        updatedAtEpochMs: Long,
    )

    /**
     * Atomically resets a failed or canceled task back to `QUEUED` (optionally clearing stale
     * byte progress and resume headers when restarting from zero).
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'QUEUED',
            downloaded_bytes = CASE WHEN :resetProgress THEN 0 ELSE downloaded_bytes END,
            total_bytes = CASE WHEN :resetProgress THEN -1 ELSE total_bytes END,
            e_tag = CASE WHEN :resetProgress THEN NULL ELSE e_tag END,
            last_modified = CASE WHEN :resetProgress THEN NULL ELSE last_modified END,
            staging_path = CASE WHEN :resetProgress THEN NULL ELSE staging_path END,
            error_message = NULL,
            speed_bytes_per_sec = 0,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun retryTaskAtomic(
        contentId: String,
        resetProgress: Boolean,
        updatedAtEpochMs: Long,
    )

    /**
     * Atomically pauses all `QUEUED` and `DOWNLOADING` tasks in one bulk SQL statement.
     * Returns the count of updated rows.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'PAUSED',
            error_message = NULL,
            speed_bytes_per_sec = 0,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE status IN ('QUEUED', 'DOWNLOADING')
        """,
    )
    suspend fun pauseAllActive(updatedAtEpochMs: Long): Int

    /**
     * Atomically resumes all `PAUSED` tasks back to `QUEUED` in one bulk SQL statement.
     * Returns the count of updated rows.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'QUEUED',
            error_message = NULL,
            speed_bytes_per_sec = 0,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE status = 'PAUSED'
        """,
    )
    suspend fun resumeAllPaused(updatedAtEpochMs: Long): Int

    /**
     * Atomically cancels all `QUEUED`, `DOWNLOADING`, and `PAUSED` tasks in one bulk SQL statement.
     * Returns the count of updated rows.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'CANCELED',
            downloaded_bytes = 0,
            total_bytes = -1,
            speed_bytes_per_sec = 0,
            e_tag = NULL,
            last_modified = NULL,
            staging_path = NULL,
            error_message = NULL,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE status IN ('QUEUED', 'DOWNLOADING', 'PAUSED')
        """,
    )
    suspend fun cancelAllActive(updatedAtEpochMs: Long): Int

    /**
     * Atomically transitions [contentId] from `QUEUED` to `DOWNLOADING`, returning `1` when
     * claimed or `0` when paused, canceled, deleted, or already claimed.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'DOWNLOADING',
            error_message = NULL,
            speed_bytes_per_sec = 0,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
          AND status = 'QUEUED'
        """,
    )
    suspend fun claimQueuedTask(
        contentId: String,
        updatedAtEpochMs: Long,
    ): Int

    /**
     * Finalizes a task as `COMPLETED` with its published MediaStore URI and clears transient fields.
     */
    @Query(
        """
        UPDATE download_tasks
        SET status = 'COMPLETED',
            media_store_uri = :mediaStoreUri,
            downloaded_bytes = CASE WHEN :totalBytes > 0 THEN :totalBytes ELSE downloaded_bytes END,
            total_bytes = :totalBytes,
            speed_bytes_per_sec = 0,
            staging_path = NULL,
            error_message = NULL,
            updated_at_epoch_ms = :updatedAtEpochMs
        WHERE content_id = :contentId
        """,
    )
    suspend fun markCompleted(
        contentId: String,
        mediaStoreUri: String,
        totalBytes: Long,
        updatedAtEpochMs: Long,
    )

    /** Deletes the download task row for [contentId], if present. */
    @Query("DELETE FROM download_tasks WHERE content_id = :contentId")
    suspend fun deleteByContentId(contentId: String)
}
