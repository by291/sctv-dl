import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../watch_controller.dart';

/// Virtualized sliver rendering the `本期节目` episode list with contextual
/// batch-download multi-select.
///
/// Built with [SliverMainAxisGroup] + [SliverList.separated] so long broadcast
/// editions lazily build only visible rows, and each row subscribes strictly
/// to its own `contentId` for watch history and download status.
class EpisodesListSection extends StatelessWidget {
  /// Creates an [EpisodesListSection] sliver.
  const EpisodesListSection({
    super.key,
    required this.contents,
    required this.activeContentId,
    required this.isBatchSelecting,
    required this.selectedBatchIds,
    required this.allPlayableSelected,
    required this.hasPlayableItems,
    required this.onTapEpisode,
    required this.onLongPressPlayable,
    required this.onEnterBatchSelect,
    required this.onExitBatchSelect,
    required this.onToggleSelectAll,
  });

  /// Episodes/clips belonging to the active broadcast edition.
  final List<ProgrammeContent> contents;

  /// Identifier of the episode currently loaded in the player.
  final String? activeContentId;

  /// Whether contextual multi-select batch download mode is active.
  final bool isBatchSelecting;

  /// Playable `contentId`s currently checked for batch download.
  final Set<String> selectedBatchIds;

  /// Whether every playable episode is currently selected.
  final bool allPlayableSelected;

  /// Whether at least one episode in [contents] is playable.
  final bool hasPlayableItems;

  /// Invoked when a row is tapped (switches playback or toggles selection).
  final ValueChanged<int> onTapEpisode;

  /// Invoked on long-press of a playable row to enter multi-select mode or
  /// toggle selection when multi-select mode is already active.
  final ValueChanged<String> onLongPressPlayable;

  /// Invoked when the `批量下载` header button is tapped.
  final VoidCallback onEnterBatchSelect;

  /// Invoked when `取消` exits multi-select mode.
  final VoidCallback onExitBatchSelect;

  /// Invoked when `全选` / `取消全选` is tapped.
  final VoidCallback onToggleSelectAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    Widget buildCompactActionButton({
      required String label,
      required VoidCallback? onPressed,
    }) {
      if (isCupertino) {
        return CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          minimumSize: const Size(36, 36),
          onPressed: onPressed,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: onPressed != null
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      return TextButton(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          minimumSize: const Size(40, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: onPressed != null
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return SliverMainAxisGroup(
      key: const ValueKey<String>('watch-episodes-section'),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SctvSectionHeader(
                title: isBatchSelecting
                    ? '已选 ${selectedBatchIds.length} 项'
                    : '本期节目',
                count: (!isBatchSelecting && contents.isNotEmpty)
                    ? contents.length
                    : null,
                trailing: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: Alignment.centerRight,
                      children: <Widget>[
                        ...previousChildren,
                        ?currentChild,
                      ],
                    );
                  },
                  child: isBatchSelecting
                      ? Row(
                          key: const ValueKey<String>('episodes-header-batch'),
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            buildCompactActionButton(
                              label: allPlayableSelected ? '取消全选' : '全选',
                              onPressed:
                                  hasPlayableItems ? onToggleSelectAll : null,
                            ),
                            buildCompactActionButton(
                              label: '取消',
                              onPressed: onExitBatchSelect,
                            ),
                          ],
                        )
                      : hasPlayableItems
                          ? KeyedSubtree(
                              key: const ValueKey<String>(
                                'episodes-header-normal',
                              ),
                              child: buildCompactActionButton(
                                label: '批量下载',
                                onPressed: onEnterBatchSelect,
                              ),
                            )
                          : const SizedBox(
                              key: ValueKey<String>('episodes-header-empty'),
                              height: 36,
                            ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        if (contents.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: StateMessageView(
                icon: Icons.video_library_outlined,
                title: '本期暂无节目内容',
                compact: true,
              ),
            ),
          )
        else
          SliverList.separated(
            itemCount: contents.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final content = contents[index];
              return _EpisodeRow(
                key: ValueKey<String>('episode-row-${content.id}'),
                content: content,
                isPlaying: content.id == activeContentId,
                isBatchSelecting: isBatchSelecting,
                isSelected:
                    isBatchSelecting && selectedBatchIds.contains(content.id),
                onTap: () => onTapEpisode(index),
                onLongPress: content.playable
                    ? () {
                        HapticFeedback.mediumImpact();
                        onLongPressPlayable(content.id);
                      }
                    : null,
              );
            },
          ),
      ],
    );
  }
}

class _EpisodeRow extends ConsumerWidget {
  const _EpisodeRow({
    super.key,
    required this.content,
    required this.isPlaying,
    required this.isBatchSelecting,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final ProgrammeContent content;
  final bool isPlaying;
  final bool isBatchSelecting;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Scope history and download subscriptions strictly to this row's contentId
    // so 5s watch-history writes and active download ticks only rebuild the
    // single affected episode row.
    final history = ref.watch(watchHistoryForContentProvider(content.id));
    final downloadTask =
        ref.watch(watchDownloadTaskForContentProvider(content.id));

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final timestamp = content.pubTime?.trim().isNotEmpty == true
        ? content.pubTime!.trim()
        : formatEpisodeTimestamp(content.pubTime);
    final progress = (history != null && history.durationMs > 0)
        ? (history.positionMs / history.durationMs).clamp(0.0, 1.0)
        : null;

    final cardColor = isBatchSelecting && isSelected
        ? colorScheme.primaryContainer.withValues(alpha: 0.55)
        : isPlaying
            ? colorScheme.primaryContainer.withValues(alpha: 0.35)
            : colorScheme.surfaceContainerLow;

    final rowContent = Opacity(
      opacity: content.playable ? 1.0 : 0.52,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          // Only mount the batch-selection checkbox slot when multi-select is
          // active so normal scrolling incurs zero implicit animation overhead.
          if (isBatchSelecting)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: SizedBox(
                width: 28,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 140),
                  child: Icon(
                    key: ValueKey<String>(
                      !content.playable
                          ? 'disabled'
                          : isSelected
                              ? 'selected'
                              : 'unselected',
                    ),
                    !content.playable
                        ? Icons.remove_circle_outline_rounded
                        : isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: !content.playable
                        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.45)
                        : isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 104,
              child: Stack(
                children: <Widget>[
                  SctvPosterImage(
                    imageUrl: content.coverUrl,
                    fallbackSeed: content.id,
                    width: 104,
                    aspectRatio: 16 / 9,
                  ),
                  if (progress != null && progress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: ProgressOverlayBar(
                        progress: progress,
                        height: 3,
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
                  content.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w500,
                    color:
                        isPlaying ? colorScheme.primary : colorScheme.onSurface,
                    height: 1.32,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: _buildMetaRowChildren(
                    theme: theme,
                    colorScheme: colorScheme,
                    isDark: isDark,
                    timestamp: timestamp,
                    downloadTask: downloadTask,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!isBatchSelecting) {
      return AdaptivePressCard(
        borderRadius: BorderRadius.circular(12),
        color: cardColor,
        padding: const EdgeInsets.all(10),
        onTap: onTap,
        onLongPress: onLongPress,
        child: rowContent,
      );
    }

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: cardColor),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, animatedColor, child) {
        return AdaptivePressCard(
          borderRadius: BorderRadius.circular(12),
          color: animatedColor ?? cardColor,
          padding: const EdgeInsets.all(10),
          onTap: onTap,
          onLongPress: onLongPress,
          child: child!,
        );
      },
      child: rowContent,
    );
  }

  List<Widget> _buildMetaRowChildren({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required bool isDark,
    required String timestamp,
    required DownloadTaskRecord? downloadTask,
  }) {
    final items = <Widget>[];
    void addItem(Widget widget) {
      if (items.isNotEmpty) {
        items.add(const SizedBox(width: 8));
      }
      items.add(widget);
    }

    if (isPlaying) {
      addItem(
        _EpisodeStatusChip(
          label: '播放中',
          icon: Icons.graphic_eq_rounded,
          tint: colorScheme.primary,
          background: colorScheme.primaryContainer,
        ),
      );
    }
    if (!content.playable) {
      addItem(
        _EpisodeStatusChip(
          label: '暂无视频',
          icon: Icons.block_rounded,
          tint: colorScheme.onSurfaceVariant,
          background: colorScheme.surfaceContainerHigh,
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.completed) {
      addItem(
        _EpisodeStatusChip(
          label: '已下载',
          icon: Icons.check_circle_rounded,
          tint: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A),
          background: isDark
              ? const Color(0x2934D399)
              : const Color(0x1F16A34A),
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.downloading) {
      addItem(
        _EpisodeStatusChip(
          label: _downloadingLabel(downloadTask!),
          icon: Icons.downloading_rounded,
          tint: colorScheme.tertiary,
          background: colorScheme.tertiaryContainer,
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.queued) {
      addItem(
        _EpisodeStatusChip(
          label: '等待中',
          icon: Icons.schedule_rounded,
          tint: colorScheme.tertiary,
          background: colorScheme.tertiaryContainer,
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.paused) {
      addItem(
        _EpisodeStatusChip(
          label: '已暂停',
          icon: Icons.pause_circle_outline_rounded,
          tint: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
          background: isDark
              ? const Color(0x29FBBF24)
              : const Color(0x21D97706),
        ),
      );
    }
    if (timestamp.isNotEmpty) {
      addItem(
        Flexible(
          child: Text(
            timestamp,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ),
      );
    }
    return items;
  }

  static String _downloadingLabel(DownloadTaskRecord task) {
    if (task.totalBytes <= 0) {
      return '下载中';
    }
    final pct = ((task.downloadedBytes / task.totalBytes) * 100)
        .round()
        .clamp(0, 100);
    return '下载中 $pct%';
  }
}

class _EpisodeStatusChip extends StatelessWidget {
  const _EpisodeStatusChip({
    required this.label,
    required this.icon,
    required this.tint,
    required this.background,
  });

  final String label;
  final IconData icon;
  final Color tint;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 12, color: tint),
            const SizedBox(width: 3),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tint,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
