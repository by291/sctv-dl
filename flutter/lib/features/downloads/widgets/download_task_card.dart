import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Active queue card (`queued`, `downloading`, `paused`, `failed`, `canceled`)
/// aligned with native Android's `ActiveDownloadCard`: status pill + programme
/// name, 6dp rounded progress bar, inline transfer metrics, and compact icon
/// action controls on the same row.
class ActiveDownloadTaskCard extends StatelessWidget {
  /// Creates an [ActiveDownloadTaskCard].
  const ActiveDownloadTaskCard({
    super.key,
    required this.task,
    required this.onPause,
    required this.onResume,
    required this.onRetry,
    required this.onCancel,
  });

  /// Current download task record.
  final DownloadTaskRecord task;

  /// Pauses a `queued` or `downloading` task.
  final VoidCallback onPause;

  /// Resumes a `paused` task.
  final VoidCallback onResume;

  /// Retries a `failed` or `canceled` task.
  final VoidCallback onRetry;

  /// Cancels an active/paused task, or removes a terminal failed/canceled row.
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    final (
      String statusLabel,
      Color statusColor,
      Color statusContainer,
    ) = switch (task.status) {
      DownloadStatus.downloading => (
          '下载中',
          extraColors.statusInfo,
          extraColors.statusInfoContainer,
        ),
      DownloadStatus.queued => (
          '排队中',
          colorScheme.onSurfaceVariant,
          colorScheme.surfaceContainerHigh,
        ),
      DownloadStatus.paused => (
          '已暂停',
          extraColors.statusWarning,
          extraColors.statusWarningContainer,
        ),
      DownloadStatus.failed => (
          '下载失败',
          extraColors.statusDanger,
          extraColors.statusDangerContainer,
        ),
      DownloadStatus.canceled => (
          '已取消',
          colorScheme.onSurfaceVariant,
          colorScheme.surfaceContainerHigh,
        ),
      DownloadStatus.completed => (
          '已完成',
          extraColors.statusSuccess,
          extraColors.statusSuccessContainer,
        ),
    };

    final totalKnown = task.totalBytes > 0;
    final progress = totalKnown
        ? (task.downloadedBytes / task.totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final isIndeterminate =
        task.status == DownloadStatus.downloading && !totalKnown;
    final transferText = _buildTransferMetricsText(task);
    final errorText = task.errorMessage?.trim();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: extraColors.borderSubtle, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 104,
                  child: SctvPosterImage(
                    imageUrl: task.coverUrl,
                    fallbackSeed: task.programmeId,
                    fallbackLabel: task.programmeName,
                    width: 104,
                    aspectRatio: 16 / 9,
                    borderRadius: BorderRadius.circular(10),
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
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          _StatusPill(
                            text: statusLabel,
                            textColor: statusColor,
                            containerColor: statusContainer,
                          ),
                          if (task.programmeName.trim().isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                task.programmeName.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  height: 17 / 12,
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
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: isIndeterminate
                  ? LinearProgressIndicator(
                      minHeight: 6,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      color: colorScheme.primary,
                    )
                  : TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: progress),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      builder: (context, animatedValue, _) {
                        return LinearProgressIndicator(
                          value: animatedValue,
                          minHeight: 6,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                          color: task.status == DownloadStatus.failed
                              ? extraColors.statusDanger
                              : colorScheme.primary,
                        );
                      },
                    ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        transferText,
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
                      if (task.status == DownloadStatus.failed &&
                          errorText != null &&
                          errorText.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            errorText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: extraColors.statusDanger,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: _buildActionButtons(
                    context: context,
                    isCupertino: isCupertino,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildActionButtons({
    required BuildContext context,
    required bool isCupertino,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttons = <Widget>[];

    switch (task.status) {
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-pause-${task.contentId}'),
            tooltip: '暂停下载',
            icon: isCupertino ? CupertinoIcons.pause : Icons.pause_rounded,
            color: colorScheme.onSurface,
            isCupertino: isCupertino,
            onPressed: onPause,
          ),
        );
        buttons.add(const SizedBox(width: 2));
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            tooltip: '取消下载',
            icon: isCupertino ? CupertinoIcons.xmark : Icons.close_rounded,
            color: colorScheme.onSurfaceVariant,
            isCupertino: isCupertino,
            onPressed: onCancel,
          ),
        );
      case DownloadStatus.paused:
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-resume-${task.contentId}'),
            tooltip: '继续下载',
            icon: isCupertino
                ? CupertinoIcons.play_arrow_solid
                : Icons.play_arrow_rounded,
            color: colorScheme.onSurface,
            isCupertino: isCupertino,
            onPressed: onResume,
          ),
        );
        buttons.add(const SizedBox(width: 2));
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            tooltip: '取消下载',
            icon: isCupertino ? CupertinoIcons.xmark : Icons.close_rounded,
            color: colorScheme.onSurfaceVariant,
            isCupertino: isCupertino,
            onPressed: onCancel,
          ),
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-retry-${task.contentId}'),
            tooltip: task.status == DownloadStatus.failed ? '重试下载' : '重新下载',
            icon: isCupertino
                ? CupertinoIcons.refresh
                : Icons.refresh_rounded,
            color: colorScheme.onSurface,
            isCupertino: isCupertino,
            onPressed: onRetry,
          ),
        );
        buttons.add(const SizedBox(width: 2));
        buttons.add(
          _CompactIconButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            tooltip: '移除记录',
            icon: isCupertino ? CupertinoIcons.xmark : Icons.close_rounded,
            color: colorScheme.onSurfaceVariant,
            isCupertino: isCupertino,
            onPressed: onCancel,
          ),
        );
      case DownloadStatus.completed:
        break;
    }

    return buttons;
  }
}

/// Compact single-row completed download card aligned with native Android's
/// `CompletedDownloadCard`: 124dp poster with centered play/missing icon and
/// bottom-right size badge, title + `programmeName · broadcastDate`, green
/// quality pill (or red `文件已移除` pill), and inline icon actions.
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

    final sizeBytes =
        task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes;
    final sizeLabel = sizeBytes > 0 ? _formatBytes(sizeBytes) : null;

    final programmeName = task.programmeName.trim();
    final broadcastDate = task.broadcastDate?.trim();
    final metadataLine = <String>[
      if (programmeName.isNotEmpty) programmeName,
      if (broadcastDate != null && broadcastDate.isNotEmpty) broadcastDate,
    ].join(' · ');

    return AdaptivePressCard(
      onTap: fileExists ? onPlayOffline : onRetryMissing,
      borderRadius: BorderRadius.circular(16),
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
              borderRadius: BorderRadius.circular(10),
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
                      _StatusPill(
                        text: '文件已移除',
                        textColor: extraColors.statusDanger,
                        containerColor: extraColors.statusDangerContainer,
                      )
                    else
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: extraColors.statusSuccessContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                isCupertino
                                    ? CupertinoIcons.check_mark_circled_solid
                                    : Icons.check_circle_rounded,
                                size: 12,
                                color: extraColors.statusSuccess,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                task.qualityLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: extraColors.statusSuccess,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (!fileExists)
                      _CompactIconButton(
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
                        _CompactIconButton(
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
                        builder: (shareContext) => _CompactIconButton(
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
                              onShare(_resolveShareOrigin(shareContext)),
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    _CompactIconButton(
                      key: ValueKey<String>('download-delete-${task.contentId}'),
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.text,
    required this.textColor,
    required this.containerColor,
  });

  final String text;
  final Color textColor;
  final Color containerColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: textColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.isCupertino,
    required this.onPressed,
    this.size = 36,
    this.iconSize = 20,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final bool isCupertino;
  final VoidCallback onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    if (isCupertino) {
      return Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: CupertinoButton(
            padding: EdgeInsets.all((size - iconSize) / 2),
            minimumSize: Size(size, size),
            onPressed: onPressed,
            child: Icon(icon, size: iconSize, color: color),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        minimumSize: Size(size, size),
        fixedSize: Size(size, size),
      ),
      icon: Icon(icon, size: iconSize, color: color),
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

String _buildTransferMetricsText(DownloadTaskRecord task) {
  final downloadedText = _formatBytes(task.downloadedBytes);
  final totalText =
      task.totalBytes > 0 ? _formatBytes(task.totalBytes) : '未知大小';
  final base = '$downloadedText / $totalText';

  if (task.status == DownloadStatus.downloading && task.speedBytesPerSec > 0) {
    return '$base · ${_formatBytes(task.speedBytesPerSec)}/s';
  }
  return base;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;

  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}
