import { ChevronLeft, ChevronRight, RotateCcw } from 'lucide-react';
import { useMemo } from 'react';
import type { BroadcastDate } from '@sctv/core';

import { Skeleton } from '../../ui/Skeleton.js';
import {
  buildDateIndex,
  findAdjacentBroadcastDate,
  getEditionLabel,
} from './date-index.js';
import type { BroadcastDateIndex } from './date-index.js';
import styles from './DateNavigator.module.css';
import { HistoricalCalendarPopover } from './HistoricalCalendarPopover.js';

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
  /** Fired whenever the user steps days, picks from calendar, or switches edition. */
  onSelectDateId: (dateId: string) => void;
  /** Shows a compact placeholder pill while dates are loading. */
  loading?: boolean | undefined;
  /** Optional extra CSS class applied to the outer navigation container. */
  className?: string | undefined;
}

/**
 * Compact inline broadcast date switcher designed to sit directly inside the
 * watch page top bar without consuming an extra row:
 * - Previous / next broadcast-day arrows (`前一天` / `后一天`)
 * - Active date trigger (`YYYY-MM-DD`) opening the 10-year {@link HistoricalCalendarPopover}
 * - Conditional `最新` shortcut when browsing historical archives
 * - Conditional multi-edition selector (`第 1 档` / `第 2 档`) when a calendar
 *   day contains multiple upstream `dateId` records.
 */
export function DateNavigator({
  dates,
  dateIndex: providedIndex,
  activeDateId,
  onSelectDateId,
  loading = false,
  className,
}: DateNavigatorProps) {
  const dateIndex = useMemo(
    () => providedIndex ?? buildDateIndex(dates),
    [providedIndex, dates],
  );

  const activeEntry = activeDateId
    ? (dateIndex.byId.get(activeDateId) ?? null)
    : null;
  const activeDate = activeEntry?.date ?? dateIndex.latestDate;

  const activeEditions = activeDate
    ? (dateIndex.byDate.get(activeDate) ?? [])
    : [];
  const effectiveEditionId = activeEntry?.id ?? activeEditions[0]?.id ?? null;

  const olderEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'older');
  const newerEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'newer');
  const latestEntry = dateIndex.latestDate
    ? (dateIndex.byDate.get(dateIndex.latestDate)?.[0] ?? null)
    : null;

  const isHistoricalDate =
    dateIndex.latestDate !== null &&
    activeDate !== null &&
    activeDate !== dateIndex.latestDate;

  if (loading) {
    return (
      <div
        className={[styles.root, className].filter(Boolean).join(' ')}
        role="status"
        aria-label="正在加载播出日期"
      >
        <Skeleton width="100%" height={36} radius="sm" />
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
      <div className={styles.primaryRow}>
        <div className={styles.controlGroup}>
          <button
            type="button"
            className={styles.stepButton}
            disabled={!olderEntry}
            onClick={() => olderEntry && onSelectDateId(olderEntry.id)}
            aria-label="前一天"
            title="前一天"
          >
            <ChevronLeft size={16} aria-hidden="true" />
          </button>

          <HistoricalCalendarPopover
            dateIndex={dateIndex}
            activeDate={activeDate}
            triggerLabel={activeDate ?? '选择日期'}
            onSelectDate={handleSelectIsoDate}
            className={styles.calendarTrigger}
          />

          <button
            type="button"
            className={styles.stepButton}
            disabled={!newerEntry}
            onClick={() => newerEntry && onSelectDateId(newerEntry.id)}
            aria-label="后一天"
            title="后一天"
          >
            <ChevronRight size={16} aria-hidden="true" />
          </button>
        </div>

        {isHistoricalDate && latestEntry && (
          <button
            type="button"
            className={styles.jumpLatestButton}
            onClick={() => onSelectDateId(latestEntry.id)}
            title="回到最新一期"
          >
            <RotateCcw size={13} aria-hidden="true" />
            <span>最新</span>
          </button>
        )}
      </div>

      {activeEditions.length > 1 && (
        <div
          className={styles.editionSegmented}
          role="group"
          aria-label="同日多档期"
        >
          {activeEditions.map((edition, idx) => {
            const isSelected = edition.id === effectiveEditionId;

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
      )}
    </nav>
  );
}
