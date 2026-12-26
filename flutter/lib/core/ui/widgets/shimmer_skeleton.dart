import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Shared phase coordinator ensuring all mounted [ShimmerSkeleton] widgets
/// drive from a single reference-counted [Ticker] instead of allocating one
/// vsync `AnimationController` per loading tile.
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

/// Subtle animated loading skeleton tuned for SCTV light and dark surfaces.
///
/// Honors [MediaQuery.disableAnimationsOf] and [TickerMode.valuesOf] by falling
/// back to a calm static surface block when reduced motion is active or the
/// subtree is offscreen.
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
  bool _attachedToSharedClock = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;

    final needsSharedClock = !disableAnimations && tickerEnabled;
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
    final highlightColor = isDark
        ? const Color(0xFF282E40)
        : const Color(0xFFF3F4F8);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;

    Widget content;
    if (disableAnimations || !tickerEnabled) {
      content = ColoredBox(color: baseColor);
    } else {
      content = ValueListenableBuilder<double>(
        valueListenable: _SharedShimmerClock.phaseListenable,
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
          : ClipRRect(borderRadius: widget.borderRadius, child: content),
    );
  }
}
