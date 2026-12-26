final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Formats a [Duration] into `MM:SS` (or `H:MM:SS` when at least one hour long).
///
/// Negative durations are clamped to `00:00`.
String formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  final paddedSeconds = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final paddedMinutes = minutes.toString().padLeft(2, '0');
    return '$hours:$paddedMinutes:$paddedSeconds';
  }

  final paddedMinutes = minutes.toString().padLeft(2, '0');
  return '$paddedMinutes:$paddedSeconds';
}

/// Formats millisecond timestamps via [formatDuration], clamping negatives to `00:00`.
String formatDurationMs(int milliseconds) {
  return formatDuration(
    Duration(milliseconds: milliseconds < 0 ? 0 : milliseconds),
  );
}

/// Formats a byte count into a human-readable `B` / `KB` / `MB` / `GB` label.
///
/// Non-positive values return [unknownLabel] (defaults to `'0 B'`).
String formatBytes(int bytes, {String unknownLabel = '0 B'}) {
  if (bytes <= 0) {
    return unknownLabel;
  }

  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;

  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

/// Formats a playback speed multiplier cleanly (for example, `1.0` → `'1x'`,
/// `1.25` → `'1.25x'`, `1.5` → `'1.5x'`).
String formatPlaybackSpeed(double speed) {
  if ((speed - speed.roundToDouble()).abs() < 0.001) {
    return '${speed.round()}x';
  }

  final formatted = speed.toStringAsFixed(2);
  if (formatted.endsWith('0')) {
    return '${formatted.substring(0, formatted.length - 1)}x';
  }
  return '${formatted}x';
}

/// Formats Gregorian `(year, month, day)` components into `YYYY-MM-DD`.
String formatIsoDate(int year, int month, int day) {
  final y = year.toString().padLeft(4, '0');
  final m = month.toString().padLeft(2, '0');
  final d = day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Returns `true` when [value] matches strict `YYYY-MM-DD` syntax and represents
/// a real Gregorian calendar date (rejecting impossible days like `2025-02-29`).
bool isStrictIsoDate(String value) => parseStrictIsoDate(value) != null;

/// Parses a strict `YYYY-MM-DD` Gregorian calendar date, returning `null` if the
/// syntax is invalid or the day overflows the month (for example, `2021-02-30`).
DateTime? parseStrictIsoDate(String value) {
  final match = _isoDatePattern.firstMatch(value);
  if (match == null) {
    return null;
  }

  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);

  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }

  // Dart's DateTime constructor silently wraps out-of-range days (e.g. Feb 30 -> Mar 2),
  // so verify every component round-trips unchanged.
  final probe = DateTime(year, month, day);
  if (probe.year != year || probe.month != month || probe.day != day) {
    return null;
  }

  return probe;
}
