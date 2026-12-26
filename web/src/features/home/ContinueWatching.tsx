import clsx from 'clsx';
import { ChevronRight } from 'lucide-react';
import { useMemo } from 'react';
import { Link } from 'react-router';

import { buildWatchPath } from '@/app/routes';
import { MediaThumbnail } from '@/components/MediaThumbnail';
import { getWatchProgressSummary } from '@/features/library/watch-progress';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { Badge } from '@/ui/Badge';
import { Button } from '@/ui/Button';
import { SectionHeader } from '@/ui/SectionHeader';
import styles from './ContinueWatching.module.css';

const MAX_FEATURED_CARDS = 4;

/**
 * Frameless 4-column "继续观看" shelf displaying the most recently watched
 * episodes with 16:9 thumbnails, hairline progress bars, and native `<Link>`
 * navigation.
 */
export function ContinueWatching() {
  const entries = useHistoryStore((state) => state.entries);
  const openOverlay = useOverlayStore((state) => state.open);

  const featured = useMemo(() => entries.slice(0, MAX_FEATURED_CARDS), [entries]);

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
          hasMore ? (
            <Button
              variant="ghost"
              size="sm"
              pill
              rightIcon={<ChevronRight size={15} aria-hidden="true" />}
              onClick={() => openOverlay('history')}
            >
              查看全部
            </Button>
          ) : undefined
        }
      />

      <div className={styles.grid}>
        {featured.map((entry) => {
          const progress = getWatchProgressSummary(entry);
          const displayTitle = entry.title || entry.programmeName;
          const href = buildWatchPath({
            programmeId: entry.programmeId,
            dateId: entry.dateId,
            videoId: entry.contentId,
          });

          return (
            <Link key={entry.contentId} to={href} className={styles.card}>
              <div className={styles.media}>
                <MediaThumbnail
                  src={entry.coverUrl}
                  title={displayTitle}
                  radius="none"
                  priority
                  playOverlayTone="light"
                  progressPercent={progress.percent}
                  completed={entry.completed}
                  replayOnCompleted
                  badge={
                    progress.badgeLabel ? (
                      <Badge
                        tone="scrim"
                        className={clsx(
                          styles.statusBadge,
                          entry.completed && styles.statusBadgeDone,
                        )}
                      >
                        {progress.badgeLabel}
                      </Badge>
                    ) : null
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
            </Link>
          );
        })}
      </div>
    </section>
  );
}
