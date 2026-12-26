import type { BroadcastDate } from '@sctv/core';

/**
 * Precomputed O(1) lookup structure for a programme's full broadcast archive.
 *
 * Programmes such as `四川新闻联播` span 10+ years (3,400+ rows) and may contain
 * multiple distinct `dateId` editions on the same calendar date. Indexing once
 * keeps day-stepping, edition switching, and Ark UI calendar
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

const ISO_DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;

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

  // Sort descending using direct ASCII code-unit comparisons rather than
  // `localeCompare`, which invokes ICU collation per comparison even though
  // dates are fixed-width `YYYY-MM-DD` strings where lexicographical order
  // matches chronological order identically.
  const uniqueDates = Array.from(availableDateSet).sort((a, b) =>
    b < a ? -1 : b > a ? 1 : 0,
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
 * Finds the most recent broadcast edition in a single zero-allocation O(N)
 * pass without constructing a full {@link BroadcastDateIndex}.
 *
 * Validates `YYYY-MM-DD` format before comparing so malformed dates never
 * outrank valid ISO strings, preserves the first upstream edition on tied
 * newest dates, and falls back to the first entry with an `id` when no entries
 * carry a valid calendar date.
 */
export function findLatestBroadcastDate(
  dates: readonly BroadcastDate[],
): BroadcastDate | null {
  let bestValid: BroadcastDate | null = null;
  let firstFallback: BroadcastDate | null = null;

  for (const entry of dates) {
    if (!entry.id) {
      continue;
    }

    if (firstFallback === null) {
      firstFallback = entry;
    }

    if (
      isIsoDateString(entry.date) &&
      (bestValid === null || entry.date > bestValid.date)
    ) {
      bestValid = entry;
    }
  }

  return bestValid ?? firstFallback;
}

/**
 * Returns the latest broadcast edition from an archive index (falling back to
 * the first entry when upstream records omit calendar dates).
 */
export function getLatestBroadcastDate(
  index: BroadcastDateIndex,
): BroadcastDate | null {
  if (index.latestDate) {
    const latestEdition = index.byDate.get(index.latestDate)?.[0];
    if (latestEdition) {
      return latestEdition;
    }
  }

  return index.entries[0] ?? null;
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
