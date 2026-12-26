import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:sctv_mobile/core/model/model.dart';

part 'sctv_playback_state.freezed.dart';

/// Returns the localized Chinese label for a [DownloadQuality] stream tier.
String qualityLabelFor(DownloadQuality quality) => switch (quality) {
  DownloadQuality.original => '原画',
  DownloadQuality.standard => '标清',
};

/// Maps a persisted download quality label back to [DownloadQuality].
DownloadQuality downloadQualityFromLabel(String? label) =>
    label == '标清' ? DownloadQuality.standard : DownloadQuality.original;

/// Formats [duration] as `MM:SS` (or `H:MM:SS` when an hour or longer).
String formatPlaybackDuration(Duration duration) => formatDuration(duration);

/// High-level playback lifecycle status consumed by player overlays and Watch UI.
enum SctvPlaybackStatus {
  /// Queue is empty or player has not loaded a clip yet.
  idle,

  /// Resolving local file / stream metadata and preparing the engine.
  loading,

  /// Buffering network or decoder frames during playback.
  buffering,

  /// Source is prepared and ready to start.
  ready,

  /// Actively playing frames.
  playing,

  /// Paused cleanly by the user, `autoPlay: false`, or session exit.
  paused,

  /// Current clip finished playing naturally.
  completed,

  /// Fatal playback error described by [SctvPlaybackState.errorMessage].
  error,
}

/// Unified queue item representing either an online edition clip or an offline
/// completed download task.
@freezed
abstract class SctvPlaybackItem with _$SctvPlaybackItem {
  /// Creates an immutable [SctvPlaybackItem].
  const factory SctvPlaybackItem({
    /// Parent programme identifier (preserved as String for Snowflake IDs).
    required String programmeId,

    /// Display name of the parent programme.
    required String programmeName,

    /// Broadcast edition identifier.
    required String dateId,

    /// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unavailable.
    required String? broadcastDate,

    /// Clip or episode identifier.
    required String contentId,

    /// Display title of the clip or episode.
    required String title,

    /// Validated cover image URL, or `null` when unavailable.
    required String? coverUrl,

    /// Primary (original-quality) online MP4 stream URL, if available.
    required String? videoUrl,

    /// Secondary (standard-definition) online MP4 stream URL, if available.
    String? standardVideoUrl,

    /// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), if available.
    String? pubTime,

    /// Whether this item has a playable online or local source.
    required bool playable,

    /// Known local file path or URI when launched from an offline download queue.
    String? offlineLocalPath,

    /// Quality label recorded for the offline file (`原画` or `标清`).
    String? offlineQualityLabel,

    /// Whether this item belongs to a zero-network offline playback queue.
    @Default(false) bool isOfflineMode,
  }) = _SctvPlaybackItem;

  /// Constructs an online queue item from a [ProgrammeContent] record.
  factory SctvPlaybackItem.fromContent({
    required String programmeId,
    required String programmeName,
    required String dateId,
    required String? broadcastDate,
    required ProgrammeContent content,
  }) {
    return SctvPlaybackItem(
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: broadcastDate,
      contentId: content.id,
      title: content.title,
      coverUrl: content.coverUrl,
      videoUrl: content.videoUrl,
      standardVideoUrl: content.standardVideoUrl,
      pubTime: content.pubTime,
      playable: content.playable,
    );
  }

  /// Constructs an offline queue item from a completed [DownloadTaskRecord].
  factory SctvPlaybackItem.fromDownload(DownloadTaskRecord record) {
    final localPath = (record.localFilePath?.trim().isNotEmpty ?? false)
        ? record.localFilePath
        : record.sharedStoragePath;
    return SctvPlaybackItem(
      programmeId: record.programmeId,
      programmeName: record.programmeName,
      dateId: record.dateId,
      broadcastDate: record.broadcastDate,
      contentId: record.contentId,
      title: record.title,
      coverUrl: record.coverUrl,
      videoUrl: record.qualityLabel == '原画' ? record.sourceUrl : null,
      standardVideoUrl: record.qualityLabel == '标清' ? record.sourceUrl : null,
      pubTime: record.broadcastDate,
      playable: localPath != null && localPath.isNotEmpty,
      offlineLocalPath: localPath,
      offlineQualityLabel: record.qualityLabel,
      isOfflineMode: true,
    );
  }
}

/// Immutable state published by `sctvPlaybackControllerProvider`.
@freezed
abstract class SctvPlaybackState with _$SctvPlaybackState {
  const SctvPlaybackState._();

  /// Creates an immutable [SctvPlaybackState].
  const factory SctvPlaybackState({
    /// Ordered playback queue currently loaded in the player.
    @Default(<SctvPlaybackItem>[]) List<SctvPlaybackItem> queue,

    /// Index of the active item in [queue], or `-1` when empty.
    @Default(-1) int currentIndex,

    /// High-level playback lifecycle status.
    @Default(SctvPlaybackStatus.idle) SctvPlaybackStatus status,

    /// Active playback position.
    @Default(Duration.zero) Duration position,

    /// Total duration of the active clip.
    @Default(Duration.zero) Duration duration,

    /// Furthest buffered position of the active clip.
    @Default(Duration.zero) Duration bufferedPosition,

    /// Quality tier currently loaded or requested.
    @Default(DownloadQuality.original) DownloadQuality activeQuality,

    /// User-facing badge label (for example, `原画`, `标清 · 已离线`).
    @Default('原画') String qualityBadgeLabel,

    /// Whether the active stream is currently reading from a verified local file.
    @Default(false) bool isPlayingOfflineFile,

    /// Active playback speed multiplier (may reflect temporary 2.0x long-press).
    @Default(1.0) double speed,

    /// Independent preference controlling whether opening/switching clips plays automatically.
    @Default(true) bool autoPlay,

    /// Independent preference controlling whether natural completion advances and plays.
    @Default(true) bool autoPlayNext,

    /// Whether native Picture-in-Picture is supported in the current view/state.
    @Default(false) bool isPipSupported,

    /// Whether Picture-in-Picture is currently active.
    @Default(false) bool isPipActive,

    /// Optional dismissible resume hint (`已从 MM:SS 继续播放`).
    String? resumeHint,

    /// Seek position associated with [resumeHint].
    Duration? resumeHintPosition,

    /// Localized error message when [status] is [SctvPlaybackStatus.error].
    String? errorMessage,
  }) = _SctvPlaybackState;

  /// Currently selected queue item, or `null` when [queue] is empty.
  SctvPlaybackItem? get currentItem =>
      (currentIndex >= 0 && currentIndex < queue.length)
      ? queue[currentIndex]
      : null;

  /// Whether frames are actively playing.
  bool get isPlaying => status == SctvPlaybackStatus.playing;

  /// Whether a fatal error overlay should be shown.
  bool get hasError => status == SctvPlaybackStatus.error;

  /// Whether a later playable item exists in [queue].
  bool get hasNext {
    for (var i = currentIndex + 1; i < queue.length; i++) {
      if (queue[i].playable) {
        return true;
      }
    }
    return false;
  }

  /// Whether an earlier playable item exists in [queue].
  bool get hasPrevious {
    for (var i = currentIndex - 1; i >= 0; i--) {
      if (queue[i].playable) {
        return true;
      }
    }
    return false;
  }
}
