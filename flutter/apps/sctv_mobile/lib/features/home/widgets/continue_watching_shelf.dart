import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

/// Horizontal shelf displaying up to 6 recent watch history entries with
/// inline crimson progress bars and a trailing `全部 ›` navigation link.
class ContinueWatchingShelf extends StatelessWidget {
  /// Maximum number of recent items rendered in the horizontal shelf.
  static const int maxVisibleItems = 6;

  /// Creates a [ContinueWatchingShelf].
  const ContinueWatchingShelf({
    super.key,
    required this.entries,
    required this.onTapEntry,
    required this.onTapSeeAll,
  });

  /// Watch history ordered most-recently-updated first.
  final List<WatchHistoryEntry> entries;

  /// Invoked when the user taps a resume card.
  final ValueChanged<WatchHistoryEntry> onTapEntry;

  /// Invoked when the user taps the trailing `全部 ›` button.
  final VoidCallback onTapSeeAll;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);
    final visible = entries.take(maxVisibleItems).toList(growable: false);
    final cardWidth = MediaQuery.sizeOf(context).width >= 600 ? 208.0 : 176.0;
    final posterHeight = cardWidth * 9 / 16;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.45);
    final shelfHeight = posterHeight + (62.0 * textScale);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 8, 10),
          child: Row(
            children: <Widget>[
              Text(
                '继续观看',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const Spacer(),
              Semantics(
                button: true,
                label: '查看全部观看历史',
                child: AdaptivePressCard(
                  key: const ValueKey<String>('continue-all-button'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTapSeeAll,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '全部',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        isCupertino
                            ? CupertinoIcons.chevron_right
                            : Icons.chevron_right_rounded,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: shelfHeight,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            physics: adaptiveScrollPhysics(context),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final entry = visible[index];
              return SizedBox(
                width: cardWidth,
                child: _ContinueWatchingCard(
                  key: ValueKey<String>('continue-card-${entry.contentId}'),
                  entry: entry,
                  posterHeight: posterHeight,
                  onTap: () => onTapEntry(entry),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContinueWatchingCard extends StatelessWidget {
  const _ContinueWatchingCard({
    super.key,
    required this.entry,
    required this.posterHeight,
    required this.onTap,
  });

  final WatchHistoryEntry entry;
  final double posterHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = entry.durationMs > 0
        ? (entry.positionMs / entry.durationMs).clamp(0.0, 1.0)
        : 0.0;
    final badge = _formatProgressBadge(entry.positionMs, entry.durationMs);
    final date = entry.broadcastDate?.trim();
    final meta = (date != null && date.isNotEmpty)
        ? '${entry.programmeName} · $date'
        : entry.programmeName;
    final displayTitle =
        entry.title.trim().isNotEmpty ? entry.title.trim() : entry.programmeName;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      color: theme.cardColor,
      semanticLabel: '$displayTitle，$meta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: posterHeight,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                SctvPosterImage(
                  imageUrl: entry.coverUrl,
                  fallbackSeed: entry.programmeId,
                  fallbackLabel: entry.programmeName,
                  fit: BoxFit.cover,
                ),
                if (badge != null)
                  Positioned(
                    right: 6,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xBD0D0F14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ProgressOverlayBar(progress: progress),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String? _formatProgressBadge(int positionMs, int durationMs) {
    if (durationMs <= 0) {
      return null;
    }

    final safePosition = positionMs < 0 ? 0 : positionMs;
    if (safePosition >= durationMs) {
      return '已看完';
    }
    if (safePosition == 0) {
      return null;
    }

    final remainingSeconds = (durationMs - safePosition) ~/ 1000;
    final hours = remainingSeconds ~/ 3600;
    final minutes = (remainingSeconds % 3600) ~/ 60;
    final seconds = remainingSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '剩 $hours:$mm:$ss' : '剩 $mm:$ss';
  }
}
