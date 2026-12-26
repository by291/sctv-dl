import dayjs from 'dayjs';
import customParseFormat from 'dayjs/plugin/customParseFormat';

import { formatIsoDateParts, formatOffsetIsoDate } from '@/lib/format-time';

dayjs.extend(customParseFormat);

const MIN_ARCHIVE_YEAR = 2000;
const MAX_ARCHIVE_YEAR = 2099;

/**
 * Normalized calendar date extracted from a Quick Jump search query.
 */
export interface ParsedDateIntent {
  /** Normalized `YYYY-MM-DD` calendar date string. */
  isoDate: string;
  /** Concise label shown in UI subtitles (e.g. `'昨天'` or `'2025-10-01'`). */
  label: string;
}

/**
 * Structured representation of a user's Quick Jump search input.
 */
export interface ParsedSearchQuery {
  raw: string;
  keyword: string;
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

const FULL_DELIMITED_DATE_RE =
  /(?:^|(?<=[^\d]))(\d{4})(?:([-/.])(\d{1,2})\2(\d{1,2})|年(\d{1,2})月(\d{1,2})[日号]?)(?=$|[^\d])/;

const COMPACT_DATE_RE = /(?:^|(?<=[^\d]))(\d{4})(\d{2})(\d{2})(?=$|[^\d])/;

const MONTH_DAY_DATE_RE =
  /(?:^|(?<=[^\d]))(\d{1,2})(?:([-/.])(\d{1,2})|月(\d{1,2})[日号]?)(?=$|[^\d])/;

function isValidArchiveDate(year: number, month: number, day: number): boolean {
  if (year < MIN_ARCHIVE_YEAR || year > MAX_ARCHIVE_YEAR) {
    return false;
  }

  return dayjs(formatIsoDateParts(year, month, day), 'YYYY-MM-DD', true).isValid();
}

function extractDateSpan(raw: string, referenceDate: Date): MatchedDateSpan | null {
  const fullMatch = FULL_DELIMITED_DATE_RE.exec(raw);

  if (fullMatch && fullMatch.index !== undefined) {
    const year = Number(fullMatch[1]);
    const month = Number(fullMatch[3] ?? fullMatch[5]);
    const day = Number(fullMatch[4] ?? fullMatch[6]);

    if (isValidArchiveDate(year, month, day)) {
      const isoDate = formatIsoDateParts(year, month, day);
      return {
        start: fullMatch.index,
        end: fullMatch.index + fullMatch[0].length,
        intent: { isoDate, label: isoDate },
      };
    }

    return null;
  }

  const compactMatch = COMPACT_DATE_RE.exec(raw);

  if (compactMatch && compactMatch.index !== undefined) {
    const year = Number(compactMatch[1]);
    const month = Number(compactMatch[2]);
    const day = Number(compactMatch[3]);

    if (isValidArchiveDate(year, month, day)) {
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
    const refDay = dayjs(referenceDate).startOf('day');
    let resolvedYear = refDay.year();

    if (isValidArchiveDate(resolvedYear, month, day)) {
      const candidate = dayjs(formatIsoDateParts(resolvedYear, month, day), 'YYYY-MM-DD', true);
      if (candidate.isAfter(refDay)) {
        resolvedYear -= 1;
      }
    } else if (month === 2 && day === 29) {
      let probeYear = resolvedYear - 1;
      while (probeYear >= MIN_ARCHIVE_YEAR && !isValidArchiveDate(probeYear, 2, 29)) {
        probeYear -= 1;
      }
      resolvedYear = probeYear;
    }

    if (isValidArchiveDate(resolvedYear, month, day)) {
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
          isoDate: formatOffsetIsoDate(referenceDate, relative.offsetDays),
          label: relative.token,
        },
      };
    }
  }

  return null;
}

/**
 * Parses a Quick Jump input string into an optional calendar
 * {@link ParsedDateIntent} and the remaining normalized keyword string.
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
