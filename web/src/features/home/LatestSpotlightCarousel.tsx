import { QueryClientContext, useQueries } from '@tanstack/react-query';
import type { UseQueryResult } from '@tanstack/react-query';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import Autoplay from 'embla-carousel-autoplay';
import useEmblaCarousel from 'embla-carousel-react';
import { ChevronLeft, ChevronRight, Play } from 'lucide-react';
import { useCallback, useContext, useEffect, useMemo, useState } from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { programmeKeys } from '../../services/api/programme-queries.js';
import { formatPublishTime } from '../../shared/format-time.js';
import { prefersReducedMotion } from '../../shared/motion.js';
import { orderProgrammesWithPins } from '../../shared/programme-utils.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { findLatestBroadcastDate } from '../dates/date-index.js';
import styles from './LatestSpotlightCarousel.module.css';

const MAX_FEATURED_PROGRAMMES = 4;
const MAX_SIDE_CLIPS = 3;
const AUTOPLAY_INTERVAL_MS = 6_500;

interface CombinedDateResult {
  latest: BroadcastDate | null;
  isPending: boolean;
}

interface CombinedContentResult {
  data: ProgrammeContent[] | undefined;
  isPending: boolean;
}

// Module-level `useQueries` combiners remain referentially stable across
// renders so TanStack Query structural sharing preserves the combined array
// identity across Embla's 6.5s autoplay ticks instead of invalidating `useMemo`.
function combineDateQueries(
  results: readonly UseQueryResult<BroadcastDate[]>[],
): CombinedDateResult[] {
  return results.map((query) => ({
    latest: query.data ? findLatestBroadcastDate(query.data) : null,
    isPending: query.isPending,
  }));
}

function combineContentQueries(
  results: readonly UseQueryResult<ProgrammeContent[]>[],
): CombinedContentResult[] {
  return results.map((query) => ({
    data: query.data,
    isPending: query.isPending,
  }));
}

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

/**
 * Embla-powered infinite horizontal spotlight carousel mounted only when a
 * TanStack `QueryClient` is present in context.
 */
function LatestSpotlightCarouselInner({
  programmes,
  pinnedIds,
  loading = false,
  onSelectProgramme,
  onPlayContent,
}: LatestSpotlightCarouselProps) {
  const [selectedIndex, setSelectedIndex] = useState(0);

  const featuredProgrammes = useMemo(
    () =>
      orderProgrammesWithPins(programmes, pinnedIds).slice(
        0,
        MAX_FEATURED_PROGRAMMES,
      ),
    [programmes, pinnedIds],
  );

  const dateResults = useQueries({
    queries: featuredProgrammes.map((programme) => ({
      queryKey: programmeKeys.latestDates(programme.id, 1),
      queryFn: ({ signal }: { signal: AbortSignal }) =>
        programmeApi.getDates(programme.id, { signal, limit: 1 }),
      staleTime: 60_000,
    })),
    combine: combineDateQueries,
  });

  const contentResults = useQueries({
    queries: featuredProgrammes.map((programme, index) => {
      const latest = dateResults[index]?.latest ?? null;

      return {
        queryKey: programmeKeys.contents(programme.id, latest?.id ?? null),
        enabled: Boolean(latest?.id),
        queryFn: ({ signal }: { signal: AbortSignal }) =>
          programmeApi.getContents(programme.id, latest!.id, { signal }),
        staleTime: 60_000,
      };
    }),
    combine: combineContentQueries,
  });

  const slides = useMemo<ResolvedSlide[]>(() => {
    const result: ResolvedSlide[] = [];

    for (let i = 0; i < featuredProgrammes.length; i += 1) {
      const programme = featuredProgrammes[i]!;
      const dateResult = dateResults[i];
      const contentResult = contentResults[i];
      const latest = dateResult?.latest ?? null;
      const isSlideLoading =
        Boolean(dateResult?.isPending) ||
        (Boolean(latest) && Boolean(contentResult?.isPending));

      if (latest && contentResult?.data) {
        const { lead, sideClips } = pickLeadAndSideClips(contentResult.data);
        if (lead) {
          result.push({
            programme,
            dateId: latest.id,
            broadcastDate: latest.date,
            totalCount: contentResult.data.length,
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
  }, [featuredProgrammes, dateResults, contentResults]);

  const slideCount = slides.length;
  const canNavigate = slideCount > 1;
  const activeIndex =
    slideCount > 0 ? Math.min(selectedIndex, slideCount - 1) : 0;

  const autoplayPlugin = useMemo(
    () =>
      Autoplay({
        delay: AUTOPLAY_INTERVAL_MS,
        playOnInit: !prefersReducedMotion(),
        stopOnInteraction: false,
        stopOnMouseEnter: true,
        stopOnFocusIn: true,
      }),
    [],
  );

  const [emblaRef, emblaApi] = useEmblaCarousel(
    {
      loop: canNavigate,
      align: 'start',
      duration: 24,
    },
    canNavigate ? [autoplayPlugin] : [],
  );

  useEffect(() => {
    if (!emblaApi) {
      return;
    }

    const syncSelected = () => {
      setSelectedIndex(emblaApi.selectedScrollSnap());
    };

    syncSelected();
    emblaApi.on('select', syncSelected);
    emblaApi.on('reInit', syncSelected);

    return () => {
      emblaApi.off('select', syncSelected);
      emblaApi.off('reInit', syncSelected);
    };
  }, [emblaApi]);

  // Re-initialize Embla cleanly when the slide set grows or reorders.
  const slideSignature = slides.map((slide) => slide.programme.id).join(',');
  useEffect(() => {
    emblaApi?.reInit();
  }, [emblaApi, slideSignature]);

  const handleStep = useCallback(
    (delta: -1 | 1) => {
      if (!canNavigate) {
        return;
      }

      if (emblaApi) {
        if (delta < 0) {
          emblaApi.scrollPrev();
        } else {
          emblaApi.scrollNext();
        }
      } else {
        setSelectedIndex((prev) => (prev + delta + slideCount) % slideCount);
      }
    },
    [canNavigate, emblaApi, slideCount],
  );

  const handleJumpTo = useCallback(
    (index: number) => {
      if (!canNavigate) {
        return;
      }

      if (emblaApi) {
        emblaApi.scrollTo(index);
      }
      setSelectedIndex(index);
    },
    [canNavigate, emblaApi],
  );

  if (loading && programmes.length === 0) {
    return (
      <section className={styles.section} aria-label="最新播出">
        <div className={styles.stageWrap} aria-hidden="true">
          <div className={styles.slideGrid}>
            <Skeleton aspectRatio="16 / 9" radius="md" />
            <div className={styles.leadInfo}>
              <Skeleton width={120} height={22} radius="pill" />
              <Skeleton width="90%" height={28} radius="sm" />
              <Skeleton width="62%" height={22} radius="sm" />
              <Skeleton width={140} height={38} radius="pill" />
            </div>
            <div className={styles.sideQueue}>
              {Array.from({ length: MAX_SIDE_CLIPS }, (_, idx) => (
                <div key={idx} className={styles.sideRowSkeleton}>
                  <Skeleton width={92} aspectRatio="16 / 9" radius="sm" />
                  <div className={styles.sideRowSkeletonText}>
                    <Skeleton width="92%" height={13} radius="sm" />
                    <Skeleton width="55%" height={11} radius="sm" />
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>
    );
  }

  if (slides.length === 0) {
    return null;
  }

  return (
    <section
      className={styles.section}
      aria-label="最新播出"
      aria-roledescription="carousel"
    >
      <div className={styles.stageWrap}>
        <div ref={emblaRef} className={styles.viewport}>
          <div className={styles.track}>
            {slides.map((slide, index) => {
              const isActive = index === activeIndex;
              const backdropUrl = slide.lead.coverUrl ?? slide.programme.coverUrl;

              return (
                <div
                  key={slide.programme.id}
                  className={styles.slide}
                  aria-hidden={!isActive}
                >
                  {backdropUrl && (
                    <img
                      src={backdropUrl}
                      alt=""
                      aria-hidden="true"
                      loading={index === 0 ? 'eager' : 'lazy'}
                      decoding="async"
                      referrerPolicy="no-referrer"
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
                            const timeLabel = formatPublishTime(
                              clip.pubTime,
                              'short',
                            );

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
        </div>

        {canNavigate && (
          <>
            <button
              type="button"
              className={clsx(styles.arrowButton, styles.arrowPrev)}
              onClick={() => handleStep(-1)}
              aria-label="上一档节目"
            >
              <ChevronLeft size={18} aria-hidden="true" />
            </button>

            <button
              type="button"
              className={clsx(styles.arrowButton, styles.arrowNext)}
              onClick={() => handleStep(1)}
              aria-label="下一档节目"
            >
              <ChevronRight size={18} aria-hidden="true" />
            </button>

            <div className={styles.dots} role="tablist" aria-label="轮播切换">
              {slides.map((slide, index) => {
                const isCurrent = index === activeIndex;

                return (
                  <button
                    key={slide.programme.id}
                    type="button"
                    role="tab"
                    aria-selected={isCurrent}
                    aria-label={`切换到 ${slide.programme.name}`}
                    className={clsx(styles.dot, isCurrent && styles.dotActive)}
                    onClick={() => handleJumpTo(index)}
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
 * Top Home spotlight carousel backed by real latest broadcast episodes.
 * Gracefully skips rendering when mounted outside a `QueryClientProvider`.
 */
export function LatestSpotlightCarousel(props: LatestSpotlightCarouselProps) {
  const queryClient = useContext(QueryClientContext);
  if (!queryClient) {
    return null;
  }

  return <LatestSpotlightCarouselInner {...props} />;
}
