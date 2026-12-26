import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import 'widgets/download_task_card.dart';

/// Segments displayed in the Downloads manager.
enum DownloadsTab {
  /// Active, queued, paused, failed, and canceled transfers.
  active,

  /// Finished downloads available for offline playback, share, or export.
  completed,
}

/// Function signature wrapping native share-sheet invocation for Downloads.
typedef DownloadShareHandler = Future<ShareResult> Function(ShareParams params);

/// Function signature wrapping Photos save invocation (`gal`) for testability.
typedef DownloadPhotoSaveHandler = Future<void> Function(String filePath);

/// Injectable share handler defaulting to `SharePlus.instance.share`.
final downloadShareHandlerProvider = Provider<DownloadShareHandler>((ref) {
  return SharePlus.instance.share;
});

/// Injectable iOS photo-library save handler defaulting to `Gal.putVideo`.
///
/// Omits `album` so iOS uses add-only Photos access matching
/// `NSPhotoLibraryAddOnlyUsageDescription`.
final downloadPhotoSaveHandlerProvider =
    Provider<DownloadPhotoSaveHandler>((ref) {
  return (filePath) => Gal.putVideo(filePath);
});

/// Reactive stream of all persisted and active download task records.
final downloadsListProvider =
    StreamProvider.autoDispose<List<DownloadTaskRecord>>((ref) {
  return ref.watch(downloadRepositoryProvider).watchAll();
});

/// Single-pass partition of [downloadsListProvider] into active vs completed
/// task lists so UI selectors avoid scanning the task list multiple times per
/// frame and completed-tab views stay completely idle during active transfer
/// progress ticks.
final downloadsPartitionedProvider = Provider.autoDispose<
    AsyncValue<
        ({
          List<DownloadTaskRecord> active,
          List<DownloadTaskRecord> completed,
        })>>((ref) {
  return ref.watch(downloadsListProvider).whenData((tasks) {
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

@immutable
final class _DownloadsViewModel {
  const _DownloadsViewModel.loading()
      : isLoading = true,
        hasError = false,
        activeCount = 0,
        completedCount = 0,
        visibleTasks = const <DownloadTaskRecord>[];

  const _DownloadsViewModel.error()
      : isLoading = false,
        hasError = true,
        activeCount = 0,
        completedCount = 0,
        visibleTasks = const <DownloadTaskRecord>[];

  const _DownloadsViewModel.data({
    required this.activeCount,
    required this.completedCount,
    required this.visibleTasks,
  })  : isLoading = false,
        hasError = false;

  final bool isLoading;
  final bool hasError;
  final int activeCount;
  final int completedCount;
  final List<DownloadTaskRecord> visibleTasks;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DownloadsViewModel &&
          other.isLoading == isLoading &&
          other.hasError == hasError &&
          other.activeCount == activeCount &&
          other.completedCount == completedCount &&
          listEquals(other.visibleTasks, visibleTasks);

  @override
  int get hashCode => Object.hash(
        isLoading,
        hasError,
        activeCount,
        completedCount,
        Object.hashAll(visibleTasks),
      );
}

/// Offline downloads manager (`下载`) with adaptive segmented switching between
/// `正在下载` and `已完成`, queue controls, share / iOS Save-to-Photos actions,
/// and resilient verification of externally removed local files.
class DownloadsScreen extends ConsumerStatefulWidget {
  /// Creates a [DownloadsScreen].
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen>
    with WidgetsBindingObserver {
  // Bound concurrent filesystem stat calls during completed-list verification
  // so large libraries avoid bursting dozens of parallel I/O tasks at once.
  static const int _fileCheckConcurrency = 6;

  DownloadsTab _selectedTab = DownloadsTab.active;

  // Monotonic generation token so invalidations (resume/refresh) cleanly
  // supersede in-flight checks without blocking a fresh verification pass.
  int _verificationEpoch = 0;
  final Map<String, bool> _fileExistsCache = <String, bool>{};
  final Map<String, String> _verifiedOrInFlightKey = <String, String>{};
  late final ProviderSubscription<AsyncValue<List<DownloadTaskRecord>>>
      _tasksSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Drive file-existence checks from a Riverpod listener rather than calling
    // _scheduleFileChecks inside build() on every rebuild.
    _tasksSubscription =
        ref.listenManual<AsyncValue<List<DownloadTaskRecord>>>(
      downloadsListProvider,
      (_, next) {
        final tasks = next.value;
        if (tasks != null) {
          _scheduleFileChecks(tasks);
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _tasksSubscription.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-verify completed files when returning from Files or Photos apps.
    if (state == AppLifecycleState.resumed) {
      _invalidateAndRecheckCompleted();
    }
  }

  String _buildCheckKey(DownloadTaskRecord task, [int? epoch]) {
    final activeEpoch = epoch ?? _verificationEpoch;
    final signature =
        '${task.localFilePath ?? ''}|${task.sharedStoragePath ?? ''}|${task.updatedAtEpochMs}';
    return '$signature#$activeEpoch';
  }

  void _invalidateAndRecheckCompleted() {
    _verificationEpoch++;
    final tasks = ref.read(downloadsListProvider).value;
    if (tasks != null) {
      _scheduleFileChecks(tasks);
    }
  }

  void _scheduleFileChecks(List<DownloadTaskRecord> tasks) {
    final activeCompletedIds = <String>{};
    final pending = <(DownloadTaskRecord task, String key)>[];

    for (final task in tasks) {
      if (task.status != DownloadStatus.completed) {
        continue;
      }
      activeCompletedIds.add(task.contentId);
      final key = _buildCheckKey(task);
      if (_verifiedOrInFlightKey[task.contentId] == key) {
        continue;
      }

      _verifiedOrInFlightKey[task.contentId] = key;
      pending.add((task, key));
    }

    _fileExistsCache.removeWhere((id, _) => !activeCompletedIds.contains(id));
    _verifiedOrInFlightKey
        .removeWhere((id, _) => !activeCompletedIds.contains(id));

    if (pending.isNotEmpty) {
      unawaited(_verifyPendingBatch(pending));
    }
  }

  /// Verifies [pending] completed files with bounded concurrency and batches
  /// all discovered availability changes into a single [setState] per pass.
  Future<void> _verifyPendingBatch(
    List<(DownloadTaskRecord task, String key)> pending,
  ) async {
    final downloadRepo = ref.read(downloadRepositoryProvider);
    var anyChanged = false;

    for (var i = 0; i < pending.length; i += _fileCheckConcurrency) {
      final end = math.min(i + _fileCheckConcurrency, pending.length);
      final chunk = pending.sublist(i, end);

      final results = await Future.wait<(String id, String key, bool exists)>(
        chunk.map((item) async {
          final (task, key) = item;
          bool exists;
          try {
            exists = await downloadRepo.verifyLocalFileExists(task);
          } catch (_) {
            exists = false;
          }
          return (task.contentId, key, exists);
        }),
      );

      if (!mounted) {
        return;
      }

      for (final (id, key, exists) in results) {
        if (_verifiedOrInFlightKey[id] != key) {
          continue;
        }
        if (_fileExistsCache[id] != exists) {
          _fileExistsCache[id] = exists;
          anyChanged = true;
        }
      }
    }

    if (mounted && anyChanged) {
      setState(() {});
    }
  }

  String? _resolveReadablePath(DownloadTaskRecord task) {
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

  Future<void> _handleShare(
    DownloadTaskRecord task, {
    Rect? sharePositionOrigin,
  }) async {
    final path = _resolveReadablePath(task);
    if (path == null) {
      showAdaptiveFeedback(context, message: '无法读取本地视频文件');
      return;
    }

    final summaryParts = <String>[
      task.title,
      if (task.programmeName.trim().isNotEmpty) task.programmeName.trim(),
      if (task.broadcastDate != null && task.broadcastDate!.trim().isNotEmpty)
        task.broadcastDate!.trim(),
    ];

    try {
      await ref.read(downloadShareHandlerProvider)(
        ShareParams(
          files: <XFile>[XFile(path)],
          text: summaryParts.join(' · '),
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } catch (_) {
      if (mounted) {
        showAdaptiveFeedback(context, message: '分享失败，请重试');
      }
    }
  }

  Future<void> _handleSaveToPhotos(DownloadTaskRecord task) async {
    final path = _resolveReadablePath(task);
    if (path == null) {
      showAdaptiveFeedback(context, message: '无法读取本地视频文件');
      return;
    }

    try {
      await ref.read(downloadPhotoSaveHandlerProvider)(path);
      if (mounted) {
        showAdaptiveFeedback(context, message: '已保存到系统相册');
      }
    } on GalException catch (error) {
      if (!mounted) {
        return;
      }
      final message = switch (error.type) {
        GalExceptionType.permissionDenied => '请在系统设置中允许访问相册以保存视频',
        GalExceptionType.notEnoughSpace => '存储空间不足，无法保存到相册',
        GalExceptionType.notSupportedFormat => '不支持该视频格式',
        GalExceptionType.unexpected => '保存到相册失败，请重试',
      };
      showAdaptiveFeedback(context, message: message);
    } catch (_) {
      if (mounted) {
        showAdaptiveFeedback(context, message: '保存到相册失败，请重试');
      }
    }
  }

  Future<void> _handleDeleteCompleted(DownloadTaskRecord task) async {
    final downloadRepo = ref.read(downloadRepositoryProvider);
    final result = await _showDeleteCompletedDialog(context, task.title);
    if (result == null || !mounted) {
      return;
    }

    _fileExistsCache.remove(task.contentId);
    _verifiedOrInFlightKey.remove(task.contentId);
    await downloadRepo.delete(task.contentId, deleteLocalFile: result);
    if (mounted) {
      showAdaptiveFeedback(
        context,
        message: result ? '已删除记录及本地文件' : '已移除下载记录',
      );
    }
  }

  Future<void> _handleRetry(String contentId) async {
    _fileExistsCache.remove(contentId);
    _verifiedOrInFlightKey.remove(contentId);
    await ref.read(downloadRepositoryProvider).retry(contentId);
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = ref.watch(
      downloadsPartitionedProvider.select((asyncPartitioned) {
        return asyncPartitioned.when(
          loading: () => const _DownloadsViewModel.loading(),
          error: (_, _) => const _DownloadsViewModel.error(),
          data: (partitioned) => _DownloadsViewModel.data(
            activeCount: partitioned.active.length,
            completedCount: partitioned.completed.length,
            visibleTasks: _selectedTab == DownloadsTab.active
                ? partitioned.active
                : partitioned.completed,
          ),
        );
      }),
    );

    return Scaffold(
      body: Column(
        children: <Widget>[
          _DownloadsHeader(
            selectedTab: _selectedTab,
            activeCount: viewModel.activeCount,
            completedCount: viewModel.completedCount,
            onTabChanged: (tab) => setState(() => _selectedTab = tab),
            onRefresh: _invalidateAndRecheckCompleted,
          ),
          Expanded(
            child: viewModel.isLoading
                ? Center(
                    child: isCupertinoPlatform(context)
                        ? const CupertinoActivityIndicator()
                        : const CircularProgressIndicator(),
                  )
                : viewModel.hasError
                    ? StateMessageView(
                        icon: isCupertinoPlatform(context)
                            ? CupertinoIcons.exclamationmark_circle
                            : Icons.error_outline_rounded,
                        title: '无法加载下载列表',
                        message: '请稍后重试。',
                        actionLabel: '重试',
                        onAction: () => ref.invalidate(downloadsListProvider),
                      )
                    : _selectedTab == DownloadsTab.active
                        ? _buildActiveList(
                            context: context,
                            tasks: viewModel.visibleTasks,
                          )
                        : _buildCompletedList(
                            context: context,
                            tasks: viewModel.visibleTasks,
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveList({
    required BuildContext context,
    required List<DownloadTaskRecord> tasks,
  }) {
    if (tasks.isEmpty) {
      return StateMessageView(
        icon: isCupertinoPlatform(context)
            ? CupertinoIcons.arrow_down_circle
            : Icons.download_for_offline_outlined,
        title: '暂无正在下载的任务',
        message: '在播放页点击下载按钮，或长按剧集进行批量下载。',
      );
    }

    final hasRunningOrQueued = tasks.any(
      (task) =>
          task.status == DownloadStatus.queued ||
          task.status == DownloadStatus.downloading,
    );
    final hasPaused = tasks.any((task) => task.status == DownloadStatus.paused);
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;
    final repo = ref.read(downloadRepositoryProvider);

    return ListView.separated(
      physics: adaptiveScrollPhysics(context),
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      itemCount: tasks.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return _ActiveQueueHeader(
            taskCount: tasks.length,
            showPauseAll: hasRunningOrQueued,
            showResumeAll: hasPaused,
            onPauseAll: () => unawaited(repo.pauseAll()),
            onResumeAll: () => unawaited(repo.resumeAll()),
          );
        }

        final task = tasks[index - 1];
        return ActiveDownloadTaskCard(
          task: task,
          onPause: () => unawaited(repo.pause(task.contentId)),
          onResume: () => unawaited(repo.resume(task.contentId)),
          onRetry: () => unawaited(_handleRetry(task.contentId)),
          onCancel: () {
            if (task.status == DownloadStatus.failed ||
                task.status == DownloadStatus.canceled) {
              unawaited(
                repo.delete(task.contentId, deleteLocalFile: true),
              );
            } else {
              unawaited(repo.cancel(task.contentId));
            }
          },
        );
      },
    );
  }

  Widget _buildCompletedList({
    required BuildContext context,
    required List<DownloadTaskRecord> tasks,
  }) {
    final isCupertino = isCupertinoPlatform(context);

    if (tasks.isEmpty) {
      return StateMessageView(
        icon: isCupertino
            ? CupertinoIcons.checkmark_circle
            : Icons.offline_pin_outlined,
        title: '暂无已下载视频',
        message: isCupertino
            ? '下载完成后可在「文件 → 观察四川 → SCTV」中查看，支持离线播放。'
            : '下载完成后将自动保存至 Movies/SCTV，支持离线播放。',
      );
    }

    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    return AdaptiveRefreshScrollView(
      onRefresh: () async {
        final refreshEpoch = ++_verificationEpoch;
        // Register every task key synchronously before awaiting so any rebuild
        // mid-refresh does not kick off a duplicate verification pass.
        final pending = <(DownloadTaskRecord task, String key)>[];
        for (final task in tasks) {
          final key = _buildCheckKey(task, refreshEpoch);
          _verifiedOrInFlightKey[task.contentId] = key;
          pending.add((task, key));
        }
        await _verifyPendingBatch(pending);
      },
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
          sliver: SliverList.separated(
            itemCount: tasks.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              if (index == 0) {
                final theme = Theme.of(context);
                return SctvSectionHeader(
                  title: '离线视频',
                  count: tasks.length,
                  trailing: Text(
                    isCupertino ? '文件 · SCTV' : 'Movies/SCTV',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }

              final task = tasks[index - 1];
              // Optimistically treat unverified cards as present for 1 frame so
              // valid downloads never flicker a missing-file warning on mount.
              final fileExists = _fileExistsCache[task.contentId] ?? true;

              return CompletedDownloadTaskCard(
                task: task,
                fileExists: fileExists,
                onPlayOffline: () => context.push(
                  SctvRoutes.watch(
                    programmeId: task.programmeId,
                    offlineContentId: task.contentId,
                  ),
                ),
                onRetryMissing: () => unawaited(_handleRetry(task.contentId)),
                onShare: (origin) => unawaited(
                  _handleShare(task, sharePositionOrigin: origin),
                ),
                onSaveToPhotos: () => unawaited(_handleSaveToPhotos(task)),
                onDelete: () => unawaited(_handleDeleteCompleted(task)),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DownloadsHeader extends StatelessWidget {
  const _DownloadsHeader({
    required this.selectedTab,
    required this.activeCount,
    required this.completedCount,
    required this.onTabChanged,
    required this.onRefresh,
  });

  final DownloadsTab selectedTab;
  final int activeCount;
  final int completedCount;
  final ValueChanged<DownloadsTab> onTabChanged;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    Widget buildSegmentLabel(String label, int count) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(label),
          if (count > 0)
            Text(
              ' ($count)',
              style: const TextStyle(
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
        ],
      );
    }

    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 48,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '下载管理',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        height: 26 / 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.15,
                      ),
                    ),
                  ),
                  if (isCupertino)
                    CupertinoButton(
                      padding: const EdgeInsets.all(6),
                      minimumSize: const Size(36, 36),
                      onPressed: onRefresh,
                      child: Icon(
                        CupertinoIcons.refresh,
                        size: 20,
                        color: colorScheme.onSurface,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: '刷新状态',
                      onPressed: onRefresh,
                      icon: Icon(
                        Icons.refresh_rounded,
                        color: colorScheme.onSurface,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: double.infinity,
                child: isCupertino
                    ? CupertinoSlidingSegmentedControl<DownloadsTab>(
                        groupValue: selectedTab,
                        onValueChanged: (value) {
                          if (value != null) {
                            onTabChanged(value);
                          }
                        },
                        children: <DownloadsTab, Widget>{
                          DownloadsTab.active: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: buildSegmentLabel('正在下载', activeCount),
                          ),
                          DownloadsTab.completed: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: buildSegmentLabel('已完成', completedCount),
                          ),
                        },
                      )
                    : SegmentedButton<DownloadsTab>(
                        showSelectedIcon: true,
                        segments: <ButtonSegment<DownloadsTab>>[
                          ButtonSegment<DownloadsTab>(
                            value: DownloadsTab.active,
                            label: buildSegmentLabel('正在下载', activeCount),
                          ),
                          ButtonSegment<DownloadsTab>(
                            value: DownloadsTab.completed,
                            label: buildSegmentLabel('已完成', completedCount),
                          ),
                        ],
                        selected: <DownloadsTab>{selectedTab},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            onTabChanged(selection.first);
                          }
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveQueueHeader extends StatelessWidget {
  const _ActiveQueueHeader({
    required this.taskCount,
    required this.showPauseAll,
    required this.showResumeAll,
    required this.onPauseAll,
    required this.onResumeAll,
  });

  final int taskCount;
  final bool showPauseAll;
  final bool showResumeAll;
  final VoidCallback onPauseAll;
  final VoidCallback onResumeAll;

  @override
  Widget build(BuildContext context) {
    final isCupertino = isCupertinoPlatform(context);

    return SctvSectionHeader(
      title: '下载队列',
      count: taskCount,
      trailing: (showPauseAll || showResumeAll)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (showPauseAll)
                  isCupertino
                      ? CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(32, 32),
                          onPressed: onPauseAll,
                          child: const Text(
                            '全部暂停',
                            style: TextStyle(fontSize: 13),
                          ),
                        )
                      : TextButton(
                          onPressed: onPauseAll,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: const Size(36, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('全部暂停'),
                        ),
                if (showResumeAll)
                  isCupertino
                      ? CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(32, 32),
                          onPressed: onResumeAll,
                          child: const Text(
                            '全部继续',
                            style: TextStyle(fontSize: 13),
                          ),
                        )
                      : TextButton(
                          onPressed: onResumeAll,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: const Size(36, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('全部继续'),
                        ),
              ],
            )
          : null,
    );
  }
}

/// Prompts deletion confirmation with a `同时删除本地视频文件` toggle.
///
/// Returns `true`/`false` (the checkbox/switch choice) when confirmed, or
/// `null` when canceled.
Future<bool?> _showDeleteCompletedDialog(
  BuildContext context,
  String title,
) {
  var deleteLocalFile = true;

  if (isCupertinoPlatform(context)) {
    return showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => CupertinoAlertDialog(
          title: const Text('删除下载记录'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 6),
              Text('确定删除「$title」？'),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      '同时删除本地视频文件',
                      textAlign: TextAlign.left,
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                  CupertinoSwitch(
                    value: deleteLocalFile,
                    onChanged: (value) {
                      setDialogState(() => deleteLocalFile = value);
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(deleteLocalFile),
              child: const Text('删除'),
            ),
          ],
        ),
      ),
    );
  }

  final colorScheme = Theme.of(context).colorScheme;
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('删除下载记录'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('确定删除「$title」？'),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('同时删除本地视频文件'),
              value: deleteLocalFile,
              onChanged: (value) {
                setDialogState(() => deleteLocalFile = value ?? false);
              },
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(deleteLocalFile),
            child: const Text('删除'),
          ),
        ],
      ),
    ),
  );
}
