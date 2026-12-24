import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';

/**
 * Derived playback progress summary shared by Continue Watching cards and the
 * Watch History drawer so progress bars and labels remain consistent.
 */
export interface WatchProgressSummary {
  /** Clamped completion percentage between `0` and `100`. */
  percent: number;
  /** Short badge label overlaid on the thumbnail (e.g. `已看完`, `剩 12:34`). */
  badgeLabel: string | null;
  /** Human-readable status line describing current resume position. */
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
 * Computes percentage fill and concise Chinese labels for a history entry.
 */
export function getWatchProgressSummary(
  entry: WatchHistoryEntry,
): WatchProgressSummary {
  const position = Math.max(0, entry.positionSeconds);
  const duration = Math.max(0, entry.durationSeconds);

  if (entry.completed) {
    return {
      percent: 100,
      badgeLabel: '已看完',
      statusLabel: '已看完 · 点击重播',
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
          ? `观看至 ${formatPlaybackTime(position)} · 剩 ${remainingText}`
          : `片长 ${formatPlaybackTime(duration)}`,
    };
  }

  return {
    percent: 0,
    badgeLabel: null,
    statusLabel:
      position > 0
        ? `上次观看至 ${formatPlaybackTime(position)}`
        : '点击继续观看',
  };
}
