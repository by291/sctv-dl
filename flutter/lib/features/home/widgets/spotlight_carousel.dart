import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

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
    final nextFraction = MediaQuery.sizeOf(context).width >= 600 ? 0.56 : 0.84;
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

    if (!mounted) {
      return;
    }

    // Pause automatic slide advances whenever this subtree is hidden inside an
    // inactive IndexedStack tab or covered by a pushed full-screen route (such
    // as /watch). Reading TickerMode.valuesOf registers an inherited dependency
    // so didChangeDependencies automatically resumes the timer on return.
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!_canLoop || !tickerEnabled || disableAnimations || _userDragging) {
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

    final controller = _pageController;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 600;
    final cardHeight = isWide ? 212.0 : 184.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cardLogicalWidth = screenWidth * (_lastViewportFraction ?? (isWide ? 0.56 : 0.84));
    final posterCacheWidth = SctvPosterImage.resolveMemCacheWidth(
      logicalWidth: cardLogicalWidth,
      devicePixelRatio: dpr,
      maxWidth: 960,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: SctvSectionHeader(
            title: '最新播出',
            count: widget.entries.length,
          ),
        ),
        SizedBox(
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
              padEnds: false,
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
                  padding: EdgeInsets.only(
                    left: 12,
                    right: _canLoop ? 0 : 12,
                  ),
                  child: _SpotlightCard(
                    key: ValueKey<String>(
                      'spotlight-card-${entry.programmeId}',
                    ),
                    entry: entry,
                    posterCacheWidth: posterCacheWidth,
                    onTap: () => widget.onTapEntry(entry),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({
    super.key,
    required this.entry,
    required this.posterCacheWidth,
    required this.onTap,
  });

  final SpotlightEntry entry;
  final int posterCacheWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCupertino = isCupertinoPlatform(context);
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
            memCacheWidth: posterCacheWidth,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0.0, 0.38, 0.68, 1.0],
                colors: <Color>[
                  Color(0x40000000),
                  Color(0x00000000),
                  Color(0x8F000000),
                  Color(0xD6000000),
                ],
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 52,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (entry.isPinned) ...<Widget>[
                        Icon(
                          isCupertino
                              ? CupertinoIcons.pin_fill
                              : Icons.push_pin_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 3),
                      ],
                      Text(
                        entry.isPinned ? '置顶 · 最新' : '最新',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
                if (date != null && date.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x85000000),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        date,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          height: 1.15,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0x7A000000),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isCupertino
                    ? CupertinoIcons.play_fill
                    : Icons.play_arrow_rounded,
                size: isCupertino ? 15 : 20,
                color: Colors.white,
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  entry.programmeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
