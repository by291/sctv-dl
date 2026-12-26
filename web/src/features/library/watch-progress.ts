import { formatPlaybackTime } from '@/lib/format-time';
import type { WatchHistoryEntry } from '@/stores/history-store';

/**
 * Derived playback progress summary shared by Continue Watching cards,
 * Library drawers, and episode list items.
 *
 * Each surface should pick at most ONE textual cue (`badgeLabel` OR
 * `statusLabel`) alongside the hairline progress bar so progress facts are
 * never repeated on the same card.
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
 * Computes percentage fill and concise Chinese progress labels for a watch
 * history record.
 */
export function getWatchProgressSummary(entry: WatchHistoryEntry): WatchProgressSummary {
  const position =
    Number.isFinite(entry.positionSeconds) && entry.positionSeconds > 0 ? entry.positionSeconds : 0;
  const duration =
    Number.isFinite(entry.durationSeconds) && entry.durationSeconds > 0 ? entry.durationSeconds : 0;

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

    return {
      percent: Math.round(ratio * 100),
      badgeLabel: position > 0 ? `剩 ${formatPlaybackTime(remainingSeconds)}` : null,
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
