import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

/// Responsive `节目广场` poster grid rendering 2 columns on phones (`< 600`)
/// and 3–5 columns across tablet widths (`>= 600`).
class ProgrammeGrid extends StatelessWidget {
  /// Creates a [ProgrammeGrid] sliver group.
  const ProgrammeGrid({
    super.key,
    required this.programmes,
    required this.pinnedProgrammeIds,
    required this.onTapProgramme,
    required this.onTogglePin,
    required this.onLongPressProgramme,
  });

  /// Programmes already sorted with pinned entries first.
  final List<Programme> programmes;

  /// Set or ordered list of currently pinned programme IDs.
  final List<String> pinnedProgrammeIds;

  /// Invoked when the user taps a programme card to browse/watch.
  final ValueChanged<Programme> onTapProgramme;

  /// Invoked when the user taps a card's discreet corner pin button.
  final ValueChanged<Programme> onTogglePin;

  /// Invoked when the user long-presses a programme card to open actions.
  final ValueChanged<Programme> onLongPressProgramme;

  /// Resolves responsive column count from logical screen [width].
  static int columnCountForWidth(double width) {
    if (width >= 1100) {
      return 5;
    }
    if (width >= 840) {
      return 4;
    }
    if (width >= 600) {
      return 3;
    }
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pinnedSet = pinnedProgrammeIds.toSet();
    final columns = columnCountForWidth(MediaQuery.sizeOf(context).width);
    const horizontalPadding = 16.0;
    const spacing = 12.0;

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '节目广场',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '共 ${programmes.length} 档',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final availableWidth =
                constraints.crossAxisExtent - horizontalPadding * 2;
            final tileWidth =
                ((availableWidth - (columns - 1) * spacing) / columns)
                    .clamp(80.0, double.infinity);
            final posterHeight = tileWidth * 9 / 16;
            final textScale =
                MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);
            final mainAxisExtent = posterHeight + (42.0 * textScale);

            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: spacing,
                  crossAxisSpacing: spacing,
                  mainAxisExtent: mainAxisExtent,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final programme = programmes[index];
                    final isPinned = pinnedSet.contains(programme.id);
                    return _ProgrammeCard(
                      key: ValueKey<String>('programme-card-${programme.id}'),
                      programme: programme,
                      posterHeight: posterHeight,
                      isPinned: isPinned,
                      onTap: () => onTapProgramme(programme),
                      onLongPress: () => onLongPressProgramme(programme),
                      onTogglePin: () => onTogglePin(programme),
                    );
                  },
                  childCount: programmes.length,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ProgrammeCard extends StatelessWidget {
  const _ProgrammeCard({
    super.key,
    required this.programme,
    required this.posterHeight,
    required this.isPinned,
    required this.onTap,
    required this.onLongPress,
    required this.onTogglePin,
  });

  final Programme programme;
  final double posterHeight;
  final bool isPinned;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    return AdaptivePressCard(
      onTap: onTap,
      onLongPress: () {
        HapticFeedback.selectionClick();
        onLongPress();
      },
      borderRadius: BorderRadius.circular(12),
      color: theme.cardColor,
      semanticLabel: isPinned ? '${programme.name}，已置顶' : programme.name,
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
                  imageUrl: programme.coverUrl,
                  fallbackSeed: programme.id,
                  fallbackLabel: programme.name,
                  fit: BoxFit.cover,
                ),
                if (isPinned)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '置顶',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Semantics(
                    button: true,
                    label: isPinned
                        ? '取消置顶${programme.name}'
                        : '置顶${programme.name}',
                    child: GestureDetector(
                      key: ValueKey<String>('programme-pin-${programme.id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTogglePin();
                      },
                      // Expand the tap area to 40x40 while keeping the visual pill compact.
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, right: 4),
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isPinned
                                    ? colorScheme.primary.withValues(alpha: 0.90)
                                    : const Color(0x880D0F14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isCupertino
                                    ? (isPinned
                                        ? CupertinoIcons.pin_fill
                                        : CupertinoIcons.pin)
                                    : (isPinned
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined),
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  programme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
