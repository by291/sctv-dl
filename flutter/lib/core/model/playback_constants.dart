/// Supported playback speed multipliers shared across Player settings and Settings screen.
const List<double> sctvPlaybackSpeeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];

/// Fraction of total video duration (`>= 95%`) at which a clip is treated as
/// completed across Home, Bookmarks, History, Search, and Player resume logic.
const double sctvCompletionFraction = 0.95;

/// Default connection timeout shared across metadata, download, and image HTTP clients.
const Duration sctvConnectTimeout = Duration(seconds: 15);

/// Default response/read timeout shared across metadata, download, and image HTTP clients.
const Duration sctvReceiveTimeout = Duration(seconds: 20);

/// Returns `true` when [positionMs] has reached or exceeded [sctvCompletionFraction]
/// (`95%`) of a known positive [durationMs].
bool isWatchCompleted({required int positionMs, required int durationMs}) {
  if (durationMs <= 0) {
    return false;
  }

  final clampedPosition = positionMs.clamp(0, durationMs);
  return clampedPosition >= (durationMs * sctvCompletionFraction).round();
}

/// Computes a clamped `0.0..1.0` watch progress fraction, returning `0.0` when
/// [durationMs] is unknown or non-positive.
double computeWatchProgressFraction({
  required int positionMs,
  required int durationMs,
}) {
  if (durationMs <= 0) {
    return 0.0;
  }

  return (positionMs / durationMs).clamp(0.0, 1.0);
}
