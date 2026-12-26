import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

/// Active queue card (`queued`, `downloading`, `paused`, `failed`, `canceled`)
/// showing transfer progress, byte totals, live speed, and queue controls.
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

    final statusColor = switch (task.status) {
      DownloadStatus.downloading => colorScheme.primary,
      DownloadStatus.failed => colorScheme.error,
      _ => colorScheme.onSurfaceVariant,
    };

    final statusLabel = switch (task.status) {
      DownloadStatus.queued => '等待中',
      DownloadStatus.downloading => '下载中',
      DownloadStatus.paused => '已暂停',
      DownloadStatus.failed => '下载失败',
      DownloadStatus.canceled => '已取消',
      DownloadStatus.completed => '已完成',
    };

    final hasDeterminateTotal = task.totalBytes > 0;
    final progress = hasDeterminateTotal
        ? (task.downloadedBytes / task.totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final isIndeterminate =
        task.status == DownloadStatus.downloading && !hasDeterminateTotal;

    final bytesSummary = hasDeterminateTotal
        ? '${_formatBytes(task.downloadedBytes)} / ${_formatBytes(task.totalBytes)}'
        : _formatBytes(task.downloadedBytes);
    final showSpeed =
        task.status == DownloadStatus.downloading && task.speedBytesPerSec > 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 96,
                child: SctvPosterImage(
                  imageUrl: task.coverUrl,
                  fallbackSeed: task.programmeId,
                  fallbackLabel: task.programmeName,
                  aspectRatio: 16 / 9,
                  borderRadius: BorderRadius.circular(8),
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
                        fontWeight: FontWeight.w600,
                        height: 1.28,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          statusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: extraColors.subtleSurface,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            task.qualityLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: isIndeterminate
                ? LinearProgressIndicator(
                    minHeight: 3,
                    backgroundColor: extraColors.progressTrack,
                    color: colorScheme.primary,
                  )
                : ProgressOverlayBar(
                    progress: progress,
                    height: 3.5,
                    fillColor: task.status == DownloadStatus.failed
                        ? colorScheme.error
                        : colorScheme.primary,
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  bytesSummary,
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
              if (showSpeed)
                Text(
                  '${_formatBytes(task.speedBytesPerSec)}/s',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
            ],
          ),
          if (task.status == DownloadStatus.failed &&
              task.errorMessage != null &&
              task.errorMessage!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              task.errorMessage!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: _buildActionButtons(
              context: context,
              isCupertino: isCupertino,
            ),
          ),
        ],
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
          _CompactActionButton(
            key: ValueKey<String>('download-pause-${task.contentId}'),
            label: '暂停',
            color: colorScheme.onSurface,
            isCupertino: isCupertino,
            onPressed: onPause,
          ),
        );
        buttons.add(const SizedBox(width: 8));
        buttons.add(
          _CompactActionButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            label: '取消',
            color: colorScheme.error,
            isCupertino: isCupertino,
            onPressed: onCancel,
          ),
        );
      case DownloadStatus.paused:
        buttons.add(
          _CompactActionButton(
            key: ValueKey<String>('download-resume-${task.contentId}'),
            label: '继续',
            color: colorScheme.primary,
            isCupertino: isCupertino,
            onPressed: onResume,
          ),
        );
        buttons.add(const SizedBox(width: 8));
        buttons.add(
          _CompactActionButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            label: '取消',
            color: colorScheme.error,
            isCupertino: isCupertino,
            onPressed: onCancel,
          ),
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        buttons.add(
          _CompactActionButton(
            key: ValueKey<String>('download-retry-${task.contentId}'),
            label: '重试',
            color: colorScheme.primary,
            isCupertino: isCupertino,
            onPressed: onRetry,
          ),
        );
        buttons.add(const SizedBox(width: 8));
        buttons.add(
          _CompactActionButton(
            key: ValueKey<String>('download-cancel-${task.contentId}'),
            label: '移除',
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

/// Completed download card displaying an uncluttered offline-first layout.
///
/// When [fileExists] is `false` (externally removed via Gallery or Files app),
/// replaces `点击离线播放` cleanly with `文件已移除 · 重新下载`.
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

    final sizeBytes = task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes;
    final sizeLabel = _formatBytes(sizeBytes);
    final storagePillLabel = isCupertino ? '文件 · SCTV' : 'Movies/SCTV';

    return AdaptivePressCard(
      onTap: fileExists ? onPlayOffline : null,
      borderRadius: BorderRadius.circular(14),
      color: theme.cardColor,
      padding: const EdgeInsets.all(12),
      semanticLabel: fileExists
          ? '${task.title}，点击离线播放'
          : '${task.title}，文件已移除',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 124,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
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
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: fileExists
                              ? const Color(0x9E0D0F14)
                              : colorScheme.error.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          fileExists
                              ? (isCupertino
                                  ? CupertinoIcons.play_fill
                                  : Icons.play_arrow_rounded)
                              : (isCupertino
                                  ? CupertinoIcons.exclamationmark
                                  : Icons.warning_amber_rounded),
                          size: 16,
                          color: Colors.white,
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
                        fontWeight: FontWeight.w600,
                        height: 1.28,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      task.sanitizedFilename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          sizeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: extraColors.subtleSurface,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            storagePillLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: extraColors.dividerHairline),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: fileExists
                      ? _CompactActionButton(
                          label: '点击离线播放',
                          icon: isCupertino
                              ? CupertinoIcons.play_circle
                              : Icons.play_circle_outline_rounded,
                          color: colorScheme.primary,
                          isCupertino: isCupertino,
                          onPressed: onPlayOffline,
                        )
                      : _CompactActionButton(
                          key: ValueKey<String>(
                            'download-missing-retry-${task.contentId}',
                          ),
                          label: '文件已移除 · 重新下载',
                          icon: isCupertino
                              ? CupertinoIcons.arrow_clockwise
                              : Icons.refresh_rounded,
                          color: colorScheme.error,
                          isCupertino: isCupertino,
                          onPressed: onRetryMissing,
                        ),
                ),
              ),
              if (fileExists && isCupertino) ...<Widget>[
                _CompactActionButton(
                  key: ValueKey<String>('download-save-photo-${task.contentId}'),
                  label: '保存到相册',
                  color: colorScheme.onSurfaceVariant,
                  isCupertino: true,
                  onPressed: onSaveToPhotos,
                ),
                const SizedBox(width: 2),
              ],
              if (fileExists)
                Builder(
                  builder: (shareContext) => _CompactIconButton(
                    key: ValueKey<String>('download-share-${task.contentId}'),
                    tooltip: '分享',
                    icon: isCupertino
                        ? CupertinoIcons.share
                        : Icons.share_outlined,
                    color: colorScheme.onSurfaceVariant,
                    isCupertino: isCupertino,
                    onPressed: () => onShare(_resolveShareOrigin(shareContext)),
                  ),
                ),
              _CompactIconButton(
                key: ValueKey<String>('download-delete-${task.contentId}'),
                tooltip: '删除',
                icon: isCupertino
                    ? CupertinoIcons.trash
                    : Icons.delete_outline_rounded,
                color: colorScheme.onSurfaceVariant,
                isCupertino: isCupertino,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.isCupertino,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final bool isCupertino;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );

    if (isCupertino) {
      return CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        minimumSize: const Size(32, 32),
        onPressed: onPressed,
        child: child,
      );
    }

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: const Size(32, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: child,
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
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final bool isCupertino;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (isCupertino) {
      return Semantics(
        button: true,
        label: tooltip,
        child: CupertinoButton(
          padding: const EdgeInsets.all(6),
          minimumSize: const Size(34, 34),
          onPressed: onPressed,
          child: Icon(icon, size: 18, color: color),
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(6),
      icon: Icon(icon, size: 19, color: color),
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
