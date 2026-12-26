import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../sctv_playback_controller.dart';
import '../sctv_playback_state.dart';

/// Dedicated timeline widget isolating `position`, `bufferedPosition`, and
/// `duration` ticks (plus local scrub previews) from the rest of the player
/// chrome. Mounted only while playback controls are visible.
class PlayerScrubberRow extends ConsumerWidget {
  /// Creates a [PlayerScrubberRow].
  const PlayerScrubberRow({
    super.key,
    required this.scrubValueMsNotifier,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
    required this.boldTimestamps,
  });

  /// Live millisecond drag value while the user scrubs the slider.
  final ValueNotifier<double?> scrubValueMsNotifier;

  /// Callback when scrubbing begins.
  final ValueChanged<double> onScrubStart;

  /// Callback on each scrubber drag update.
  final ValueChanged<double> onScrubUpdate;

  /// Callback when scrubbing finishes and seeks.
  final ValueChanged<double> onScrubEnd;

  /// Whether timestamps use medium font weight (portrait mode).
  final bool boldTimestamps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timeline = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          position: s.position,
          bufferedPosition: s.bufferedPosition,
          duration: s.duration,
        ),
      ),
    );
    final weight = boldTimestamps ? FontWeight.w500 : null;

    return ValueListenableBuilder<double?>(
      valueListenable: scrubValueMsNotifier,
      builder: (context, scrubMs, _) {
        final effectivePos = scrubMs != null
            ? Duration(milliseconds: scrubMs.round())
            : timeline.position;

        return Row(
          children: <Widget>[
            Text(
              formatPlaybackDuration(effectivePos),
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: weight,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactScrubber(
                position: effectivePos,
                bufferedPosition: timeline.bufferedPosition,
                duration: timeline.duration,
                onScrubStart: onScrubStart,
                onScrubUpdate: onScrubUpdate,
                onScrubEnd: onScrubEnd,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatPlaybackDuration(timeline.duration),
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11.5,
                fontWeight: weight,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CompactScrubber extends StatelessWidget {
  const _CompactScrubber({
    required this.position,
    required this.bufferedPosition,
    required this.duration,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
  });

  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;

  @override
  Widget build(BuildContext context) {
    final hasDuration = duration.inMilliseconds > 0;
    final maxMs = hasDuration ? duration.inMilliseconds.toDouble() : 1.0;
    final clampedMs = hasDuration
        ? position.inMilliseconds.toDouble().clamp(0.0, maxMs)
        : 0.0;
    final clampedBufferedMs = hasDuration
        ? bufferedPosition.inMilliseconds.toDouble().clamp(clampedMs, maxMs)
        : 0.0;

    return SizedBox(
      height: 28,
      child: SliderTheme(
        data: SliderThemeData(
          trackHeight: 4.0,
          activeTrackColor: SctvColors.darkPrimary,
          secondaryActiveTrackColor: Colors.white.withValues(alpha: 0.54),
          inactiveTrackColor: Colors.white.withValues(alpha: 0.30),
          thumbColor: SctvColors.darkPrimary,
          overlayColor: SctvColors.darkPrimary.withValues(alpha: 0.22),
          trackShape: const _ExpressiveGapTrackShape(),
          thumbShape: const _VerticalBarThumbShape(),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        ),
        child: Slider(
          key: const ValueKey<String>('player-scrubber'),
          value: clampedMs,
          secondaryTrackValue: clampedBufferedMs,
          min: 0.0,
          max: maxMs,
          onChangeStart: hasDuration ? onScrubStart : null,
          onChanged: hasDuration ? onScrubUpdate : null,
          onChangeEnd: hasDuration ? onScrubEnd : null,
        ),
      ),
    );
  }
}

/// Custom Material 3 Expressive-inspired vertical bar thumb (`3.5 x 15`) matching
/// the restrained proportions tuned on the native Android player.
class _VerticalBarThumbShape extends SliderComponentShape {
  const _VerticalBarThumbShape();

  static const double _width = 3.5;
  static const double _height = 15.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size(_width, _height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final paint = Paint()
      ..color = sliderTheme.thumbColor ?? SctvColors.darkPrimary
      ..style = PaintingStyle.fill;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: _width, height: _height),
      const Radius.circular(_width / 2),
    );
    context.canvas.drawRRect(rect, paint);
  }
}

/// Rounded track shape leaving a tight `4px` breathing gap around the vertical
/// thumb while rendering both buffered and active progress cleanly.
class _ExpressiveGapTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _ExpressiveGapTrackShape();

  static const double _thumbGap = 4.0;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4.0;
    final trackLeft = offset.dx + 4.0;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2.0;
    final trackWidth = (parentBox.size.width - 8.0).clamp(0.0, double.infinity);
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (trackRect.width <= 0) {
      return;
    }

    final radius = Radius.circular(trackRect.height / 2);
    final activePaint = Paint()
      ..color = sliderTheme.activeTrackColor ?? SctvColors.darkPrimary;
    final bufferedPaint = Paint()
      ..color =
          sliderTheme.secondaryActiveTrackColor ??
          Colors.white.withValues(alpha: 0.54);
    final inactivePaint = Paint()
      ..color =
          sliderTheme.inactiveTrackColor ?? Colors.white.withValues(alpha: 0.3);

    final activeRight = (thumbCenter.dx - _thumbGap).clamp(
      trackRect.left,
      trackRect.right,
    );
    if (activeRight - trackRect.left > 1.0) {
      context.canvas.drawRRect(
        RRect.fromLTRBR(
          trackRect.left,
          trackRect.top,
          activeRight,
          trackRect.bottom,
          radius,
        ),
        activePaint,
      );
    }

    final inactiveLeft = (thumbCenter.dx + _thumbGap).clamp(
      trackRect.left,
      trackRect.right,
    );
    if (trackRect.right - inactiveLeft > 1.0) {
      context.canvas.drawRRect(
        RRect.fromLTRBR(
          inactiveLeft,
          trackRect.top,
          trackRect.right,
          trackRect.bottom,
          radius,
        ),
        inactivePaint,
      );

      if (secondaryOffset != null) {
        final bufferedRight = secondaryOffset.dx.clamp(
          inactiveLeft,
          trackRect.right,
        );
        if (bufferedRight - inactiveLeft > 1.0) {
          context.canvas.drawRRect(
            RRect.fromLTRBR(
              inactiveLeft,
              trackRect.top,
              bufferedRight,
              trackRect.bottom,
              radius,
            ),
            bufferedPaint,
          );
        }
      }
    }
  }
}
