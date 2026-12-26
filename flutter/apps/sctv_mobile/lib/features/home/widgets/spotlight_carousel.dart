import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../home_controller.dart';

/// Infinite-loop horizontal carousel highlighting the latest broadcast editions
/// of pinned and flagship programmes.
class SpotlightCarousel extends StatefulWidget {
  /// Creates a [SpotlightCarousel].
  const SpotlightCarousel({
    super.key,
    required this.entries,
    required this.onTapEntry,
    this.autoAdvanceInterval = const Duration(seconds: 5),
  });

  /// Spotlight entries to cycle through.
  final List<SpotlightEntry> entries;

  /// Invoked when the user taps a spotlight card.
  final ValueChanged<SpotlightEntry> onTapEntry;

  /// Delay between automatic slide advances when multiple entries are shown.
  final Duration autoAdvanceInterval;

  @override
  State<SpotlightCarousel> createState() => _SpotlightCarouselState();
}

class _SpotlightCarouselState extends State<SpotlightCarousel> {
  static const int _virtualLoopMultiplier = 1000;

  PageController? _pageController;
  Timer? _autoAdvanceTimer;
  double? _lastViewportFraction;
  int _activeIndex = 0;
  bool _userDragging = false;

  int get _entryCount => widget.entries.length;
  bool get _canLoop => _entryCount > 1;

  int _anchorPage(int actualIndex) =>
      (_virtualLoopMultiplier ~/ 2) * _entryCount + actualIndex;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextFraction = MediaQuery.sizeOf(context).width >= 600 ? 0.62 : 0.92;
    if (_pageController == null || _lastViewportFraction != nextFraction) {
      final oldController = _pageController;
      _lastViewportFraction = nextFraction;
      _pageController = PageController(
        initialPage: _canLoop ? _anchorPage(_activeIndex) : 0,
        viewportFraction: nextFraction,
      );
      if (oldController != null) {
        // Defer disposal until after the frame so ScrollableState swaps off
        // the previous PageController before it is disposed.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => oldController.dispose(),
        );
      }
    }
    _syncAutoAdvanceTimer();
  }

  @override
  void didUpdateWidget(covariant SpotlightCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries.length != widget.entries.length) {
      _activeIndex = _entryCount == 0 ? 0 : _activeIndex % _entryCount;
      final controller = _pageController;
      if (controller != null && controller.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !controller.hasClients) {
            return;
          }
          controller.jumpToPage(_canLoop ? _anchorPage(_activeIndex) : 0);
        });
      }
      _syncAutoAdvanceTimer();
    } else if (oldWidget.autoAdvanceInterval != widget.autoAdvanceInterval) {
      _syncAutoAdvanceTimer();
    }
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _pageController?.dispose();
    super.dispose();
  }

  void _syncAutoAdvanceTimer() {
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = null;

    if (!_canLoop || !mounted) {
      return;
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations || _userDragging) {
      return;
    }

    _autoAdvanceTimer = Timer.periodic(widget.autoAdvanceInterval, (_) {
      final controller = _pageController;
      if (!mounted || _userDragging || controller == null || !controller.hasClients) {
        return;
      }

      final currentPage = controller.page?.round() ?? _anchorPage(_activeIndex);
      unawaited(
        controller.animateToPage(
          currentPage + 1,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final viewportFraction = _lastViewportFraction ?? 0.92;
    final controller = _pageController;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Text(
            '最新播出',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth * viewportFraction - 10;
            final cardHeight = (cardWidth * 9 / 16).clamp(176.0, 260.0);

            return SizedBox(
              height: cardHeight,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollStartNotification &&
                      notification.dragDetails != null) {
                    _userDragging = true;
                    _syncAutoAdvanceTimer();
                  } else if (notification is ScrollEndNotification &&
                      _userDragging) {
                    _userDragging = false;
                    _syncAutoAdvanceTimer();
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: controller,
                  physics: adaptiveScrollPhysics(
                    context,
                    parent: const PageScrollPhysics(),
                  ),
                  itemCount: _canLoop ? null : _entryCount,
                  onPageChanged: (virtualIndex) {
                    final nextActual = virtualIndex % _entryCount;
                    if (nextActual != _activeIndex) {
                      setState(() => _activeIndex = nextActual);
                    }
                  },
                  itemBuilder: (context, virtualIndex) {
                    final entry = widget.entries[virtualIndex % _entryCount];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: _SpotlightCard(
                        key: ValueKey<String>(
                          'spotlight-card-${entry.programmeId}',
                        ),
                        entry: entry,
                        onTap: () => widget.onTapEntry(entry),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
        if (_canLoop) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(_entryCount, (index) {
              final selected = index == _activeIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: selected ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({
    super.key,
    required this.entry,
    required this.onTap,
  });

  final SpotlightEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final date = entry.broadcastDate?.trim();
    final metaLabel = (date != null && date.isNotEmpty)
        ? '${entry.programmeName} · $date'
        : entry.programmeName;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      semanticLabel: '$metaLabel，${entry.headline}',
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SctvPosterImage(
            imageUrl: entry.coverUrl,
            fallbackSeed: entry.programmeId,
            fallbackLabel: entry.programmeName,
            fit: BoxFit.cover,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0.0, 0.42, 1.0],
                colors: <Color>[
                  Color(0x33000000),
                  Color(0x14000000),
                  Color(0xCC06080C),
                ],
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x990D0F14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        '最新',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (entry.isPinned) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          CupertinoIcons.pin_fill,
                          size: 10,
                          color: Colors.white,
                        ),
                        SizedBox(width: 3),
                        Text(
                          '置顶',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  metaLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
