import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:share_plus/share_plus.dart';

import 'watch_session_loader.dart';
import 'watch_state.dart';

export 'watch_state.dart';

/// Single-pass `contentId` membership set derived from canonical
/// [savedVideosListProvider] so bookmark checks open zero extra DB streams.
final watchSavedIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final saved =
      ref.watch(savedVideosListProvider).value ?? const <SavedVideoEntry>[];
  if (saved.isEmpty) {
    return const <String>{};
  }
  return Set<String>.unmodifiable(saved.map((entry) => entry.contentId));
});

/// Scoped bookmark membership selector for a single `contentId`.
final watchIsSavedProvider = Provider.autoDispose.family<bool, String>((
  ref,
  contentId,
) {
  if (contentId.trim().isEmpty) {
    return false;
  }
  return ref.watch(
    watchSavedIdsProvider.select((savedIds) => savedIds.contains(contentId)),
  );
});

/// Single-pass `contentId -> DownloadTaskRecord` lookup derived from canonical
/// [downloadTasksListProvider] so Watch action bar and episode rows share one
/// database subscription.
final watchDownloadTasksMapProvider =
    Provider.autoDispose<Map<String, DownloadTaskRecord>>((ref) {
      final tasks =
          ref.watch(downloadTasksListProvider).value ??
          const <DownloadTaskRecord>[];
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
final watchDownloadTaskForContentProvider = Provider.autoDispose
    .family<DownloadTaskRecord?, String>((ref, contentId) {
      if (contentId.isEmpty) {
        return null;
      }
      return ref.watch(
        watchDownloadTasksMapProvider.select(
          (tasksById) => tasksById[contentId],
        ),
      );
    });

/// Single-pass `contentId -> WatchHistoryEntry` map derived from canonical
/// [watchHistoryListProvider].
final watchHistoryMapProvider =
    Provider.autoDispose<Map<String, WatchHistoryEntry>>((ref) {
      final entries =
          ref.watch(watchHistoryListProvider).value ??
          const <WatchHistoryEntry>[];
      if (entries.isEmpty) {
        return const <String, WatchHistoryEntry>{};
      }
      return Map<String, WatchHistoryEntry>.unmodifiable(
        <String, WatchHistoryEntry>{
          for (final entry in entries) entry.contentId: entry,
        },
      );
    });

/// Scoped watch-history selector for a single `contentId` so 5-second progress
/// writes rebuild only the single matching episode row.
final watchHistoryForContentProvider = Provider.autoDispose
    .family<WatchHistoryEntry?, String>((ref, contentId) {
      if (contentId.isEmpty) {
        return null;
      }
      return ref.watch(
        watchHistoryMapProvider.select((historyById) => historyById[contentId]),
      );
    });

/// Coordinates Watch archive resolution, multi-edition switching, offline-first
/// fallback, batch downloads, bookmarks, and sharing.
class WatchController extends Notifier<WatchState> {
  /// Creates a [WatchController] scoped by [args].
  WatchController(this.args);

  /// Canonical route arguments identifying this Watch destination.
  final WatchRouteArgs args;

  int _loadGeneration = 0;

  WatchSessionLoader get _loader => WatchSessionLoader(
    programmeRepository: ref.read(programmeRepositoryProvider),
    downloadRepository: ref.read(downloadRepositoryProvider),
    buildDateIndex: ref.read(broadcastDateIndexBuilderProvider),
  );

  @override
  WatchState build() {
    // Schedule async hydration right after the synchronous initial state commits.
    unawaited(Future<void>.microtask(load));
    return WatchState(
      isLoading: true,
      isOfflineMode: args.isOfflineMode,
      programmeId: args.programmeId ?? '',
    );
  }

  /// Loads either the zero-network offline queue or online archive metadata.
  Future<void> load({bool forceRefresh = false}) async {
    if (args.isOfflineMode) {
      await _loadOffline();
    } else {
      await _loadOnline(forceRefresh: forceRefresh);
    }
  }

  Future<void> _loadOffline() async {
    final generation = ++_loadGeneration;
    final targetId = args.offlineContentId!.trim();
    ref.read(sctvPlaybackControllerProvider.notifier).prepareForLoading();
    state = state.copyWith(
      isLoading: true,
      isOfflineMode: true,
      errorMessage: null,
      offlineFallbackNotice: null,
      dateFallbackNotice: null,
    );

    try {
      final result = await _loader.loadOfflineQueue(targetContentId: targetId);
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }

      if (result.targetIndex < 0) {
        final playbackController = ref.read(
          sctvPlaybackControllerProvider.notifier,
        );
        await playbackController.pause();
        await playbackController.loadQueue(items: const <SctvPlaybackItem>[]);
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

      final activeTask = result.queue[result.targetIndex];
      final queueItems = result.queue
          .map(SctvPlaybackItem.fromDownload)
          .toList(growable: false);

      state = state.copyWith(
        isLoading: false,
        programmeId: activeTask.programmeId,
        programmeName: activeTask.programmeName,
        offlineQueue: result.queue,
        errorMessage: null,
      );

      await ref
          .read(sctvPlaybackControllerProvider.notifier)
          .loadQueue(items: queueItems, initialIndex: result.targetIndex);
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

  Future<void> _loadOnline({required bool forceRefresh}) async {
    final generation = ++_loadGeneration;
    final programmeId = (args.programmeId ?? '').trim();

    if (programmeId.isEmpty) {
      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(isLoading: false, errorMessage: '节目参数缺失，无法加载视频');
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

    OnlineArchiveLoadResult archive;
    try {
      archive = await _loader.loadOnlineArchive(
        programmeId: programmeId,
        forceRefresh: forceRefresh,
      );
    } catch (error) {
      if (!ref.mounted || generation != _loadGeneration) {
        return;
      }

      final fellBack = await _tryFallbackToLocalDownload(
        generation: generation,
      );
      if (fellBack || !ref.mounted || generation != _loadGeneration) {
        return;
      }

      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        programmeName: programmeId,
        errorMessage: _errorMessageOf(error),
      );
      return;
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    if (archive.dateIndex.orderedUniqueDates.isEmpty) {
      final fellBack = await _tryFallbackToLocalDownload(
        generation: generation,
      );
      if (fellBack || !ref.mounted || generation != _loadGeneration) {
        return;
      }

      ref.read(sctvPlaybackControllerProvider.notifier).clearLoadingToIdle();
      state = state.copyWith(
        isLoading: false,
        programmeName: archive.programmeName,
        dateIndex: archive.dateIndex,
        errorMessage: '该节目暂无可浏览的播出日期',
      );
      return;
    }

    final resolution = _loader.resolveInitialDate(
      args: args,
      rawDates: archive.rawDates,
      dateIndex: archive.dateIndex,
    );
    state = state.copyWith(
      programmeName: archive.programmeName,
      dateIndex: archive.dateIndex,
      selectedDate: resolution.date,
      selectedEditionId: resolution.editionId,
      dateFallbackNotice: resolution.fallbackNotice,
    );

    await _loadEditionContents(
      generation: generation,
      programmeId: programmeId,
      programmeName: archive.programmeName,
      broadcastDate: resolution.date,
      editionId: resolution.editionId,
      preferredVideoId: args.videoId,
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
  Future<void> selectEdition(String editionId, {String? explicitDate}) async {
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

    final initialIndex = _loader.resolveInitialVideoIndex(
      contents,
      preferredVideoId,
    );
    state = state.copyWith(
      isLoading: false,
      isLoadingEdition: false,
      contents: List<ProgrammeContent>.unmodifiable(contents),
      errorMessage: null,
      offlineFallbackNotice: null,
      activeOfflineFallback: null,
    );

    final playbackController = ref.read(
      sctvPlaybackControllerProvider.notifier,
    );
    if (queueItems.isNotEmpty) {
      await playbackController.loadQueue(
        items: queueItems,
        initialIndex: initialIndex,
      );
    } else {
      // Clear any prior playback session so stale metadata and action buttons
      // never leak into an empty broadcast edition.
      await playbackController.pause();
      await playbackController.loadQueue(items: const <SctvPlaybackItem>[]);
    }
  }

  Future<bool> _tryFallbackToLocalDownload({required int generation}) async {
    final completed = await _loader.findVerifiedLocalFallback(args.videoId);
    if (completed == null || !ref.mounted || generation != _loadGeneration) {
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

    await ref
        .read(sctvPlaybackControllerProvider.notifier)
        .loadQueue(
          items: <SctvPlaybackItem>[SctvPlaybackItem.fromDownload(completed)],
          initialIndex: 0,
        );
    return true;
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
            isWatchContentPlayable(match) &&
            !state.selectedBatchContentIds.contains(match.id)) {
          state = state.copyWith(
            selectedBatchContentIds: Set<String>.unmodifiable(
              Set<String>.of(state.selectedBatchContentIds)..add(match.id),
            ),
          );
        }
      }
      return;
    }

    final initialSet = <String>{};
    if (initialContentId != null) {
      final match = state.contents
          .where((item) => item.id == initialContentId)
          .firstOrNull;
      if (match != null && isWatchContentPlayable(match)) {
        initialSet.add(match.id);
      }
    }

    state = state.copyWith(
      isBatchSelecting: true,
      selectedBatchContentIds: Set<String>.unmodifiable(initialSet),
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
    final target = state.contents
        .where((item) => item.id == contentId)
        .firstOrNull;
    if (target == null || !isWatchContentPlayable(target)) {
      return;
    }

    final next = Set<String>.of(state.selectedBatchContentIds);
    if (!next.add(contentId)) {
      next.remove(contentId);
    }

    state = state.copyWith(
      selectedBatchContentIds: Set<String>.unmodifiable(next),
    );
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
        selectedBatchContentIds: Set<String>.unmodifiable(
          playable.map((item) => item.id),
        ),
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
      if (!selectedIds.contains(content.id) ||
          !isWatchContentPlayable(content)) {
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
    return ref
        .read(savedVideoRepositoryProvider)
        .toggle(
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
    final summary = buildVideoShareText(
      title: item.title,
      programmeName: item.programmeName,
      broadcastDate: item.broadcastDate,
    );

    if (existingTask != null &&
        existingTask.status == DownloadStatus.completed) {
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
      ShareParams(text: summary, sharePositionOrigin: sharePositionOrigin),
    );
  }

  String _errorMessageOf(Object error) {
    if (error is ProgrammeFailure) {
      return error.message;
    }
    return '加载节目信息失败，请稍后重试';
  }
}

/// Riverpod provider exposing [WatchController] scoped by [WatchRouteArgs].
final watchControllerProvider = NotifierProvider.autoDispose
    .family<WatchController, WatchState, WatchRouteArgs>(WatchController.new);
