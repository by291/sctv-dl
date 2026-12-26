import { useQuery } from '@tanstack/react-query';
import clsx from 'clsx';
import createAutoplay from 'embla-carousel-autoplay';
import useEmblaCarousel from 'embla-carousel-react';
import { ChevronLeft, ChevronRight, Play } from 'lucide-react';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router';

import { spotlightQueryOptions } from '@/api/queries';
import { buildWatchPath } from '@/app/routes';
import { MediaThumbnail } from '@/components/MediaThumbnail';
import { formatPublishTime } from '@/lib/format-time';
import { prefersReducedMotion } from '@/lib/motion';
import { useFavoritesStore } from '@/stores/favorites-store';
import { Badge } from '@/ui/Badge';
import { CoverImage } from '@/ui/CoverImage';
import { IconButton } from '@/ui/IconButton';
import { Skeleton } from '@/ui/Skeleton';
import styles from './SpotlightCarousel.module.css';

const AUTOPLAY_INTERVAL_MS = 6_500;
const SKELETON_SIDE_CLIPS = 3;

/**
 * Top Home spotlight carousel powered by the single-round-trip
 * `GET /api/v1/spotlight?pinnedIds=...` BFF endpoint, firing in parallel with
 * the programme catalogue on initial Home mount.
 */
export function SpotlightCarousel() {
  const pinnedIds = useFavoritesStore((state) => state.ids);
  const [selectedIndex, setSelectedIndex] = useState(0);

  const spotlightQuery = useQuery(spotlightQueryOptions(pinnedIds));
  const slides = spotlightQuery.data ?? [];

  const slideCount = slides.length;
  const canNavigate = slideCount > 1;
  const activeIndex = slideCount > 0 ? Math.min(selectedIndex, slideCount - 1) : 0;

  const autoplayPlugin = useMemo(
    () =>
      createAutoplay({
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

  const slideSignature = slides.map((slide) => slide.programme.id).join(',');

  useEffect(() => {
    if (emblaApi && slideSignature.length > 0) {
      emblaApi.reInit();
    }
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

      emblaApi?.scrollTo(index);
      setSelectedIndex(index);
    },
    [canNavigate, emblaApi],
  );

  if (spotlightQuery.isPending) {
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
              {Array.from({ length: SKELETON_SIDE_CLIPS }, (_, idx) => (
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
    <section className={styles.section} aria-label="最新播出" aria-roledescription="carousel">
      <div className={styles.stageWrap}>
        <div ref={emblaRef} className={styles.viewport}>
          <div className={styles.track}>
            {slides.map((slide, index) => {
              const isActive = index === activeIndex;
              const backdropUrl = slide.lead.coverUrl ?? slide.programme.coverUrl;
              const leadHref = buildWatchPath({
                programmeId: slide.programme.id,
                dateId: slide.dateId,
                videoId: slide.lead.id,
              });
              const programmeHref = buildWatchPath({
                programmeId: slide.programme.id,
              });

              return (
                <div key={slide.programme.id} className={styles.slide} aria-hidden={!isActive}>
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
                    <Link
                      to={leadHref}
                      tabIndex={isActive ? 0 : -1}
                      className={styles.leadMediaLink}
                      aria-label={`立即观看 ${slide.lead.title}`}
                    >
                      <MediaThumbnail
                        src={slide.lead.coverUrl ?? slide.programme.coverUrl}
                        title={slide.lead.title}
                        radius="none"
                        priority={index === 0}
                        playOverlayTone="light"
                      />
                    </Link>

                    <div className={styles.leadInfo}>
                      <div className={styles.eyebrow}>
                        <Badge className={styles.programmePill}>{slide.programme.name}</Badge>
                        {slide.broadcastDate && (
                          <span className={styles.dateText}>{slide.broadcastDate}</span>
                        )}
                      </div>

                      <h3 className={styles.leadTitle} title={slide.lead.title}>
                        {slide.lead.title}
                      </h3>

                      <div className={styles.leadActions}>
                        <Link
                          to={leadHref}
                          tabIndex={isActive ? 0 : -1}
                          className={styles.primaryCta}
                        >
                          <Play size={14} fill="currentColor" aria-hidden="true" />
                          <span>立即观看</span>
                        </Link>

                        <Link
                          to={programmeHref}
                          tabIndex={isActive ? 0 : -1}
                          className={styles.secondaryCta}
                        >
                          {slide.totalCount > 0 ? `本期全部 (${slide.totalCount})` : '进入节目'}
                        </Link>
                      </div>
                    </div>

                    <div className={styles.sideQueue}>
                      {slide.sideClips.map((clip) => {
                        const timeLabel = formatPublishTime(clip.pubTime, 'short');
                        const clipHref = buildWatchPath({
                          programmeId: slide.programme.id,
                          dateId: slide.dateId,
                          videoId: clip.id,
                        });

                        return (
                          <Link
                            key={clip.id}
                            to={clipHref}
                            tabIndex={isActive ? 0 : -1}
                            className={styles.sideRow}
                          >
                            <div className={styles.sideThumb}>
                              <CoverImage
                                src={clip.coverUrl ?? slide.programme.coverUrl}
                                title={clip.title}
                                radius="none"
                              />
                            </div>

                            <div className={styles.sideMeta}>
                              <span className={styles.sideTitle}>{clip.title}</span>
                              {timeLabel && <span className={styles.sideTime}>{timeLabel}</span>}
                            </div>
                          </Link>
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
            <IconButton
              variant="scrim"
              size="md"
              className={clsx(styles.arrowButton, styles.arrowPrev)}
              aria-label="上一档节目"
              onClick={() => handleStep(-1)}
            >
              <ChevronLeft size={18} aria-hidden="true" />
            </IconButton>

            <IconButton
              variant="scrim"
              size="md"
              className={clsx(styles.arrowButton, styles.arrowNext)}
              aria-label="下一档节目"
              onClick={() => handleStep(1)}
            >
              <ChevronRight size={18} aria-hidden="true" />
            </IconButton>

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
