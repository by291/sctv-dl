import 'package:freezed_annotation/freezed_annotation.dart';

part 'library_models.freezed.dart';

/// Preferred MP4 stream quality variant for playback and offline downloads.
enum DownloadQuality {
  /// Highest-quality original upstream MP4 stream (`videoUrl`).
  original,

  /// Standard-definition upstream MP4 stream (`standardVideoUrl`) when available.
  standard,
}

/// Lifecycle state of an offline MP4 download task.
enum DownloadStatus {
  /// Task is accepted and waiting for a download slot.
  queued,

  /// Task is actively transferring bytes.
  downloading,

  /// Task is paused by the user or system and can be resumed via HTTP `Range`.
  paused,

  /// Task finished transferring and exported its output file.
  completed,

  /// Task terminated with a recoverable or fatal error.
  failed,

  /// Task was canceled by the user.
  canceled,
}

/// Persisted playback history record backing Home "继续观看", History, and resume.
@freezed
abstract class WatchHistoryEntry with _$WatchHistoryEntry {
  /// Creates an immutable [WatchHistoryEntry].
  const factory WatchHistoryEntry({
    /// Identifier of the programme containing this video.
    required String programmeId,

    /// Display name of the programme at the time of playback.
    required String programmeName,

    /// Identifier of the broadcast edition containing this video.
    required String dateId,

    /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
    required String? broadcastDate,

    /// Identifier of the watched clip or episode.
    required String contentId,

    /// Display title of the watched clip or episode.
    required String title,

    /// Validated cover image URL, or `null` when unavailable.
    required String? coverUrl,

    /// Last saved playback position in milliseconds.
    required int positionMs,

    /// Total video duration in milliseconds (`0` when unknown).
    required int durationMs,

    /// Unix epoch timestamp in milliseconds when playback progress was last updated.
    required int updatedAtEpochMs,
  }) = _WatchHistoryEntry;
}

/// Persisted local bookmark for a single video clip or episode.
///
/// Intentionally omits ephemeral stream URLs so opening a bookmark always resolves
/// fresh playback URLs from `(programmeId, dateId, contentId)` or offline storage.
@freezed
abstract class SavedVideoEntry with _$SavedVideoEntry {
  /// Creates an immutable [SavedVideoEntry].
  const factory SavedVideoEntry({
    /// Identifier of the programme containing this video.
    required String programmeId,

    /// Display name of the programme when bookmarked.
    required String programmeName,

    /// Identifier of the broadcast edition containing this video.
    required String dateId,

    /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
    required String? broadcastDate,

    /// Identifier of the bookmarked clip or episode.
    required String contentId,

    /// Display title of the bookmarked clip or episode.
    required String title,

    /// Validated cover image URL, or `null` when unavailable.
    required String? coverUrl,

    /// Unix epoch timestamp in milliseconds when the bookmark was created.
    required int savedAtEpochMs,
  }) = _SavedVideoEntry;
}

/// Persisted state record for a resumable offline MP4 download task.
///
/// [totalBytes] uses `-1` when the upstream server has not reported a known
/// `Content-Length`.
@freezed
abstract class DownloadTaskRecord with _$DownloadTaskRecord {
  /// Creates an immutable [DownloadTaskRecord].
  const factory DownloadTaskRecord({
    /// Identifier of the video content being downloaded (primary key).
    required String contentId,

    /// Identifier of the parent programme.
    required String programmeId,

    /// Display name of the parent programme.
    required String programmeName,

    /// Identifier of the broadcast edition.
    required String dateId,

    /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
    required String? broadcastDate,

    /// Display title of the video.
    required String title,

    /// Validated cover image URL, or `null` when unavailable.
    required String? coverUrl,

    /// Validated upstream media URL selected for this task.
    required String sourceUrl,

    /// Human-readable quality label (for example, `原画` or `标清`).
    required String qualityLabel,

    /// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
    required String sanitizedFilename,

    /// Current lifecycle state of this download task.
    required DownloadStatus status,

    /// Bytes transferred so far.
    @Default(0) int downloadedBytes,

    /// Expected total file size in bytes, or `-1` while unknown.
    @Default(-1) int totalBytes,

    /// Instantaneous transfer speed in bytes per second.
    @Default(0) int speedBytesPerSec,

    /// App-private staging or local readable file path, or `null` if unset.
    String? localFilePath,

    /// Exported public storage URI/path (`Movies/SCTV/...` or `Documents/SCTV/...`).
    String? sharedStoragePath,

    /// Localized failure detail when [status] is [DownloadStatus.failed].
    String? errorMessage,

    /// Unix epoch timestamp in milliseconds when the task was created.
    @Default(0) int createdAtEpochMs,

    /// Unix epoch timestamp in milliseconds when the task was last updated.
    @Default(0) int updatedAtEpochMs,
  }) = _DownloadTaskRecord;
}
