import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';

/// Reactive stream of saved single-video bookmarks ordered most-recently-saved first.
final bookmarksListProvider =
    StreamProvider.autoDispose<List<SavedVideoEntry>>((ref) {
  return ref.watch(savedVideoRepositoryProvider).watchAll();
});

/// Reactive stream of watch history used solely to render linked playback progress
/// bars on bookmarked cards.
final bookmarksWatchHistoryProvider =
    StreamProvider.autoDispose<List<WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll();
});

/// Single-video bookmarks tab (`我的收藏`).
///
/// Intentionally omits any top-bar history shortcut per design guidelines.
/// Supports swipe-to-unbookmark with Undo preserving the original `savedAtEpochMs`,
/// confirmed bulk clearing, and linked watch progress indicators.
class BookmarksScreen extends ConsumerWidget {
  /// Creates a [BookmarksScreen].
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarksAsync = ref.watch(bookmarksListProvider);
    final historyEntries =
        ref.watch(bookmarksWatchHistoryProvider).value ??
        const <WatchHistoryEntry>[];
    final historyByContentId = <String, WatchHistoryEntry>{
      for (final entry in historyEntries) entry.contentId: entry,
    };

    final bookmarks = bookmarksAsync.value;
    final hasBookmarks = bookmarks != null && bookmarks.isNotEmpty;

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

    return Scaffold(
      body: Column(
        children: <Widget>[
          _BookmarksTopBar(
            showClear: hasBookmarks,
            onTapClear: handleClearAll,
          ),
          Expanded(
            child: bookmarksAsync.when(
              loading: () => Center(
                child: isCupertinoPlatform(context)
                    ? const CupertinoActivityIndicator()
                    : const CircularProgressIndicator(),
              ),
              error: (_, _) => StateMessageView(
                icon: isCupertinoPlatform(context)
                    ? CupertinoIcons.exclamationmark_circle
                    : Icons.error_outline_rounded,
                title: '无法加载收藏列表',
                message: '请稍后重试。',
                actionLabel: '重试',
                onAction: () => ref.invalidate(bookmarksListProvider),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return StateMessageView(
                    icon: isCupertinoPlatform(context)
                        ? CupertinoIcons.bookmark
                        : Icons.bookmark_border_rounded,
                    title: '暂无收藏视频',
                    message: '在播放页点击收藏按钮，即可保存视频方便随时回看。',
                  );
                }

                // Clear iOS's frosted extendBody CupertinoTabBar.
                final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

                return ListView.separated(
                  physics: adaptiveScrollPhysics(context),
                  padding: EdgeInsets.fromLTRB(16, 8, 16, bottomClearance),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final linkedHistory = historyByContentId[entry.contentId];

                    return _BookmarkSwipeTile(
                      entry: entry,
                      historyEntry: linkedHistory,
                      onTap: () => context.push(
                        SctvRoutes.watch(
                          programmeId: entry.programmeId,
                          dateId: entry.dateId,
                          videoId: entry.contentId,
                        ),
                      ),
                      onDismissed: () {
                        // Capture repository before showing Undo so restoring works
                        // even if this widget subtree rebuilds or unmounts.
                        final savedRepo = ref.read(savedVideoRepositoryProvider);
                        unawaited(savedRepo.remove(entry.contentId));
                        showAdaptiveFeedback(
                          context,
                          message: '已取消收藏',
                          actionLabel: '撤销',
                          onAction: () {
                            unawaited(savedRepo.save(entry));
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BookmarksTopBar extends StatelessWidget {
  const _BookmarksTopBar({
    required this.showClear,
    required this.onTapClear,
  });

  final bool showClear;
  final VoidCallback onTapClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '我的收藏',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (showClear)
              if (isCupertino)
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(44, 36),
                  onPressed: onTapClear,
                  child: Text(
                    '清空',
                    style: TextStyle(
                      color: colorScheme.error,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                )
              else
                TextButton(
                  onPressed: onTapClear,
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  child: const Text('清空'),
                ),
          ],
        ),
      ),
    );
  }
}

class _BookmarkSwipeTile extends StatelessWidget {
  const _BookmarkSwipeTile({
    required this.entry,
    required this.historyEntry,
    required this.onTap,
    required this.onDismissed,
  });

  final SavedVideoEntry entry;
  final WatchHistoryEntry? historyEntry;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);
    final progressInfo = _buildWatchProgressInfo(historyEntry);

    final date = entry.broadcastDate?.trim();
    final metaLine = (date != null && date.isNotEmpty)
        ? '${entry.programmeName} · $date'
        : entry.programmeName;

    return Dismissible(
      key: ValueKey<String>('bookmark-dismiss-${entry.contentId}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: colorScheme.error,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              isCupertino ? CupertinoIcons.trash : Icons.delete_outline_rounded,
              size: 18,
              color: colorScheme.onError,
            ),
            const SizedBox(width: 6),
            Text(
              '取消收藏',
              style: TextStyle(
                color: colorScheme.onError,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) => onDismissed(),
      child: AdaptivePressCard(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        color: theme.cardColor,
        padding: const EdgeInsets.all(10),
        semanticLabel: '${entry.title}，$metaLine',
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 132,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Stack(
                  children: <Widget>[
                    SctvPosterImage(
                      imageUrl: entry.coverUrl,
                      fallbackSeed: entry.programmeId,
                      fallbackLabel: entry.programmeName,
                      width: 132,
                      aspectRatio: 16 / 9,
                    ),
                    if (progressInfo != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ProgressOverlayBar(progress: progressInfo.fraction),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    metaLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  if (progressInfo != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      progressInfo.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: progressInfo.isCompleted
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: progressInfo.isCompleted
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _WatchProgressInfo {
  const _WatchProgressInfo({
    required this.fraction,
    required this.label,
    required this.isCompleted,
  });

  final double fraction;
  final String label;
  final bool isCompleted;
}

_WatchProgressInfo? _buildWatchProgressInfo(WatchHistoryEntry? entry) {
  if (entry == null || entry.durationMs <= 0) {
    return null;
  }

  final safePosition = entry.positionMs < 0 ? 0 : entry.positionMs;
  final isCompleted = safePosition >= entry.durationMs ||
      safePosition >= (entry.durationMs * 0.95).round();
  if (isCompleted) {
    return const _WatchProgressInfo(
      fraction: 1.0,
      label: '已看完',
      isCompleted: true,
    );
  }

  final fraction = (safePosition / entry.durationMs).clamp(0.0, 1.0);
  return _WatchProgressInfo(
    fraction: fraction,
    label:
        '${_formatDurationMs(safePosition)} / ${_formatDurationMs(entry.durationMs)}',
    isCompleted: false,
  );
}

String _formatDurationMs(int ms) {
  final totalSeconds = ms ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}
