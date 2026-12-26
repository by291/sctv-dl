import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../watch_controller.dart';

/// Clean `本期节目` episode list with contextual batch-download multi-select.
///
/// Episode rows intentionally omit hover buttons and bookmark icons; only the
/// 16:9 poster, crimson playing indicator, `pubTime` + watch progress bar, and
/// trailing download state icon/ring are rendered.
class EpisodesListSection extends StatelessWidget {
  /// Creates an [EpisodesListSection].
  const EpisodesListSection({
    super.key,
    required this.contents,
    required this.activeContentId,
    required this.historyByContentId,
    required this.downloadTasksByContentId,
    required this.isBatchSelecting,
    required this.selectedBatchIds,
    required this.allPlayableSelected,
    required this.hasPlayableItems,
    required this.onTapEpisode,
    required this.onLongPressPlayable,
    required this.onEnterBatchSelect,
    required this.onExitBatchSelect,
    required this.onToggleSelectAll,
    required this.onTapRowDownload,
  });

  /// Episodes/clips belonging to the active broadcast edition.
  final List<ProgrammeContent> contents;

  /// Identifier of the episode currently loaded in the player.
  final String? activeContentId;

  /// Watch progress lookup keyed by `contentId`.
  final Map<String, WatchHistoryEntry> historyByContentId;

  /// Live download task lookup keyed by `contentId`.
  final Map<String, DownloadTaskRecord> downloadTasksByContentId;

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

  /// Invoked when a row's trailing download icon is tapped.
  final ValueChanged<int> onTapRowDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    return Column(
      key: const ValueKey<String>('watch-episodes-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              isBatchSelecting ? '已选 ${selectedBatchIds.length} 项' : '本期节目',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (!isBatchSelecting && contents.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                '${contents.length} 条',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const Spacer(),
            if (isBatchSelecting) ...<Widget>[
              TextButton(
                onPressed: hasPlayableItems ? onToggleSelectAll : null,
                child: Text(allPlayableSelected ? '取消全选' : '全选'),
              ),
              TextButton(
                onPressed: onExitBatchSelect,
                child: const Text('取消'),
              ),
            ] else if (hasPlayableItems)
              TextButton.icon(
                onPressed: onEnterBatchSelect,
                icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                label: const Text('批量下载'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (contents.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: StateMessageView(
              icon: Icons.video_library_outlined,
              title: '本期暂无节目内容',
            ),
          )
        else
          for (var i = 0; i < contents.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                indent: isBatchSelecting ? 36 : 0,
                color: extraColors.dividerHairline,
              ),
            _EpisodeRow(
              key: ValueKey<String>('episode-row-${contents[i].id}'),
              content: contents[i],
              isPlaying: contents[i].id == activeContentId,
              history: historyByContentId[contents[i].id],
              downloadTask: downloadTasksByContentId[contents[i].id],
              isBatchSelecting: isBatchSelecting,
              isSelected: selectedBatchIds.contains(contents[i].id),
              onTap: () => onTapEpisode(i),
              onLongPress: contents[i].playable
                  ? () {
                      HapticFeedback.mediumImpact();
                      onLongPressPlayable(contents[i].id);
                    }
                  : null,
              onTapDownload: () => onTapRowDownload(i),
            ),
          ],
      ],
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    super.key,
    required this.content,
    required this.isPlaying,
    required this.history,
    required this.downloadTask,
    required this.isBatchSelecting,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.onTapDownload,
  });

  final ProgrammeContent content;
  final bool isPlaying;
  final WatchHistoryEntry? history;
  final DownloadTaskRecord? downloadTask;
  final bool isBatchSelecting;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onTapDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final timestamp = formatEpisodeTimestamp(content.pubTime);
    final progress = (history != null && history!.durationMs > 0)
        ? (history!.positionMs / history!.durationMs).clamp(0.0, 1.0)
        : null;

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(10),
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.35)
          : isPlaying
              ? colorScheme.primaryContainer.withValues(alpha: 0.18)
              : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Opacity(
        opacity: content.playable ? 1.0 : 0.56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (isBatchSelecting) ...<Widget>[
              SizedBox(
                width: 28,
                child: Icon(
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
              const SizedBox(width: 6),
            ],
            Stack(
              children: <Widget>[
                Container(
                  width: 112,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: isPlaying
                        ? Border.all(color: colorScheme.primary, width: 1.5)
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(isPlaying ? 6.5 : 8),
                    child: Stack(
                      children: <Widget>[
                        SctvPosterImage(
                          imageUrl: content.coverUrl,
                          fallbackSeed: content.id,
                          width: 112,
                          aspectRatio: 16 / 9,
                        ),
                        if (isPlaying)
                          Positioned(
                            left: 5,
                            top: 5,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                '播放中',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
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
              ],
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
                      fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w500,
                      color: isPlaying
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      if (timestamp.isNotEmpty)
                        Flexible(
                          child: Text(
                            timestamp,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      if (!content.playable) ...<Widget>[
                        if (timestamp.isNotEmpty) const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: extraColors.subtleSurface,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '暂无视频',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (!isBatchSelecting && content.playable) ...<Widget>[
              const SizedBox(width: 4),
              _TrailingDownloadIndicator(
                task: downloadTask,
                onTap: onTapDownload,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrailingDownloadIndicator extends StatelessWidget {
  const _TrailingDownloadIndicator({
    required this.task,
    required this.onTap,
  });

  final DownloadTaskRecord? task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    Widget icon;
    String tooltip;

    switch (task?.status) {
      case DownloadStatus.completed:
        icon = Icon(
          isCupertino
              ? CupertinoIcons.checkmark_circle_fill
              : Icons.download_done_rounded,
          size: 19,
          color: colorScheme.primary,
        );
        tooltip = '已下载';
      case DownloadStatus.downloading:
        final total = task!.totalBytes;
        final fraction = total > 0
            ? (task!.downloadedBytes / total).clamp(0.0, 1.0)
            : null;
        icon = SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            value: fraction,
            strokeWidth: 2.2,
            color: colorScheme.primary,
          ),
        );
        tooltip = '暂停下载';
      case DownloadStatus.queued:
        icon = Icon(
          Icons.schedule_rounded,
          size: 19,
          color: colorScheme.onSurfaceVariant,
        );
        tooltip = '排队中';
      case DownloadStatus.paused:
        icon = Icon(
          Icons.pause_circle_outline_rounded,
          size: 19,
          color: colorScheme.onSurfaceVariant,
        );
        tooltip = '继续下载';
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
      case null:
        icon = Icon(
          isCupertino
              ? CupertinoIcons.arrow_down_to_line
              : Icons.download_rounded,
          size: 19,
          color: colorScheme.onSurfaceVariant,
        );
        tooltip = '下载';
    }

    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: icon,
    );
  }
}
