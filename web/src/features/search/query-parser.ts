import { formatIsoDateParts } from '../dates/date-index.js';

const MIN_ARCHIVE_YEAR = 2000;
const MAX_ARCHIVE_YEAR = 2099;

/**
 * Normalized calendar date extracted from a Quick Jump search query.
 */
export interface ParsedDateIntent {
  /** Normalized `YYYY-MM-DD` calendar date string. */
  isoDate: string;
  /** Concise label shown in UI badges (e.g. `'昨天'` or `'2025-10-01'`). */
  label: string;
}

/**
 * Structured representation of a user's Quick Jump search input.
 */
export interface ParsedSearchQuery {
  /** Trimmed raw query string. */
  raw: string;
  /** Remaining non-date keyword tokens collapsed to single spaces. */
  keyword: string;
  /** Valid calendar date intent extracted from the query, if any. */
  dateIntent: ParsedDateIntent | null;
}

interface MatchedDateSpan {
  start: number;
  end: number;
  intent: ParsedDateIntent;
}

const RELATIVE_OFFSETS: ReadonlyArray<{ token: string; offsetDays: number }> = [
  { token: '今天', offsetDays: 0 },
  { token: '昨天', offsetDays: -1 },
  { token: '前天', offsetDays: -2 },
];

// Full 4-digit year with `-`, `/`, `.`, or Chinese `年月日` delimiters.
const FULL_DELIMITED_DATE_RE =
  /(?:^|(?<=[^\d]))(\d{4})(?:([-/.])(\d{1,2})\2(\d{1,2})|年(\d{1,2})月(\d{1,2})[日号]?)(?=$|[^\d])/;

// Compact 8-digit `YYYYMMDD` bounded away from longer numeric IDs.
const COMPACT_DATE_RE = /(?:^|(?<=[^\d]))(\d{4})(\d{2})(\d{2})(?=$|[^\d])/;

// Month-day with `-`, `/`, `.`, or `M月D日` delimiters.
const MONTH_DAY_DATE_RE =
  /(?:^|(?<=[^\d]))(\d{1,2})(?:([-/.])(\d{1,2})|月(\d{1,2})[日号]?)(?=$|[^\d])/;

/**
 * Validates a real Gregorian calendar triple within the supported archive year range.
 */
function isValidCalendarDate(year: number, month: number, day: number): boolean {
  if (
    year < MIN_ARCHIVE_YEAR ||
    year > MAX_ARCHIVE_YEAR ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > 31
  ) {
    return false;
  }

  const probe = new Date(year, month - 1, day);
  return (
    probe.getFullYear() === year &&
    probe.getMonth() === month - 1 &&
    probe.getDate() === day
  );
}

/**
 * Builds a normalized `YYYY-MM-DD` string shifted by `offsetDays` from `referenceDate`.
 */
function formatOffsetDate(referenceDate: Date, offsetDays: number): string {
  const shifted = new Date(
    referenceDate.getFullYear(),
    referenceDate.getMonth(),
    referenceDate.getDate() + offsetDays,
  );

  return formatIsoDateParts(
    shifted.getFullYear(),
    shifted.getMonth() + 1,
    shifted.getDate(),
  );
}

/**
 * Attempts to locate the most specific valid calendar date token inside `raw`.
 */
function extractDateSpan(
  raw: string,
  referenceDate: Date,
): MatchedDateSpan | null {
  const fullMatch = FULL_DELIMITED_DATE_RE.exec(raw);
  if (fullMatch && fullMatch.index !== undefined) {
    const year = Number(fullMatch[1]);
    const month = Number(fullMatch[3] ?? fullMatch[5]);
    const day = Number(fullMatch[4] ?? fullMatch[6]);

    if (isValidCalendarDate(year, month, day)) {
      const isoDate = formatIsoDateParts(year, month, day);
      return {
        start: fullMatch.index,
        end: fullMatch.index + fullMatch[0].length,
        intent: { isoDate, label: isoDate },
      };
    }

    // Reject impossible full dates like `2025-02-30` rather than partially
    // matching `02-30` in the fallback month-day regex below.
    return null;
  }

  const compactMatch = COMPACT_DATE_RE.exec(raw);
  if (compactMatch && compactMatch.index !== undefined) {
    const year = Number(compactMatch[1]);
    const month = Number(compactMatch[2]);
    const day = Number(compactMatch[3]);

    if (isValidCalendarDate(year, month, day)) {
      const isoDate = formatIsoDateParts(year, month, day);
      return {
        start: compactMatch.index,
        end: compactMatch.index + compactMatch[0].length,
        intent: { isoDate, label: isoDate },
      };
    }

    return null;
  }

  const monthDayMatch = MONTH_DAY_DATE_RE.exec(raw);
  if (monthDayMatch && monthDayMatch.index !== undefined) {
    const month = Number(monthDayMatch[1]);
    const day = Number(monthDayMatch[3] ?? monthDayMatch[4]);
    const refYear = referenceDate.getFullYear();

    // Roll back one year when a month-day token would otherwise point into the
    // future relative to `referenceDate` (e.g. searching `12.28` in January).
    const todayMidnight = new Date(
      refYear,
      referenceDate.getMonth(),
      referenceDate.getDate(),
    ).getTime();

    let resolvedYear = refYear;
    if (isValidCalendarDate(refYear, month, day)) {
      const candidateTime = new Date(refYear, month - 1, day).getTime();
      if (candidateTime > todayMidnight) {
        resolvedYear = refYear - 1;
      }
    } else if (month === 2 && day === 29) {
      // Allow searching Feb 29 in non-leap years by rolling to the previous leap year.
      let probeYear = refYear - 1;
      while (probeYear >= MIN_ARCHIVE_YEAR && !isValidCalendarDate(probeYear, 2, 29)) {
        probeYear -= 1;
      }
      resolvedYear = probeYear;
    }

    if (isValidCalendarDate(resolvedYear, month, day)) {
      const isoDate = formatIsoDateParts(resolvedYear, month, day);
      return {
        start: monthDayMatch.index,
        end: monthDayMatch.index + monthDayMatch[0].length,
        intent: { isoDate, label: isoDate },
      };
    }

    return null;
  }

  for (const relative of RELATIVE_OFFSETS) {
    const index = raw.indexOf(relative.token);
    if (index !== -1) {
      return {
        start: index,
        end: index + relative.token.length,
        intent: {
          isoDate: formatOffsetDate(referenceDate, relative.offsetDays),
          label: relative.token,
        },
      };
    }
  }

  return null;
}

/**
 * Parses a Quick Jump input string into an optional calendar {@link ParsedDateIntent}
 * and the remaining normalized keyword string.
 */
export function parseSearchQuery(
  rawQuery: string,
  referenceDate: Date = new Date(),
): ParsedSearchQuery {
  const raw = rawQuery.trim();
  if (raw.length === 0) {
    return { raw: '', keyword: '', dateIntent: null };
  }

  const span = extractDateSpan(raw, referenceDate);
  if (!span) {
    return {
      raw,
      keyword: raw.replace(/\s+/g, ' '),
      dateIntent: null,
    };
  }

  const remaining = `${raw.slice(0, span.start)} ${raw.slice(span.end)}`
    .replace(/\s+/g, ' ')
    .trim();

  return {
    raw,
    keyword: remaining,
    dateIntent: span.intent,
  };
}
