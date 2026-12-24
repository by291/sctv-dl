import { DatePicker, parseDate } from '@ark-ui/react/date-picker';
import type { DateValue } from '@ark-ui/react/date-picker';
import { Popover } from '@ark-ui/react/popover';
import { Portal } from '@ark-ui/react/portal';
import { CalendarDays, ChevronDown, ChevronLeft, ChevronRight } from 'lucide-react';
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
  /** Optional text displayed on the trigger button (defaults to `activeDate` or `选择日期`). */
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
 * Minimal historical broadcast calendar built with Ark UI `Popover` and
 * `DatePicker`.
 *
 * Uses O(1) lookups against `dateIndex.availableDateSet` so unavailable dates
 * across 3,400+ archive days are disabled instantaneously, with clean inline
 * year and month selectors for direct historical jumps.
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
      positioning={{ placement: 'bottom', gutter: 8 }}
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
          <Popover.Content className={styles.content} aria-label="历史播出日历">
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
                      <div className={styles.selectWrap}>
                        <DatePicker.YearSelect className={styles.select} />
                        <ChevronDown
                          size={12}
                          className={styles.selectChevron}
                          aria-hidden="true"
                        />
                      </div>

                      <div className={styles.selectWrap}>
                        <DatePicker.MonthSelect className={styles.select} />
                        <ChevronDown
                          size={12}
                          className={styles.selectChevron}
                          aria-hidden="true"
                        />
                      </div>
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
                                {WEEKDAY_SHORT_ZH[(index + 1) % 7] ??
                                  weekDay.narrow}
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

            {dateIndex.latestDate && !isAlreadyLatest && (
              <div className={styles.footer}>
                <button
                  type="button"
                  className={styles.latestButton}
                  onClick={handleJumpLatest}
                >
                  回到最新（{dateIndex.latestDate}）
                </button>
              </div>
            )}
          </Popover.Content>
        </Popover.Positioner>
      </Portal>
    </Popover.Root>
  );
}
