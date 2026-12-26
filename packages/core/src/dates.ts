import type { BroadcastDate } from './models.js';

/**
 * Canonical `YYYY-MM-DD` calendar date pattern shared across upstream parsing,
 * server date projection, and client historical archive indexing.
 */
export const ISO_DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;

/**
 * Returns `true` when `value` strictly matches the `YYYY-MM-DD` format.
 */
export function isIsoDateString(value: string): boolean {
  return ISO_DATE_PATTERN.test(value);
}

/**
 * Finds the most recent broadcast edition in a single zero-allocation O(N) pass.
 *
 * Validates `YYYY-MM-DD` format before comparing so malformed dates never
 * outrank valid ISO strings, preserves the first upstream edition when multiple
 * editions share the newest date, and falls back to the first entry with an `id`
 * if no entry carries a valid calendar date.
 */
export function findLatestBroadcastDate(dates: readonly BroadcastDate[]): BroadcastDate | null {
  let bestValid: BroadcastDate | null = null;
  let firstFallback: BroadcastDate | null = null;

  for (const entry of dates) {
    if (!entry.id) {
      continue;
    }

    if (firstFallback === null) {
      firstFallback = entry;
    }

    if (isIsoDateString(entry.date) && (bestValid === null || entry.date > bestValid.date)) {
      bestValid = entry;
    }
  }

  return bestValid ?? firstFallback;
}

/**
 * Projects the newest `limit` broadcast dates from a full archive list without
 * mutating the input array.
 *
 * Uses a zero-allocation O(N) pass for the common `limit === 1` case and falls
 * back to a stable descending ISO-date sort for larger limits.
 */
export function selectLatestBroadcastDates(
  dates: readonly BroadcastDate[],
  limit: number,
): BroadcastDate[] {
  if (dates.length === 0 || limit <= 0) {
    return [];
  }

  if (limit === 1) {
    const latest = findLatestBroadcastDate(dates);
    return latest ? [latest] : [];
  }

  // Sort valid ISO dates descending using direct ASCII code-unit comparison
  // (which matches chronological order identically for fixed-width YYYY-MM-DD),
  // pushing malformed dates to the tail while keeping upstream order on ties.
  const sorted = dates.toSorted((a, b) => {
    const aValid = isIsoDateString(a.date);
    const bValid = isIsoDateString(b.date);

    if (aValid && bValid) {
      return b.date < a.date ? -1 : b.date > a.date ? 1 : 0;
    }

    if (aValid !== bValid) {
      return aValid ? -1 : 1;
    }

    return 0;
  });

  return sorted.slice(0, limit);
}
