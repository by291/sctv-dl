package com.sctv.dl.core.database.entity

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey
import com.sctv.dl.core.model.WatchHistoryEntry

/**
 * Room table backing playback resume positions and the Home "Continue Watching" row.
 *
 * Indexed on `watched_at_epoch_ms` so reverse-chronological queries and the 100-entry LRU trim
 * stay fast without scanning the full table. All upstream IDs are stored as [String] because
 * 19-digit Snowflake identifiers exceed safe integer precision on some runtimes.
 */
@Entity(
    tableName = "watch_history",
    indices = [
        Index(value = ["watched_at_epoch_ms"]),
    ],
)
data class WatchHistoryEntity(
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
    @ColumnInfo(name = "position_ms")
    val positionMs: Long,
    @ColumnInfo(name = "duration_ms")
    val durationMs: Long,
    @ColumnInfo(name = "watched_at_epoch_ms")
    val watchedAtEpochMs: Long,
)

/**
 * Maps this persisted Room row to the pure-JVM [WatchHistoryEntry] domain model.
 */
fun WatchHistoryEntity.toDomain(): WatchHistoryEntry = WatchHistoryEntry(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    positionMs = positionMs,
    durationMs = durationMs,
    watchedAtEpochMs = watchedAtEpochMs,
)

/**
 * Maps this [WatchHistoryEntry] domain model to a Room [WatchHistoryEntity] for upsertion.
 */
fun WatchHistoryEntry.toEntity(): WatchHistoryEntity = WatchHistoryEntity(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    positionMs = positionMs,
    durationMs = durationMs,
    watchedAtEpochMs = watchedAtEpochMs,
)
