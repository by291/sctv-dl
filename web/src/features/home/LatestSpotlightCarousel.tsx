import { QueryClientContext, useQueries } from '@tanstack/react-query';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import { Play } from 'lucide-react';
import { useContext, useEffect, useMemo, useState } from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { buildDateIndex } from '../dates/date-index.js';
import styles from './LatestSpotlightCarousel.module.css';

const MAX_FEATURED_PROGRAMMES = 4;
const MAX_SIDE_CLIPS = 3;
const AUTOPLAY_INTERVAL_MS = 6_500;

/** Target payload emitted when jumping directly into a carousel video. */
export interface CarouselPlayTarget {
  programmeId: string;
  dateId: string;
  videoId: string;
}

/**
 * Props accepted by {@link LatestSpotlightCarousel}.
 */
export interface LatestSpotlightCarouselProps {
  /** Full programme catalogue loaded on the Home page. */
  programmes: Programme[];
  /** Pinned programme IDs prioritized ahead of catalogue defaults. */
  pinnedIds: string[];
  /** True while the top-level programme catalogue is still loading. */
  loading?: boolean | undefined;
  /** Opens a programme's watch page at its latest broadcast date. */
  onSelectProgramme: (programme: Programme) => void;
  /** Jumps directly to a specific clip in the watch view. */
  onPlayContent: (target: CarouselPlayTarget) => void;
}

interface ResolvedSlide {
  programme: Programme;
  dateId: string;
  broadcastDate: string;
  totalCount: number;
  lead: ProgrammeContent;
  sideClips: ProgrammeContent[];
  loading: boolean;
}

function formatShortTime(pubTime: string | null): string | null {
  if (!pubTime) {
    return null;
  }

  const trimmed = pubTime.trim();
  const match = /^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}:\d{2})/.exec(trimmed);
  if (match) {
    return `${match[2]}-${match[3]} ${match[4]}`;
  }

  return trimmed || null;
}

function pickLeadAndSideClips(contents: readonly ProgrammeContent[]): {
  lead: ProgrammeContent | null;
  sideClips: ProgrammeContent[];
} {
  const playable = contents.filter((item) => item.playable && item.videoUrl);
  if (playable.length === 0) {
    return { lead: null, sideClips: [] };
  }

  // Prefer the first playable item with a real broadcast thumbnail as the visual lead.
  const lead = playable.find((item) => Boolean(item.coverUrl)) ?? playable[0]!;
  const sideClips = playable
    .filter((item) => item.id !== lead.id)
    .slice(0, MAX_SIDE_CLIPS);

  return { lead, sideClips };
}

function resolveLatestEdition(
  dates: readonly BroadcastDate[],
): BroadcastDate | null {
  if (dates.length === 0) {
    return null;
  }

  const index = buildDateIndex(dates);
  const latestDate = index.latestDate;
  return (
    (latestDate ? index.byDate.get(latestDate)?.[0] : null) ??
    dates[0] ??
    null
  );
}

/**
 * Inner query-powered cross-fade spotlight carousel mounted only when a
 * TanStack `QueryClient` is present in context.
 *
 * Shares the exact `['dates', id, 0]` and `['contents', id, dateId, 0]` cache
 * keys with `WatchView` so clicking any slide opens playback instantaneously.
 * Uses smooth cross-fade transitions instead of scroll-snap rewinding so
 * looping from the last slide back to the first always flows seamlessly forward.
 */
function LatestSpotlightCarouselInner({
  programmes,
  pinnedIds,
  loading = false,
  onSelectProgramme,
  onPlayContent,
}: LatestSpotlightCarouselProps) {
  const [activeIndex, setActiveIndex] = useState(0);
  const [isPaused, setIsPaused] = useState(false);

  // Feature pinned programmes first, filling up to 4 slides from catalogue order.
  const featuredProgrammes = useMemo(() => {
    const pinnedSet = new Set(pinnedIds);
    const pinned: Programme[] = [];
    const defaults: Programme[] = [];

    for (const programme of programmes) {
      if (pinnedSet.has(programme.id)) {
        pinned.push(programme);
      } else {
        defaults.push(programme);
      }
    }

    return [...pinned, ...defaults].slice(0, MAX_FEATURED_PROGRAMMES);
  }, [programmes, pinnedIds]);

  const dateQueries = useQueries({
    queries: featuredProgrammes.map((programme) => ({
      queryKey: ['dates', programme.id, 0] as const,
      queryFn: ({ signal }: { signal: AbortSignal }) =>
        programmeApi.getDates(programme.id, { signal }),
      staleTime: 60_000,
    })),
  });

  const latestEditions = useMemo(
    () =>
      dateQueries.map((query) =>
        query.data ? resolveLatestEdition(query.data) : null,
      ),
    [dateQueries],
  );

  const contentQueries = useQueries({
    queries: featuredProgrammes.map((programme, index) => {
      const latest = latestEditions[index] ?? null;

      return {
        queryKey: ['contents', programme.id, latest?.id ?? null, 0] as const,
        enabled: Boolean(latest?.id),
        queryFn: ({ signal }: { signal: AbortSignal }) =>
          programmeApi.getContents(programme.id, latest!.id, { signal }),
        staleTime: 60_000,
      };
    }),
  });

  const slides = useMemo<ResolvedSlide[]>(() => {
    const result: ResolvedSlide[] = [];

    for (let i = 0; i < featuredProgrammes.length; i += 1) {
      const programme = featuredProgrammes[i]!;
      const dateQuery = dateQueries[i];
      const contentQuery = contentQueries[i];
      const latest = latestEditions[i] ?? null;
      const isSlideLoading =
        Boolean(dateQuery?.isPending) ||
        (Boolean(latest) && Boolean(contentQuery?.isPending));

      if (latest && contentQuery?.data) {
        const { lead, sideClips } = pickLeadAndSideClips(contentQuery.data);
        if (lead) {
          result.push({
            programme,
            dateId: latest.id,
            broadcastDate: latest.date,
            totalCount: contentQuery.data.length,
            lead,
            sideClips,
            loading: false,
          });
          continue;
        }
      }

      if (isSlideLoading) {
        result.push({
          programme,
          dateId: latest?.id ?? '',
          broadcastDate: latest?.date ?? '',
          totalCount: 0,
          lead: {
            id: `placeholder-${programme.id}`,
            title: programme.name,
            coverUrl: programme.coverUrl,
            videoUrl: null,
            standardVideoUrl: null,
            pubTime: null,
            playable: false,
          },
          sideClips: [],
          loading: true,
        });
      }
    }

    return result;
  }, [featuredProgrammes, dateQueries, contentQueries, latestEditions]);

  const slideCount = slides.length;
  const safeIndex = slideCount > 0 ? activeIndex % slideCount : 0;

  // Seamless cross-fade autoplay that wraps forward cleanly without rewinding.
  useEffect(() => {
    if (slideCount <= 1 || isPaused) {
      return;
    }

    const timer = window.setInterval(() => {
      setActiveIndex((prev) => (prev + 1) % slideCount);
    }, AUTOPLAY_INTERVAL_MS);

    return () => {
      window.clearInterval(timer);
    };
  }, [slideCount, isPaused]);

  if (loading) {
    return (
      <section className={styles.section} aria-label="最新播出加载中">
        <Skeleton width="100%" height={304} radius="lg" />
      </section>
    );
  }

  if (slideCount === 0) {
    return null;
  }

  const canNavigate = slideCount > 1;
  const activeSlide = slides[safeIndex]!;
  const backdropSrc =
    activeSlide.lead.coverUrl ?? activeSlide.programme.coverUrl;

  return (
    <section
      className={styles.section}
      aria-label="最新播出"
      aria-roledescription="carousel"
      onMouseEnter={() => setIsPaused(true)}
      onMouseLeave={() => setIsPaused(false)}
      onFocusCapture={() => setIsPaused(true)}
      onBlurCapture={() => setIsPaused(false)}
    >
      <div className={styles.stageWrap}>
        {/* Soft luminous ambient tint derived from the active 16:9 cover */}
        <div className={styles.ambientLayer} aria-hidden="true">
          {backdropSrc && (
            <img
              key={backdropSrc}
              src={backdropSrc}
              alt=""
              className={styles.backdropImage}
            />
          )}
          <div className={styles.backdropVeil} />
        </div>

        {/* Cross-fading slide stack so looping last -> first never rewinds */}
        <div className={styles.slideDeck}>
          {slides.map((slide, index) => {
            const isActive = index === safeIndex;

            return (
              <div
                key={slide.programme.id}
                role="group"
                aria-roledescription="slide"
                aria-label={`${index + 1} / ${slideCount}`}
                aria-hidden={!isActive}
                className={
                  isActive
                    ? `${styles.slide} ${styles.slideActive}`
                    : styles.slide
                }
              >
                <div className={styles.slideGrid}>
                  {/* Sharp, 100% uncropped 16:9 lead thumbnail */}
                  <button
                    type="button"
                    tabIndex={isActive ? 0 : -1}
                    className={styles.leadMediaButton}
                    disabled={slide.loading}
                    onClick={() =>
                      slide.loading
                        ? undefined
                        : onPlayContent({
                            programmeId: slide.programme.id,
                            dateId: slide.dateId,
                            videoId: slide.lead.id,
                          })
                    }
                    aria-label={`立即观看 ${slide.lead.title}`}
                  >
                    <CoverImage
                      src={slide.lead.coverUrl ?? slide.programme.coverUrl}
                      title={slide.lead.title}
                      priority={index === 0}
                      className={styles.leadCover}
                      overlay={
                        !slide.loading ? (
                          <span
                            className={styles.leadPlayOverlay}
                            aria-hidden="true"
                          >
                            <span className={styles.leadPlayCircle}>
                              <Play size={20} fill="currentColor" />
                            </span>
                          </span>
                        ) : null
                      }
                    />
                  </button>

                  {/* Center headline & primary action */}
                  <div className={styles.leadInfo}>
                    <div className={styles.eyebrow}>
                      <span className={styles.programmePill}>
                        {slide.programme.name}
                      </span>
                      {slide.broadcastDate && (
                        <span className={styles.dateText}>
                          {slide.broadcastDate}
                        </span>
                      )}
                    </div>

                    {slide.loading ? (
                      <div className={styles.skeletonText}>
                        <Skeleton width="88%" height={26} radius="sm" />
                        <Skeleton width="58%" height={20} radius="sm" />
                      </div>
                    ) : (
                      <h3 className={styles.leadTitle} title={slide.lead.title}>
                        {slide.lead.title}
                      </h3>
                    )}

                    <div className={styles.leadActions}>
                      <button
                        type="button"
                        tabIndex={isActive ? 0 : -1}
                        className={styles.primaryCta}
                        disabled={slide.loading}
                        onClick={() =>
                          onPlayContent({
                            programmeId: slide.programme.id,
                            dateId: slide.dateId,
                            videoId: slide.lead.id,
                          })
                        }
                      >
                        <Play size={14} fill="currentColor" aria-hidden="true" />
                        <span>立即观看</span>
                      </button>

                      <button
                        type="button"
                        tabIndex={isActive ? 0 : -1}
                        className={styles.secondaryCta}
                        onClick={() => onSelectProgramme(slide.programme)}
                      >
                        {slide.totalCount > 0
                          ? `本期全部 (${slide.totalCount})`
                          : '进入节目'}
                      </button>
                    </div>
                  </div>

                  {/* Right translucent glass mini-queue of additional clips */}
                  <div className={styles.sideQueue}>
                    {slide.loading
                      ? Array.from({ length: MAX_SIDE_CLIPS }, (_, idx) => (
                          <div key={idx} className={styles.sideRowSkeleton}>
                            <Skeleton
                              width={88}
                              aspectRatio="16 / 9"
                              radius="sm"
                            />
                            <div className={styles.sideRowSkeletonText}>
                              <Skeleton width="90%" height={13} radius="sm" />
                              <Skeleton width="52%" height={11} radius="sm" />
                            </div>
                          </div>
                        ))
                      : slide.sideClips.map((clip) => {
                          const timeLabel = formatShortTime(clip.pubTime);

                          return (
                            <button
                              key={clip.id}
                              type="button"
                              tabIndex={isActive ? 0 : -1}
                              className={styles.sideRow}
                              onClick={() =>
                                onPlayContent({
                                  programmeId: slide.programme.id,
                                  dateId: slide.dateId,
                                  videoId: clip.id,
                                })
                              }
                            >
                              <div className={styles.sideThumb}>
                                <CoverImage
                                  src={clip.coverUrl ?? slide.programme.coverUrl}
                                  title={clip.title}
                                />
                              </div>

                              <div className={styles.sideMeta}>
                                <span className={styles.sideTitle}>
                                  {clip.title}
                                </span>
                                {timeLabel && (
                                  <span className={styles.sideTime}>
                                    {timeLabel}
                                  </span>
                                )}
                              </div>
                            </button>
                          );
                        })}
                  </div>
                </div>
              </div>
            );
          })}
        </div>

        {canNavigate && (
          <div className={styles.dots} role="tablist" aria-label="轮播切换">
            {slides.map((slide, index) => {
              const isCurrent = index === safeIndex;

              return (
                <button
                  key={slide.programme.id}
                  type="button"
                  role="tab"
                  aria-selected={isCurrent}
                  aria-label={`切换到 ${slide.programme.name}`}
                  className={
                    isCurrent
                      ? `${styles.dot} ${styles.dotActive}`
                      : styles.dot
                  }
                  onClick={() => setActiveIndex(index)}
                />
              );
            })}
          </div>
        )}
      </div>
    </section>
  );
}

/**
 * Safe wrapper around {@link LatestSpotlightCarouselInner} that guards against
 * isolated unit tests rendering `HomeView` without a `QueryClientProvider`.
 */
export function LatestSpotlightCarousel(props: LatestSpotlightCarouselProps) {
  const queryClient = useContext(QueryClientContext);
  if (!queryClient) {
    return null;
  }

  return <LatestSpotlightCarouselInner {...props} />;
}
