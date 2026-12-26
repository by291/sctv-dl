import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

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

/// Reactive map of `contentId -> WatchHistoryEntry` shared by bookmark rows so
/// each card selects only its own entry and 5-second playback updates never
/// rebuild `BookmarksScreen` or unrelated rows.
final bookmarksWatchHistoryMapProvider =
    Provider.autoDispose<Map<String, WatchHistoryEntry>>((ref) {
  final entries =
      ref.watch(bookmarksWatchHistoryProvider).value ?? const <WatchHistoryEntry>[];
  if (entries.isEmpty) {
    return const <String, WatchHistoryEntry>{};
  }
  return Map<String, WatchHistoryEntry>.unmodifiable(<String, WatchHistoryEntry>{
    for (final entry in entries) entry.contentId: entry,
  });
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
                  padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final entry = entries[index];

                    return _BookmarkSwipeTile(
                      entry: entry,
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
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
        child: SizedBox(
          height: 48,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '我的收藏',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    height: 26 / 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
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
                        color: colorScheme.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  )
                else
                  TextButton(
                    onPressed: onTapClear,
                    child: const Text('清空'),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookmarkSwipeTile extends ConsumerWidget {
  const _BookmarkSwipeTile({
    required this.entry,
    required this.onTap,
    required this.onDismissed,
  });

  final SavedVideoEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Scope history lookup to this tile's contentId so 5-second watch-history
    // writes only touch the single matching bookmarked item (if present).
    final historyEntry = ref.watch(
      bookmarksWatchHistoryMapProvider.select((map) => map[entry.contentId]),
    );
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);
    final progressInfo = _buildWatchProgressInfo(historyEntry);

    final title = entry.title.trim().isNotEmpty
        ? entry.title.trim()
        : entry.programmeName;
    final programmeName = entry.programmeName.trim();
    final date = entry.broadcastDate?.trim();
    final metaLine = <String>[
      if (programmeName.isNotEmpty) programmeName,
      if (date != null && date.isNotEmpty) date,
    ].join(' · ');

    final progressColor = progressInfo?.isCompleted == true
        ? extraColors.statusSuccess
        : colorScheme.primary;

    return Dismissible(
      key: ValueKey<String>('bookmark-dismiss-${entry.contentId}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(
          isCupertino
              ? CupertinoIcons.bookmark_fill
              : Icons.bookmark_remove_rounded,
          size: 22,
          color: colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => onDismissed(),
      child: AdaptivePressCard(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        color: theme.cardColor,
        border: BorderSide(color: extraColors.borderSubtle, width: 1),
        padding: const EdgeInsets.all(12),
        semanticLabel: metaLine.isNotEmpty ? '$title，$metaLine' : title,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 128,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  children: <Widget>[
                    SctvPosterImage(
                      imageUrl: entry.coverUrl,
                      fallbackSeed: entry.programmeId,
                      fallbackLabel: entry.programmeName,
                      width: 128,
                      aspectRatio: 16 / 9,
                    ),
                    if (progressInfo != null && progressInfo.fraction > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ProgressOverlayBar(
                          progress: progressInfo.fraction,
                          height: 3,
                          trackColor: Colors.black.withValues(alpha: 0.45),
                          fillColor: progressColor,
                        ),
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
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (metaLine.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      metaLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        height: 17 / 12,
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                  if (progressInfo != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      progressInfo.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        height: 16 / 12,
                        color: progressColor,
                        fontWeight: FontWeight.w500,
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
  if (entry == null) {
    return null;
  }

  final safePosition = entry.positionMs < 0 ? 0 : entry.positionMs;
  if (entry.durationMs > 0) {
    final isCompleted = safePosition >= entry.durationMs ||
        safePosition >= (entry.durationMs * 0.95).round();
    if (isCompleted) {
      return const _WatchProgressInfo(
        fraction: 1.0,
        label: '已看完',
        isCompleted: true,
      );
    }
    if (safePosition <= 0) {
      return null;
    }
    final fraction = (safePosition / entry.durationMs).clamp(0.0, 1.0);
    return _WatchProgressInfo(
      fraction: fraction,
      label:
          '${_formatDurationMs(safePosition)} / ${_formatDurationMs(entry.durationMs)}',
      isCompleted: false,
    );
  }

  if (safePosition > 0) {
    return _WatchProgressInfo(
      fraction: 0.0,
      label: '已观看 ${_formatDurationMs(safePosition)}',
      isCompleted: false,
    );
  }

  return null;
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
