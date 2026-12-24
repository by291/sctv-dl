import { Play, SearchX, Star, Tv } from 'lucide-react';
import { useMemo } from 'react';
import type { Programme } from '@sctv/core';

import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { StateView } from '../../ui/StateView.js';
import styles from './ProgrammeGallery.module.css';

/** Filter tabs supported by {@link ProgrammeGallery}. */
export type GalleryFilter = 'all' | 'favorites';

const SKELETON_CARD_COUNT = 8;

/**
 * Props accepted by {@link ProgrammeGallery}.
 */
export interface ProgrammeGalleryProps {
  /** Full catalogue list returned by `/api/v1/programmes`. */
  programmes: Programme[];
  /** Favorited programme IDs used for both favorites-first ordering and filtering. */
  favoriteIds: string[];
  /** Active filter pill (`'all'` or `'favorites'`). */
  filter: GalleryFilter;
  /** Callback fired when toggling between `全部` and `我的收藏`. */
  onFilterChange: (filter: GalleryFilter) => void;
  /** Callback fired when clicking a card's star favorite toggle. */
  onToggleFavorite: (programmeId: string) => void;
  /** Callback fired when selecting a programme card to browse/watch. */
  onSelectProgramme: (programme: Programme) => void;
  /** Shows shimmering 4-column poster skeletons while fetching metadata. */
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
 * Responsive 4-column 16:9 poster gallery (`节目广场`) featuring hover lift and
 * play shimmer, accessible top-right favorite star toggles, `全部 / 我的收藏`
 * segmented pills, favorites-first sorting, skeletons, and recovery states.
 */
export function ProgrammeGallery({
  programmes,
  favoriteIds,
  filter,
  onFilterChange,
  onToggleFavorite,
  onSelectProgramme,
  loading = false,
  error = null,
  onRetry,
  searchQuery = '',
  onClearSearch,
}: ProgrammeGalleryProps) {
  const favoriteSet = useMemo(() => new Set(favoriteIds), [favoriteIds]);
  const normalizedQuery = searchQuery.trim().toLocaleLowerCase();
  const hasQuery = normalizedQuery.length > 0;

  const { displayedProgrammes, totalFavorites } = useMemo(() => {
    let favCount = 0;
    const favoritedMatches: Programme[] = [];
    const regularMatches: Programme[] = [];

    for (const programme of programmes) {
      const isFavorite = favoriteSet.has(programme.id);
      if (isFavorite) {
        favCount += 1;
      }

      if (
        hasQuery &&
        !programme.name.toLocaleLowerCase().includes(normalizedQuery)
      ) {
        continue;
      }

      if (filter === 'favorites' && !isFavorite) {
        continue;
      }

      if (isFavorite) {
        favoritedMatches.push(programme);
      } else {
        regularMatches.push(programme);
      }
    }

    // Stable partition ensures favorites always lead while preserving catalogue order.
    return {
      displayedProgrammes: [...favoritedMatches, ...regularMatches],
      totalFavorites: favCount,
    };
  }, [programmes, favoriteSet, filter, hasQuery, normalizedQuery]);

  const countLabel =
    filter === 'favorites'
      ? `${displayedProgrammes.length} 档收藏`
      : hasQuery
        ? `找到 ${displayedProgrammes.length} 档`
        : `${programmes.length} 档节目`;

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
              <div className={styles.skeletonBody}>
                <Skeleton width="68%" height={18} radius="sm" />
                <Skeleton width="42%" height={13} radius="sm" />
              </div>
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
          title="暂无可点播节目"
          description="当前没有获取到节目列表，请稍后重新尝试。"
          actionLabel={onRetry ? '重新加载' : undefined}
          onAction={onRetry}
        />
      );
    }

    if (displayedProgrammes.length === 0) {
      if (filter === 'favorites') {
        return (
          <StateView
            variant="empty"
            icon={<Star size={24} aria-hidden="true" />}
            title={hasQuery ? '收藏中未找到匹配节目' : '还没有收藏的节目'}
            description={
              hasQuery
                ? `收藏列表里没有包含“${searchQuery.trim()}”的节目。`
                : '点击节目卡片右上角的星标，即可把常看栏目置顶到这里。'
            }
            actionLabel={hasQuery && onClearSearch ? '清空搜索' : '查看全部节目'}
            onAction={
              hasQuery && onClearSearch
                ? onClearSearch
                : () => onFilterChange('all')
            }
          />
        );
      }

      return (
        <StateView
          variant="empty"
          icon={<SearchX size={24} aria-hidden="true" />}
          title="未找到相关节目"
          description={`没有找到与“${searchQuery.trim()}”匹配的节目，换个关键词试试。`}
          actionLabel={onClearSearch ? '清空搜索' : undefined}
          onAction={onClearSearch}
        />
      );
    }

    return (
      <div className={styles.grid}>
        {displayedProgrammes.map((programme, index) => {
          const isFavorite = favoriteSet.has(programme.id);

          return (
            <article
              key={programme.id}
              data-programme-id={programme.id}
              data-favorite={isFavorite ? 'true' : 'false'}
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
                    priority={index < 4}
                    className={styles.poster}
                    overlay={
                      <span className={styles.posterOverlay} aria-hidden="true">
                        <span className={styles.shimmerSweep} />
                        <span className={styles.playCircle}>
                          <Play size={20} fill="currentColor" />
                        </span>
                      </span>
                    }
                  />
                </div>

                <div className={styles.cardBody}>
                  <h3 className={styles.cardTitle}>{programme.name}</h3>
                  <p className={styles.cardMeta}>
                    {isFavorite ? '已收藏 · 优先显示' : '点击浏览往期节目'}
                  </p>
                </div>
              </button>

              <button
                type="button"
                className={
                  isFavorite
                    ? `${styles.favoriteButton} ${styles.favoriteActive}`
                    : styles.favoriteButton
                }
                aria-pressed={isFavorite}
                aria-label={
                  isFavorite
                    ? `取消收藏 ${programme.name}`
                    : `收藏 ${programme.name}`
                }
                title={isFavorite ? '取消收藏' : '收藏节目'}
                onClick={() => onToggleFavorite(programme.id)}
              >
                <Star
                  size={16}
                  fill={isFavorite ? 'currentColor' : 'none'}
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

        <div className={styles.filterGroup} role="group" aria-label="节目筛选">
          <button
            type="button"
            className={
              filter === 'all'
                ? `${styles.filterPill} ${styles.filterPillActive}`
                : styles.filterPill
            }
            aria-pressed={filter === 'all'}
            onClick={() => onFilterChange('all')}
          >
            全部
          </button>
          <button
            type="button"
            className={
              filter === 'favorites'
                ? `${styles.filterPill} ${styles.filterPillActive}`
                : styles.filterPill
            }
            aria-pressed={filter === 'favorites'}
            onClick={() => onFilterChange('favorites')}
          >
            <Star
              size={13}
              fill={filter === 'favorites' ? 'currentColor' : 'none'}
              aria-hidden="true"
            />
            我的收藏
            {totalFavorites > 0 && (
              <span className={styles.filterCount}>{totalFavorites}</span>
            )}
          </button>
        </div>
      </div>

      {renderContent()}
    </section>
  );
}
