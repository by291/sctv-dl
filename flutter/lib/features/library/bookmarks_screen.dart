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

/// Single-pass `contentId -> WatchHistoryEntry` lookup derived from canonical
/// [watchHistoryListProvider] so each bookmark tile subscribes only to its own
/// progress updates without opening duplicate database streams.
final bookmarksWatchHistoryMapProvider =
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

/// Single-video bookmarks tab (`我的收藏`).
///
/// Supports swipe-to-unbookmark with Undo preserving the original
/// `savedAtEpochMs`, confirmed bulk clearing, and linked watch progress bars.
class BookmarksScreen extends ConsumerWidget {
  /// Creates a [BookmarksScreen].
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarksAsync = ref.watch(savedVideosListProvider);
    final isCupertino = isCupertinoPlatform(context);

    Future<void> handleClearAll() async {
      final confirmed = await showAdaptiveConfirmDialog(
        context,
        title: '清空我的收藏',
        message: '将移除全部收藏视频，此操作无法撤销。',
        confirmLabel: '清空',
        destructive: true,
      );
      if (!confirmed || !context.mounted) {
        return;
      }

      await ref.read(savedVideoRepositoryProvider).clearAll();
      if (context.mounted) {
        showAdaptiveFeedback(context, message: '已清空我的收藏');
      }
    }

    return LibraryListScaffold<SavedVideoEntry>(
      title: '我的收藏',
      entriesAsync: bookmarksAsync,
      emptyIcon: isCupertino
          ? CupertinoIcons.bookmark
          : Icons.bookmark_border_rounded,
      emptyTitle: '暂无收藏视频',
      emptyMessage: '在播放页点击收藏按钮，即可保存视频方便随时回看。',
      errorIcon: isCupertino
          ? CupertinoIcons.exclamationmark_circle
          : Icons.error_outline_rounded,
      errorTitle: '无法加载收藏列表',
      onRetry: () => ref.invalidate(savedVideosListProvider),
      onClearAll: () => unawaited(handleClearAll()),
      itemBuilder: (context, entry) => _BookmarkTile(
        entry: entry,
        onTap: () => context.push(
          SctvRoutes.watch(
            programmeId: entry.programmeId,
            dateId: entry.dateId,
            videoId: entry.contentId,
          ),
        ),
        onDismissed: () {
          // Capture repository before showing Undo so restoring works even if
          // this widget subtree rebuilds or unmounts.
          final savedRepo = ref.read(savedVideoRepositoryProvider);
          unawaited(savedRepo.remove(entry.contentId));
          showAdaptiveFeedback(
            context,
            message: '已取消收藏',
            actionLabel: '撤销',
            onAction: () => unawaited(savedRepo.save(entry)),
          );
        },
      ),
    );
  }
}

class _BookmarkTile extends ConsumerWidget {
  const _BookmarkTile({
    required this.entry,
    required this.onTap,
    required this.onDismissed,
  });

  final SavedVideoEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyEntry = ref.watch(
      bookmarksWatchHistoryMapProvider.select((map) => map[entry.contentId]),
    );
    final progress = buildWatchProgressDisplay(
      historyEntry,
      includeUnknownDurationPosition: true,
    );

    final title = entry.title.trim().isNotEmpty
        ? entry.title.trim()
        : entry.programmeName;
    final programmeName = entry.programmeName.trim();
    final date = entry.broadcastDate?.trim();
    final metaLine = <String>[
      if (programmeName.isNotEmpty) programmeName,
      if (date != null && date.isNotEmpty) date,
    ].join(' · ');

    return SwipeToDeleteTile(
      dismissKey: ValueKey<String>('bookmark-dismiss-${entry.contentId}'),
      actionLabel: '取消收藏',
      onDismissed: onDismissed,
      child: MediaEntryTile(
        title: title,
        subtitle: metaLine,
        coverUrl: entry.coverUrl,
        progressFraction: progress?.fraction,
        statusLabel: progress?.label,
        statusHighlighted: progress?.isCompleted ?? false,
        thumbnailWidth: 128,
        onTap: onTap,
      ),
    );
  }
}
