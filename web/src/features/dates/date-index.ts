import type { BroadcastDate } from '@sctv/core';

/**
 * Precomputed O(1) lookup structure for a programme's full broadcast archive.
 *
 * Programmes such as `四川新闻联播` span 10+ years (3,400+ rows) and may contain
 * multiple distinct `dateId` editions on the same calendar date. Indexing once
 * keeps date-strip windowing, edition switching, and Ark UI calendar
 * `isDateUnavailable` checks instantaneous.
 */
export interface BroadcastDateIndex {
  /** Shallow immutable copy of the normalized input entries. */
  entries: readonly BroadcastDate[];
  /** O(1) lookup from upstream `dateId` to its {@link BroadcastDate} record. */
  byId: ReadonlyMap<string, BroadcastDate>;
  /** O(1) lookup from `YYYY-MM-DD` date string to all editions aired that day. */
  byDate: ReadonlyMap<string, readonly BroadcastDate[]>;
  /** Distinct `YYYY-MM-DD` dates sorted descending (newest broadcast first). */
  uniqueDates: readonly string[];
  /** O(1) position lookup inside {@link uniqueDates} for day-by-day stepping. */
  uniqueDatePosition: ReadonlyMap<string, number>;
  /** Distinct archive years sorted descending (e.g. `[2026, 2025, ..., 2017]`). */
  years: readonly number[];
  /** O(1) availability set used by Ark UI `DatePicker`'s `isDateUnavailable`. */
  availableDateSet: ReadonlySet<string>;
  /** Most recent broadcast date in `YYYY-MM-DD` format, or `null` when empty. */
  latestDate: string | null;
  /** Earliest broadcast date in `YYYY-MM-DD` format, or `null` when empty. */
  earliestDate: string | null;
}

/**
 * Display parts extracted from an ISO `YYYY-MM-DD` broadcast date without
 * invoking UTC-to-local string parsing.
 */
export interface DatePillParts {
  /** Four-digit year string (e.g. `'2021'`). */
  year: string;
  /** Compact `MM/DD` label rendered as the primary pill text (e.g. `'06/08'`). */
  shortDate: string;
  /** Short Chinese weekday label (e.g. `'周二'`), or empty for invalid dates. */
  weekday: string;
}

const ISO_DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;
const WEEKDAY_LABELS = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'] as const;

/**
 * Returns `true` when `value` strictly matches `YYYY-MM-DD`.
 */
export function isIsoDateString(value: string): boolean {
  return ISO_DATE_PATTERN.test(value);
}

/**
 * Formats an integer `(year, month, day)` triple into `YYYY-MM-DD`.
 */
export function formatIsoDateParts(
  year: number,
  month: number,
  day: number,
): string {
  return (
    `${String(year).padStart(4, '0')}-` +
    `${String(month).padStart(2, '0')}-` +
    `${String(day).padStart(2, '0')}`
  );
}

/**
 * Builds a {@link BroadcastDateIndex} from raw upstream broadcast date records.
 *
 * Distinct `id` entries sharing the same calendar `date` are preserved in their
 * upstream order inside `byDate.get(date)` so multi-edition selector pills
 * map stably to `第 1 档`, `第 2 档`, and so on. Duplicate identical `id` rows
 * are skipped defensively.
 */
export function buildDateIndex(
  dates: readonly BroadcastDate[],
): BroadcastDateIndex {
  const entries: BroadcastDate[] = [];
  const byId = new Map<string, BroadcastDate>();
  const mutableByDate = new Map<string, BroadcastDate[]>();
  const availableDateSet = new Set<string>();
  const yearSet = new Set<number>();

  for (const entry of dates) {
    if (!entry.id || byId.has(entry.id)) {
      continue;
    }

    entries.push(entry);
    byId.set(entry.id, entry);

    if (!entry.date) {
      continue;
    }

    availableDateSet.add(entry.date);

    const existingGroup = mutableByDate.get(entry.date);
    if (existingGroup) {
      existingGroup.push(entry);
    } else {
      mutableByDate.set(entry.date, [entry]);
    }

    const match = ISO_DATE_PATTERN.exec(entry.date);
    if (match?.[1]) {
      yearSet.add(Number(match[1]));
    }
  }

  // Sort descending so index `0` is always the newest broadcast date regardless
  // of upstream ordering guarantees.
  const uniqueDates = Array.from(availableDateSet).sort((a, b) =>
    b.localeCompare(a),
  );
  const uniqueDatePosition = new Map<string, number>();

  for (let i = 0; i < uniqueDates.length; i += 1) {
    const isoDate = uniqueDates[i];
    if (isoDate !== undefined) {
      uniqueDatePosition.set(isoDate, i);
    }
  }

  const years = Array.from(yearSet).sort((a, b) => b - a);
  const byDate = new Map<string, readonly BroadcastDate[]>(mutableByDate);

  return {
    entries,
    byId,
    byDate,
    uniqueDates,
    uniqueDatePosition,
    years,
    availableDateSet,
    latestDate: uniqueDates[0] ?? null,
    earliestDate: uniqueDates[uniqueDates.length - 1] ?? null,
  };
}

/**
 * Formats a `YYYY-MM-DD` date string into display-ready pill parts using local
 * calendar construction so timezone offsets never shift the displayed day.
 */
export function formatDatePillParts(isoDate: string): DatePillParts {
  const match = ISO_DATE_PATTERN.exec(isoDate);

  if (!match) {
    return {
      year: '',
      shortDate: isoDate,
      weekday: '',
    };
  }

  const yearNum = Number(match[1]);
  const monthNum = Number(match[2]);
  const dayNum = Number(match[3]);
  const localDate = new Date(yearNum, monthNum - 1, dayNum);
  const weekday = Number.isNaN(localDate.getDay())
    ? ''
    : (WEEKDAY_LABELS[localDate.getDay()] ?? '');

  return {
    year: String(yearNum),
    shortDate: `${match[2]}/${match[3]}`,
    weekday,
  };
}

/**
 * Returns the concise label for a 0-based edition index on a multi-edition day.
 */
export function getEditionLabel(editionIndex: number): string {
  return `第 ${editionIndex + 1} 档`;
}

/**
 * Resolves the adjacent broadcast date relative to `activeDate`.
 *
 * Because {@link BroadcastDateIndex.uniqueDates} is ordered newest-first,
 * `'older'` steps forward in index (`+1`) and `'newer'` steps backward (`-1`).
 */
export function findAdjacentBroadcastDate(
  index: BroadcastDateIndex,
  activeDate: string | null,
  direction: 'older' | 'newer',
): BroadcastDate | null {
  if (!activeDate) {
    return null;
  }

  const currentPos = index.uniqueDatePosition.get(activeDate);
  if (currentPos === undefined) {
    return null;
  }

  const nextPos = direction === 'older' ? currentPos + 1 : currentPos - 1;
  const targetDate = index.uniqueDates[nextPos];

  if (!targetDate) {
    return null;
  }

  return index.byDate.get(targetDate)?.[0] ?? null;
}

/**
 * Resolves the exact broadcast edition for `targetIsoDate`, or snaps to the
 * nearest earlier broadcast date when that calendar day had no broadcast.
 * Falls back to the earliest archived edition if `targetIsoDate` precedes the
 * entire archive, or returns `null` for an empty index.
 */
export function findClosestBroadcastDate(
  index: BroadcastDateIndex,
  targetIsoDate: string,
): BroadcastDate | null {
  if (index.uniqueDates.length === 0) {
    return null;
  }

  const exact = index.byDate.get(targetIsoDate)?.[0];
  if (exact) {
    return exact;
  }

  // `uniqueDates` is sorted descending (newest first), so the first date
  // strictly less than `targetIsoDate` is the closest earlier broadcast day.
  for (const isoDate of index.uniqueDates) {
    if (isoDate < targetIsoDate) {
      return index.byDate.get(isoDate)?.[0] ?? null;
    }
  }

  const earliest = index.earliestDate;
  return earliest ? (index.byDate.get(earliest)?.[0] ?? null) : null;
}

/**
 * Returns a bounded window of `uniqueDates` centered on `activeDate` so the
 * horizontal pill strip stays responsive even for 3,400+ historical dates.
 */
export function getVisibleDateWindow(
  index: BroadcastDateIndex,
  activeDate: string | null,
  maxItems: number,
): readonly string[] {
  const { uniqueDates } = index;

  if (maxItems <= 0 || uniqueDates.length <= maxItems) {
    return uniqueDates;
  }

  const activePos = activeDate
    ? (index.uniqueDatePosition.get(activeDate) ?? 0)
    : 0;
  const halfWindow = Math.floor(maxItems / 2);

  let start = Math.max(0, activePos - halfWindow);
  const end = Math.min(uniqueDates.length, start + maxItems);

  // Pull start backward when anchored near the oldest end so the strip stays full.
  if (end - start < maxItems) {
    start = Math.max(0, end - maxItems);
  }

  return uniqueDates.slice(start, end);
}
