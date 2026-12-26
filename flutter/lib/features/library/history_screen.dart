import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'library_list_scaffold.dart';

/// Level-2 watch history screen (`观看历史`) pushed from Home's `继续观看 → 全部 ›`.
///
/// Displays reverse-chronological history with uniform 95% completion badges,
/// swipe-to-delete with Undo restoration, and confirmed bulk clearing.
class HistoryScreen extends ConsumerWidget {
  /// Creates a [HistoryScreen].
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(watchHistoryListProvider);
    final isCupertino = isCupertinoPlatform(context);

    Future<void> handleClearAll() async {
      final confirmed = await showAdaptiveConfirmDialog(
        context,
        title: '清空观看历史',
        message: '将清除全部观看记录，此操作无法撤销。',
        confirmLabel: '清空',
        destructive: true,
      );
      if (!confirmed || !context.mounted) {
        return;
      }

      await ref.read(watchHistoryRepositoryProvider).clearAll();
      if (context.mounted) {
        showAdaptiveFeedback(context, message: '已清空观看历史');
      }
    }

    return LibraryListScaffold<WatchHistoryEntry>(
      title: '观看历史',
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        }
      },
      destructiveClearButton: true,
      horizontalPadding: 12,
      entriesAsync: historyAsync,
      emptyIcon: isCupertino ? CupertinoIcons.clock : Icons.history_rounded,
      emptyTitle: '暂无观看历史',
      emptyMessage: '观看过的节目会记录在这里，方便随时继续观看。',
      errorIcon: isCupertino
          ? CupertinoIcons.exclamationmark_circle
          : Icons.error_outline_rounded,
      errorTitle: '无法加载观看历史',
      onRetry: () => ref.invalidate(watchHistoryListProvider),
      onClearAll: () => unawaited(handleClearAll()),
      itemBuilder: (context, entry) {
        final progress = buildWatchProgressDisplay(entry);
        final date = entry.broadcastDate?.trim();
        final metaLine = (date != null && date.isNotEmpty)
            ? '${entry.programmeName} · $date'
            : entry.programmeName;

        return SwipeToDeleteTile(
          dismissKey: ValueKey<String>('history-dismiss-${entry.contentId}'),
          onDismissed: () {
            // Capture repository before Undo fires so restoring works even if
            // this widget subtree rebuilds or unmounts.
            final historyRepo = ref.read(watchHistoryRepositoryProvider);
            unawaited(historyRepo.remove(entry.contentId));
            showAdaptiveFeedback(
              context,
              message: '已删除观看记录',
              actionLabel: '撤销',
              onAction: () => unawaited(historyRepo.upsert(entry)),
            );
          },
          child: MediaEntryTile(
            title: entry.title,
            subtitle: metaLine,
            coverUrl: entry.coverUrl,
            progressFraction: progress?.fraction,
            statusLabel: progress?.label,
            statusHighlighted: progress?.isCompleted ?? false,
            thumbnailWidth: 120,
            onTap: () => context.push(
              SctvRoutes.watch(
                programmeId: entry.programmeId,
                dateId: entry.dateId,
                videoId: entry.contentId,
              ),
            ),
          ),
        );
      },
    );
  }
}
