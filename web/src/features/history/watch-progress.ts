import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';

/**
 * Derived playback progress summary shared by Continue Watching cards,
 * Watch History rows, and episode list items.
 *
 * Each surface should pick at most ONE textual cue (`badgeLabel` OR
 * `statusLabel`) alongside the hairline progress bar so the same progress fact
 * is never repeated multiple times on one card.
 */
export interface WatchProgressSummary {
  /** Clamped completion percentage between `0` and `100`. */
  percent: number;
  /** Short badge label for thumbnail overlays (e.g. `已看完`, `剩 12:34`). */
  badgeLabel: string | null;
  /** Compact inline time label for list rows (e.g. `00:09 / 00:45`, `已看完`). */
  statusLabel: string;
}

/**
 * Formats a non-negative duration in seconds as `MM:SS` or `H:MM:SS`.
 */
export function formatPlaybackTime(seconds: number): string {
  const safeSeconds =
    Number.isFinite(seconds) && seconds > 0 ? Math.floor(seconds) : 0;

  const hours = Math.floor(safeSeconds / 3600);
  const minutes = Math.floor((safeSeconds % 3600) / 60);
  const remainderSeconds = safeSeconds % 60;

  const paddedSeconds = String(remainderSeconds).padStart(2, '0');

  if (hours > 0) {
    const paddedMinutes = String(minutes).padStart(2, '0');
    return `${hours}:${paddedMinutes}:${paddedSeconds}`;
  }

  return `${String(minutes).padStart(2, '0')}:${paddedSeconds}`;
}

/**
 * Computes percentage fill and non-redundant concise Chinese labels for a
 * watch-history entry.
 */
export function getWatchProgressSummary(
  entry: WatchHistoryEntry,
): WatchProgressSummary {
  const position =
    Number.isFinite(entry.positionSeconds) && entry.positionSeconds > 0
      ? entry.positionSeconds
      : 0;
  const duration =
    Number.isFinite(entry.durationSeconds) && entry.durationSeconds > 0
      ? entry.durationSeconds
      : 0;

  if (entry.completed) {
    return {
      percent: 100,
      badgeLabel: '已看完',
      statusLabel: '已看完',
    };
  }

  if (duration > 0) {
    const ratio = Math.min(1, Math.max(0, position / duration));
    const remainingSeconds = Math.max(0, duration - position);
    const remainingText = formatPlaybackTime(remainingSeconds);

    return {
      percent: Math.round(ratio * 100),
      badgeLabel: position > 0 ? `剩 ${remainingText}` : null,
      statusLabel:
        position > 0
          ? `${formatPlaybackTime(position)} / ${formatPlaybackTime(duration)}`
          : formatPlaybackTime(duration),
    };
  }

  return {
    percent: 0,
    badgeLabel: null,
    statusLabel: position > 0 ? formatPlaybackTime(position) : '',
  };
}
