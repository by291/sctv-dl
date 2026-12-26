import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Equal-width 3-button Watch toolbar (`下载`, `收藏 / 已收藏`, `分享`).
///
/// Strictly avoids below-player playback controls, `搜本期`, or `已置顶` and uses
/// equal `Expanded` slots with an `8px` gap so state labels never cause
/// horizontal width shifts.
class WatchActionBar extends StatelessWidget {
  /// Creates a [WatchActionBar].
  const WatchActionBar({
    super.key,
    required this.isSaved,
    required this.downloadTask,
    required this.onDownloadTap,
    required this.onBookmarkTap,
    required this.onShareTap,
    this.downloadEnabled = true,
  });

  /// Whether the active video is currently bookmarked.
  final bool isSaved;

  /// Current download record for the active video, or `null` when not queued.
  final DownloadTaskRecord? downloadTask;

  /// Whether tapping the download slot is enabled.
  final bool downloadEnabled;

  /// Invoked when `下载` is tapped.
  final VoidCallback onDownloadTap;

  /// Invoked when `收藏 / 已收藏` is tapped.
  final VoidCallback onBookmarkTap;

  /// Invoked when `分享` is tapped, carrying the button's global bounds for
  /// iPad/macOS popover anchoring when laid out.
  final ValueChanged<Rect?> onShareTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    final downloadPresentation = _resolveDownloadPresentation(
      downloadTask,
      colorScheme: colorScheme,
      extraColors: extraColors,
      isCupertino: isCupertino,
    );

    return Row(
      children: <Widget>[
        Expanded(
          child: _ActionButtonSlot(
            key: const ValueKey<String>('watch-action-download'),
            icon: downloadPresentation.icon,
            label: downloadPresentation.label,
            foregroundColor: downloadEnabled
                ? downloadPresentation.foregroundColor
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
            backgroundColor: downloadPresentation.backgroundColor,
            progressFraction: downloadPresentation.progressFraction,
            onTap: downloadEnabled ? onDownloadTap : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionButtonSlot(
            key: const ValueKey<String>('watch-action-bookmark'),
            icon: isSaved
                ? (isCupertino
                    ? CupertinoIcons.bookmark_fill
                    : Icons.bookmark_rounded)
                : (isCupertino
                    ? CupertinoIcons.bookmark
                    : Icons.bookmark_border_rounded),
            label: isSaved ? '已收藏' : '收藏',
            foregroundColor:
                isSaved ? colorScheme.primary : colorScheme.onSurface,
            backgroundColor: isSaved
                ? colorScheme.primaryContainer.withValues(alpha: 0.65)
                : extraColors.subtleSurface,
            onTap: onBookmarkTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Builder(
            builder: (shareContext) => _ActionButtonSlot(
              key: const ValueKey<String>('watch-action-share'),
              icon: isCupertino ? CupertinoIcons.share : Icons.share_rounded,
              label: '分享',
              foregroundColor: colorScheme.onSurface,
              backgroundColor: extraColors.subtleSurface,
              onTap: () => onShareTap(_resolveShareOrigin(shareContext)),
            ),
          ),
        ),
      ],
    );
  }

  _DownloadPresentation _resolveDownloadPresentation(
    DownloadTaskRecord? task, {
    required ColorScheme colorScheme,
    required SctvExtraColors extraColors,
    required bool isCupertino,
  }) {
    if (task == null) {
      return _DownloadPresentation(
        icon: isCupertino
            ? CupertinoIcons.arrow_down_to_line
            : Icons.download_rounded,
        label: '下载',
        foregroundColor: colorScheme.onSurface,
        backgroundColor: extraColors.subtleSurface,
      );
    }

    switch (task.status) {
      case DownloadStatus.completed:
        return _DownloadPresentation(
          icon: isCupertino
              ? CupertinoIcons.checkmark_circle_fill
              : Icons.download_done_rounded,
          label: '已下载',
          foregroundColor: colorScheme.primary,
          backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.55),
        );
      case DownloadStatus.downloading:
        final hasTotal = task.totalBytes > 0;
        final fraction = hasTotal
            ? (task.downloadedBytes / task.totalBytes).clamp(0.0, 1.0)
            : null;
        final percentLabel =
            fraction != null ? '下载中 ${(fraction * 100).round()}%' : '下载中';
        return _DownloadPresentation(
          icon: Icons.downloading_rounded,
          label: percentLabel,
          foregroundColor: colorScheme.primary,
          backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.45),
          progressFraction: fraction,
        );
      case DownloadStatus.queued:
        return _DownloadPresentation(
          icon: Icons.schedule_rounded,
          label: '排队中',
          foregroundColor: colorScheme.onSurface,
          backgroundColor: extraColors.subtleSurface,
        );
      case DownloadStatus.paused:
        return _DownloadPresentation(
          icon: Icons.pause_circle_outline_rounded,
          label: '已暂停',
          foregroundColor: colorScheme.onSurface,
          backgroundColor: extraColors.subtleSurface,
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        return _DownloadPresentation(
          icon: isCupertino
              ? CupertinoIcons.arrow_down_to_line
              : Icons.download_rounded,
          label: '下载',
          foregroundColor: colorScheme.onSurface,
          backgroundColor: extraColors.subtleSurface,
        );
    }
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

final class _DownloadPresentation {
  const _DownloadPresentation({
    required this.icon,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.progressFraction,
  });

  final IconData icon;
  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final double? progressFraction;
}

class _ActionButtonSlot extends StatelessWidget {
  const _ActionButtonSlot({
    super.key,
    required this.icon,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.onTap,
    this.progressFraction,
  });

  final IconData icon;
  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final VoidCallback? onTap;
  final double? progressFraction;

  @override
  Widget build(BuildContext context) {
    return AdaptivePressCard(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: 44,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (progressFraction != null)
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    value: progressFraction,
                    strokeWidth: 2,
                    color: foregroundColor,
                  ),
                )
              else
                Icon(icon, size: 17, color: foregroundColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: foregroundColor,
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
    );
  }
}
