import 'package:sctv_mobile/core/model/model.dart';

/// Sentinel distinguishing omitted `copyWith` arguments from explicit `null`.
const Object _unset = Object();

/// Supported playback speed multipliers exposed in player controls and Settings.
const List<double> sctvPlaybackSpeeds = <double>[
  0.75,
  1.0,
  1.25,
  1.5,
  2.0,
];

/// Returns the localized Chinese label for a [DownloadQuality] stream tier.
String qualityLabelFor(DownloadQuality quality) => switch (quality) {
      DownloadQuality.original => '原画',
      DownloadQuality.standard => '标清',
    };

/// Maps a persisted download quality label back to [DownloadQuality].
DownloadQuality downloadQualityFromLabel(String? label) =>
    label == '标清' ? DownloadQuality.standard : DownloadQuality.original;

/// Formats [duration] as `MM:SS` (or `H:MM:SS` when an hour or longer).
String formatPlaybackDuration(Duration duration) {
  final safeSeconds = duration.isNegative ? 0 : duration.inSeconds;
  final hours = safeSeconds ~/ 3600;
  final minutes = (safeSeconds % 3600) ~/ 60;
  final seconds = safeSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}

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
final class SctvPlaybackItem {
  /// Parent programme identifier (preserved as String for Snowflake IDs).
  final String programmeId;

  /// Display name of the parent programme.
  final String programmeName;

  /// Broadcast edition identifier.
  final String dateId;

  /// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unavailable.
  final String? broadcastDate;

  /// Clip or episode identifier.
  final String contentId;

  /// Display title of the clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Primary (original-quality) online MP4 stream URL, if available.
  final String? videoUrl;

  /// Secondary (standard-definition) online MP4 stream URL, if available.
  final String? standardVideoUrl;

  /// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), if available.
  final String? pubTime;

  /// Whether this item has a playable online or local source.
  final bool playable;

  /// Known local file path or URI when launched from an offline download queue.
  final String? offlineLocalPath;

  /// Quality label recorded for the offline file (`原画` or `标清`).
  final String? offlineQualityLabel;

  /// Whether this item belongs to a zero-network offline playback queue.
  final bool isOfflineMode;

  /// Creates an immutable [SctvPlaybackItem].
  const SctvPlaybackItem({
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.contentId,
    required this.title,
    required this.coverUrl,
    required this.videoUrl,
    this.standardVideoUrl,
    this.pubTime,
    required this.playable,
    this.offlineLocalPath,
    this.offlineQualityLabel,
    this.isOfflineMode = false,
  });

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

  /// Returns `true` if switching to the opposite online quality stream is possible.
  bool get hasBothOnlineQualities =>
      (videoUrl?.isNotEmpty ?? false) && (standardVideoUrl?.isNotEmpty ?? false);
}

/// Immutable state published by `sctvPlaybackControllerProvider`.
final class SctvPlaybackState {
  /// Ordered playback queue currently loaded in the player.
  final List<SctvPlaybackItem> queue;

  /// Index of the active item in [queue], or `-1` when empty.
  final int currentIndex;

  /// High-level playback lifecycle status.
  final SctvPlaybackStatus status;

  /// Active playback position.
  final Duration position;

  /// Total duration of the active clip.
  final Duration duration;

  /// Furthest buffered position of the active clip.
  final Duration bufferedPosition;

  /// Quality tier currently loaded or requested.
  final DownloadQuality activeQuality;

  /// User-facing badge label (for example, `原画`, `标清 · 已离线`).
  final String qualityBadgeLabel;

  /// Whether the active stream is currently reading from a verified local file.
  final bool isPlayingOfflineFile;

  /// Active playback speed multiplier (may reflect temporary 2.0x long-press).
  final double speed;

  /// Independent preference controlling whether opening/switching clips plays automatically.
  final bool autoPlay;

  /// Independent preference controlling whether natural completion advances and plays.
  final bool autoPlayNext;

  /// Whether native Picture-in-Picture is supported in the current view/state.
  final bool isPipSupported;

  /// Whether Picture-in-Picture is currently active.
  final bool isPipActive;

  /// Optional dismissible resume hint (`已从 MM:SS 继续播放`).
  final String? resumeHint;

  /// Seek position associated with [resumeHint].
  final Duration? resumeHintPosition;

  /// Localized error message when [status] is [SctvPlaybackStatus.error].
  final String? errorMessage;

  /// Creates an immutable [SctvPlaybackState].
  const SctvPlaybackState({
    this.queue = const <SctvPlaybackItem>[],
    this.currentIndex = -1,
    this.status = SctvPlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.activeQuality = DownloadQuality.original,
    this.qualityBadgeLabel = '原画',
    this.isPlayingOfflineFile = false,
    this.speed = 1.0,
    this.autoPlay = true,
    this.autoPlayNext = true,
    this.isPipSupported = false,
    this.isPipActive = false,
    this.resumeHint,
    this.resumeHintPosition,
    this.errorMessage,
  });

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

  /// Returns a copy with the provided fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear their value.
  SctvPlaybackState copyWith({
    List<SctvPlaybackItem>? queue,
    int? currentIndex,
    SctvPlaybackStatus? status,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    DownloadQuality? activeQuality,
    String? qualityBadgeLabel,
    bool? isPlayingOfflineFile,
    double? speed,
    bool? autoPlay,
    bool? autoPlayNext,
    bool? isPipSupported,
    bool? isPipActive,
    Object? resumeHint = _unset,
    Object? resumeHintPosition = _unset,
    Object? errorMessage = _unset,
  }) {
    return SctvPlaybackState(
      queue: queue == null ? this.queue : List<SctvPlaybackItem>.unmodifiable(queue),
      currentIndex: currentIndex ?? this.currentIndex,
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      activeQuality: activeQuality ?? this.activeQuality,
      qualityBadgeLabel: qualityBadgeLabel ?? this.qualityBadgeLabel,
      isPlayingOfflineFile: isPlayingOfflineFile ?? this.isPlayingOfflineFile,
      speed: speed ?? this.speed,
      autoPlay: autoPlay ?? this.autoPlay,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      isPipSupported: isPipSupported ?? this.isPipSupported,
      isPipActive: isPipActive ?? this.isPipActive,
      resumeHint: identical(resumeHint, _unset)
          ? this.resumeHint
          : resumeHint as String?,
      resumeHintPosition: identical(resumeHintPosition, _unset)
          ? this.resumeHintPosition
          : resumeHintPosition as Duration?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}
