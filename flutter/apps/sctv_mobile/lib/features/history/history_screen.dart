import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';

/// Reactive stream of watch history ordered most-recently-updated first.
final historyEntriesProvider =
    StreamProvider.autoDispose<List<WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll();
});

/// Level-2 watch history screen (`观看历史`) pushed solely from Home's
/// `继续观看 → 全部 ›`.
///
/// Displays reverse-chronological history with inline progress bars,
/// swipe-to-delete with Undo restoration, and confirmed bulk clearing.
class HistoryScreen extends ConsumerWidget {
  /// Creates a [HistoryScreen].
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(historyEntriesProvider);
    final entries = historyAsync.value;
    final hasEntries = entries != null && entries.isNotEmpty;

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

    return Scaffold(
      body: Column(
        children: <Widget>[
          _HistoryTopBar(
            showClear: hasEntries,
            onBack: () {
              if (context.canPop()) {
                context.pop();
              }
            },
            onTapClear: handleClearAll,
          ),
          Expanded(
            child: historyAsync.when(
              loading: () => Center(
                child: isCupertinoPlatform(context)
                    ? const CupertinoActivityIndicator()
                    : const CircularProgressIndicator(),
              ),
              error: (_, _) => StateMessageView(
                icon: isCupertinoPlatform(context)
                    ? CupertinoIcons.exclamationmark_circle
                    : Icons.error_outline_rounded,
                title: '无法加载观看历史',
                message: '请稍后重试。',
                actionLabel: '重试',
                onAction: () => ref.invalidate(historyEntriesProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return StateMessageView(
                    icon: isCupertinoPlatform(context)
                        ? CupertinoIcons.clock
                        : Icons.history_rounded,
                    title: '暂无观看历史',
                    message: '观看过的节目会记录在这里，方便随时继续观看。',
                  );
                }

                final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

                return ListView.separated(
                  physics: adaptiveScrollPhysics(context),
                  padding: EdgeInsets.fromLTRB(16, 8, 16, bottomClearance),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final entry = items[index];
                    return _HistorySwipeTile(
                      entry: entry,
                      onTap: () => context.push(
                        SctvRoutes.watch(
                          programmeId: entry.programmeId,
                          dateId: entry.dateId,
                          videoId: entry.contentId,
                        ),
                      ),
                      onDismissed: () {
                        // Capture repository before Undo fires so restoring works
                        // even if this widget subtree rebuilds or unmounts.
                        final historyRepo =
                            ref.read(watchHistoryRepositoryProvider);
                        unawaited(historyRepo.remove(entry.contentId));
                        showAdaptiveFeedback(
                          context,
                          message: '已删除观看记录',
                          actionLabel: '撤销',
                          onAction: () {
                            unawaited(historyRepo.upsert(entry));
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

class _HistoryTopBar extends StatelessWidget {
  const _HistoryTopBar({
    required this.showClear,
    required this.onBack,
    required this.onTapClear,
  });

  final bool showClear;
  final VoidCallback onBack;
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
        padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
        child: Row(
          children: <Widget>[
            if (isCupertino)
              Semantics(
                button: true,
                label: '返回',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(40, 40),
                  onPressed: onBack,
                  child: Icon(
                    CupertinoIcons.back,
                    color: colorScheme.onSurface,
                  ),
                ),
              )
            else
              IconButton(
                tooltip: '返回',
                onPressed: onBack,
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: colorScheme.onSurface,
                ),
              ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                '观看历史',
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

class _HistorySwipeTile extends StatelessWidget {
  const _HistorySwipeTile({
    required this.entry,
    required this.onTap,
    required this.onDismissed,
  });

  final WatchHistoryEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);
    final progressInfo = _buildProgressInfo(entry);

    final date = entry.broadcastDate?.trim();
    final metaLine = (date != null && date.isNotEmpty)
        ? '${entry.programmeName} · $date'
        : entry.programmeName;

    return Dismissible(
      key: ValueKey<String>('history-dismiss-${entry.contentId}'),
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
              '删除',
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

final class _HistoryProgressInfo {
  const _HistoryProgressInfo({
    required this.fraction,
    required this.label,
    required this.isCompleted,
  });

  final double fraction;
  final String label;
  final bool isCompleted;
}

_HistoryProgressInfo? _buildProgressInfo(WatchHistoryEntry entry) {
  if (entry.durationMs <= 0) {
    return null;
  }

  final safePosition = entry.positionMs < 0 ? 0 : entry.positionMs;
  final isCompleted = safePosition >= entry.durationMs ||
      safePosition >= (entry.durationMs * 0.95).round();
  if (isCompleted) {
    return const _HistoryProgressInfo(
      fraction: 1.0,
      label: '已看完',
      isCompleted: true,
    );
  }

  final fraction = (safePosition / entry.durationMs).clamp(0.0, 1.0);
  return _HistoryProgressInfo(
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
