import 'dart:async';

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
                  duration: SctvMotion.normal,
                  switchInCurve: SctvMotion.standardCurve,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: Alignment.centerRight,
                      children: <Widget>[...previousChildren, ?currentChild],
                    );
                  },
                  child: isBatchSelecting
                      ? Row(
                          key: const ValueKey<String>('episodes-header-batch'),
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AdaptiveTextActionButton(
                              label: allPlayableSelected ? '取消全选' : '全选',
                              onPressed: hasPlayableItems
                                  ? onToggleSelectAll
                                  : null,
                            ),
                            AdaptiveTextActionButton(
                              label: '取消',
                              onPressed: onExitBatchSelect,
                            ),
                          ],
                        )
                      : hasPlayableItems
                      ? KeyedSubtree(
                          key: const ValueKey<String>('episodes-header-normal'),
                          child: AdaptiveTextActionButton(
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
                        unawaited(HapticFeedback.mediumImpact());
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
    final downloadTask = ref.watch(
      watchDownloadTaskForContentProvider(content.id),
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final timestamp = formatEpisodeTimestamp(content.pubTime);
    final progress = (history != null && history.durationMs > 0)
        ? computeWatchProgressFraction(
            positionMs: history.positionMs,
            durationMs: history.durationMs,
          )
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
                  duration: SctvMotion.fast,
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
                      child: ProgressOverlayBar(progress: progress, height: 3),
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
                    color: isPlaying
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                    height: 1.32,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: _buildMetaRowChildren(
                    theme: theme,
                    colorScheme: colorScheme,
                    extraColors: extraColors,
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
      duration: SctvMotion.fast,
      curve: SctvMotion.standardCurve,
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
    required SctvExtraColors extraColors,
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
        StatusPill(
          label: '播放中',
          icon: Icons.graphic_eq_rounded,
          foregroundColor: colorScheme.primary,
          backgroundColor: colorScheme.primaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        ),
      );
    }

    if (!content.playable) {
      addItem(
        StatusPill(
          label: '暂无视频',
          icon: Icons.block_rounded,
          foregroundColor: colorScheme.onSurfaceVariant,
          backgroundColor: colorScheme.surfaceContainerHigh,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.completed) {
      addItem(
        StatusPill(
          label: '已下载',
          icon: Icons.check_circle_rounded,
          foregroundColor: extraColors.statusSuccess,
          backgroundColor: extraColors.statusSuccess.withValues(alpha: 0.14),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.downloading) {
      addItem(
        StatusPill(
          label: _downloadingLabel(downloadTask!),
          icon: Icons.downloading_rounded,
          foregroundColor: colorScheme.tertiary,
          backgroundColor: colorScheme.tertiaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.queued) {
      addItem(
        StatusPill(
          label: '等待中',
          icon: Icons.schedule_rounded,
          foregroundColor: colorScheme.tertiary,
          backgroundColor: colorScheme.tertiaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        ),
      );
    } else if (downloadTask?.status == DownloadStatus.paused) {
      addItem(
        StatusPill(
          label: '已暂停',
          icon: Icons.pause_circle_outline_rounded,
          foregroundColor: extraColors.statusWarning,
          backgroundColor: extraColors.statusWarning.withValues(alpha: 0.14),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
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
    final pct = ((task.downloadedBytes / task.totalBytes) * 100).round().clamp(
      0,
      100,
    );
    return '下载中 $pct%';
  }
}
