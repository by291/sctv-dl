import { Pin, Play, SearchX, Tv } from 'lucide-react';
import { useMemo } from 'react';
import type { Programme } from '@sctv/core';

import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { StateView } from '../../ui/StateView.js';
import styles from './ProgrammeGallery.module.css';

const SKELETON_CARD_COUNT = 10;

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
  /** Active search query used to filter programmes by name. */
  searchQuery?: string | undefined;
  /** Optional callback to clear an active search query from the empty state. */
  onClearSearch?: (() => void) | undefined;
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
  searchQuery = '',
  onClearSearch,
}: ProgrammeGalleryProps) {
  const pinnedSet = useMemo(() => new Set(favoriteIds), [favoriteIds]);
  const normalizedQuery = searchQuery.trim().toLocaleLowerCase();
  const hasQuery = normalizedQuery.length > 0;

  const displayedProgrammes = useMemo(() => {
    const pinnedMatches: Programme[] = [];
    const regularMatches: Programme[] = [];

    for (const programme of programmes) {
      if (
        hasQuery &&
        !programme.name.toLocaleLowerCase().includes(normalizedQuery)
      ) {
        continue;
      }

      if (pinnedSet.has(programme.id)) {
        pinnedMatches.push(programme);
      } else {
        regularMatches.push(programme);
      }
    }

    // Stable partition ensures pinned programmes lead while preserving catalogue order.
    return [...pinnedMatches, ...regularMatches];
  }, [programmes, pinnedSet, hasQuery, normalizedQuery]);

  const countLabel = hasQuery
    ? `找到 ${displayedProgrammes.length} 档`
    : `${programmes.length}`;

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

    if (displayedProgrammes.length === 0) {
      return (
        <StateView
          variant="empty"
          icon={<SearchX size={24} aria-hidden="true" />}
          title="未找到相关节目"
          actionLabel={onClearSearch ? '清空搜索' : undefined}
          onAction={onClearSearch}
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
                onClick={() => onToggleFavorite(programme.id)}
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
