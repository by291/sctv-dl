import { ChevronLeft, ChevronRight, Layers, RotateCcw } from 'lucide-react';
import { useEffect, useMemo, useRef } from 'react';
import type { BroadcastDate } from '@sctv/core';

import { Skeleton } from '../../ui/Skeleton.js';
import {
  buildDateIndex,
  findAdjacentBroadcastDate,
  formatDatePillParts,
  getEditionLabel,
  getVisibleDateWindow,
} from './date-index.js';
import type { BroadcastDateIndex } from './date-index.js';
import styles from './DateNavigator.module.css';
import { HistoricalCalendarPopover } from './HistoricalCalendarPopover.js';

const DEFAULT_VISIBLE_PILLS = 45;
const SKELETON_PILL_COUNT = 10;

/**
 * Props accepted by {@link DateNavigator}.
 */
export interface DateNavigatorProps {
  /** Full broadcast date list for the active programme. */
  dates: readonly BroadcastDate[];
  /** Optional precomputed index; built automatically when omitted. */
  dateIndex?: BroadcastDateIndex | undefined;
  /** Currently active upstream `dateId`. */
  activeDateId: string | null;
  /** Fired whenever the user selects a date pill, steps days, or switches edition. */
  onSelectDateId: (dateId: string) => void;
  /** Shows shimmering capsule placeholders while dates are loading. */
  loading?: boolean | undefined;
  /** Caps simultaneously rendered pills around the active date for smooth scrolling. */
  maxVisiblePills?: number | undefined;
  /** Optional extra CSS class applied to the outer navigation container. */
  className?: string | undefined;
}

/**
 * Sleek horizontal broadcast date strip with prev/next broadcast-day stepping,
 * jump-to-latest pill, automatic multi-edition switching (`第 1 档` / `第 2 档`),
 * and a right-aligned trigger for the 10-year {@link HistoricalCalendarPopover}.
 */
export function DateNavigator({
  dates,
  dateIndex: providedIndex,
  activeDateId,
  onSelectDateId,
  loading = false,
  maxVisiblePills = DEFAULT_VISIBLE_PILLS,
  className,
}: DateNavigatorProps) {
  const activePillRef = useRef<HTMLButtonElement | null>(null);

  const dateIndex = useMemo(
    () => providedIndex ?? buildDateIndex(dates),
    [providedIndex, dates],
  );

  const activeEntry = activeDateId
    ? (dateIndex.byId.get(activeDateId) ?? null)
    : null;
  const activeDate = activeEntry?.date ?? dateIndex.latestDate;

  const visibleDates = useMemo(
    () => getVisibleDateWindow(dateIndex, activeDate, maxVisiblePills),
    [dateIndex, activeDate, maxVisiblePills],
  );

  const activeEditions = activeDate
    ? (dateIndex.byDate.get(activeDate) ?? [])
    : [];
  const newerEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'newer');
  const olderEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'older');
  const latestEntry = dateIndex.latestDate
    ? (dateIndex.byDate.get(dateIndex.latestDate)?.[0] ?? null)
    : null;

  const latestYear = dateIndex.years[0] !== undefined
    ? String(dateIndex.years[0])
    : '';
  const isHistoricalDate =
    dateIndex.latestDate !== null &&
    activeDate !== null &&
    activeDate !== dateIndex.latestDate;

  // Smoothly center the active pill whenever switching dates or jumping from
  // the historical calendar. Guarded because jsdom omits `scrollIntoView`.
  useEffect(() => {
    const node = activePillRef.current;
    if (node && typeof node.scrollIntoView === 'function') {
      node.scrollIntoView({
        behavior: 'smooth',
        block: 'nearest',
        inline: 'center',
      });
    }
  }, [activeDate]);

  if (loading) {
    return (
      <div
        className={[styles.root, className].filter(Boolean).join(' ')}
        role="status"
        aria-label="正在加载播出日期"
      >
        <div className={styles.stripRow}>
          {Array.from({ length: SKELETON_PILL_COUNT }, (_, idx) => (
            <Skeleton
              key={idx}
              width={72}
              height={40}
              radius="pill"
              className={styles.skeletonPill}
            />
          ))}
        </div>
      </div>
    );
  }

  if (dateIndex.uniqueDates.length === 0) {
    return null;
  }

  const handleSelectIsoDate = (isoDate: string) => {
    const firstEdition = dateIndex.byDate.get(isoDate)?.[0];
    if (firstEdition) {
      onSelectDateId(firstEdition.id);
    }
  };

  return (
    <nav
      className={[styles.root, className].filter(Boolean).join(' ')}
      aria-label="播出日期导航"
    >
      <div className={styles.stripRow}>
        <div className={styles.stepperGroup}>
          <button
            type="button"
            className={styles.stepButton}
            disabled={!newerEntry}
            onClick={() => newerEntry && onSelectDateId(newerEntry.id)}
            aria-label="较新一天"
            title="较新一天"
          >
            <ChevronLeft size={16} aria-hidden="true" />
          </button>

          <button
            type="button"
            className={styles.stepButton}
            disabled={!olderEntry}
            onClick={() => olderEntry && onSelectDateId(olderEntry.id)}
            aria-label="前一天"
            title="前一天"
          >
            <ChevronRight size={16} aria-hidden="true" />
          </button>
        </div>

        <div className={styles.track} role="group" aria-label="近期播出日期">
          {visibleDates.map((isoDate) => {
            const editions = dateIndex.byDate.get(isoDate) ?? [];
            const primaryEdition = editions[0];
            if (!primaryEdition) {
              return null;
            }

            const isActive = isoDate === activeDate;
            const parts = formatDatePillParts(isoDate);
            const showYear = Boolean(parts.year && parts.year !== latestYear);

            return (
              <button
                key={isoDate}
                ref={isActive ? activePillRef : undefined}
                type="button"
                aria-pressed={isActive}
                data-active={isActive ? 'true' : undefined}
                data-date={isoDate}
                className={
                  isActive
                    ? `${styles.pill} ${styles.pillActive}`
                    : styles.pill
                }
                onClick={() => onSelectDateId(primaryEdition.id)}
              >
                <span className={styles.pillMeta}>
                  {showYear ? `${parts.year} · ${parts.weekday}` : parts.weekday}
                </span>
                <span className={styles.pillDateRow}>
                  <span className={styles.pillDate}>{parts.shortDate}</span>
                  {editions.length > 1 && (
                    <span className={styles.editionCount}>
                      {editions.length}档
                    </span>
                  )}
                </span>
              </button>
            );
          })}
        </div>

        <div className={styles.rightControls}>
          {isHistoricalDate && latestEntry && (
            <button
              type="button"
              className={styles.jumpLatestButton}
              onClick={() => onSelectDateId(latestEntry.id)}
            >
              <RotateCcw size={13} aria-hidden="true" />
              <span>回到最新</span>
            </button>
          )}

          <HistoricalCalendarPopover
            dateIndex={dateIndex}
            activeDate={activeDate}
            onSelectDate={handleSelectIsoDate}
          />
        </div>
      </div>

      {activeEditions.length > 1 && (
        <div
          className={styles.editionRow}
          role="group"
          aria-label="同日多档期"
        >
          <span className={styles.editionLabel}>
            <Layers size={13} aria-hidden="true" />
            <span>当日 {activeEditions.length} 档</span>
          </span>

          <div className={styles.editionSegmented}>
            {activeEditions.map((edition, idx) => {
              const isSelected = edition.id === activeDateId;

              return (
                <button
                  key={edition.id}
                  type="button"
                  aria-pressed={isSelected}
                  className={
                    isSelected
                      ? `${styles.editionPill} ${styles.editionPillActive}`
                      : styles.editionPill
                  }
                  onClick={() => onSelectDateId(edition.id)}
                >
                  {getEditionLabel(idx)}
                </button>
              );
            })}
          </div>
        </div>
      )}
    </nav>
  );
}
