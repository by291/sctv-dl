import 'package:flutter/material.dart';

import '../theme/sctv_extra_colors.dart';

/// Thin linear progress overlay designed for the bottom edge of 16:9 thumbnails.
class ProgressOverlayBar extends StatelessWidget {
  /// Creates a [ProgressOverlayBar].
  const ProgressOverlayBar({
    super.key,
    required this.progress,
    this.height = 3.0,
    this.trackColor,
    this.fillColor,
  });

  /// Completion fraction clamped safely into `0.0..1.0`.
  final double progress;

  /// Bar thickness in logical pixels.
  final double height;

  /// Optional track background color; defaults to [SctvExtraColors.progressTrack].
  final Color? trackColor;

  /// Optional foreground progress color; defaults to the primary brand color.
  final Color? fillColor;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final resolvedTrack =
        trackColor ?? SctvExtraColors.of(context).progressTrack;
    final resolvedFill = fillColor ?? Theme.of(context).colorScheme.primary;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(color: resolvedTrack),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: clamped,
            heightFactor: 1.0,
            child: ColoredBox(color: resolvedFill),
          ),
        ),
      ),
    );
  }
}
