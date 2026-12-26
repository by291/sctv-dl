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
    final pinnedSet = pinnedProgrammeIds.toSet();
    final columns = columnCountForWidth(MediaQuery.sizeOf(context).width);
    const horizontalPadding = 12.0;
    const crossAxisSpacing = 12.0;
    const mainAxisSpacing = 16.0;

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
            child: SctvSectionHeader(
              title: '节目广场',
              count: programmes.length,
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final availableWidth =
                constraints.crossAxisExtent - horizontalPadding * 2;
            final tileWidth =
                ((availableWidth - (columns - 1) * crossAxisSpacing) / columns)
                    .clamp(80.0, double.infinity);
            final posterHeight = tileWidth * 9 / 16;
            final textScale =
                MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);
            final mainAxisExtent = posterHeight + (32.0 * textScale);

            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: mainAxisSpacing,
                  crossAxisSpacing: crossAxisSpacing,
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

    // Borderless editorial poster card: rounded 16:9 poster directly above
    // the programme name, eliminating extra white card chrome.
    return AdaptivePressCard(
      onTap: onTap,
      onLongPress: () {
        HapticFeedback.selectionClick();
        onLongPress();
      },
      borderRadius: BorderRadius.circular(12),
      semanticLabel: isPinned ? '${programme.name}，已置顶' : programme.name,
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
                    imageUrl: programme.coverUrl,
                    fallbackSeed: programme.id,
                    fallbackLabel: programme.name,
                    fit: BoxFit.cover,
                  ),
                  if (isPinned)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '置顶',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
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
                              padding: const EdgeInsets.only(top: 6, right: 6),
                              child: Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isPinned
                                      ? colorScheme.primary.withValues(alpha: 0.92)
                                      : const Color(0x6B000000),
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
                                  size: 15,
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
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              programme.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                height: 1.3,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
