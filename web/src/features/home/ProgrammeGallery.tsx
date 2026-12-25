import { Pin, Play, Tv } from 'lucide-react';
import { useLayoutEffect, useMemo, useRef } from 'react';
import type { Programme } from '@sctv/core';

import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { StateView } from '../../ui/StateView.js';
import styles from './ProgrammeGallery.module.css';

const SKELETON_CARD_COUNT = 10;
const FLIP_DURATION_MS = 280;
const FLIP_EASING = 'cubic-bezier(0.22, 1, 0.36, 1)';

/**
 * Props accepted by {@link ProgrammeGallery}.
 */
export interface ProgrammeGalleryProps {
  /** Full catalogue list returned by `/api/v1/programmes`. */
  programmes: Programme[];
  /** Pinned programme IDs floated cleanly to the front of the gallery. */
  favoriteIds: string[];
  /** Callback fired when clicking a card's top-right pin toggle. */
  onToggleFavorite: (programmeId: string) => void;
  /** Callback fired when selecting a programme card to browse/watch. */
  onSelectProgramme: (programme: Programme) => void;
  /** Shows shimmering poster skeletons while fetching metadata. */
  loading?: boolean | undefined;
  /** Optional error message triggering an error `StateView` with retry. */
  error?: string | null | undefined;
  /** Retry callback invoked by the error or empty state action button. */
  onRetry?: (() => void) | undefined;
}

/**
 * Frameless 5-column 16:9 poster gallery (`全部节目`) with pure pin-to-top
 * ordering (no separate favorites tab), hover play overlays, skeletons, and
 * recovery states.
 */
export function ProgrammeGallery({
  programmes,
  favoriteIds,
  onToggleFavorite,
  onSelectProgramme,
  loading = false,
  error = null,
  onRetry,
}: ProgrammeGalleryProps) {
  const pinnedSet = useMemo(() => new Set(favoriteIds), [favoriteIds]);
  const cardNodesRef = useRef<Map<string, HTMLElement>>(new Map());
  const prevRectsRef = useRef<Map<string, DOMRect>>(new Map());
  const movedProgrammeIdRef = useRef<string | null>(null);

  const displayedProgrammes = useMemo(() => {
    const pinnedMatches: Programme[] = [];
    const regularMatches: Programme[] = [];

    for (const programme of programmes) {
      if (pinnedSet.has(programme.id)) {
        pinnedMatches.push(programme);
      } else {
        regularMatches.push(programme);
      }
    }

    // Stable partition ensures pinned programmes lead while preserving catalogue order.
    return [...pinnedMatches, ...regularMatches];
  }, [programmes, pinnedSet]);

  const orderSignature = useMemo(
    () => displayedProgrammes.map((programme) => programme.id).join(','),
    [displayedProgrammes],
  );

  // FLIP-animate cards smoothly to their new slots when pinning/unpinning
  // reorders the grid, using Web Animations API so CSS hover states stay intact.
  useLayoutEffect(() => {
    const prevRects = prevRectsRef.current;
    if (prevRects.size === 0) {
      return;
    }

    const movedId = movedProgrammeIdRef.current;
    prevRectsRef.current = new Map();
    movedProgrammeIdRef.current = null;

    if (
      typeof window !== 'undefined' &&
      typeof window.matchMedia === 'function' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches
    ) {
      return;
    }

    for (const [id, element] of cardNodesRef.current.entries()) {
      const prev = prevRects.get(id);
      if (!prev || typeof element.animate !== 'function') {
        continue;
      }

      const next = element.getBoundingClientRect();
      const dx = prev.left - next.left;
      const dy = prev.top - next.top;

      if (Math.abs(dx) < 0.5 && Math.abs(dy) < 0.5) {
        continue;
      }

      const isMovedCard = id === movedId;
      if (isMovedCard) {
        element.style.zIndex = '2';
      }

      const animation = element.animate(
        [
          { transform: `translate3d(${dx}px, ${dy}px, 0)` },
          { transform: 'translate3d(0, 0, 0)' },
        ],
        {
          duration: FLIP_DURATION_MS,
          easing: FLIP_EASING,
        },
      );

      if (isMovedCard) {
        const clearZIndex = () => {
          element.style.zIndex = '';
        };
        animation.onfinish = clearZIndex;
        animation.oncancel = clearZIndex;
      }
    }
  }, [orderSignature]);

  const handleTogglePin = (programmeId: string) => {
    const snapshot = new Map<string, DOMRect>();
    for (const [id, element] of cardNodesRef.current.entries()) {
      snapshot.set(id, element.getBoundingClientRect());
    }

    prevRectsRef.current = snapshot;
    movedProgrammeIdRef.current = programmeId;
    onToggleFavorite(programmeId);
  };

  const countLabel = `${programmes.length}`;

  const renderContent = () => {
    if (loading) {
      return (
        <div
          className={styles.grid}
          role="status"
          aria-label="正在加载节目列表"
        >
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
      <div className={styles.grid}>
        {displayedProgrammes.map((programme, index) => {
          const isPinned = pinnedSet.has(programme.id);

          return (
            <article
              key={programme.id}
              ref={(node) => {
                if (node) {
                  cardNodesRef.current.set(programme.id, node);
                } else {
                  cardNodesRef.current.delete(programme.id);
                }
              }}
              data-programme-id={programme.id}
              data-favorite={isPinned ? 'true' : 'false'}
              className={styles.card}
            >
              <button
                type="button"
                className={styles.cardAction}
                onClick={() => onSelectProgramme(programme)}
                aria-label={`观看 ${programme.name}`}
              >
                <div className={styles.posterSlot}>
                  <CoverImage
                    src={programme.coverUrl}
                    title={programme.name}
                    radius="none"
                    priority={index < 5}
                    className={styles.poster}
                    overlay={
                      <span className={styles.posterOverlay} aria-hidden="true">
                        <span className={styles.playCircle}>
                          <Play size={18} fill="currentColor" />
                        </span>
                      </span>
                    }
                  />
                </div>

                <div className={styles.cardBody}>
                  <h3 className={styles.cardTitle}>{programme.name}</h3>
                  {isPinned && <span className={styles.pinTag}>置顶</span>}
                </div>
              </button>

              <button
                type="button"
                className={
                  isPinned
                    ? `${styles.pinButton} ${styles.pinButtonActive}`
                    : styles.pinButton
                }
                aria-pressed={isPinned}
                aria-label={
                  isPinned
                    ? `取消置顶 ${programme.name}`
                    : `置顶 ${programme.name}`
                }
                title={isPinned ? '取消置顶' : '置顶节目'}
                onClick={() => handleTogglePin(programme.id)}
              >
                <Pin
                  size={14}
                  fill={isPinned ? 'currentColor' : 'none'}
                  strokeWidth={2}
                  aria-hidden="true"
                />
              </button>
            </article>
          );
        })}
      </div>
    );
  };

  return (
    <section className={styles.section} aria-labelledby="programme-gallery-title">
      <div className={styles.header}>
        <div className={styles.titleRow}>
          <span className={styles.accentBar} aria-hidden="true" />
          <h2 id="programme-gallery-title" className={styles.heading}>
            节目广场
          </h2>
          {!loading && !error && (
            <span className={styles.countPill}>{countLabel}</span>
          )}
        </div>
      </div>

      {renderContent()}
    </section>
  );
}
