/// Sentinel distinguishing an omitted `copyWith` argument from an explicit `null`.
const Object _unset = Object();

/// Preferred MP4 stream quality variant for offline downloads.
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

/// Persisted playback history record backing the Home "继续观看" shelf and resume flow.
final class WatchHistoryEntry {
  /// Identifier of the programme containing this video.
  final String programmeId;

  /// Display name of the programme at the time of playback.
  final String programmeName;

  /// Identifier of the broadcast edition containing this video.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Identifier of the watched clip or episode.
  final String contentId;

  /// Display title of the watched clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Last saved playback position in milliseconds.
  final int positionMs;

  /// Total video duration in milliseconds (`0` when unknown).
  final int durationMs;

  /// Unix epoch timestamp in milliseconds when playback progress was last updated.
  final int updatedAtEpochMs;

  /// Creates an immutable [WatchHistoryEntry].
  const WatchHistoryEntry({
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.contentId,
    required this.title,
    required this.coverUrl,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAtEpochMs,
  });

  /// Returns a copy with the specified fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear their current value.
  WatchHistoryEntry copyWith({
    String? programmeId,
    String? programmeName,
    String? dateId,
    Object? broadcastDate = _unset,
    String? contentId,
    String? title,
    Object? coverUrl = _unset,
    int? positionMs,
    int? durationMs,
    int? updatedAtEpochMs,
  }) {
    return WatchHistoryEntry(
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: identical(broadcastDate, _unset)
          ? this.broadcastDate
          : broadcastDate as String?,
      contentId: contentId ?? this.contentId,
      title: title ?? this.title,
      coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as String?,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WatchHistoryEntry &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.dateId == dateId &&
          other.broadcastDate == broadcastDate &&
          other.contentId == contentId &&
          other.title == title &&
          other.coverUrl == coverUrl &&
          other.positionMs == positionMs &&
          other.durationMs == durationMs &&
          other.updatedAtEpochMs == updatedAtEpochMs;

  @override
  int get hashCode => Object.hash(
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        contentId,
        title,
        coverUrl,
        positionMs,
        durationMs,
        updatedAtEpochMs,
      );

  @override
  String toString() =>
      'WatchHistoryEntry(contentId: $contentId, title: $title, positionMs: $positionMs/$durationMs)';
}

/// Persisted local bookmark for a single video clip or episode.
///
/// Intentionally omits ephemeral stream URLs so opening a bookmark always resolves
/// fresh playback URLs from `(programmeId, dateId, contentId)` or offline storage.
final class SavedVideoEntry {
  /// Identifier of the programme containing this video.
  final String programmeId;

  /// Display name of the programme when bookmarked.
  final String programmeName;

  /// Identifier of the broadcast edition containing this video.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Identifier of the bookmarked clip or episode.
  final String contentId;

  /// Display title of the bookmarked clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Unix epoch timestamp in milliseconds when the bookmark was created.
  final int savedAtEpochMs;

  /// Creates an immutable [SavedVideoEntry].
  const SavedVideoEntry({
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.contentId,
    required this.title,
    required this.coverUrl,
    required this.savedAtEpochMs,
  });

  /// Returns a copy with the specified fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear their current value.
  SavedVideoEntry copyWith({
    String? programmeId,
    String? programmeName,
    String? dateId,
    Object? broadcastDate = _unset,
    String? contentId,
    String? title,
    Object? coverUrl = _unset,
    int? savedAtEpochMs,
  }) {
    return SavedVideoEntry(
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: identical(broadcastDate, _unset)
          ? this.broadcastDate
          : broadcastDate as String?,
      contentId: contentId ?? this.contentId,
      title: title ?? this.title,
      coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as String?,
      savedAtEpochMs: savedAtEpochMs ?? this.savedAtEpochMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedVideoEntry &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.dateId == dateId &&
          other.broadcastDate == broadcastDate &&
          other.contentId == contentId &&
          other.title == title &&
          other.coverUrl == coverUrl &&
          other.savedAtEpochMs == savedAtEpochMs;

  @override
  int get hashCode => Object.hash(
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        contentId,
        title,
        coverUrl,
        savedAtEpochMs,
      );

  @override
  String toString() => 'SavedVideoEntry(contentId: $contentId, title: $title)';
}

/// Persisted state record for a resumable offline MP4 download task.
///
/// [totalBytes] uses `-1` when the upstream server has not reported a known
/// `Content-Length`.
final class DownloadTaskRecord {
  /// Identifier of the video content being downloaded (primary key).
  final String contentId;

  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme.
  final String programmeName;

  /// Identifier of the broadcast edition.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Display title of the video.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Validated upstream media URL selected for this task.
  final String sourceUrl;

  /// Human-readable quality label (for example, `原画` or `标清`).
  final String qualityLabel;

  /// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
  final String sanitizedFilename;

  /// Current lifecycle state of this download task.
  final DownloadStatus status;

  /// Bytes transferred so far.
  final int downloadedBytes;

  /// Expected total file size in bytes, or `-1` while unknown.
  final int totalBytes;

  /// Instantaneous transfer speed in bytes per second.
  final int speedBytesPerSec;

  /// App-private staging or local readable file path, or `null` if unset.
  final String? localFilePath;

  /// Exported public storage URI/path (`Movies/SCTV/...` or `Documents/SCTV/...`).
  final String? sharedStoragePath;

  /// Localized failure detail when [status] is [DownloadStatus.failed].
  final String? errorMessage;

  /// Unix epoch timestamp in milliseconds when the task was created.
  final int createdAtEpochMs;

  /// Unix epoch timestamp in milliseconds when the task was last updated.
  final int updatedAtEpochMs;

  /// Creates an immutable [DownloadTaskRecord].
  const DownloadTaskRecord({
    required this.contentId,
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.title,
    required this.coverUrl,
    required this.sourceUrl,
    required this.qualityLabel,
    required this.sanitizedFilename,
    required this.status,
    this.downloadedBytes = 0,
    this.totalBytes = -1,
    this.speedBytesPerSec = 0,
    this.localFilePath,
    this.sharedStoragePath,
    this.errorMessage,
    this.createdAtEpochMs = 0,
    this.updatedAtEpochMs = 0,
  });

  /// Returns a copy with the specified fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear their current value.
  DownloadTaskRecord copyWith({
    String? contentId,
    String? programmeId,
    String? programmeName,
    String? dateId,
    Object? broadcastDate = _unset,
    String? title,
    Object? coverUrl = _unset,
    String? sourceUrl,
    String? qualityLabel,
    String? sanitizedFilename,
    DownloadStatus? status,
    int? downloadedBytes,
    int? totalBytes,
    int? speedBytesPerSec,
    Object? localFilePath = _unset,
    Object? sharedStoragePath = _unset,
    Object? errorMessage = _unset,
    int? createdAtEpochMs,
    int? updatedAtEpochMs,
  }) {
    return DownloadTaskRecord(
      contentId: contentId ?? this.contentId,
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: identical(broadcastDate, _unset)
          ? this.broadcastDate
          : broadcastDate as String?,
      title: title ?? this.title,
      coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as String?,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      sanitizedFilename: sanitizedFilename ?? this.sanitizedFilename,
      status: status ?? this.status,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      localFilePath: identical(localFilePath, _unset)
          ? this.localFilePath
          : localFilePath as String?,
      sharedStoragePath: identical(sharedStoragePath, _unset)
          ? this.sharedStoragePath
          : sharedStoragePath as String?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadTaskRecord &&
          other.contentId == contentId &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.dateId == dateId &&
          other.broadcastDate == broadcastDate &&
          other.title == title &&
          other.coverUrl == coverUrl &&
          other.sourceUrl == sourceUrl &&
          other.qualityLabel == qualityLabel &&
          other.sanitizedFilename == sanitizedFilename &&
          other.status == status &&
          other.downloadedBytes == downloadedBytes &&
          other.totalBytes == totalBytes &&
          other.speedBytesPerSec == speedBytesPerSec &&
          other.localFilePath == localFilePath &&
          other.sharedStoragePath == sharedStoragePath &&
          other.errorMessage == errorMessage &&
          other.createdAtEpochMs == createdAtEpochMs &&
          other.updatedAtEpochMs == updatedAtEpochMs;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        contentId,
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        title,
        coverUrl,
        sourceUrl,
        qualityLabel,
        sanitizedFilename,
        status,
        downloadedBytes,
        totalBytes,
        speedBytesPerSec,
        localFilePath,
        sharedStoragePath,
        errorMessage,
        createdAtEpochMs,
        updatedAtEpochMs,
      ]);

  @override
  String toString() =>
      'DownloadTaskRecord(contentId: $contentId, status: $status, filename: $sanitizedFilename)';
}
