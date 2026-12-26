package com.sctv.dl.core.database.entity

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey
import com.sctv.dl.core.model.SavedVideoEntry

/**
 * Room table backing locally bookmarked single videos for later re-watching.
 *
 * Indexed on `saved_at_epoch_ms` so reverse-chronological bookmark queries and the 500-entry
 * cap stay fast without full-table scans. All upstream IDs are stored as [String] because
 * 19-digit Snowflake identifiers exceed safe integer precision on some runtimes.
 */
@Entity(
    tableName = "saved_videos",
    indices = [
        Index(value = ["saved_at_epoch_ms"]),
    ],
)
data class SavedVideoEntity(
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
    @ColumnInfo(name = "saved_at_epoch_ms")
    val savedAtEpochMs: Long,
)

/**
 * Maps this persisted Room row to the pure-JVM [SavedVideoEntry] domain model.
 */
fun SavedVideoEntity.toDomain(): SavedVideoEntry = SavedVideoEntry(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    savedAtMs = savedAtEpochMs,
)

/**
 * Maps this [SavedVideoEntry] domain model to a Room [SavedVideoEntity] for upsertion.
 */
fun SavedVideoEntry.toEntity(): SavedVideoEntity = SavedVideoEntity(
    contentId = contentId,
    programmeId = programmeId,
    programmeName = programmeName,
    dateId = dateId,
    broadcastDate = broadcastDate,
    title = title,
    coverUrl = coverUrl,
    savedAtEpochMs = savedAtMs,
)
