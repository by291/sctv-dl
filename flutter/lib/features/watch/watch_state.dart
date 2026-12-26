import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:sctv_mobile/core/model/model.dart';

part 'watch_state.freezed.dart';

/// Immutable UI state managed by [WatchController].
@freezed
abstract class WatchState with _$WatchState {
  const WatchState._();

  /// Creates an immutable [WatchState].
  const factory WatchState({
    /// True while initial archive metadata or offline queue is loading.
    @Default(true) bool isLoading,

    /// True while switching broadcast dates or editions over existing content.
    @Default(false) bool isLoadingEdition,

    /// True when launched via `offlineContentId` with zero network calls.
    @Default(false) bool isOfflineMode,

    /// Localized fatal load error message when no fallback playback is available.
    String? errorMessage,

    /// Parent programme identifier for the active online route.
    @Default('') String programmeId,

    /// Display name of the active programme.
    @Default('') String programmeName,

    /// Full broadcast archive index (null in offline mode or before hydration).
    BroadcastDateIndex? dateIndex,

    /// Currently selected calendar broadcast date (`YYYY-MM-DD`).
    String? selectedDate,

    /// Currently selected broadcast edition identifier.
    String? selectedEditionId,

    /// Optional notice displayed when `dateFallback` snapped to an earlier date.
    String? dateFallbackNotice,

    /// Optional notice displayed when online metadata failed but a local file plays.
    String? offlineFallbackNotice,

    /// Verified completed local download used when online archive loading fails.
    DownloadTaskRecord? activeOfflineFallback,

    /// Episode/clip items belonging to the currently selected online edition.
    @Default(<ProgrammeContent>[]) List<ProgrammeContent> contents,

    /// Completed offline tasks powering Offline Watch Mode (`已下载视频`).
    @Default(<DownloadTaskRecord>[]) List<DownloadTaskRecord> offlineQueue,

    /// Whether contextual multi-select batch download mode is currently active.
    @Default(false) bool isBatchSelecting,

    /// Playable `contentId`s currently selected for batch download.
    @Default(<String>{}) Set<String> selectedBatchContentIds,
  }) = _WatchState;

  /// Playable items eligible for batch download selection.
  List<ProgrammeContent> get playableContents =>
      contents.where(isWatchContentPlayable).toList(growable: false);

  /// Count of selected playable items in batch download mode.
  int get selectedBatchCount => selectedBatchContentIds.length;

  /// Whether every playable item in the current edition is selected.
  bool get allPlayableSelected {
    final playable = playableContents;
    return playable.isNotEmpty &&
        playable.every((item) => selectedBatchContentIds.contains(item.id));
  }
}

/// Returns `true` when [content] is flagged playable and carries at least one
/// trusted upstream stream URL.
bool isWatchContentPlayable(ProgrammeContent content) {
  if (!content.playable) {
    return false;
  }

  final original = content.videoUrl;
  if (original != null && isTrustedMediaUrl(original)) {
    return true;
  }

  final standard = content.standardVideoUrl;
  return standard != null && isTrustedMediaUrl(standard);
}

final RegExp _episodePubTimePattern = RegExp(
  r'^\d{4}-(\d{2}-\d{2})\s+(\d{2}:\d{2})',
);

/// Returns a concise timestamp label for episode rows (`YYYY-MM-DD HH:mm:ss`
/// -> `MM-DD HH:mm`, or the trimmed raw value for alternate formats).
String formatEpisodeTimestamp(String? pubTime) {
  final trimmed = pubTime?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return '';
  }

  final match = _episodePubTimePattern.firstMatch(trimmed);
  if (match != null) {
    return '${match.group(1)} ${match.group(2)}';
  }

  return trimmed;
}
