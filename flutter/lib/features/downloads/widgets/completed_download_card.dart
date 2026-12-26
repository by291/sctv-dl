import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'active_download_card.dart';

/// Compact single-row completed download card showing a 124dp 16:9 poster with
/// centered play/missing badge and bottom-right size label, metadata, quality
/// or missing-file pill, and inline share / iOS Save-to-Photos / delete buttons.
class CompletedDownloadTaskCard extends StatelessWidget {
  /// Creates a [CompletedDownloadTaskCard].
  const CompletedDownloadTaskCard({
    super.key,
    required this.task,
    required this.fileExists,
    required this.onPlayOffline,
    required this.onRetryMissing,
    required this.onShare,
    required this.onSaveToPhotos,
    required this.onDelete,
  });

  /// Completed download task record.
  final DownloadTaskRecord task;

  /// Whether the backing local or shared video file still exists.
  final bool fileExists;

  /// Launches zero-network offline playback for this video.
  final VoidCallback onPlayOffline;

  /// Re-queues this task from scratch after external file removal.
  final VoidCallback onRetryMissing;

  /// Shares the local video file via `share_plus`, carrying the button's
  /// global bounds for iPad/macOS popover anchoring when laid out.
  final ValueChanged<Rect?> onShare;

  /// Saves the local video file to the iOS Photos library via `gal`.
  final VoidCallback onSaveToPhotos;

  /// Opens the delete confirmation dialog offering optional local file deletion.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    final sizeBytes = task.totalBytes > 0
        ? task.totalBytes
        : task.downloadedBytes;
    final sizeLabel = sizeBytes > 0 ? formatBytes(sizeBytes) : null;

    final programmeName = task.programmeName.trim();
    final broadcastDate = task.broadcastDate?.trim();
    final metadataLine = <String>[
      if (programmeName.isNotEmpty) programmeName,
      if (broadcastDate != null && broadcastDate.isNotEmpty) broadcastDate,
    ].join(' · ');

    return AdaptivePressCard(
      onTap: fileExists ? onPlayOffline : onRetryMissing,
      borderRadius: BorderRadius.circular(SctvMotion.radiusLg),
      color: theme.cardColor,
      border: BorderSide(color: extraColors.borderSubtle, width: 1),
      padding: const EdgeInsets.all(12),
      semanticLabel: fileExists
          ? '${task.title}，点击离线播放'
          : '${task.title}，文件已移除，点击重新下载',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 124,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SctvMotion.radiusSm),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  SctvPosterImage(
                    imageUrl: task.coverUrl,
                    fallbackSeed: task.programmeId,
                    fallbackLabel: task.programmeName,
                    width: 124,
                    aspectRatio: 16 / 9,
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.56),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      fileExists
                          ? (isCupertino
                                ? CupertinoIcons.play_fill
                                : Icons.play_arrow_rounded)
                          : (isCupertino
                                ? CupertinoIcons.exclamationmark_triangle
                                : Icons.broken_image_rounded),
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  if (fileExists && sizeLabel != null)
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            sizeLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontSize: 11,
                              height: 14 / 11,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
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
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                if (metadataLine.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    metadataLine,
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
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    if (!fileExists)
                      StatusPill(
                        label: '文件已移除',
                        foregroundColor: colorScheme.error,
                        backgroundColor: colorScheme.errorContainer,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                      )
                    else
                      StatusPill(
                        label: task.qualityLabel,
                        icon: isCupertino
                            ? CupertinoIcons.check_mark_circled_solid
                            : Icons.check_circle_rounded,
                        foregroundColor: extraColors.statusSuccess,
                        backgroundColor: extraColors.statusSuccessContainer,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                      ),
                    const Spacer(),
                    if (!fileExists)
                      DownloadCompactIconButton(
                        key: ValueKey<String>(
                          'download-missing-retry-${task.contentId}',
                        ),
                        tooltip: '重新下载',
                        icon: isCupertino
                            ? CupertinoIcons.refresh
                            : Icons.refresh_rounded,
                        color: colorScheme.primary,
                        isCupertino: isCupertino,
                        size: 32,
                        iconSize: 18,
                        onPressed: onRetryMissing,
                      )
                    else ...<Widget>[
                      if (isCupertino) ...<Widget>[
                        DownloadCompactIconButton(
                          key: ValueKey<String>(
                            'download-save-photo-${task.contentId}',
                          ),
                          tooltip: '保存到相册',
                          icon: CupertinoIcons.photo_on_rectangle,
                          color: colorScheme.onSurfaceVariant,
                          isCupertino: true,
                          size: 32,
                          iconSize: 18,
                          onPressed: onSaveToPhotos,
                        ),
                        const SizedBox(width: 2),
                      ],
                      Builder(
                        builder: (shareContext) => DownloadCompactIconButton(
                          key: ValueKey<String>(
                            'download-share-${task.contentId}',
                          ),
                          tooltip: '分享视频',
                          icon: isCupertino
                              ? CupertinoIcons.share
                              : Icons.share_rounded,
                          color: colorScheme.onSurfaceVariant,
                          isCupertino: isCupertino,
                          size: 32,
                          iconSize: 18,
                          onPressed: () =>
                              onShare(resolveShareOrigin(shareContext)),
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    DownloadCompactIconButton(
                      key: ValueKey<String>(
                        'download-delete-${task.contentId}',
                      ),
                      tooltip: '删除下载记录',
                      icon: isCupertino
                          ? CupertinoIcons.trash
                          : Icons.delete_outline_rounded,
                      color: colorScheme.onSurfaceVariant,
                      isCupertino: isCupertino,
                      size: 32,
                      iconSize: 18,
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
