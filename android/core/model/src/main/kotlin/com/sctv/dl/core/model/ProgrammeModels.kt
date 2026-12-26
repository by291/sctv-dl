package com.sctv.dl.core.model

import kotlinx.serialization.Serializable

/**
 * Normalized SCTV programme entry returned by the catalogue endpoint.
 *
 * All identifiers stay [String] because upstream serializes 19-digit Snowflake IDs as strings
 * that exceed safe integer precision on some runtimes.
 */
@Serializable
data class Programme(
    val id: String,
    val name: String,
    val coverUrl: String?,
)

/**
 * Single broadcast edition entry for a programme.
 *
 * Multiple distinct [id] values may legitimately share the same calendar [date]
 * (for example, morning and evening editions aired on the same day).
 */
@Serializable
data class BroadcastDate(
    val id: String,
    val date: String,
)

/**
 * Normalized clip or full-episode entry within a broadcast edition.
 *
 * When a historical row carries a missing or untrusted video URL, only that row degrades to
 * `videoUrl = null` and `playable = false` so sibling items in the same edition remain usable.
 */
@Serializable
data class ProgrammeContent(
    val id: String,
    val title: String,
    val coverUrl: String?,
    val videoUrl: String?,
    val standardVideoUrl: String?,
    val pubTime: String?,
    val playable: Boolean,
)

/**
 * Persisted playback history record used to power the Home "Continue Watching" row
 * and resume episodes from their last watched position.
 */
@Serializable
data class WatchHistoryEntry(
    val contentId: String,
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val title: String,
    val coverUrl: String?,
    val positionMs: Long,
    val durationMs: Long,
    val watchedAtEpochMs: Long,
)

/**
 * Stream quality variant selectable for offline MP4 downloads.
 */
@Serializable
enum class DownloadQuality {
    /** Highest-quality original upstream MP4 stream (`videoUrl`). */
    ORIGINAL,

    /** Standard-definition upstream MP4 stream (`standardVideoUrl`) when available. */
    STANDARD,
}

/**
 * Lifecycle state of an offline MP4 download task managed by the download engine.
 */
@Serializable
enum class DownloadStatus {
    QUEUED,
    DOWNLOADING,
    PAUSED,
    COMPLETED,
    FAILED,
    CANCELED,
}

/**
 * Domain model describing a resumable offline MP4 download task and its persisted progress.
 *
 * [totalBytes] uses `-1L` when the upstream server has not yet reported a known `Content-Length`.
 */
@Serializable
data class DownloadTask(
    val contentId: String,
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val title: String,
    val coverUrl: String?,
    val sourceUrl: String,
    val quality: DownloadQuality,
    val sanitizedFilename: String,
    val status: DownloadStatus,
    val downloadedBytes: Long = 0L,
    val totalBytes: Long = -1L,
    val speedBytesPerSec: Long = 0L,
    val eTag: String? = null,
    val lastModified: String? = null,
    val stagingPath: String? = null,
    val mediaStoreUri: String? = null,
    val errorMessage: String? = null,
    val createdAtEpochMs: Long = 0L,
    val updatedAtEpochMs: Long = 0L,
)

/**
 * User-selected appearance mode for Material 3 theming.
 */
@Serializable
enum class ThemeMode {
    SYSTEM,
    LIGHT,
    DARK,
}

/**
 * Persisted user preferences shared across Home, Watch, Downloads, and Settings.
 */
@Serializable
data class UserPreferences(
    val themeMode: ThemeMode = ThemeMode.SYSTEM,
    val useDynamicColor: Boolean = false,
    val pinnedProgrammeIds: List<String> = emptyList(),
    val defaultPlaybackSpeed: Float = 1.0f,
    val autoPlay: Boolean = true,
    val autoPlayNext: Boolean = true,
    val defaultDownloadQuality: DownloadQuality = DownloadQuality.ORIGINAL,
    val wifiOnlyDownloads: Boolean = false,
)
