import autoAnimate from '@formkit/auto-animate';
import type { Programme } from '@sctv/core';
import clsx from 'clsx';
import { Pin, Tv } from 'lucide-react';
import { useCallback, useMemo } from 'react';
import { Link } from 'react-router';

import { buildWatchPath } from '@/app/routes';
import { MediaThumbnail } from '@/components/MediaThumbnail';
import { prefersReducedMotion } from '@/lib/motion';
import { orderProgrammesWithPins } from '@/lib/programme-utils';
import { useFavoritesStore } from '@/stores/favorites-store';
import { Badge } from '@/ui/Badge';
import { IconButton } from '@/ui/IconButton';
import { SectionHeader } from '@/ui/SectionHeader';
import { Skeleton } from '@/ui/Skeleton';
import { StateView } from '@/ui/StateView';
import styles from './ProgrammeGallery.module.css';

const SKELETON_CARD_COUNT = 10;

export interface ProgrammeGalleryProps {
  programmes: readonly Programme[];
  loading?: boolean | undefined;
  error?: string | null | undefined;
  onRetry?: (() => void) | undefined;
}

/**
 * Frameless 5-column 16:9 poster gallery (`节目广场`) with pin-to-top ordering,
 * `@formkit/auto-animate` smooth reordering, native `<Link>` cards, and
 * recoverable empty/error states.
 */
export function ProgrammeGallery({
  programmes,
  loading = false,
  error = null,
  onRetry,
}: ProgrammeGalleryProps) {
  const pinnedIds = useFavoritesStore((state) => state.ids);
  const togglePin = useFavoritesStore((state) => state.toggle);

  const pinnedSet = useMemo(() => new Set(pinnedIds), [pinnedIds]);
  const displayedProgrammes = useMemo(
    () => orderProgrammesWithPins(programmes, pinnedSet),
    [programmes, pinnedSet],
  );

  // Attach `@formkit/auto-animate` when the grid container mounts unless the
  // user requested reduced motion or WAAPI is unavailable (e.g. jsdom).
  const attachGridRef = useCallback((node: HTMLDivElement | null) => {
    if (node && typeof node.animate === 'function' && !prefersReducedMotion()) {
      autoAnimate(node, { duration: 240, easing: 'ease-out' });
    }
  }, []);

  const renderContent = () => {
    if (loading) {
      return (
        <div className={styles.grid} role="status" aria-label="正在加载节目列表">
          {Array.from({ length: SKELETON_CARD_COUNT }, (_, idx) => (
            <div key={idx} className={styles.skeletonCard} aria-hidden="true">
              <Skeleton aspectRatio="16 / 9" radius="md" />
              <Skeleton width="64%" height={16} radius="sm" />
            </div>
          ))}
        </div>
      );
    }

    if (error) {
      return (
        <StateView
          variant="error"
          title="节目列表加载失败"
          description={error}
          actionLabel={onRetry ? '重新加载' : undefined}
          onAction={onRetry}
        />
      );
    }

    if (programmes.length === 0) {
      return (
        <StateView
          variant="empty"
          icon={<Tv size={24} aria-hidden="true" />}
          title="暂无节目"
          actionLabel={onRetry ? '重新加载' : undefined}
          onAction={onRetry}
        />
      );
    }

    return (
      <div ref={attachGridRef} className={styles.grid}>
        {displayedProgrammes.map((programme, index) => {
          const isPinned = pinnedSet.has(programme.id);

          return (
            <article
              key={programme.id}
              data-programme-id={programme.id}
              data-pinned={isPinned ? 'true' : 'false'}
              className={styles.card}
            >
              <Link
                to={buildWatchPath({ programmeId: programme.id })}
                className={styles.cardLink}
                aria-label={`观看 ${programme.name}`}
              >
                <div className={styles.posterSlot}>
                  <MediaThumbnail
                    src={programme.coverUrl}
                    title={programme.name}
                    radius="none"
                    priority={index < 5}
                    playOverlayTone="light"
                  />
                </div>

                <div className={styles.cardBody}>
                  <h3 className={styles.cardTitle}>{programme.name}</h3>
                  {isPinned && <Badge tone="accent">置顶</Badge>}
                </div>
              </Link>

              <IconButton
                variant="scrim"
                size="sm"
                className={clsx(styles.pinButton, isPinned && styles.pinButtonActive)}
                aria-pressed={isPinned}
                aria-label={isPinned ? `取消置顶 ${programme.name}` : `置顶 ${programme.name}`}
                title={isPinned ? '取消置顶' : '置顶节目'}
                onClick={() => togglePin(programme.id)}
              >
                <Pin
                  size={14}
                  fill={isPinned ? 'currentColor' : 'none'}
                  strokeWidth={2}
                  aria-hidden="true"
                />
              </IconButton>
            </article>
          );
        })}
      </div>
    );
  };

  return (
    <section className={styles.section} aria-labelledby="programme-gallery-title">
      <SectionHeader
        title="节目广场"
        titleId="programme-gallery-title"
        count={!loading && !error ? programmes.length : undefined}
      />

      {renderContent()}
    </section>
  );
}
