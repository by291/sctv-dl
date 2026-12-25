import clsx from 'clsx';
import { ChevronRight, Play, RotateCcw } from 'lucide-react';
import { useMemo } from 'react';

import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { SectionHeader } from '../../ui/SectionHeader.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import styles from './ContinueWatching.module.css';

const MAX_FEATURED_CARDS = 4;

/**
 * Props accepted by {@link ContinueWatching}.
 */
export interface ContinueWatchingProps {
  /** Watch history entries ordered most-recent first. */
  entries: WatchHistoryEntry[];
  /** Invoked when the user clicks a card to resume playback. */
  onResume: (entry: WatchHistoryEntry) => void;
  /** Optional callback for the "查看全部" action when history exceeds 4 items. */
  onOpenHistory?: (() => void) | undefined;
}

/**
 * Frameless 4-column "继续观看" shelf displaying the most recently watched
 * episodes with 16:9 thumbnails, hairline progress bars, and one-click resume.
 */
export function ContinueWatching({
  entries,
  onResume,
  onOpenHistory,
}: ContinueWatchingProps) {
  const featured = useMemo(
    () => entries.slice(0, MAX_FEATURED_CARDS),
    [entries],
  );

  if (featured.length === 0) {
    return null;
  }

  const hasMore = entries.length > featured.length;

  return (
    <section className={styles.section} aria-labelledby="continue-watching-title">
      <SectionHeader
        title="继续观看"
        titleId="continue-watching-title"
        count={entries.length}
        action={
          onOpenHistory && hasMore ? (
            <button
              type="button"
              className={styles.viewAll}
              onClick={onOpenHistory}
            >
              查看全部
              <ChevronRight size={15} aria-hidden="true" />
            </button>
          ) : undefined
        }
      />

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
                  radius="none"
                  priority
                  badge={
                    progress.badgeLabel ? (
                      <span
                        className={clsx(
                          styles.statusBadge,
                          entry.completed && styles.statusBadgeDone,
                        )}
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
                          className={clsx(
                            styles.progressFill,
                            entry.completed && styles.progressFillDone,
                          )}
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
              </div>
            </button>
          );
        })}
      </div>
    </section>
  );
}
