import 'package:flutter/material.dart';

/// Subtle animated loading skeleton tuned for SCTV light and dark surfaces.
///
/// Honors [MediaQuery.disableAnimationsOf] by falling back to a calm static
/// surface block when reduced motion is active.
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

  @override
  State<ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<ShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        isDark ? const Color(0xFF1C202C) : const Color(0xFFE7E9F0);
    final highlightColor =
        isDark ? const Color(0xFF282E40) : const Color(0xFFF3F4F8);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget content;
    if (disableAnimations) {
      content = ColoredBox(color: baseColor);
    } else {
      content = AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final shift = _controller.value * 2.4 - 1.2;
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
