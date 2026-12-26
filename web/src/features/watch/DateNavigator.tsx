import type { BroadcastDate } from '@sctv/core';
import clsx from 'clsx';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { useMemo } from 'react';

import { Skeleton } from '@/ui/Skeleton';
import { buildDateIndex, findAdjacentBroadcastDate, getEditionLabel } from './date-index';
import type { BroadcastDateIndex } from './date-index';
import styles from './DateNavigator.module.css';
import { HistoricalCalendarPopover } from './HistoricalCalendarPopover';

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
  className?: string | undefined;
}

/**
 * Compact inline broadcast date switcher pairing prev/next day steppers, the
 * 10-year `HistoricalCalendarPopover`, and conditional multi-edition pills.
 */
export function DateNavigator({
  dates,
  dateIndex: providedIndex,
  activeDateId,
  onSelectDateId,
  loading = false,
  className,
}: DateNavigatorProps) {
  const dateIndex = useMemo(() => providedIndex ?? buildDateIndex(dates), [providedIndex, dates]);

  const activeEntry = activeDateId ? (dateIndex.byId.get(activeDateId) ?? null) : null;
  const activeDate = activeEntry?.date ?? dateIndex.latestDate;

  const activeEditions = activeDate ? (dateIndex.byDate.get(activeDate) ?? []) : [];
  const effectiveEditionId = activeEntry?.id ?? activeEditions[0]?.id ?? null;

  const olderEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'older');
  const newerEntry = findAdjacentBroadcastDate(dateIndex, activeDate, 'newer');

  if (loading) {
    return (
      <div className={clsx(styles.root, className)} role="status" aria-label="正在加载播出日期">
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
    <nav className={clsx(styles.root, className)} aria-label="播出日期导航">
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
      </div>

      {activeEditions.length > 1 && (
        <div className={styles.editionSegmented} role="group" aria-label="同日多档期">
          {activeEditions.map((edition, idx) => {
            const isSelected = edition.id === effectiveEditionId;

            return (
              <button
                key={edition.id}
                type="button"
                aria-pressed={isSelected}
                className={clsx(styles.editionPill, isSelected && styles.editionPillActive)}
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
