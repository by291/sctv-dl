import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Shared phase coordinator ensuring all mounted [ShimmerSkeleton] widgets
/// without an ancestor [ShimmerScope] drive from a single [Ticker] instead of
/// spinning up one vsync `AnimationController` per loading tile.
final class _SharedShimmerClock {
  static const int _periodMicroseconds = 1200 * 1000;

  static final ValueNotifier<double> _phase = ValueNotifier<double>(0.0);
  static Ticker? _ticker;
  static int _subscriberCount = 0;

  static ValueListenable<double> get phaseListenable => _phase;

  static bool get isTickerActive => _ticker?.isActive ?? false;

  static void attach() {
    _subscriberCount++;
    if (_subscriberCount == 1) {
      _ticker = Ticker(_onTick, debugLabel: 'SharedShimmerClock')..start();
    }
  }

  static void detach() {
    if (_subscriberCount <= 0) {
      return;
    }
    _subscriberCount--;
    if (_subscriberCount == 0) {
      _ticker?.stop();
      _ticker?.dispose();
      _ticker = null;
    }
  }

  static void _onTick(Duration elapsed) {
    final micros = elapsed.inMicroseconds % _periodMicroseconds;
    _phase.value = micros / _periodMicroseconds;
  }
}

/// Exposes whether the shared [ShimmerSkeleton] ticker is currently running.
@visibleForTesting
bool get debugIsSharedShimmerTickerActive => _SharedShimmerClock.isTickerActive;

/// Optional scope owning a single [AnimationController] shared by descendant
/// [ShimmerSkeleton] widgets.
///
/// Useful when a screen wants a locally scoped shimmer wave; even without an
/// explicit [ShimmerScope], [ShimmerSkeleton] automatically shares one
/// reference-counted global ticker across all mounted animated skeletons.
class ShimmerScope extends StatefulWidget {
  /// Creates a [ShimmerScope].
  const ShimmerScope({
    super.key,
    required this.child,
  });

  /// Descendant subtree sharing this scope's shimmer animation phase.
  final Widget child;

  /// Returns the shared shimmer animation from the nearest ancestor
  /// [ShimmerScope], or `null` when none is mounted.
  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerScopeInherited>()
        ?.animation;
  }

  @override
  State<ShimmerScope> createState() => _ShimmerScopeState();
}

class _ShimmerScopeState extends State<ShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (disableAnimations || !tickerEnabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerScopeInherited(
      animation: _controller,
      child: widget.child,
    );
  }
}

class _ShimmerScopeInherited extends InheritedWidget {
  const _ShimmerScopeInherited({
    required this.animation,
    required super.child,
  });

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_ShimmerScopeInherited oldWidget) =>
      animation != oldWidget.animation;
}

/// Subtle animated loading skeleton tuned for SCTV light and dark surfaces.
///
/// Honors [MediaQuery.disableAnimationsOf] and [TickerMode.valuesOf] by falling back
/// to a calm static surface block when reduced motion is active or the subtree
/// is offscreen. Shares a single shimmer ticker across all mounted skeletons
/// rather than allocating a per-tile [AnimationController].
class ShimmerSkeleton extends StatefulWidget {
  /// Creates a [ShimmerSkeleton].
  const ShimmerSkeleton({
    super.key,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
  });

  /// Optional fixed width for the skeleton box.
  final double? width;

  /// Optional fixed height for the skeleton box.
  final double? height;

  /// Corner radius applied to the placeholder block.
  final BorderRadius borderRadius;

  /// Base placeholder surface color matching [ShimmerSkeleton]'s resting tone.
  static Color baseColorFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF1C202C)
          : const Color(0xFFE7E9F0);

  @override
  State<ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<ShimmerSkeleton> {
  Animation<double>? _scopedAnimation;
  bool _attachedToSharedClock = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    _scopedAnimation = ShimmerScope.maybeOf(context);

    final needsSharedClock =
        _scopedAnimation == null && !disableAnimations && tickerEnabled;
    if (needsSharedClock && !_attachedToSharedClock) {
      _attachedToSharedClock = true;
      _SharedShimmerClock.attach();
    } else if (!needsSharedClock && _attachedToSharedClock) {
      _attachedToSharedClock = false;
      _SharedShimmerClock.detach();
    }
  }

  @override
  void dispose() {
    if (_attachedToSharedClock) {
      _attachedToSharedClock = false;
      _SharedShimmerClock.detach();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final baseColor = ShimmerSkeleton.baseColorFor(brightness);
    final highlightColor =
        isDark ? const Color(0xFF282E40) : const Color(0xFFF3F4F8);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;

    Widget content;
    if (disableAnimations || !tickerEnabled) {
      content = ColoredBox(color: baseColor);
    } else {
      final phaseListenable =
          _scopedAnimation ?? _SharedShimmerClock.phaseListenable;
      content = ValueListenableBuilder<double>(
        valueListenable: phaseListenable,
        builder: (context, phase, _) {
          final shift = phase * 2.4 - 1.2;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(shift - 0.8, 0),
                end: Alignment(shift + 0.8, 0),
                colors: <Color>[baseColor, highlightColor, baseColor],
              ),
            ),
          );
        },
      );
    }

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: widget.borderRadius == BorderRadius.zero
          ? content
          : ClipRRect(
              borderRadius: widget.borderRadius,
              child: content,
            ),
    );
  }
}
