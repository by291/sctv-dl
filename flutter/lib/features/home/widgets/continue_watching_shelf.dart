import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../home_controller.dart';

/// Value-equal wrapper around the top-6 watch history slice so Riverpod's
/// `.select(...)` skips rebuilds when entries outside the visible shelf change.
@immutable
final class _TopHistorySlice {
  const _TopHistorySlice(this.entries);

  final List<WatchHistoryEntry> entries;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _TopHistorySlice && listEquals(entries, other.entries);

  @override
  int get hashCode => Object.hashAll(entries);
}

/// Horizontal shelf displaying up to 6 recent watch history entries with
/// inline crimson progress bars and a trailing `全部 ›` navigation link.
///
/// Subscribes directly to the top-6 slice of [homeWatchHistoryProvider] so
/// periodic 5-second watch-history writes remain isolated to this shelf rather
/// than waking the full `HomeScreen` tree.
class ContinueWatchingShelf extends ConsumerWidget {
  /// Maximum number of recent items rendered in the horizontal shelf.
  static const int maxVisibleItems = 6;

  /// Creates a [ContinueWatchingShelf].
  const ContinueWatchingShelf({
    super.key,
    required this.onTapEntry,
    required this.onTapSeeAll,
  });

  /// Invoked when the user taps a resume card.
  final ValueChanged<WatchHistoryEntry> onTapEntry;

  /// Invoked when the user taps the trailing `全部 ›` button.
  final VoidCallback onTapSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = ref.watch(
      homeWatchHistoryProvider.select((asyncHistory) {
        final entries = asyncHistory.value;
        if (entries == null || entries.isEmpty) {
          return const _TopHistorySlice(<WatchHistoryEntry>[]);
        }
        return _TopHistorySlice(
          entries.take(maxVisibleItems).toList(growable: false),
        );
      }),
    );
    final visible = slice.entries;
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);
    final cardWidth = MediaQuery.sizeOf(context).width >= 600 ? 240.0 : 216.0;
    final posterHeight = cardWidth * 9 / 16;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final posterCacheWidth = SctvPosterImage.resolveMemCacheWidth(
      logicalWidth: cardWidth,
      devicePixelRatio: dpr,
      maxWidth: 480,
    );
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.45);
    final shelfHeight = posterHeight + (56.0 * textScale);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 22, 4, 12),
          child: SctvSectionHeader(
            title: '继续观看',
            trailing: AdaptivePressCard(
              key: const ValueKey<String>('continue-all-button'),
              borderRadius: BorderRadius.circular(8),
              onTap: onTapSeeAll,
              semanticLabel: '查看全部观看历史',
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '全部',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    isCupertino
                        ? CupertinoIcons.chevron_right
                        : Icons.chevron_right_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: shelfHeight,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                  posterCacheWidth: posterCacheWidth,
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
    required this.posterCacheWidth,
    required this.onTap,
  });

  final WatchHistoryEntry entry;
  final double posterHeight;
  final int posterCacheWidth;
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

    // Borderless editorial card: crisp 16:9 poster followed directly by
    // title and metadata without an enclosing white box.
    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      semanticLabel: '$displayTitle，$meta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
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
                    memCacheWidth: posterCacheWidth,
                  ),
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            Color(0x00000000),
                            Color(0xA6000000),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      right: 8,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xAD000000),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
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
          ),
          const SizedBox(height: 8),
          Text(
            displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              height: 1.3,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.3,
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
    if (safePosition >= durationMs || durationMs - safePosition < 1000) {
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
