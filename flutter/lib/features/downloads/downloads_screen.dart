import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'downloads_controller.dart';
import 'widgets/active_download_card.dart';
import 'widgets/completed_download_card.dart';

export 'downloads_controller.dart';

@immutable
final class _DownloadsHeaderSummary {
  const _DownloadsHeaderSummary({
    required this.isLoading,
    required this.hasError,
    required this.activeCount,
    required this.completedCount,
    required this.activeIds,
    required this.hasRunningOrQueued,
    required this.hasPaused,
    required this.completedTasks,
  });

  final bool isLoading;
  final bool hasError;
  final int activeCount;
  final int completedCount;
  final List<String> activeIds;
  final bool hasRunningOrQueued;
  final bool hasPaused;
  final List<DownloadTaskRecord> completedTasks;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DownloadsHeaderSummary &&
          other.isLoading == isLoading &&
          other.hasError == hasError &&
          other.activeCount == activeCount &&
          other.completedCount == completedCount &&
          listEquals(other.activeIds, activeIds) &&
          other.hasRunningOrQueued == hasRunningOrQueued &&
          other.hasPaused == hasPaused &&
          listEquals(other.completedTasks, completedTasks);

  @override
  int get hashCode => Object.hash(
    isLoading,
    hasError,
    activeCount,
    completedCount,
    Object.hashAll(activeIds),
    hasRunningOrQueued,
    hasPaused,
    Object.hashAll(completedTasks),
  );
}

/// Offline downloads manager (`下载`) with adaptive segmented switching between
/// `正在下载` and `已完成`, queue controls, share / iOS Save-to-Photos actions,
/// and resilient verification of externally removed local files via
/// [LocalFileAvailabilityStore].
class DownloadsScreen extends ConsumerStatefulWidget {
  /// Creates a [DownloadsScreen].
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  DownloadsTab _selectedTab = DownloadsTab.active;
  late final AppLifecycleListener _lifecycleListener;
  late final ProviderSubscription<CompletedTasksSnapshot>
  _completedSubscription;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        // Re-verify completed files when returning from Files or Photos apps.
        unawaited(
          ref
              .read(downloadsControllerProvider)
              .verifyCompletedTasks(forceRecheck: true),
        );
      },
    );

    // Subscribe strictly to completed-task mutations so active 500ms download
    // progress ticks never schedule redundant filesystem existence checks.
    _completedSubscription = ref.listenManual<CompletedTasksSnapshot>(
      completedDownloadsSnapshotProvider,
      (_, next) {
        if (next.tasks.isNotEmpty) {
          unawaited(
            ref.read(downloadsControllerProvider).verifyCompletedTasks(),
          );
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _completedSubscription.close();
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _handleShare(
    DownloadTaskRecord task, {
    Rect? sharePositionOrigin,
  }) async {
    final error = await ref
        .read(downloadsControllerProvider)
        .shareTask(task, sharePositionOrigin: sharePositionOrigin);
    if (error != null && mounted) {
      showAdaptiveFeedback(context, message: error);
    }
  }

  Future<void> _handleSaveToPhotos(DownloadTaskRecord task) async {
    final message = await ref
        .read(downloadsControllerProvider)
        .saveToPhotos(task);
    if (mounted) {
      showAdaptiveFeedback(context, message: message);
    }
  }

  Future<void> _handleDeleteCompleted(DownloadTaskRecord task) async {
    final result = await showAdaptiveConfirmDialogWithToggle(
      context,
      title: '删除下载记录',
      message: '确定删除「${task.title}」？',
      toggleLabel: '同时删除本地视频文件',
      confirmLabel: '删除',
      initialToggleValue: true,
      destructive: true,
    );
    if (!result.confirmed || !mounted) {
      return;
    }

    await ref
        .read(downloadsControllerProvider)
        .deleteCompleted(task, deleteLocalFile: result.toggleValue);
    if (mounted) {
      showAdaptiveFeedback(
        context,
        message: result.toggleValue ? '已删除记录及本地文件' : '已移除下载记录',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Select structural metadata and active contentIds so high-frequency byte
    // ticks rebuild only the individual _ActiveDownloadCardHost rather than
    // the entire DownloadsScreen scaffold or completed tab.
    final summary = ref.watch(
      downloadsPartitionedProvider.select((asyncPartitioned) {
        return asyncPartitioned.when(
          loading: () => const _DownloadsHeaderSummary(
            isLoading: true,
            hasError: false,
            activeCount: 0,
            completedCount: 0,
            activeIds: <String>[],
            hasRunningOrQueued: false,
            hasPaused: false,
            completedTasks: <DownloadTaskRecord>[],
          ),
          error: (_, _) => const _DownloadsHeaderSummary(
            isLoading: false,
            hasError: true,
            activeCount: 0,
            completedCount: 0,
            activeIds: <String>[],
            hasRunningOrQueued: false,
            hasPaused: false,
            completedTasks: <DownloadTaskRecord>[],
          ),
          data: (partitioned) {
            final active = partitioned.active;
            return _DownloadsHeaderSummary(
              isLoading: false,
              hasError: false,
              activeCount: active.length,
              completedCount: partitioned.completed.length,
              activeIds: active
                  .map((task) => task.contentId)
                  .toList(growable: false),
              hasRunningOrQueued: active.any(
                (task) =>
                    task.status == DownloadStatus.queued ||
                    task.status == DownloadStatus.downloading,
              ),
              hasPaused: active.any(
                (task) => task.status == DownloadStatus.paused,
              ),
              completedTasks: partitioned.completed,
            );
          },
        );
      }),
    );

    final isCupertino = isCupertinoPlatform(context);
    final controller = ref.read(downloadsControllerProvider);

    return Scaffold(
      body: Column(
        children: <Widget>[
          AdaptiveTopBar(
            title: '下载管理',
            trailing: isCupertino
                ? CupertinoButton(
                    padding: const EdgeInsets.all(6),
                    minimumSize: const Size(36, 36),
                    onPressed: () => unawaited(
                      controller.verifyCompletedTasks(forceRecheck: true),
                    ),
                    child: Icon(
                      CupertinoIcons.refresh,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  )
                : IconButton(
                    tooltip: '刷新状态',
                    onPressed: () => unawaited(
                      controller.verifyCompletedTasks(forceRecheck: true),
                    ),
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
            bottom: AdaptiveSegmentedControl<DownloadsTab>(
              selected: _selectedTab,
              segments: <DownloadsTab, String>{
                DownloadsTab.active: summary.activeCount > 0
                    ? '正在下载 (${summary.activeCount})'
                    : '正在下载',
                DownloadsTab.completed: summary.completedCount > 0
                    ? '已完成 (${summary.completedCount})'
                    : '已完成',
              },
              onChanged: (tab) => setState(() => _selectedTab = tab),
            ),
          ),
          Expanded(
            child: summary.isLoading
                ? const Center(child: CircularProgressIndicator.adaptive())
                : summary.hasError
                ? StateMessageView(
                    icon: isCupertino
                        ? CupertinoIcons.exclamationmark_circle
                        : Icons.error_outline_rounded,
                    title: '无法加载下载列表',
                    message: '请稍后重试。',
                    actionLabel: '重试',
                    onAction: () => ref.invalidate(downloadTasksListProvider),
                  )
                : _selectedTab == DownloadsTab.active
                ? _buildActiveList(context: context, summary: summary)
                : _buildCompletedList(
                    context: context,
                    tasks: summary.completedTasks,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveList({
    required BuildContext context,
    required _DownloadsHeaderSummary summary,
  }) {
    if (summary.activeIds.isEmpty) {
      return StateMessageView(
        icon: isCupertinoPlatform(context)
            ? CupertinoIcons.arrow_down_circle
            : Icons.download_for_offline_outlined,
        title: '暂无正在下载的任务',
        message: '在播放页点击下载按钮，或长按剧集进行批量下载。',
      );
    }

    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;
    final controller = ref.read(downloadsControllerProvider);

    return ListView.separated(
      physics: adaptiveScrollPhysics(context),
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      itemCount: summary.activeIds.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return SctvSectionHeader(
            title: '下载队列',
            count: summary.activeCount,
            trailing: (summary.hasRunningOrQueued || summary.hasPaused)
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (summary.hasRunningOrQueued)
                        AdaptiveTextActionButton(
                          label: '全部暂停',
                          onPressed: () => unawaited(controller.pauseAll()),
                        ),
                      if (summary.hasPaused)
                        AdaptiveTextActionButton(
                          label: '全部继续',
                          onPressed: () => unawaited(controller.resumeAll()),
                        ),
                    ],
                  )
                : null,
          );
        }

        final contentId = summary.activeIds[index - 1];
        return _ActiveDownloadCardHost(
          key: ValueKey<String>('active-download-host-$contentId'),
          contentId: contentId,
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
    final availabilitySnapshot = ref.watch(downloadsAvailabilityProvider).value;
    final controller = ref.read(downloadsControllerProvider);

    return AdaptiveRefreshScrollView(
      onRefresh: () => controller.verifyCompletedTasks(forceRecheck: true),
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
              final fileExists = controller.isFileAvailable(
                task,
                availabilitySnapshot,
              );

              return CompletedDownloadTaskCard(
                task: task,
                fileExists: fileExists,
                onPlayOffline: () => context.push(
                  SctvRoutes.watch(
                    programmeId: task.programmeId,
                    offlineContentId: task.contentId,
                  ),
                ),
                onRetryMissing: () => unawaited(controller.retryTask(task)),
                onShare: (origin) =>
                    unawaited(_handleShare(task, sharePositionOrigin: origin)),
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

class _ActiveDownloadCardHost extends ConsumerWidget {
  const _ActiveDownloadCardHost({super.key, required this.contentId});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(activeDownloadTaskByIdProvider(contentId));
    if (task == null) {
      return const SizedBox.shrink();
    }

    final controller = ref.read(downloadsControllerProvider);
    return ActiveDownloadTaskCard(
      task: task,
      onPause: () => unawaited(controller.pauseTask(task.contentId)),
      onResume: () => unawaited(controller.resumeTask(task.contentId)),
      onRetry: () => unawaited(controller.retryTask(task)),
      onCancel: () => unawaited(controller.cancelOrRemoveTask(task)),
    );
  }
}
