package com.sctv.dl.core.database.entity

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask

/**
 * Room table persisting resumable offline MP4 download tasks across process restarts.
 *
 * Keyed by `content_id` so each upstream episode maps to at most one download record.
 * [quality] and [status] are stored as enum names to avoid brittle ordinal migrations.
 */
@Entity(
    tableName = "download_tasks",
    indices = [
        Index(value = ["status"]),
        Index(value = ["created_at_epoch_ms"]),
        Index(value = ["updated_at_epoch_ms"]),
    ],
)
data class DownloadTaskEntity(
    @PrimaryKey
    @ColumnInfo(name = "content_id")
    val contentId: String,
    @ColumnInfo(name = "programme_id")
    val programmeId: String,
    @ColumnInfo(name = "programme_name")
    val programmeName: String,
    @ColumnInfo(name = "date_id")
    val dateId: String,
    @ColumnInfo(name = "broadcast_date")
    val broadcastDate: String?,
    @ColumnInfo(name = "title")
    val title: String,
    @ColumnInfo(name = "cover_url")
    val coverUrl: String?,
    @ColumnInfo(name = "source_url")
    val sourceUrl: String,
    @ColumnInfo(name = "quality")
    val quality: String,
    @ColumnInfo(name = "sanitized_filename")
    val sanitizedFilename: String,
    @ColumnInfo(name = "status")
    val status: String,
    @ColumnInfo(name = "downloaded_bytes")
    val downloadedBytes: Long,
    @ColumnInfo(name = "total_bytes")
    val totalBytes: Long,
    @ColumnInfo(name = "speed_bytes_per_sec")
    val speedBytesPerSec: Long,
    @ColumnInfo(name = "e_tag")
    val eTag: String?,
    @ColumnInfo(name = "last_modified")
    val lastModified: String?,
    @ColumnInfo(name = "staging_path")
    val stagingPath: String?,
    @ColumnInfo(name = "media_store_uri")
    val mediaStoreUri: String?,
    @ColumnInfo(name = "error_message")
    val errorMessage: String?,
    @ColumnInfo(name = "created_at_epoch_ms")
    val createdAtEpochMs: Long,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long,
)

/**
 * Maps this persisted Room row to the pure-JVM [DownloadTask] domain model.
 *
 * Unrecognized enum names degrade safely rather than crashing the stream: unknown qualities fall
 * back to [DownloadQuality.ORIGINAL], and unknown statuses fall back to [DownloadStatus.FAILED]
 * so corrupted state never auto-starts or masquerades as completed.
 */
fun DownloadTaskEntity.toDomain(): DownloadTask = DownloadTask(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    sourceUrl = sourceUrl,
    quality = DownloadQuality.entries.firstOrNull { it.name == quality } ?: DownloadQuality.ORIGINAL,
    sanitizedFilename = sanitizedFilename,
    status = DownloadStatus.entries.firstOrNull { it.name == status } ?: DownloadStatus.FAILED,
    downloadedBytes = downloadedBytes,
    totalBytes = totalBytes,
    speedBytesPerSec = speedBytesPerSec,
    eTag = eTag,
    lastModified = lastModified,
    stagingPath = stagingPath,
    mediaStoreUri = mediaStoreUri,
    errorMessage = errorMessage,
    createdAtEpochMs = createdAtEpochMs,
    updatedAtEpochMs = updatedAtEpochMs,
)

/**
 * Maps this [DownloadTask] domain model to a Room [DownloadTaskEntity] for persistence.
 */
fun DownloadTask.toEntity(): DownloadTaskEntity = DownloadTaskEntity(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    sourceUrl = sourceUrl,
    quality = quality.name,
    sanitizedFilename = sanitizedFilename,
    status = status.name,
    downloadedBytes = downloadedBytes,
    totalBytes = totalBytes,
    speedBytesPerSec = speedBytesPerSec,
    eTag = eTag,
    lastModified = lastModified,
    stagingPath = stagingPath,
    mediaStoreUri = mediaStoreUri,
    errorMessage = errorMessage,
    createdAtEpochMs = createdAtEpochMs,
    updatedAtEpochMs = updatedAtEpochMs,
)
