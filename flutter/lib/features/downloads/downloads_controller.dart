import 'dart:async';
import 'dart:ui' show Rect;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:share_plus/share_plus.dart';

/// Segments displayed in the Downloads manager.
enum DownloadsTab {
  /// Active, queued, paused, failed, and canceled transfers.
  active,

  /// Finished downloads available for offline playback, share, or export.
  completed,
}

/// Function signature wrapping Photos save invocation (`gal`) for testability.
typedef DownloadPhotoSaveHandler = Future<void> Function(String filePath);

/// Injectable iOS photo-library save handler defaulting to `Gal.putVideo`.
///
/// Omits `album` so iOS uses add-only Photos access matching
/// `NSPhotoLibraryAddOnlyUsageDescription`.
final downloadPhotoSaveHandlerProvider = Provider<DownloadPhotoSaveHandler>((
  ref,
) {
  return (filePath) => Gal.putVideo(filePath);
});

/// Single-pass partition of canonical [downloadTasksListProvider] into active
/// vs completed lists so UI views avoid scanning the task list repeatedly.
final downloadsPartitionedProvider =
    Provider.autoDispose<
      AsyncValue<
        ({List<DownloadTaskRecord> active, List<DownloadTaskRecord> completed})
      >
    >((ref) {
      return ref.watch(downloadTasksListProvider).whenData((tasks) {
        final active = <DownloadTaskRecord>[];
        final completed = <DownloadTaskRecord>[];
        for (final task in tasks) {
          if (task.status == DownloadStatus.completed) {
            completed.add(task);
          } else {
            active.add(task);
          }
        }
        return (
          active: List<DownloadTaskRecord>.unmodifiable(active),
          completed: List<DownloadTaskRecord>.unmodifiable(completed),
        );
      });
    });

/// Value-equal wrapper isolating the completed-tasks list from high-frequency
/// active download progress ticks so [LocalFileAvailabilityStore] never re-runs
/// probes when only active transfer bytes change.
@immutable
final class CompletedTasksSnapshot {
  static const ListEquality<DownloadTaskRecord> _equality =
      ListEquality<DownloadTaskRecord>();

  /// Creates a [CompletedTasksSnapshot].
  const CompletedTasksSnapshot(this.tasks);

  /// Immutable list of completed download records.
  final List<DownloadTaskRecord> tasks;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompletedTasksSnapshot && _equality.equals(tasks, other.tasks);

  @override
  int get hashCode => _equality.hash(tasks);
}

/// Completed download list provider whose value only changes when a completed
/// task is added, removed, or mutated — ignoring active-download progress ticks.
final completedDownloadsSnapshotProvider =
    Provider.autoDispose<CompletedTasksSnapshot>((ref) {
      final completed = ref.watch(
        downloadsPartitionedProvider.select(
          (asyncPart) =>
              asyncPart.value?.completed ?? const <DownloadTaskRecord>[],
        ),
      );
      return CompletedTasksSnapshot(completed);
    });

/// Scoped lookup for a single active download task by `contentId`, isolating
/// high-frequency progress updates to the single matching card.
final activeDownloadTaskByIdProvider = Provider.autoDispose
    .family<DownloadTaskRecord?, String>((ref, contentId) {
      return ref.watch(
        downloadsPartitionedProvider.select((asyncPart) {
          final active = asyncPart.value?.active;
          if (active == null) {
            return null;
          }
          for (final task in active) {
            if (task.contentId == contentId) {
              return task;
            }
          }
          return null;
        }),
      );
    });

/// Reactive verified local-file availability map from [LocalFileAvailabilityStore].
final downloadsAvailabilityProvider =
    StreamProvider.autoDispose<Map<String, bool>>((ref) {
      return ref.watch(localFileAvailabilityStoreProvider).watchAvailability();
    });

/// Coordinates Downloads manager side effects: bounded file availability
/// verification via [LocalFileAvailabilityStore], native file sharing, iOS
/// Photos export, and queue lifecycle mutations.
class DownloadsController {
  /// Creates a [DownloadsController].
  const DownloadsController(this._ref);

  final Ref _ref;

  DownloadRepository get _downloadRepo => _ref.read(downloadRepositoryProvider);

  LocalFileAvailabilityStore get _availabilityStore =>
      _ref.read(localFileAvailabilityStoreProvider);

  /// Verifies completed download files on device using [LocalFileAvailabilityStore].
  Future<void> verifyCompletedTasks({bool forceRecheck = false}) async {
    final completed = _ref.read(completedDownloadsSnapshotProvider).tasks;
    if (completed.isEmpty) {
      return;
    }
    await _availabilityStore.verifyCompletedTasks(
      completed,
      forceRecheck: forceRecheck,
    );
  }

  /// Resolves whether [task] is currently known to exist on disk (`true` while
  /// unchecked so valid cards never flash a missing-file state on first frame).
  bool isFileAvailable(DownloadTaskRecord task, Map<String, bool>? snapshot) {
    if (task.status != DownloadStatus.completed) {
      return true;
    }
    final key = LocalFileAvailabilityStore.cacheKeyFor(task);
    if (key == null) {
      return false;
    }
    if (snapshot != null && snapshot.containsKey(key)) {
      return snapshot[key]!;
    }
    return _availabilityStore.isKnownAvailable(task);
  }

  /// Shares [task]'s local video file via canonical [sctvShareHandlerProvider].
  ///
  /// Returns a localized error message when sharing fails, or `null` on success.
  Future<String?> shareTask(
    DownloadTaskRecord task, {
    Rect? sharePositionOrigin,
  }) async {
    final path = _resolveReadablePath(task);
    if (path == null) {
      return '无法读取本地视频文件';
    }

    final summary = buildVideoShareText(
      title: task.title,
      programmeName: task.programmeName,
      broadcastDate: task.broadcastDate,
    );

    try {
      await _ref.read(sctvShareHandlerProvider)(
        ShareParams(
          files: <XFile>[XFile(path)],
          text: summary,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
      return null;
    } catch (_) {
      return '分享失败，请重试';
    }
  }

  /// Saves [task]'s local video file to the iOS Photos library via `gal`.
  ///
  /// Returns a localized feedback message describing the outcome.
  Future<String> saveToPhotos(DownloadTaskRecord task) async {
    final path = _resolveReadablePath(task);
    if (path == null) {
      return '无法读取本地视频文件';
    }

    try {
      await _ref.read(downloadPhotoSaveHandlerProvider)(path);
      return '已保存到系统相册';
    } on GalException catch (error) {
      return switch (error.type) {
        GalExceptionType.permissionDenied => '请在系统设置中允许访问相册以保存视频',
        GalExceptionType.notEnoughSpace => '存储空间不足，无法保存到相册',
        GalExceptionType.notSupportedFormat => '不支持该视频格式',
        GalExceptionType.unexpected => '保存到相册失败，请重试',
      };
    } catch (_) {
      return '保存到相册失败，请重试';
    }
  }

  /// Deletes a completed [task] record and optionally removes its local file.
  Future<void> deleteCompleted(
    DownloadTaskRecord task, {
    required bool deleteLocalFile,
  }) async {
    _availabilityStore.invalidate(task);
    await _downloadRepo.delete(
      task.contentId,
      deleteLocalFile: deleteLocalFile,
    );
  }

  /// Retries a failed, canceled, or externally deleted download task.
  Future<void> retryTask(DownloadTaskRecord task) async {
    _availabilityStore.invalidate(task);
    await _downloadRepo.retry(task.contentId);
  }

  /// Cancels an active/paused task, or deletes a terminal failed/canceled row.
  Future<void> cancelOrRemoveTask(DownloadTaskRecord task) async {
    if (task.status == DownloadStatus.failed ||
        task.status == DownloadStatus.canceled) {
      await _downloadRepo.delete(task.contentId, deleteLocalFile: true);
    } else {
      await _downloadRepo.cancel(task.contentId);
    }
  }

  /// Pauses a single active or queued download.
  Future<void> pauseTask(String contentId) => _downloadRepo.pause(contentId);

  /// Resumes a single paused download.
  Future<void> resumeTask(String contentId) => _downloadRepo.resume(contentId);

  /// Pauses all currently queued and active downloads.
  Future<void> pauseAll() => _downloadRepo.pauseAll();

  /// Resumes all paused downloads.
  Future<void> resumeAll() => _downloadRepo.resumeAll();

  static String? _resolveReadablePath(DownloadTaskRecord task) {
    final local = task.localFilePath?.trim();
    if (local != null && local.isNotEmpty) {
      return local;
    }
    final shared = task.sharedStoragePath?.trim();
    if (shared != null && shared.isNotEmpty) {
      return shared;
    }
    return null;
  }
}

/// Provider exposing stateless [DownloadsController] action coordinator.
final downloadsControllerProvider = Provider<DownloadsController>((ref) {
  return DownloadsController(ref);
});
