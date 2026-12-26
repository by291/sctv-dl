import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

/// Threshold above which [BroadcastDateIndex.fromDates] is offloaded to a
/// background isolate so 10-year archives (3,400+ rows) never jank frame layout.
const int sctvDateIndexIsolateThreshold = 250;

/// Function signature building a [BroadcastDateIndex] asynchronously.
typedef BroadcastDateIndexBuilder =
    Future<BroadcastDateIndex> Function(List<BroadcastDate> dates);

/// Default [BroadcastDateIndexBuilder] offloading large archives via [Isolate.run].
Future<BroadcastDateIndex> buildBroadcastDateIndex(
  List<BroadcastDate> dates,
) async {
  if (dates.length < sctvDateIndexIsolateThreshold) {
    return BroadcastDateIndex.fromDates(dates);
  }
  return Isolate.run(() => BroadcastDateIndex.fromDates(dates));
}

/// Provider supplying the [BroadcastDateIndexBuilder] used by [WatchSessionLoader].
///
/// Overridden in tests when deterministic isolate-offload assertions are needed.
final broadcastDateIndexBuilderProvider = Provider<BroadcastDateIndexBuilder>((
  ref,
) {
  return buildBroadcastDateIndex;
});

/// Result of resolving the offline watch queue from persisted downloads.
@immutable
final class OfflineWatchLoadResult {
  /// Creates an [OfflineWatchLoadResult].
  const OfflineWatchLoadResult({
    required this.queue,
    required this.targetIndex,
  });

  /// Completed download records forming the offline queue.
  final List<DownloadTaskRecord> queue;

  /// Index of the requested `offlineContentId`, or `-1` when not found.
  final int targetIndex;
}

/// Resolved initial broadcast date and edition selection for an online route.
@immutable
final class ResolvedBroadcastSelection {
  /// Creates a [ResolvedBroadcastSelection].
  const ResolvedBroadcastSelection({
    required this.date,
    required this.editionId,
    this.fallbackNotice,
  });

  /// Selected calendar broadcast date (`YYYY-MM-DD`).
  final String date;

  /// Selected broadcast edition identifier.
  final String editionId;

  /// Optional notice displayed when `dateFallback` snapped to another date.
  final String? fallbackNotice;
}

/// Result of loading a programme's display name and indexed broadcast archive.
@immutable
final class OnlineArchiveLoadResult {
  /// Creates an [OnlineArchiveLoadResult].
  const OnlineArchiveLoadResult({
    required this.programmeName,
    required this.rawDates,
    required this.dateIndex,
  });

  /// Resolved display name (falls back to `programmeId` if catalogue lookup fails).
  final String programmeName;

  /// Raw upstream broadcast date rows.
  final List<BroadcastDate> rawDates;

  /// Precomputed Gregorian archive lookup index.
  final BroadcastDateIndex dateIndex;
}

/// Stateless helper coordinating Watch archive hydration, offline queue
/// snapshotting, closest-date fallback, and verified local fallback lookups.
final class WatchSessionLoader {
  /// Creates a [WatchSessionLoader].
  const WatchSessionLoader({
    required this.programmeRepository,
    required this.downloadRepository,
    this.buildDateIndex = buildBroadcastDateIndex,
  });

  /// Upstream/cached programme catalogue and archive repository.
  final ProgrammeRepository programmeRepository;

  /// Local download queue and file verification repository.
  final DownloadRepository downloadRepository;

  /// Builder converting raw [BroadcastDate] rows into a [BroadcastDateIndex].
  final BroadcastDateIndexBuilder buildDateIndex;

  /// Loads the completed offline download queue without making any network calls.
  ///
  /// Reads only the first emitted snapshot and cancels the subscription without
  /// blocking on async stream cancellation futures (important for Drift/FakeAsync).
  Future<OfflineWatchLoadResult> loadOfflineQueue({
    required String targetContentId,
  }) async {
    final allTasks = await _readFirstSnapshot<List<DownloadTaskRecord>>(
      downloadRepository.watchAll(),
      fallback: const <DownloadTaskRecord>[],
    );

    final completed = allTasks
        .where((task) => task.status == DownloadStatus.completed)
        .toList();

    if (!completed.any((task) => task.contentId == targetContentId)) {
      final direct = await downloadRepository.getCompletedByContentId(
        targetContentId,
      );
      if (direct != null) {
        completed.insert(0, direct);
      }
    }

    final targetIndex = completed.indexWhere(
      (task) => task.contentId == targetContentId,
    );

    return OfflineWatchLoadResult(
      queue: List<DownloadTaskRecord>.unmodifiable(completed),
      targetIndex: targetIndex,
    );
  }

  /// Resolves the best-effort display name for [programmeId].
  Future<String> resolveProgrammeName(
    String programmeId, {
    required bool forceRefresh,
  }) async {
    try {
      final programmes = await programmeRepository.getProgrammes(
        forceRefresh: forceRefresh,
      );
      for (final programme in programmes) {
        if (programme.id == programmeId) {
          return programme.name;
        }
      }
    } catch (_) {
      // Best-effort lookup so a direct route still opens if catalogue fetch fails.
    }

    return programmeId;
  }

  /// Loads and indexes the full broadcast archive for [programmeId].
  Future<OnlineArchiveLoadResult> loadOnlineArchive({
    required String programmeId,
    required bool forceRefresh,
  }) async {
    final programmeName = await resolveProgrammeName(
      programmeId,
      forceRefresh: forceRefresh,
    );
    final rawDates = await programmeRepository.getDates(
      programmeId,
      forceRefresh: forceRefresh,
    );
    final dateIndex = await buildDateIndex(rawDates);

    return OnlineArchiveLoadResult(
      programmeName: programmeName,
      rawDates: rawDates,
      dateIndex: dateIndex,
    );
  }

  /// Looks up a verified local completed download for [videoId] to keep playback
  /// working when online archive or episode metadata fails.
  Future<DownloadTaskRecord?> findVerifiedLocalFallback(String? videoId) async {
    final trimmedId = videoId?.trim();
    if (trimmedId == null || trimmedId.isEmpty) {
      return null;
    }

    try {
      final completed = await downloadRepository.getCompletedByContentId(
        trimmedId,
      );
      if (completed == null) {
        return null;
      }

      final exists = await downloadRepository.verifyLocalFileExists(completed);
      return exists ? completed : null;
    } catch (_) {
      return null;
    }
  }

  /// Resolves the initial broadcast date and edition from [args] against [dateIndex].
  ResolvedBroadcastSelection resolveInitialDate({
    required WatchRouteArgs args,
    required List<BroadcastDate> rawDates,
    required BroadcastDateIndex dateIndex,
  }) {
    final requestedDateId = args.dateId?.trim();
    if (requestedDateId != null && requestedDateId.isNotEmpty) {
      for (final entry in rawDates) {
        if (entry.id == requestedDateId &&
            dateIndex.availableDates.contains(entry.date)) {
          return ResolvedBroadcastSelection(
            date: entry.date,
            editionId: entry.id,
          );
        }
      }
    }

    final fallback = args.dateFallback?.trim();
    if (fallback != null && fallback.isNotEmpty) {
      final closest = dateIndex.findClosestBroadcastDate(fallback);
      if (closest != null) {
        final edition = dateIndex.editionsForDate(closest).first;
        final notice = closest != fallback
            ? '$fallback 暂无播出，已切换至最近播出日 $closest'
            : null;
        return ResolvedBroadcastSelection(
          date: closest,
          editionId: edition.id,
          fallbackNotice: notice,
        );
      }

      final latestDate = dateIndex.orderedUniqueDates.first;
      return ResolvedBroadcastSelection(
        date: latestDate,
        editionId: dateIndex.editionsForDate(latestDate).first.id,
        fallbackNotice: '$fallback 暂无播出，已切换至最新播出日 $latestDate',
      );
    }

    final latestDate = dateIndex.orderedUniqueDates.first;
    return ResolvedBroadcastSelection(
      date: latestDate,
      editionId: dateIndex.editionsForDate(latestDate).first.id,
    );
  }

  /// Resolves the initial episode index inside [contents], preferring
  /// [preferredVideoId] or falling back to the first playable episode.
  int resolveInitialVideoIndex(
    List<ProgrammeContent> contents,
    String? preferredVideoId,
  ) {
    if (contents.isEmpty) {
      return 0;
    }

    final targetId = preferredVideoId?.trim();
    if (targetId != null && targetId.isNotEmpty) {
      final match = contents.indexWhere((item) => item.id == targetId);
      if (match >= 0) {
        return match;
      }
    }

    final firstPlayable = contents.indexWhere((item) => item.playable);
    return firstPlayable >= 0 ? firstPlayable : 0;
  }

  Future<T> _readFirstSnapshot<T>(Stream<T> stream, {required T fallback}) {
    final completer = Completer<T>();
    late final StreamSubscription<T> subscription;
    var canceled = false;

    void cancelOnce() {
      if (canceled) {
        return;
      }
      canceled = true;
      unawaited(subscription.cancel());
    }

    subscription = stream.listen(
      (value) {
        if (!completer.isCompleted) {
          completer.complete(value);
        }
        cancelOnce();
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
        cancelOnce();
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.complete(fallback);
        }
        cancelOnce();
      },
    );
    return completer.future;
  }
}
