package com.sctv.dl.core.model

/**
 * Normalized SCTV programme entry returned by the catalogue endpoint.
 *
 * All identifiers stay [String] because upstream serializes 19-digit Snowflake IDs as strings
 * that exceed safe integer precision on some runtimes.
 */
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
data class BroadcastDate(
    val id: String,
    val date: String,
)

/**
 * Normalized clip or full-episode entry within a broadcast edition.
 *
 * When a historical row carries missing or untrusted video URLs for both original and standard
 * qualities, only that row degrades to `playable = false` so sibling items remain usable.
 */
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
 * Stream quality variant selectable for offline MP4 downloads and playback.
 */
enum class DownloadQuality {
    /** Highest-quality original upstream MP4 stream (`videoUrl`). */
    ORIGINAL,

    /** Standard-definition upstream MP4 stream (`standardVideoUrl`) when available. */
    STANDARD,
}

/**
 * Lifecycle state of an offline MP4 download task managed by the download engine.
 */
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
enum class ThemeMode {
    SYSTEM,
    LIGHT,
    DARK,
}

/**
 * Persisted user preferences shared across Home, Watch, Downloads, and Settings.
 */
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

/**
 * Snapshot of a cached broadcast clip supplied by the repository cache for instant offline search.
 */
data class CachedSearchClip(
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val content: ProgrammeContent,
)
