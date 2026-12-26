import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';

/// Function signature wrapping native share-sheet invocation for testability.
typedef SctvShareHandler = Future<ShareResult> Function(ShareParams params);

/// Provider supplying the share-sheet handler used by the Watch feature.
///
/// Overridden in widget tests to assert exact text/file share payloads without
/// invoking platform channels.
final sctvShareHandlerProvider = Provider<SctvShareHandler>((ref) {
  return SharePlus.instance.share;
});

/// Reactive bookmark membership stream for a single video clip.
final watchIsSavedProvider =
    StreamProvider.autoDispose.family<bool, String>((ref, contentId) {
  if (contentId.trim().isEmpty) {
    return Stream<bool>.value(false);
  }
  return ref.watch(savedVideoRepositoryProvider).watchIsSaved(contentId);
});

/// Reactive stream of all persisted download task records.
final watchDownloadTasksProvider =
    StreamProvider.autoDispose<List<DownloadTaskRecord>>((ref) {
  return ref.watch(downloadRepositoryProvider).watchAll();
});

/// Single-pass `contentId -> DownloadTaskRecord` lookup shared across Watch
/// action bar and episode rows so each consumer selects only its own item.
final watchDownloadTasksMapProvider =
    Provider.autoDispose<Map<String, DownloadTaskRecord>>((ref) {
  final tasks =
      ref.watch(watchDownloadTasksProvider).value ?? const <DownloadTaskRecord>[];
  if (tasks.isEmpty) {
    return const <String, DownloadTaskRecord>{};
  }
  return Map<String, DownloadTaskRecord>.unmodifiable(
    <String, DownloadTaskRecord>{
      for (final task in tasks) task.contentId: task,
    },
  );
});

/// Scoped download record selector for a single `contentId`, preventing
/// in-flight download progress broadcasts from rebuilding `WatchScreen` or
/// unrelated episode rows.
final watchDownloadTaskForContentProvider =
    Provider.autoDispose.family<DownloadTaskRecord?, String>((ref, contentId) {
  if (contentId.isEmpty) {
    return null;
  }
  return ref.watch(
    watchDownloadTasksMapProvider.select((tasksById) => tasksById[contentId]),
  );
});

/// Reactive map of `contentId -> WatchHistoryEntry` used to decorate episode rows.
final watchHistoryMapProvider =
    StreamProvider.autoDispose<Map<String, WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll().map((entries) {
    return Map<String, WatchHistoryEntry>.unmodifiable(<String, WatchHistoryEntry>{
      for (final entry in entries) entry.contentId: entry,
    });
  });
});

/// Scoped watch-history selector for a single `contentId` so 5-second progress
/// writes rebuild only the single matching episode row.
final watchHistoryForContentProvider =
    Provider.autoDispose.family<WatchHistoryEntry?, String>((ref, contentId) {
  if (contentId.isEmpty) {
    return null;
  }
  return ref.watch(
    watchHistoryMapProvider.select((asyncMap) => asyncMap.value?[contentId]),
  );
});

/// Immutable route arguments keying a [WatchController] instance.
@immutable
final class WatchRouteParams {
  /// Parent programme ID (preserved as String for Snowflake IDs).
  final String programmeId;

  /// Optional specific broadcast edition ID.
  final String? dateId;

  /// Optional calendar date (`YYYY-MM-DD`) for closest-broadcast-date fallback.
  final String? dateFallback;

  /// Optional specific video/clip ID to highlight and start playing.
  final String? videoId;

  /// Optional content ID activating zero-network Offline Watch Mode.
  final String? offlineContentId;

  /// Creates immutable [WatchRouteParams].
  const WatchRouteParams({
    required this.programmeId,
    this.dateId,
    this.dateFallback,
    this.videoId,
    this.offlineContentId,
  });

  /// Whether this Watch instance opens in zero-network offline playback mode.
  bool get isOfflineMode => (offlineContentId?.trim().isNotEmpty ?? false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WatchRouteParams &&
          other.programmeId == programmeId &&
          other.dateId == dateId &&
          other.dateFallback == dateFallback &&
          other.videoId == videoId &&
          other.offlineContentId == offlineContentId;

  @override
  int get hashCode => Object.hash(
        programmeId,
        dateId,
        dateFallback,
        videoId,
        offlineContentId,
      );
}

/// Sentinel distinguishing omitted `copyWith` arguments from explicit `null`.
const Object _unset = Object();

/// Immutable UI state managed by [WatchController].
@immutable
final class WatchState {
  /// True while initial archive metadata or offline queue is loading.
  final bool isLoading;

  /// True while switching broadcast dates or editions over existing content.
  final bool isLoadingEdition;

  /// True when launched via `offlineContentId` with zero network calls.
  final bool isOfflineMode;

  /// Localized fatal load error message when no fallback playback is available.
  final String? errorMessage;

  /// Parent programme identifier for the active online route.
  final String programmeId;

  /// Display name of the active programme.
  final String programmeName;

  /// Full broadcast archive index (empty in offline mode or before hydration).
  final BroadcastDateIndex? dateIndex;

  /// Currently selected calendar broadcast date (`YYYY-MM-DD`).
  final String? selectedDate;

  /// Currently selected broadcast edition identifier.
  final String? selectedEditionId;

  /// Optional notice displayed when `dateFallback` snapped to an earlier date.
  final String? dateFallbackNotice;

  /// Optional notice displayed when online metadata failed but a local file plays.
  final String? offlineFallbackNotice;

  /// Verified completed local download used when online archive loading fails.
  final DownloadTaskRecord? activeOfflineFallback;

  /// Episode/clip items belonging to the currently selected online edition.
  final List<ProgrammeContent> contents;

  /// Completed offline tasks powering Offline Watch Mode (`已下载视频`).
  final List<DownloadTaskRecord> offlineQueue;

  /// Whether contextual multi-select batch download mode is currently active.
  final bool isBatchSelecting;

  /// Playable `contentId`s currently selected for batch download.
  final Set<String> selectedBatchContentIds;

  /// Creates an immutable [WatchState].
  const WatchState({
    this.isLoading = true,
    this.isLoadingEdition = false,
    this.isOfflineMode = false,
    this.errorMessage,
    this.programmeId = '',
    this.programmeName = '',
    this.dateIndex,
    this.selectedDate,
    this.selectedEditionId,
    this.dateFallbackNotice,
    this.offlineFallbackNotice,
    this.activeOfflineFallback,
    this.contents = const <ProgrammeContent>[],
    this.offlineQueue = const <DownloadTaskRecord>[],
    this.isBatchSelecting = false,
    this.selectedBatchContentIds = const <String>{},
  });

  /// All broadcast editions sharing [selectedDate] in upstream order.
  List<BroadcastDate> get editionsForSelectedDate {
    final index = dateIndex;
    final date = selectedDate;
    if (index == null || date == null) {
      return const <BroadcastDate>[];
    }
    return index.editionsForDate(date);
  }

  /// Playable items eligible for batch download selection.
  List<ProgrammeContent> get playableContents =>
      contents.where(_isContentPlayable).toList(growable: false);

  /// Count of selected playable items in batch download mode.
  int get selectedBatchCount => selectedBatchContentIds.length;

  /// Whether every playable item in the current edition is selected.
  bool get allPlayableSelected {
    final playable = playableContents;
    return playable.isNotEmpty &&
        playable.every((item) => selectedBatchContentIds.contains(item.id));
  }

  /// Returns a copy with specified fields replaced.
  WatchState copyWith({
    bool? isLoading,
    bool? isLoadingEdition,
    bool? isOfflineMode,
    Object? errorMessage = _unset,
    String? programmeId,
    String? programmeName,
    Object? dateIndex = _unset,
    Object? selectedDate = _unset,
    Object? selectedEditionId = _unset,
    Object? dateFallbackNotice = _unset,
    Object? offlineFallbackNotice = _unset,
    Object? activeOfflineFallback = _unset,
    List<ProgrammeContent>? contents,
    List<DownloadTaskRecord>? offlineQueue,
    bool? isBatchSelecting,
    Set<String>? selectedBatchContentIds,
  }) {
    return WatchState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingEdition: isLoadingEdition ?? this.isLoadingEdition,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateIndex: identical(dateIndex, _unset)
          ? this.dateIndex
          : dateIndex as BroadcastDateIndex?,
      selectedDate: identical(selectedDate, _unset)
          ? this.selectedDate
          : selectedDate as String?,
      selectedEditionId: identical(selectedEditionId, _unset)
          ? this.selectedEditionId
          : selectedEditionId as String?,
      dateFallbackNotice: identical(dateFallbackNotice, _unset)
          ? this.dateFallbackNotice
          : dateFallbackNotice as String?,
      offlineFallbackNotice: identical(offlineFallbackNotice, _unset)
          ? this.offlineFallbackNotice
          : offlineFallbackNotice as String?,
      activeOfflineFallback: identical(activeOfflineFallback, _unset)
          ? this.activeOfflineFallback
          : activeOfflineFallback as DownloadTaskRecord?,
      contents: contents == null
          ? this.contents
          : List<ProgrammeContent>.unmodifiable(contents),
      offlineQueue: offlineQueue == null
          ? this.offlineQueue
          : List<DownloadTaskRecord>.unmodifiable(offlineQueue),
      isBatchSelecting: isBatchSelecting ?? this.isBatchSelecting,
      selectedBatchContentIds: selectedBatchContentIds == null
          ? this.selectedBatchContentIds
          : Set<String>.unmodifiable(selectedBatchContentIds),
    );
  }
}

/// Coordinates Watch archive resolution, multi-edition switching, offline-first
/// fallback, batch downloads, bookmarks, and sharing.
class WatchController extends Notifier<WatchState> {
  /// Creates a [WatchController] for [params].
  WatchController(this.params);

  /// Route arguments identifying this Watch destination.
  final WatchRouteParams params;

  int _loadGeneration = 0;

  @override
  WatchState build() {
    // Schedule async hydration right after the synchronous initial state is committed.
    Future<void>.microtask(load);
    return WatchState(
      isLoading: true,
      isOfflineMode: params.isOfflineMode,
      programmeId: params.programmeId,
    );
  }

  /// Loads either the zero-network offline queue or online archive metadata.
  Future<void> load({bool forceRefresh = false}) async {
    if (params.isOfflineMode) {
      await _loadOffline();
    } else {
      await _loadOnline(forceRefresh: forceRefresh);
    }
  }

  Future<void> _loadOffline() async {
    final generation = ++_loadGeneration;
    final targetId = params.offlineContentId!.trim();
    ref.read(sctvPlaybackControllerProvider.notifier).prepareForLoading();
    state = state.copyWith(
      isLoading: true,
      isOfflineMode: true,
      errorMessage: null,
      offlineFallbackNotice: null,
      dateFallbackNotice: null,
    );

    try {
      final downloadRepo = ref.read(downloadRepositoryProvider);
      final allTasks = await _readFirstTaskSnapshot(downloadRepo);
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }

      final completed = allTasks
          .where((task) => task.status == DownloadStatus.completed)
          .toList();

      if (!completed.any((task) => task.contentId == targetId)) {
        final direct = await downloadRepo.getCompletedByContentId(targetId);
        if (!ref.mounted || generation != _loadGeneration) {
          return;
        }
        if (direct != null) {
          completed.insert(0, direct);
        }
      }

      final targetIndex =
          completed.indexWhere((task) => task.contentId == targetId);
      if (targetIndex < 0) {
        final playbackController =
            ref.read(sctvPlaybackControllerProvider.notifier);
        await playbackController.pause();
        await playbackController.loadQueue(
          items: const <SctvPlaybackItem>[],
          isOfflineQueue: true,
        );
        if (!ref.mounted || generation != _loadGeneration) {
          return;
        }
        state = state.copyWith(
          isLoading: false,
          offlineQueue: const <DownloadTaskRecord>[],
          errorMessage: '未找到该离线视频，可能已被删除',
        );
        return;
      }

      final activeTask = completed[targetIndex];
      final queueItems = completed
          .map(SctvPlaybackItem.fromDownload)
          .toList(growable: false);

      state = state.copyWith(
        isLoading: false,
        programmeId: activeTask.programmeId,
        programmeName: activeTask.programmeName,
        offlineQueue: completed,
        errorMessage: null,
      );

      await ref.read(sctvPlaybackControllerProvider.notifier).loadQueue(
            items: queueItems,
            initialIndex: targetIndex,
            isOfflineQueue: true,
          );
    } catch (_) {
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        errorMessage: '读取离线视频列表失败，请稍后重试',
      );
    }
  }

  /// Reads the initial task snapshot without blocking on stream cancellation
  /// futures or throwing `StateError` if the stream closes empty.
  Future<List<DownloadTaskRecord>> _readFirstTaskSnapshot(
    DownloadRepository downloadRepo,
  ) {
    final completer = Completer<List<DownloadTaskRecord>>();
    StreamSubscription<List<DownloadTaskRecord>>? subscription;
    subscription = downloadRepo.watchAll().listen(
      (tasks) {
        if (!completer.isCompleted) {
          completer.complete(tasks);
        }
        final active = subscription;
        subscription = null;
        if (active != null) {
          unawaited(active.cancel());
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
        final active = subscription;
        subscription = null;
        if (active != null) {
          unawaited(active.cancel());
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.complete(const <DownloadTaskRecord>[]);
        }
      },
    );
    return completer.future;
  }

  Future<void> _loadOnline({required bool forceRefresh}) async {
    final generation = ++_loadGeneration;
    final programmeId = params.programmeId.trim();

    if (programmeId.isEmpty) {
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        errorMessage: '节目参数缺失，无法加载视频',
      );
      return;
    }

    if (!forceRefresh) {
      ref.read(sctvPlaybackControllerProvider.notifier).prepareForLoading();
    }
    state = state.copyWith(
      isLoading: true,
      isOfflineMode: false,
      errorMessage: null,
      offlineFallbackNotice: null,
      activeOfflineFallback: null,
    );

    final programmeRepo = ref.read(programmeRepositoryProvider);
    final downloadRepo = ref.read(downloadRepositoryProvider);

    String programmeName = programmeId;
    try {
      final programmes =
          await programmeRepo.getProgrammes(forceRefresh: forceRefresh);
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }
      for (final programme in programmes) {
        if (programme.id == programmeId) {
          programmeName = programme.name;
          break;
        }
      }
    } catch (_) {
      // Catalogue label lookup is best-effort so a cached or direct route
      // still opens when the programme catalogue request fails transiently.
    }

    List<BroadcastDate> dates;
    try {
      dates = await programmeRepo.getDates(
        programmeId,
        forceRefresh: forceRefresh,
      );
    } catch (error) {
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }
      final fellBack = await _tryFallbackToLocalDownload(
        downloadRepo: downloadRepo,
        generation: generation,
      );
      if (fellBack || !ref.mounted || generation != _loadGeneration) {
        return;
      }
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        programmeName: programmeName,
        errorMessage: _errorMessageOf(error),
      );
      return;
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    final dateIndex = BroadcastDateIndex.fromDates(dates);
    if (dateIndex.orderedUniqueDates.isEmpty) {
      final fellBack = await _tryFallbackToLocalDownload(
        downloadRepo: downloadRepo,
        generation: generation,
      );
      if (fellBack || !ref.mounted || generation != _loadGeneration) {
        return;
      }
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        programmeName: programmeName,
        dateIndex: dateIndex,
        errorMessage: '该节目暂无可浏览的播出日期',
      );
      return;
    }

    final resolution = _resolveInitialDate(dates, dateIndex);
    state = state.copyWith(
      programmeName: programmeName,
      dateIndex: dateIndex,
      selectedDate: resolution.date,
      selectedEditionId: resolution.editionId,
      dateFallbackNotice: resolution.fallbackNotice,
    );

    await _loadEditionContents(
      generation: generation,
      programmeId: programmeId,
      programmeName: programmeName,
      broadcastDate: resolution.date,
      editionId: resolution.editionId,
      preferredVideoId: params.videoId,
      forceRefresh: forceRefresh,
      allowLocalFallback: true,
    );
  }

  /// Switches to [isoDate] (picking its first broadcast edition).
  Future<void> selectDate(String isoDate) async {
    final index = state.dateIndex;
    if (index == null) {
      return;
    }
    final editions = index.editionsForDate(isoDate);
    if (editions.isEmpty) {
      return;
    }

    await selectEdition(editions.first.id, explicitDate: isoDate);
  }

  /// Switches to a specific broadcast edition [editionId].
  Future<void> selectEdition(
    String editionId, {
    String? explicitDate,
  }) async {
    final index = state.dateIndex;
    if (index == null) {
      return;
    }

    String? resolvedDate = explicitDate;
    if (resolvedDate == null) {
      for (final date in index.orderedUniqueDates) {
        if (index.editionsForDate(date).any((entry) => entry.id == editionId)) {
          resolvedDate = date;
          break;
        }
      }
    }
    if (resolvedDate == null) {
      return;
    }

    final generation = ++_loadGeneration;
    state = state.copyWith(
      isLoadingEdition: true,
      selectedDate: resolvedDate,
      selectedEditionId: editionId,
      dateFallbackNotice: null,
      errorMessage: null,
      isBatchSelecting: false,
      selectedBatchContentIds: const <String>{},
    );

    await _loadEditionContents(
      generation: generation,
      programmeId: state.programmeId,
      programmeName: state.programmeName,
      broadcastDate: resolvedDate,
      editionId: editionId,
      preferredVideoId: null,
      forceRefresh: false,
      allowLocalFallback: false,
    );
  }

  Future<void> _loadEditionContents({
    required int generation,
    required String programmeId,
    required String programmeName,
    required String broadcastDate,
    required String editionId,
    required String? preferredVideoId,
    required bool forceRefresh,
    required bool allowLocalFallback,
  }) async {
    final programmeRepo = ref.read(programmeRepositoryProvider);
    final downloadRepo = ref.read(downloadRepositoryProvider);

    List<ProgrammeContent> contents;
    try {
      contents = await programmeRepo.getContents(
        programmeId,
        editionId,
        forceRefresh: forceRefresh,
      );
    } catch (error) {
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }
      if (allowLocalFallback) {
        final fellBack = await _tryFallbackToLocalDownload(
          downloadRepo: downloadRepo,
          generation: generation,
        );
        if (fellBack || !ref.mounted || generation != _loadGeneration) {
          return;
        }
      }
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        isLoadingEdition: false,
        errorMessage: _errorMessageOf(error),
      );
      return;
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    final queueItems = contents
        .map(
          (content) => SctvPlaybackItem.fromContent(
            programmeId: programmeId,
            programmeName: programmeName,
            dateId: editionId,
            broadcastDate: broadcastDate,
            content: content,
          ),
        )
        .toList(growable: false);

    final initialIndex = _resolveInitialVideoIndex(contents, preferredVideoId);
    state = state.copyWith(
      isLoading: false,
      isLoadingEdition: false,
      contents: contents,
      errorMessage: null,
      offlineFallbackNotice: null,
      activeOfflineFallback: null,
    );

    final playbackController = ref.read(sctvPlaybackControllerProvider.notifier);
    if (queueItems.isNotEmpty) {
      await playbackController.loadQueue(
        items: queueItems,
        initialIndex: initialIndex,
        isOfflineQueue: false,
      );
    } else {
      // Clear any prior playback session so stale metadata and action buttons
      // never leak into an empty broadcast edition.
      await playbackController.pause();
      await playbackController.loadQueue(
        items: const <SctvPlaybackItem>[],
        isOfflineQueue: false,
      );
    }
  }

  Future<bool> _tryFallbackToLocalDownload({
    required DownloadRepository downloadRepo,
    required int generation,
  }) async {
    final targetVideoId = params.videoId?.trim();
    if (targetVideoId == null || targetVideoId.isEmpty) {
      return false;
    }

    try {
      final completed =
          await downloadRepo.getCompletedByContentId(targetVideoId);
      if (completed == null) {
        return false;
      }
      final exists = await downloadRepo.verifyLocalFileExists(completed);
      if (!exists || !ref.mounted || generation != _loadGeneration) {
        return false;
      }

      state = state.copyWith(
        isLoading: false,
        isLoadingEdition: false,
        programmeId: completed.programmeId,
        programmeName: completed.programmeName,
        activeOfflineFallback: completed,
        offlineFallbackNotice: '网络不可用，已自动切换本地离线播放',
        errorMessage: null,
      );

      await ref.read(sctvPlaybackControllerProvider.notifier).loadQueue(
            items: <SctvPlaybackItem>[SctvPlaybackItem.fromDownload(completed)],
            initialIndex: 0,
            isOfflineQueue: true,
          );
      return true;
    } catch (_) {
      // Every caller surfaces its own guarded error state when fallback returns false.
      return false;
    }
  }

  _ResolvedDate _resolveInitialDate(
    List<BroadcastDate> rawDates,
    BroadcastDateIndex dateIndex,
  ) {
    final requestedDateId = params.dateId?.trim();
    if (requestedDateId != null && requestedDateId.isNotEmpty) {
      for (final entry in rawDates) {
        if (entry.id == requestedDateId &&
            dateIndex.availableDates.contains(entry.date)) {
          return _ResolvedDate(
            date: entry.date,
            editionId: entry.id,
          );
        }
      }
    }

    final fallback = params.dateFallback?.trim();
    if (fallback != null && fallback.isNotEmpty) {
      final closest = dateIndex.findClosestBroadcastDate(fallback);
      if (closest != null) {
        final edition = dateIndex.editionsForDate(closest).first;
        final notice = closest != fallback
            ? '$fallback 暂无播出，已切换至最近播出日 $closest'
            : null;
        return _ResolvedDate(
          date: closest,
          editionId: edition.id,
          fallbackNotice: notice,
        );
      }
      final latestDate = dateIndex.orderedUniqueDates.first;
      return _ResolvedDate(
        date: latestDate,
        editionId: dateIndex.editionsForDate(latestDate).first.id,
        fallbackNotice: '$fallback 暂无播出，已切换至最新播出日 $latestDate',
      );
    }

    final latestDate = dateIndex.orderedUniqueDates.first;
    return _ResolvedDate(
      date: latestDate,
      editionId: dateIndex.editionsForDate(latestDate).first.id,
    );
  }

  int _resolveInitialVideoIndex(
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

  /// Enters contextual multi-select batch download mode.
  ///
  /// When [initialContentId] corresponds to a playable episode, it is
  /// pre-selected immediately; unplayable items are ignored. Calling this while
  /// already in batch-select mode preserves the existing selection instead of
  /// wiping it.
  void enterBatchSelect([String? initialContentId]) {
    if (state.playableContents.isEmpty) {
      return;
    }
    if (state.isBatchSelecting) {
      if (initialContentId != null) {
        final match = state.contents
            .where((item) => item.id == initialContentId)
            .firstOrNull;
        if (match != null &&
            _isContentPlayable(match) &&
            !state.selectedBatchContentIds.contains(match.id)) {
          state = state.copyWith(
            selectedBatchContentIds:
                Set<String>.of(state.selectedBatchContentIds)..add(match.id),
          );
        }
      }
      return;
    }
    final initialSet = <String>{};
    if (initialContentId != null) {
      final match =
          state.contents.where((item) => item.id == initialContentId).firstOrNull;
      if (match != null && _isContentPlayable(match)) {
        initialSet.add(match.id);
      }
    }
    state = state.copyWith(
      isBatchSelecting: true,
      selectedBatchContentIds: initialSet,
    );
  }

  /// Exits batch download mode and clears the current selection.
  void exitBatchSelect() {
    if (!state.isBatchSelecting && state.selectedBatchContentIds.isEmpty) {
      return;
    }
    state = state.copyWith(
      isBatchSelecting: false,
      selectedBatchContentIds: const <String>{},
    );
  }

  /// Toggles selection membership for [contentId], skipping unplayable items.
  void toggleBatchItem(String contentId) {
    final target =
        state.contents.where((item) => item.id == contentId).firstOrNull;
    if (target == null || !_isContentPlayable(target)) {
      return;
    }
    final next = Set<String>.of(state.selectedBatchContentIds);
    if (!next.add(contentId)) {
      next.remove(contentId);
    }
    state = state.copyWith(selectedBatchContentIds: next);
  }

  /// Selects all playable episodes or clears selection when all are selected.
  void toggleSelectAllPlayable() {
    final playable = state.playableContents;
    if (playable.isEmpty) {
      return;
    }
    if (state.allPlayableSelected) {
      state = state.copyWith(selectedBatchContentIds: const <String>{});
    } else {
      state = state.copyWith(
        selectedBatchContentIds: playable.map((item) => item.id).toSet(),
      );
    }
  }

  /// Enqueues all currently selected playable episodes and exits multi-select.
  Future<int> enqueueSelectedBatch() async {
    final selectedIds = state.selectedBatchContentIds;
    if (selectedIds.isEmpty) {
      return 0;
    }

    final requests = <DownloadRequest>[];
    for (final content in state.contents) {
      if (!selectedIds.contains(content.id) || !_isContentPlayable(content)) {
        continue;
      }
      requests.add(
        DownloadRequest(
          contentId: content.id,
          programmeId: state.programmeId,
          programmeName: state.programmeName,
          dateId: state.selectedEditionId ?? '',
          broadcastDate: state.selectedDate,
          title: content.title,
          coverUrl: content.coverUrl,
          videoUrl: content.videoUrl,
          standardVideoUrl: content.standardVideoUrl,
        ),
      );
    }

    if (requests.isEmpty) {
      exitBatchSelect();
      return 0;
    }
    // Exit multi-select only after enqueueBatch succeeds so failures preserve
    // the user's selected episodes for immediate retry.
    await ref.read(downloadRepositoryProvider).enqueueBatch(requests);
    if (ref.mounted) {
      exitBatchSelect();
    }
    return requests.length;
  }

  /// Toggles bookmark state for [item] inside [SavedVideoRepository].
  Future<bool> toggleBookmark(SctvPlaybackItem item) {
    return ref.read(savedVideoRepositoryProvider).toggle(
          SavedVideoEntry(
            programmeId: item.programmeId,
            programmeName: item.programmeName,
            dateId: item.dateId,
            broadcastDate: item.broadcastDate,
            contentId: item.contentId,
            title: item.title,
            coverUrl: item.coverUrl,
            savedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  /// Handles tapping the download action for a single online video item.
  ///
  /// Returns a concise feedback message when user attention is helpful, or
  /// `null` when the state badge itself communicates the transition.
  Future<String?> handleDownloadAction({
    required SctvPlaybackItem item,
    required DownloadTaskRecord? existingTask,
  }) async {
    final downloadRepo = ref.read(downloadRepositoryProvider);

    if (existingTask != null) {
      switch (existingTask.status) {
        case DownloadStatus.completed:
          final exists = await downloadRepo.verifyLocalFileExists(existingTask);
          if (exists) {
            return '视频已下载至本地';
          }
          await downloadRepo.retry(existingTask.contentId);
          return '本地文件已移除，已重新加入下载队列';
        case DownloadStatus.downloading:
        case DownloadStatus.queued:
          await downloadRepo.pause(existingTask.contentId);
          return '已暂停下载';
        case DownloadStatus.paused:
          await downloadRepo.resume(existingTask.contentId);
          return '已继续下载';
        case DownloadStatus.failed:
        case DownloadStatus.canceled:
          await downloadRepo.retry(existingTask.contentId);
          return '已重新加入下载队列';
      }
    }

    final hasTrustedStream =
        (item.videoUrl != null && isTrustedMediaUrl(item.videoUrl!)) ||
            (item.standardVideoUrl != null &&
                isTrustedMediaUrl(item.standardVideoUrl!));
    if (!item.playable || !hasTrustedStream) {
      return '当前视频暂不可下载';
    }

    await downloadRepo.enqueue(
      DownloadRequest(
        contentId: item.contentId,
        programmeId: item.programmeId,
        programmeName: item.programmeName,
        dateId: item.dateId,
        broadcastDate: item.broadcastDate,
        title: item.title,
        coverUrl: item.coverUrl,
        videoUrl: item.videoUrl,
        standardVideoUrl: item.standardVideoUrl,
      ),
    );
    return '已加入下载队列';
  }

  /// Shares the verified local video file when downloaded, otherwise shares the
  /// episode title and broadcast information via `share_plus`.
  ///
  /// Forward [sharePositionOrigin] from the invoking button's global bounds so
  /// iPad/macOS popover share sheets anchor safely.
  Future<void> shareItem({
    required SctvPlaybackItem item,
    required DownloadTaskRecord? existingTask,
    Rect? sharePositionOrigin,
  }) async {
    final shareHandler = ref.read(sctvShareHandlerProvider);
    final downloadRepo = ref.read(downloadRepositoryProvider);
    final textParts = <String>[
      item.title,
      if (item.programmeName.trim().isNotEmpty) item.programmeName.trim(),
      if (item.broadcastDate != null && item.broadcastDate!.trim().isNotEmpty)
        item.broadcastDate!.trim(),
    ];
    final summary = textParts.join(' · ');

    if (existingTask != null && existingTask.status == DownloadStatus.completed) {
      final exists = await downloadRepo.verifyLocalFileExists(existingTask);
      final localPath = (existingTask.localFilePath?.trim().isNotEmpty ?? false)
          ? existingTask.localFilePath!.trim()
          : existingTask.sharedStoragePath?.trim();
      if (exists && localPath != null && localPath.isNotEmpty) {
        await shareHandler(
          ShareParams(
            files: <XFile>[XFile(localPath)],
            text: summary,
            sharePositionOrigin: sharePositionOrigin,
          ),
        );
        return;
      }
    }

    if (item.isOfflineMode &&
        item.offlineLocalPath != null &&
        item.offlineLocalPath!.trim().isNotEmpty) {
      await shareHandler(
        ShareParams(
          files: <XFile>[XFile(item.offlineLocalPath!.trim())],
          text: summary,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
      return;
    }

    await shareHandler(
      ShareParams(
        text: summary,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }

  String _errorMessageOf(Object error) {
    if (error is ProgrammeFailure) {
      return error.message;
    }
    return '加载节目信息失败，请稍后重试';
  }
}

final class _ResolvedDate {
  const _ResolvedDate({
    required this.date,
    required this.editionId,
    this.fallbackNotice,
  });

  final String date;
  final String editionId;
  final String? fallbackNotice;
}

bool _isContentPlayable(ProgrammeContent content) {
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

/// Formats byte counts into compact human-readable file sizes (e.g. `52.0 MB`).
String formatDownloadBytes(int bytes) {
  if (bytes <= 0) {
    return '未知大小';
  }
  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;
  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

/// Returns a concise timestamp label for episode rows (`YYYY-MM-DD HH:mm` -> `HH:mm` or full string).
String formatEpisodeTimestamp(String? pubTime) {
  final trimmed = pubTime?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return '';
  }
  final match = RegExp(r'^\d{4}-(\d{2}-\d{2})\s+(\d{2}:\d{2})').firstMatch(trimmed);
  if (match != null) {
    return '${match.group(1)} ${match.group(2)}';
  }
  return trimmed;
}

/// Formats an ISO date pill concisely, showing the year only when different from [referenceDate].
String formatDatePillLabel(String isoDate, {String? referenceDate}) {
  if (isoDate.length != 10) {
    return isoDate;
  }
  final refYear =
      referenceDate != null && referenceDate.length >= 4 ? referenceDate.substring(0, 4) : null;
  if (refYear != null && isoDate.substring(0, 4) != refYear) {
    return isoDate;
  }
  return isoDate.substring(5);
}

/// Riverpod provider exposing [WatchController] scoped by [WatchRouteParams].
final watchControllerProvider = NotifierProvider.autoDispose
    .family<WatchController, WatchState, WatchRouteParams>(
  WatchController.new,
);
