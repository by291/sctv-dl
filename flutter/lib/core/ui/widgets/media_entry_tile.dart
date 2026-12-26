import 'package:flutter/material.dart';

import '../adaptive/platform_adaptive.dart';
import '../theme/sctv_extra_colors.dart';
import '../theme/sctv_motion.dart';
import 'progress_overlay_bar.dart';
import 'sctv_poster_image.dart';

/// Shared horizontal 16:9 media card used across Bookmarks, History, and
/// library lists, keeping poster aspect ratio, progress overlay, typography,
/// and border framing consistent across screens.
class MediaEntryTile extends StatelessWidget {
  /// Creates a [MediaEntryTile].
  const MediaEntryTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.coverUrl,
    this.progressFraction,
    this.statusLabel,
    this.statusHighlighted = false,
    this.trailing,
    this.thumbnailWidth = 124,
  });

  /// Primary clip or episode title (up to 2 lines).
  final String title;

  /// Secondary metadata line (for example, `四川新闻联播 · 2026-12-25`).
  final String subtitle;

  /// Tap handler opening the target video.
  final VoidCallback onTap;

  /// Optional validated cover image URL.
  final String? coverUrl;

  /// Optional clamped `0.0..1.0` watch progress rendered along the thumbnail bottom.
  final double? progressFraction;

  /// Optional watch progress or completion caption (for example, `已看完` or `已看 04:12`).
  final String? statusLabel;

  /// When `true`, renders [statusLabel] with success emphasis instead of muted text.
  final bool statusHighlighted;

  /// Optional trailing action widget (for example, overflow or delete button).
  final Widget? trailing;

  /// Fixed width of the leading 16:9 thumbnail.
  final double thumbnailWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final radius = BorderRadius.circular(SctvMotion.radiusLg);

    return AdaptivePressCard(
      onTap: onTap,
      color: theme.cardColor,
      borderRadius: radius,
      border: BorderSide(color: extraColors.borderSubtle, width: 1),
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: thumbnailWidth,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SctvMotion.radiusSm),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    SctvPosterImage(
                      imageUrl: coverUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: (thumbnailWidth * 2).round(),
                    ),
                    if (progressFraction != null && progressFraction! > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ProgressOverlayBar(
                          progress: progressFraction!,
                          height: 3,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (statusLabel != null && statusLabel!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    statusLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: statusHighlighted
                          ? extraColors.statusSuccess
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 4),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Shared end-to-start swipe-to-delete wrapper with consistent destructive
/// backdrop styling across Bookmarks and History lists.
class SwipeToDeleteTile extends StatelessWidget {
  /// Creates a [SwipeToDeleteTile].
  const SwipeToDeleteTile({
    super.key,
    required this.dismissKey,
    required this.onDismissed,
    required this.child,
    this.actionLabel = '删除',
    this.borderRadius = const BorderRadius.all(
      Radius.circular(SctvMotion.radiusLg),
    ),
  });

  /// Unique key identifying the dismissible item.
  final Key dismissKey;

  /// Callback invoked once the swipe gesture completes.
  final VoidCallback onDismissed;

  /// Foreground tile widget.
  final Widget child;

  /// Label displayed next to the delete icon in the revealed background.
  final String actionLabel;

  /// Corner radius matching [child]'s card surface.
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Dismissible(
      key: dismissKey,
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismissed(),
      background: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: borderRadius,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 6),
                Text(
                  actionLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
