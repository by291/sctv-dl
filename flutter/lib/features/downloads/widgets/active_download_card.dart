import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Active queue card (`queued`, `downloading`, `paused`, `failed`, `canceled`)
/// displaying status pill, programme name, animated 6dp rounded progress bar,
/// live transfer metrics, and compact icon action controls.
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
        colorScheme.primary,
        colorScheme.primaryContainer,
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
        colorScheme.error,
        colorScheme.errorContainer,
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
        borderRadius: BorderRadius.circular(SctvMotion.radiusLg),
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
                    borderRadius: BorderRadius.circular(SctvMotion.radiusSm),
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
                          StatusPill(
                            label: statusLabel,
                            foregroundColor: statusColor,
                            backgroundColor: statusContainer,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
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
                      duration: SctvMotion.medium,
                      curve: SctvMotion.standardCurve,
                      builder: (context, animatedValue, _) {
                        return LinearProgressIndicator(
                          value: animatedValue,
                          minHeight: 6,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                          color: task.status == DownloadStatus.failed
                              ? colorScheme.error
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
                              color: colorScheme.error,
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
          DownloadCompactIconButton(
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
          DownloadCompactIconButton(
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
          DownloadCompactIconButton(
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
          DownloadCompactIconButton(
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
          DownloadCompactIconButton(
            key: ValueKey<String>('download-retry-${task.contentId}'),
            tooltip: task.status == DownloadStatus.failed ? '重试下载' : '重新下载',
            icon: isCupertino ? CupertinoIcons.refresh : Icons.refresh_rounded,
            color: colorScheme.onSurface,
            isCupertino: isCupertino,
            onPressed: onRetry,
          ),
        );
        buttons.add(const SizedBox(width: 2));
        buttons.add(
          DownloadCompactIconButton(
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

  static String _buildTransferMetricsText(DownloadTaskRecord task) {
    final downloadedText = formatBytes(task.downloadedBytes);
    final totalText = task.totalBytes > 0
        ? formatBytes(task.totalBytes)
        : '未知大小';
    final base = '$downloadedText / $totalText';

    if (task.status == DownloadStatus.downloading &&
        task.speedBytesPerSec > 0) {
      return '$base · ${formatBytes(task.speedBytesPerSec)}/s';
    }
    return base;
  }
}

/// Compact platform-adaptive icon button shared across active and completed
/// download task cards.
class DownloadCompactIconButton extends StatelessWidget {
  /// Creates a [DownloadCompactIconButton].
  const DownloadCompactIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.isCupertino,
    required this.onPressed,
    this.size = 36,
    this.iconSize = 20,
  });

  /// Semantic label and Material tooltip.
  final String tooltip;

  /// Leading icon glyph.
  final IconData icon;

  /// Foreground icon tint.
  final Color color;

  /// Whether to render a Cupertino button instead of Material `IconButton`.
  final bool isCupertino;

  /// Tap callback.
  final VoidCallback onPressed;

  /// Touch target box dimension.
  final double size;

  /// Icon glyph size.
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
