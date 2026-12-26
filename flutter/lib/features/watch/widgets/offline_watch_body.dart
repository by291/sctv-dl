import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../watch_controller.dart';
import 'expandable_watch_title.dart';

/// Clip metadata card and quiet `在线查看该节目 ›` link shown in Offline Watch Mode.
class OfflineClipMetadataSection extends StatelessWidget {
  /// Creates an [OfflineClipMetadataSection].
  const OfflineClipMetadataSection({
    super.key,
    required this.task,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onShare,
    required this.onOpenOnline,
  });

  /// Active completed download task playing offline.
  final DownloadTaskRecord task;

  /// Whether the clip title is expanded beyond 2 lines.
  final bool isExpanded;

  /// Toggles title expansion.
  final VoidCallback onToggleExpanded;

  /// Shares the offline local video file, carrying the button's global bounds
  /// for iPad/macOS popover anchoring when laid out.
  final ValueChanged<Rect?> onShare;

  /// Navigates to the online Watch route for this programme/episode.
  final VoidCallback? onOpenOnline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    final sizeBytes = task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes;
    final sizeLabel = formatDownloadBytes(sizeBytes);
    final metaLine = <String>[
      if (task.programmeName.trim().isNotEmpty) task.programmeName.trim(),
      if (task.broadcastDate != null && task.broadcastDate!.trim().isNotEmpty)
        task.broadcastDate!.trim(),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExpandableWatchTitle(
          title: task.title,
          isExpanded: isExpanded,
          onToggleExpanded: onToggleExpanded,
        ),
        if (metaLine.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            metaLine,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.offline_pin_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '已离线 · $sizeLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Builder(
              builder: (shareContext) => AdaptivePressCard(
                key: const ValueKey<String>('watch-action-share'),
                color: extraColors.subtleSurface,
                borderRadius: BorderRadius.circular(12),
                onTap: () => onShare(_resolveShareOrigin(shareContext)),
                semanticLabel: '分享',
                child: SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          isCupertino
                              ? CupertinoIcons.share
                              : Icons.share_rounded,
                          size: 16,
                          color: colorScheme.onSurface,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '分享',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (onOpenOnline != null) ...<Widget>[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onOpenOnline,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Text(
                  '在线查看该节目 ›',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Virtualized offline playback queue sliver (`已下载视频`) allowing zero-network
/// clip switching without eagerly building offscreen download rows.
class OfflineQueueListSection extends StatelessWidget {
  /// Creates an [OfflineQueueListSection] sliver.
  const OfflineQueueListSection({
    super.key,
    required this.queue,
    required this.activeContentId,
    required this.onTapIndex,
  });

  /// Completed download tasks available for offline playback.
  final List<DownloadTaskRecord> queue;

  /// Identifier of the currently playing offline clip.
  final String? activeContentId;

  /// Called when the user taps an item in the queue.
  final ValueChanged<int> onTapIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '已下载视频',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${queue.length} 条',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        SliverList.separated(
          itemCount: queue.length,
          separatorBuilder: (_, _) =>
              Divider(height: 1, color: extraColors.dividerHairline),
          itemBuilder: (context, index) {
            final task = queue[index];
            return _OfflineQueueRow(
              task: task,
              isPlaying: task.contentId == activeContentId,
              onTap: () => onTapIndex(index),
            );
          },
        ),
      ],
    );
  }
}

class _OfflineQueueRow extends StatelessWidget {
  const _OfflineQueueRow({
    required this.task,
    required this.isPlaying,
    required this.onTap,
  });

  final DownloadTaskRecord task;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final sizeBytes = task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes;
    final subtitle = <String>[
      if (task.programmeName.trim().isNotEmpty) task.programmeName.trim(),
      if (task.broadcastDate != null && task.broadcastDate!.trim().isNotEmpty)
        task.broadcastDate!.trim(),
      formatDownloadBytes(sizeBytes),
    ].join(' · ');

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(10),
      color: isPlaying
          ? colorScheme.primaryContainer.withValues(alpha: 0.18)
          : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      onTap: onTap,
      child: Row(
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
                    imageUrl: task.coverUrl,
                    fallbackSeed: task.contentId,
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
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w500,
                    color:
                        isPlaying ? colorScheme.primary : colorScheme.onSurface,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Complete virtualized sliver body used on portrait phones in Offline Watch Mode.
class OfflineWatchBody extends StatelessWidget {
  /// Creates an [OfflineWatchBody] sliver.
  const OfflineWatchBody({
    super.key,
    required this.activeTask,
    required this.queue,
    required this.isTitleExpanded,
    required this.onToggleTitleExpanded,
    required this.onShare,
    required this.onOpenOnline,
    required this.onTapQueueIndex,
  });

  /// Currently playing completed download record.
  final DownloadTaskRecord activeTask;

  /// Full completed downloads queue.
  final List<DownloadTaskRecord> queue;

  /// Whether the active clip title is expanded.
  final bool isTitleExpanded;

  /// Toggles title expansion.
  final VoidCallback onToggleTitleExpanded;

  /// Shares the active local video file, carrying the button's global bounds
  /// for iPad/macOS popover anchoring when laid out.
  final ValueChanged<Rect?> onShare;

  /// Navigates to the online Watch route for the active clip.
  final VoidCallback? onOpenOnline;

  /// Plays the offline queue entry at the tapped index.
  final ValueChanged<int> onTapQueueIndex;

  @override
  Widget build(BuildContext context) {
    final extraColors = SctvExtraColors.of(context);

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              OfflineClipMetadataSection(
                task: activeTask,
                isExpanded: isTitleExpanded,
                onToggleExpanded: onToggleTitleExpanded,
                onShare: onShare,
                onOpenOnline: onOpenOnline,
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: extraColors.dividerHairline),
              const SizedBox(height: 14),
            ],
          ),
        ),
        OfflineQueueListSection(
          queue: queue,
          activeContentId: activeTask.contentId,
          onTapIndex: onTapQueueIndex,
        ),
      ],
    );
  }
}

Rect? _resolveShareOrigin(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is! RenderBox ||
      !renderObject.attached ||
      !renderObject.hasSize ||
      renderObject.size.isEmpty) {
    return null;
  }
  return renderObject.localToGlobal(Offset.zero) & renderObject.size;
}
