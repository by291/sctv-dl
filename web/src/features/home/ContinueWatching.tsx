import { ChevronRight, Play, RotateCcw } from 'lucide-react';
import { useMemo } from 'react';

import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import styles from './ContinueWatching.module.css';

const DEFAULT_MAX_CARDS = 3;

/**
 * Props accepted by {@link ContinueWatching}.
 */
export interface ContinueWatchingProps {
  /** Watch history entries ordered most-recent first. */
  entries: WatchHistoryEntry[];
  /** Invoked when the user clicks a card to resume playback. */
  onResume: (entry: WatchHistoryEntry) => void;
  /** Optional callback for the "查看全部" action when history exceeds `maxItems`. */
  onOpenHistory?: (() => void) | undefined;
  /** Maximum number of horizontal cards displayed. Defaults to `3`. */
  maxItems?: number | undefined;
}

/**
 * Compact 3-column "继续观看" strip showing the most recently watched episodes
 * with 16:9 thumbnails, hairline progress bars, remaining/completed labels, and
 * one-click resume. Renders nothing when `entries` is empty.
 */
export function ContinueWatching({
  entries,
  onResume,
  onOpenHistory,
  maxItems = DEFAULT_MAX_CARDS,
}: ContinueWatchingProps) {
  const featured = useMemo(
    () => entries.slice(0, Math.max(0, maxItems)),
    [entries, maxItems],
  );

  if (featured.length === 0) {
    return null;
  }

  const hasMore = entries.length > featured.length;

  return (
    <section className={styles.section} aria-labelledby="continue-watching-title">
      <div className={styles.header}>
        <div className={styles.titleRow}>
          <span className={styles.accentBar} aria-hidden="true" />
          <h2 id="continue-watching-title" className={styles.heading}>
            继续观看
          </h2>
          <span className={styles.count}>{entries.length}</span>
        </div>

        {onOpenHistory && hasMore && (
          <button
            type="button"
            className={styles.viewAll}
            onClick={onOpenHistory}
          >
            查看全部
            <ChevronRight size={15} aria-hidden="true" />
          </button>
        )}
      </div>

      <div className={styles.grid}>
        {featured.map((entry) => {
          const progress = getWatchProgressSummary(entry);
          const displayTitle = entry.title || entry.programmeName;

          return (
            <button
              key={entry.contentId}
              type="button"
              className={styles.card}
              onClick={() => onResume(entry)}
            >
              <div className={styles.media}>
                <CoverImage
                  src={entry.coverUrl}
                  title={displayTitle}
                  priority
                  badge={
                    progress.badgeLabel ? (
                      <span
                        className={
                          entry.completed
                            ? `${styles.statusBadge} ${styles.statusBadgeDone}`
                            : styles.statusBadge
                        }
                      >
                        {progress.badgeLabel}
                      </span>
                    ) : null
                  }
                  overlay={
                    <>
                      <span className={styles.hoverOverlay} aria-hidden="true">
                        <span className={styles.playPill}>
                          {entry.completed ? (
                            <RotateCcw size={16} />
                          ) : (
                            <Play size={16} fill="currentColor" />
                          )}
                        </span>
                      </span>
                      <span className={styles.progressTrack} aria-hidden="true">
                        <span
                          className={
                            entry.completed
                              ? `${styles.progressFill} ${styles.progressFillDone}`
                              : styles.progressFill
                          }
                          style={{ width: `${progress.percent}%` }}
                        />
                      </span>
                    </>
                  }
                />
              </div>

              <div className={styles.body}>
                <p className={styles.eyebrow}>
                  {entry.programmeName}
                  {entry.date ? ` · ${entry.date}` : ''}
                </p>
                <p className={styles.title}>{displayTitle}</p>
                <p
                  className={
                    entry.completed
                      ? `${styles.meta} ${styles.metaDone}`
                      : styles.meta
                  }
                >
                  {progress.statusLabel}
                </p>
              </div>
            </button>
          );
        })}
      </div>
    </section>
  );
}
