import { DatePicker, parseDate } from '@ark-ui/react/date-picker';
import type { DateValue } from '@ark-ui/react/date-picker';
import { Popover } from '@ark-ui/react/popover';
import { Portal } from '@ark-ui/react/portal';
import { CalendarDays, ChevronDown, ChevronLeft, ChevronRight, X } from 'lucide-react';
import { useMemo, useState } from 'react';

import {
  formatIsoDateParts,
  isIsoDateString,
} from './date-index.js';
import type { BroadcastDateIndex } from './date-index.js';
import styles from './HistoricalCalendarPopover.module.css';

/**
 * Props accepted by {@link HistoricalCalendarPopover}.
 */
export interface HistoricalCalendarPopoverProps {
  /** Precomputed broadcast archive index backing instant availability checks. */
  dateIndex: BroadcastDateIndex;
  /** Currently selected calendar date (`YYYY-MM-DD`), or `null`. */
  activeDate: string | null;
  /** Fired with the selected `YYYY-MM-DD` broadcast date. */
  onSelectDate: (isoDate: string) => void;
  /** Optional text displayed on the trigger button (defaults to `activeDate` or `历史日历`). */
  triggerLabel?: string | undefined;
  /** Disables the calendar trigger when dates are loading or empty. */
  disabled?: boolean | undefined;
  /** Optional extra CSS class applied to the trigger button. */
  className?: string | undefined;
}

const WEEKDAY_SHORT_ZH = ['日', '一', '二', '三', '四', '五', '六'] as const;

/**
 * Safely parses a strict `YYYY-MM-DD` string into an Ark UI `DateValue`.
 * Returns `undefined` for malformed or empty strings so UI rendering never throws.
 */
function parseSafeDateValue(isoDate: string | null): DateValue | undefined {
  if (!isoDate || !isIsoDateString(isoDate)) {
    return undefined;
  }

  try {
    return parseDate(isoDate);
  } catch {
    return undefined;
  }
}

/**
 * Converts an Ark UI `DateValue` back into a canonical `YYYY-MM-DD` key.
 */
function toIsoDateKey(dateValue: DateValue): string {
  return formatIsoDateParts(dateValue.year, dateValue.month, dateValue.day);
}

/**
 * Floating 10-year historical broadcast calendar built with Ark UI `Popover`
 * and `DatePicker`.
 *
 * Uses O(1) lookups against `dateIndex.availableDateSet` so unavailable dates
 * across 3,400+ archive days are disabled instantaneously with year and month
 * dropdown selectors for direct historical jumps.
 */
export function HistoricalCalendarPopover({
  dateIndex,
  activeDate,
  onSelectDate,
  triggerLabel,
  disabled = false,
  className,
}: HistoricalCalendarPopoverProps) {
  const [open, setOpen] = useState(false);

  const fallbackFocusDate = useMemo(
    () =>
      parseSafeDateValue(activeDate) ??
      parseSafeDateValue(dateIndex.latestDate),
    [activeDate, dateIndex.latestDate],
  );

  // Track calendar month/year navigation independently from the selected date
  // so changing YearSelect or MonthSelect browses freely before picking a day.
  const [focusedValue, setFocusedValue] = useState<DateValue | undefined>(
    fallbackFocusDate,
  );

  const minDate = useMemo(
    () => parseSafeDateValue(dateIndex.earliestDate),
    [dateIndex.earliestDate],
  );
  const maxDate = useMemo(
    () => parseSafeDateValue(dateIndex.latestDate),
    [dateIndex.latestDate],
  );
  const selectedValues = useMemo(() => {
    const parsed = parseSafeDateValue(activeDate);
    return parsed ? [parsed] : [];
  }, [activeDate]);

  const spanLabel = useMemo(() => {
    const newestYear = dateIndex.years[0];
    const oldestYear = dateIndex.years[dateIndex.years.length - 1];

    if (newestYear === undefined || oldestYear === undefined) {
      return null;
    }

    return newestYear === oldestYear
      ? `${newestYear} 年`
      : `${oldestYear}–${newestYear}`;
  }, [dateIndex.years]);

  const handleOpenChange = (nextOpen: boolean) => {
    setOpen(nextOpen);

    if (nextOpen && fallbackFocusDate) {
      setFocusedValue(fallbackFocusDate);
    }
  };

  const handlePickDate = (values: DateValue[]) => {
    const picked = values[0];
    if (!picked) {
      return;
    }

    const isoDate = toIsoDateKey(picked);
    if (!dateIndex.availableDateSet.has(isoDate)) {
      return;
    }

    onSelectDate(isoDate);
    setOpen(false);
  };

  const handleJumpLatest = () => {
    if (!dateIndex.latestDate) {
      return;
    }

    onSelectDate(dateIndex.latestDate);
    setOpen(false);
  };

  const triggerClasses = [styles.trigger, className].filter(Boolean).join(' ');
  const isAlreadyLatest =
    dateIndex.latestDate !== null && activeDate === dateIndex.latestDate;

  return (
    <Popover.Root
      open={open}
      onOpenChange={(details) => handleOpenChange(details.open)}
      positioning={{ placement: 'bottom-end', gutter: 10 }}
      lazyMount
      unmountOnExit
    >
      <Popover.Trigger
        className={triggerClasses}
        disabled={disabled || dateIndex.uniqueDates.length === 0}
        aria-label="选择播出日期"
      >
        <CalendarDays size={15} aria-hidden="true" />
        <span>{triggerLabel ?? activeDate ?? '选择日期'}</span>
        <ChevronDown size={14} aria-hidden="true" />
      </Popover.Trigger>

      <Portal>
        <Popover.Positioner className={styles.positioner}>
          <Popover.Content className={styles.content}>
            <div className={styles.header}>
              <div className={styles.titleGroup}>
                <Popover.Title className={styles.title}>历史日历</Popover.Title>
                {spanLabel && (
                  <span className={styles.spanBadge}>{spanLabel}</span>
                )}
              </div>

              <div className={styles.headerActions}>
                {dateIndex.latestDate && !isAlreadyLatest && (
                  <button
                    type="button"
                    className={styles.latestButton}
                    onClick={handleJumpLatest}
                  >
                    最新一期
                  </button>
                )}

                <Popover.CloseTrigger
                  className={styles.closeButton}
                  aria-label="关闭历史日历"
                >
                  <X size={15} aria-hidden="true" />
                </Popover.CloseTrigger>
              </div>
            </div>

            <DatePicker.Root
              inline
              locale="zh-CN"
              startOfWeek={1}
              selectionMode="single"
              closeOnSelect={false}
              min={minDate}
              max={maxDate}
              value={selectedValues}
              focusedValue={focusedValue}
              onFocusChange={(details) => setFocusedValue(details.focusedValue)}
              onValueChange={(details) => handlePickDate(details.value)}
              isDateUnavailable={(date) =>
                !dateIndex.availableDateSet.has(toIsoDateKey(date))
              }
              translations={{
                yearSelect: '选择年份',
                monthSelect: '选择月份',
                prevTrigger: () => '上个月',
                nextTrigger: () => '下个月',
              }}
              className={styles.datePicker}
            >
              <DatePicker.Content className={styles.calendarSurface}>
                <DatePicker.View view="day" className={styles.view}>
                  <DatePicker.ViewControl className={styles.viewControl}>
                    <DatePicker.PrevTrigger
                      className={styles.navButton}
                      aria-label="上个月"
                    >
                      <ChevronLeft size={16} aria-hidden="true" />
                    </DatePicker.PrevTrigger>

                    <div className={styles.selectGroup}>
                      <DatePicker.YearSelect className={styles.select} />
                      <DatePicker.MonthSelect className={styles.select} />
                    </div>

                    <DatePicker.NextTrigger
                      className={styles.navButton}
                      aria-label="下个月"
                    >
                      <ChevronRight size={16} aria-hidden="true" />
                    </DatePicker.NextTrigger>
                  </DatePicker.ViewControl>

                  <DatePicker.Context>
                    {(datePicker) => (
                      <DatePicker.Table className={styles.table}>
                        <DatePicker.TableHead>
                          <DatePicker.TableRow className={styles.headerRow}>
                            {datePicker.weekDays.map((weekDay, index) => (
                              <DatePicker.TableHeader
                                key={`${weekDay.short}-${index}`}
                                className={styles.weekdayHeader}
                              >
                                {WEEKDAY_SHORT_ZH[
                                  (index + 1) % 7
                                ] ?? weekDay.narrow}
                              </DatePicker.TableHeader>
                            ))}
                          </DatePicker.TableRow>
                        </DatePicker.TableHead>

                        <DatePicker.TableBody>
                          {datePicker.weeks.map((week, rowIndex) => (
                            <DatePicker.TableRow key={rowIndex}>
                              {week.map((dayValue, colIndex) => {
                                const isoKey = toIsoDateKey(dayValue);
                                const editionCount =
                                  dateIndex.byDate.get(isoKey)?.length ?? 0;

                                return (
                                  <DatePicker.TableCell
                                    key={`${isoKey}-${colIndex}`}
                                    value={dayValue}
                                    className={styles.cell}
                                  >
                                    <DatePicker.TableCellTrigger
                                      className={styles.cellTrigger}
                                    >
                                      <span>{dayValue.day}</span>
                                      {editionCount > 1 && (
                                        <span
                                          className={styles.multiDot}
                                          aria-hidden="true"
                                        />
                                      )}
                                    </DatePicker.TableCellTrigger>
                                  </DatePicker.TableCell>
                                );
                              })}
                            </DatePicker.TableRow>
                          ))}
                        </DatePicker.TableBody>
                      </DatePicker.Table>
                    )}
                  </DatePicker.Context>
                </DatePicker.View>
              </DatePicker.Content>
            </DatePicker.Root>

            <div className={styles.footer}>
              <span className={styles.summary}>
                共 {dateIndex.uniqueDates.length.toLocaleString('zh-CN')} 个播出日
              </span>
              <span className={styles.legend}>
                <span className={styles.legendItem}>
                  <span className={styles.legendDotActive} aria-hidden="true" />
                  当前
                </span>
                <span className={styles.legendItem}>
                  <span className={styles.legendDotMulti} aria-hidden="true" />
                  多档期
                </span>
              </span>
            </div>
          </Popover.Content>
        </Popover.Positioner>
      </Portal>
    </Popover.Root>
  );
}
