import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';

void main() {
  group('playback_constants', () {
    test('isWatchCompleted enforces uniform 95% threshold', () {
      expect(isWatchCompleted(positionMs: 9500, durationMs: 10000), isTrue);
      expect(isWatchCompleted(positionMs: 10000, durationMs: 10000), isTrue);
      expect(isWatchCompleted(positionMs: 9499, durationMs: 10000), isFalse);
      expect(isWatchCompleted(positionMs: 5000, durationMs: 0), isFalse);
      expect(isWatchCompleted(positionMs: -100, durationMs: 10000), isFalse);
    });

    test('computeWatchProgressFraction clamps values safely', () {
      expect(
        computeWatchProgressFraction(positionMs: 500, durationMs: 1000),
        0.5,
      );
      expect(
        computeWatchProgressFraction(positionMs: 2000, durationMs: 1000),
        1.0,
      );
      expect(
        computeWatchProgressFraction(positionMs: -10, durationMs: 1000),
        0.0,
      );
      expect(computeWatchProgressFraction(positionMs: 500, durationMs: 0), 0.0);
    });
  });

  group('formatters', () {
    test('formatDuration and formatDurationMs render MM:SS and H:MM:SS', () {
      expect(formatDuration(Duration.zero), '00:00');
      expect(formatDuration(const Duration(seconds: -5)), '00:00');
      expect(formatDuration(const Duration(minutes: 4, seconds: 9)), '04:09');
      expect(
        formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
      expect(formatDurationMs(65000), '01:05');
      expect(formatDurationMs(-50), '00:00');
    });

    test('formatBytes formats units and supports custom unknownLabel', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(-1, unknownLabel: '未知大小'), '未知大小');
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(1572864), '1.5 MB');
      expect(formatBytes(1610612736), '1.50 GB');
    });

    test('formatPlaybackSpeed strips redundant trailing zeros', () {
      expect(formatPlaybackSpeed(0.75), '0.75x');
      expect(formatPlaybackSpeed(1.0), '1x');
      expect(formatPlaybackSpeed(1.25), '1.25x');
      expect(formatPlaybackSpeed(1.5), '1.5x');
      expect(formatPlaybackSpeed(2.0), '2x');
    });

    test('parseStrictIsoDate rejects impossible calendar dates', () {
      expect(parseStrictIsoDate('2024-02-29'), DateTime(2024, 2, 29));
      expect(parseStrictIsoDate('2025-02-29'), isNull);
      expect(parseStrictIsoDate('2025-02-30'), isNull);
      expect(parseStrictIsoDate('not-a-date'), isNull);
      expect(formatIsoDate(2026, 3, 5), '2026-03-05');
    });
  });

  group('clampToUtf8Bytes', () {
    test('strips trailing dots and spaces after byte clamping', () {
      expect(clampToUtf8Bytes('abc.  ', 5), 'abc');
      expect(clampToUtf8Bytes('四川新闻联播', 7), '四川');
    });
  });
}
