import { QueryClientContext, useQueries } from '@tanstack/react-query';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import { ChevronLeft, ChevronRight, Play } from 'lucide-react';
import { useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { buildDateIndex } from '../dates/date-index.js';
import styles from './LatestSpotlightCarousel.module.css';

const MAX_FEATURED_PROGRAMMES = 4;
const MAX_SIDE_CLIPS = 3;
const AUTOPLAY_INTERVAL_MS = 6_500;
const SLIDE_TRANSITION_MS = 520;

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
 * Inner query-powered horizontal infinite carousel mounted only when a
 * TanStack `QueryClient` is present in context.
 *
 * Uses leading & trailing clones (`[clone(N-1), 0, ..., N-1, clone(0)]`) so
 * both forward and backward wrapping glide smoothly in the intended horizontal
 * direction instead of rewinding across all slides.
 */
function LatestSpotlightCarouselInner({
  programmes,
  pinnedIds,
  loading = false,
  onSelectProgramme,
  onPlayContent,
}: LatestSpotlightCarouselProps) {
  // Index 1 corresponds to real slide 0 when clones are active (`slideCount > 1`).
  const [trackIndex, setTrackIndex] = useState(1);
  const [animate, setAnimate] = useState(true);
  const [isPaused, setIsPaused] = useState(false);
  const resetTimerRef = useRef<number | null>(null);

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
  const canNavigate = slideCount > 1;
  const maxTrackIndex = canNavigate ? slideCount + 1 : 0;
  const clampedTrackIndex = canNavigate
    ? Math.max(0, Math.min(trackIndex, maxTrackIndex))
    : 0;
  const activeDotIndex = !canNavigate
    ? 0
    : (((clampedTrackIndex - 1) % slideCount) + slideCount) % slideCount;

  // Bookend the track with clones of the last and first slides for seamless
  // bidirectional infinite horizontal sliding.
  const renderedSlides = useMemo(() => {
    if (!canNavigate) {
      return slides;
    }

    return [slides[slideCount - 1]!, ...slides, slides[0]!];
  }, [slides, canNavigate, slideCount]);

  const snapIfOnClone = useCallback(
    (index: number) => {
      if (!canNavigate) {
        return;
      }

      if (resetTimerRef.current !== null) {
        window.clearTimeout(resetTimerRef.current);
        resetTimerRef.current = null;
      }

      if (index === slideCount + 1) {
        setAnimate(false);
        setTrackIndex(1);
      } else if (index === 0) {
        setAnimate(false);
        setTrackIndex(slideCount);
      }
    },
    [canNavigate, slideCount],
  );

  // Re-enable smooth slide animation on the frame after an invisible clone snap.
  useEffect(() => {
    if (animate) {
      return;
    }

    const frame = window.requestAnimationFrame(() => {
      setAnimate(true);
    });

    return () => {
      window.cancelAnimationFrame(frame);
    };
  }, [animate]);

  // Fallback snap timer if transitionend is suppressed (e.g. reduced motion / background tab).
  useEffect(() => {
    if (
      !canNavigate ||
      (clampedTrackIndex !== 0 && clampedTrackIndex !== slideCount + 1)
    ) {
      return;
    }

    resetTimerRef.current = window.setTimeout(() => {
      snapIfOnClone(clampedTrackIndex);
    }, SLIDE_TRANSITION_MS + 60);

    return () => {
      if (resetTimerRef.current !== null) {
        window.clearTimeout(resetTimerRef.current);
        resetTimerRef.current = null;
      }
    };
  }, [canNavigate, clampedTrackIndex, slideCount, snapIfOnClone]);

  const stepSlide = useCallback(
    (delta: 1 | -1) => {
      if (!canNavigate) {
        return;
      }

      setAnimate(true);
      setTrackIndex((prev) => {
        // Recover immediately if the user clicks rapidly while already on a clone.
        if (prev >= slideCount + 1) {
          return delta > 0 ? 2 : slideCount;
        }
        if (prev <= 0) {
          return delta > 0 ? 1 : slideCount - 1;
        }

        return prev + delta;
      });
    },
    [canNavigate, slideCount],
  );

  // Forward-only horizontal autoplay.
  useEffect(() => {
    if (!canNavigate || isPaused) {
      return;
    }

    const timer = window.setInterval(() => {
      stepSlide(1);
    }, AUTOPLAY_INTERVAL_MS);

    return () => {
      window.clearInterval(timer);
    };
  }, [canNavigate, isPaused, stepSlide]);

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

  const handleSelectDot = (index: number) => {
    setAnimate(true);
    setTrackIndex(canNavigate ? index + 1 : 0);
  };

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
        <div
          className={
            animate
              ? `${styles.track} ${styles.trackAnimated}`
              : styles.track
          }
          style={{
            transform: `translate3d(-${clampedTrackIndex * 100}%, 0, 0)`,
          }}
          onTransitionEnd={(event) => {
            if (event.target === event.currentTarget) {
              snapIfOnClone(clampedTrackIndex);
            }
          }}
        >
          {renderedSlides.map((slide, index) => {
            const isClone =
              canNavigate && (index === 0 || index === slideCount + 1);
            const logicalIndex = canNavigate ? index - 1 : index;
            const isActive = !isClone && logicalIndex === activeDotIndex;
            const backdropSrc = slide.lead.coverUrl ?? slide.programme.coverUrl;

            return (
              <div
                key={
                  isClone
                    ? `${slide.programme.id}-clone-${index}`
                    : slide.programme.id
                }
                role="group"
                aria-roledescription="slide"
                aria-label={
                  isClone
                    ? undefined
                    : `${logicalIndex + 1} / ${slideCount}`
                }
                aria-hidden={!isActive}
                className={styles.slide}
              >
                {/* Rich luminous dark backdrop letting the cover's real hues glow through */}
                {backdropSrc && (
                  <img
                    src={backdropSrc}
                    alt=""
                    aria-hidden="true"
                    className={styles.backdropImage}
                  />
                )}
                <div className={styles.backdropScrim} aria-hidden="true" />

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
                      radius="none"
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
                              width={92}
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
                                  radius="none"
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
          <>
            <button
              type="button"
              className={`${styles.arrowButton} ${styles.arrowPrev}`}
              onClick={() => stepSlide(-1)}
              aria-label="上一档节目"
            >
              <ChevronLeft size={18} aria-hidden="true" />
            </button>

            <button
              type="button"
              className={`${styles.arrowButton} ${styles.arrowNext}`}
              onClick={() => stepSlide(1)}
              aria-label="下一档节目"
            >
              <ChevronRight size={18} aria-hidden="true" />
            </button>

            <div className={styles.dots} role="tablist" aria-label="轮播切换">
              {slides.map((slide, index) => {
                const isCurrent = index === activeDotIndex;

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
                    onClick={() => handleSelectDot(index)}
                  />
                );
              })}
            </div>
          </>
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
