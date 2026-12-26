import { DatePicker, parseDate } from '@ark-ui/react/date-picker';
import type { DateValue } from '@ark-ui/react/date-picker';
import { Popover } from '@ark-ui/react/popover';
import { Portal } from '@ark-ui/react/portal';
import clsx from 'clsx';
import { CalendarDays, ChevronDown, ChevronLeft, ChevronRight } from 'lucide-react';
import { useMemo, useState } from 'react';

import { formatIsoDateParts } from '@/lib/format-time';
import { isIsoDateString } from './date-index';
import type { BroadcastDateIndex } from './date-index';
import styles from './HistoricalCalendarPopover.module.css';

export interface HistoricalCalendarPopoverProps {
  dateIndex: BroadcastDateIndex;
  activeDate: string | null;
  onSelectDate: (isoDate: string) => void;
  triggerLabel?: string | undefined;
  className?: string | undefined;
}

const WEEKDAY_SHORT_ZH = ['日', '一', '二', '三', '四', '五', '六'] as const;
const POPOVER_POSITIONING = { placement: 'bottom', gutter: 8 } as const;

const DATE_PICKER_TRANSLATIONS = {
  prevTrigger: (view: string) =>
    view === 'day' ? '上个月' : view === 'month' ? '上一年' : '上一年代',
  nextTrigger: (view: string) =>
    view === 'day' ? '下个月' : view === 'month' ? '下一年' : '下一年代',
  viewTrigger: (view: string) => (view === 'day' ? '切换月份视图' : '切换年份视图'),
} as const;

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

function toIsoDateKey(dateValue: DateValue): string {
  return formatIsoDateParts(dateValue.year, dateValue.month, dateValue.day);
}

/**
 * Historical broadcast calendar built on Ark UI `Popover` + `DatePicker`
 * multi-view drill-down (`day` -> `month` -> `year`) with O(1) availability
 * checks against `dateIndex.availableDateSet`.
 */
export function HistoricalCalendarPopover({
  dateIndex,
  activeDate,
  onSelectDate,
  triggerLabel,
  className,
}: HistoricalCalendarPopoverProps) {
  const [open, setOpen] = useState(false);

  const fallbackFocusDate = useMemo(
    () => parseSafeDateValue(activeDate) ?? parseSafeDateValue(dateIndex.latestDate),
    [activeDate, dateIndex.latestDate],
  );

  const [focusedValue, setFocusedValue] = useState<DateValue | undefined>(fallbackFocusDate);

  const minDate = useMemo(
    () => parseSafeDateValue(dateIndex.earliestDate),
    [dateIndex.earliestDate],
  );
  const maxDate = useMemo(() => parseSafeDateValue(dateIndex.latestDate), [dateIndex.latestDate]);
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

  const isAlreadyLatest = dateIndex.latestDate !== null && activeDate === dateIndex.latestDate;

  return (
    <Popover.Root
      open={open}
      onOpenChange={(details) => handleOpenChange(details.open)}
      positioning={POPOVER_POSITIONING}
      lazyMount
      unmountOnExit
    >
      <Popover.Trigger
        className={clsx(styles.trigger, className)}
        disabled={dateIndex.uniqueDates.length === 0}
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
              fixedWeeks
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
              isDateUnavailable={(date) => !dateIndex.availableDateSet.has(toIsoDateKey(date))}
              translations={DATE_PICKER_TRANSLATIONS}
              className={styles.datePicker}
            >
              <DatePicker.Content className={styles.calendarSurface}>
                <DatePicker.View view="day" className={styles.view}>
                  <DatePicker.ViewControl className={styles.viewControl}>
                    <DatePicker.PrevTrigger className={styles.navButton}>
                      <ChevronLeft size={16} aria-hidden="true" />
                    </DatePicker.PrevTrigger>

                    <DatePicker.ViewTrigger className={styles.viewTrigger}>
                      <DatePicker.RangeText />
                      <ChevronDown size={13} className={styles.viewChevron} aria-hidden="true" />
                    </DatePicker.ViewTrigger>

                    <DatePicker.NextTrigger className={styles.navButton}>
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
                                {WEEKDAY_SHORT_ZH[(index + 1) % 7] ?? weekDay.narrow}
                              </DatePicker.TableHeader>
                            ))}
                          </DatePicker.TableRow>
                        </DatePicker.TableHead>

                        <DatePicker.TableBody>
                          {datePicker.weeks.map((week, rowIndex) => (
                            <DatePicker.TableRow key={rowIndex}>
                              {week.map((dayValue, colIndex) => {
                                const isoKey = toIsoDateKey(dayValue);
                                const editionCount = dateIndex.byDate.get(isoKey)?.length ?? 0;

                                return (
                                  <DatePicker.TableCell
                                    key={`${isoKey}-${colIndex}`}
                                    value={dayValue}
                                    className={styles.cell}
                                  >
                                    <DatePicker.TableCellTrigger className={styles.cellTrigger}>
                                      <span>{dayValue.day}</span>
                                      {editionCount > 1 && (
                                        <span className={styles.multiDot} aria-hidden="true" />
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

                <DatePicker.View view="month" className={styles.view}>
                  <DatePicker.ViewControl className={styles.viewControl}>
                    <DatePicker.PrevTrigger className={styles.navButton}>
                      <ChevronLeft size={16} aria-hidden="true" />
                    </DatePicker.PrevTrigger>

                    <DatePicker.ViewTrigger className={styles.viewTrigger}>
                      <DatePicker.RangeText />
                      <ChevronDown size={13} className={styles.viewChevron} aria-hidden="true" />
                    </DatePicker.ViewTrigger>

                    <DatePicker.NextTrigger className={styles.navButton}>
                      <ChevronRight size={16} aria-hidden="true" />
                    </DatePicker.NextTrigger>
                  </DatePicker.ViewControl>

                  <DatePicker.Context>
                    {(datePicker) =>
                      datePicker.view === 'month' ? (
                        <DatePicker.Table className={styles.gridTable}>
                          <DatePicker.TableBody>
                            {datePicker
                              .getMonthsGrid({ columns: 3, format: 'short' })
                              .map((months, rowIndex) => (
                                <DatePicker.TableRow key={rowIndex}>
                                  {months.map((month, colIndex) => (
                                    <DatePicker.TableCell
                                      key={colIndex}
                                      value={month.value}
                                      className={styles.gridCell}
                                    >
                                      <DatePicker.TableCellTrigger className={styles.gridTrigger}>
                                        {month.label}
                                      </DatePicker.TableCellTrigger>
                                    </DatePicker.TableCell>
                                  ))}
                                </DatePicker.TableRow>
                              ))}
                          </DatePicker.TableBody>
                        </DatePicker.Table>
                      ) : null
                    }
                  </DatePicker.Context>
                </DatePicker.View>

                <DatePicker.View view="year" className={styles.view}>
                  <DatePicker.ViewControl className={styles.viewControl}>
                    <DatePicker.PrevTrigger className={styles.navButton}>
                      <ChevronLeft size={16} aria-hidden="true" />
                    </DatePicker.PrevTrigger>

                    <span className={styles.rangeLabel}>
                      <DatePicker.RangeText />
                    </span>

                    <DatePicker.NextTrigger className={styles.navButton}>
                      <ChevronRight size={16} aria-hidden="true" />
                    </DatePicker.NextTrigger>
                  </DatePicker.ViewControl>

                  <DatePicker.Context>
                    {(datePicker) =>
                      datePicker.view === 'year' ? (
                        <DatePicker.Table className={styles.gridTable}>
                          <DatePicker.TableBody>
                            {datePicker.getYearsGrid({ columns: 3 }).map((years, rowIndex) => (
                              <DatePicker.TableRow key={rowIndex}>
                                {years.map((year, colIndex) => (
                                  <DatePicker.TableCell
                                    key={colIndex}
                                    value={year.value}
                                    className={styles.gridCell}
                                  >
                                    <DatePicker.TableCellTrigger className={styles.gridTrigger}>
                                      {year.label}
                                    </DatePicker.TableCellTrigger>
                                  </DatePicker.TableCell>
                                ))}
                              </DatePicker.TableRow>
                            ))}
                          </DatePicker.TableBody>
                        </DatePicker.Table>
                      ) : null
                    }
                  </DatePicker.Context>
                </DatePicker.View>
              </DatePicker.Content>
            </DatePicker.Root>

            {dateIndex.latestDate && (
              <div className={styles.footer}>
                <button
                  type="button"
                  className={styles.latestButton}
                  disabled={isAlreadyLatest}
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
