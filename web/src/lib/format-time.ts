import dayjs from 'dayjs';
import customParseFormat from 'dayjs/plugin/customParseFormat';

dayjs.extend(customParseFormat);

export type PublishTimeFormat = 'full' | 'short' | 'time';

const CLOCK_TIME_RE = /(\d{2}:\d{2})/;

/**
 * Formats an upstream `pubTime` string (`YYYY-MM-DD HH:mm:ss`) into a display
 * preset using `dayjs`:
 * - `'full'`: trimmed raw timestamp
 * - `'short'`: compact `MM-DD HH:mm`
 * - `'time'`: compact `HH:mm`
 */
export function formatPublishTime(
  pubTime: string | null | undefined,
  format: PublishTimeFormat = 'short',
): string | null {
  if (!pubTime) {
    return null;
  }

  const trimmed = pubTime.trim();

  if (trimmed.length === 0) {
    return null;
  }

  if (format === 'full') {
    return trimmed;
  }

  const parsed = dayjs(trimmed, ['YYYY-MM-DD HH:mm:ss', 'YYYY-MM-DD HH:mm'], true);

  if (parsed.isValid()) {
    return format === 'time' ? parsed.format('HH:mm') : parsed.format('MM-DD HH:mm');
  }

  if (format === 'time') {
    const match = CLOCK_TIME_RE.exec(trimmed);
    return match?.[1] ?? trimmed;
  }

  return trimmed;
}

/**
 * Formats a non-negative duration in seconds as `MM:SS` or `H:MM:SS`.
 */
export function formatPlaybackTime(seconds: number): string {
  const safeSeconds = Number.isFinite(seconds) && seconds > 0 ? Math.floor(seconds) : 0;

  const hours = Math.floor(safeSeconds / 3600);
  const minutes = Math.floor((safeSeconds % 3600) / 60);
  const remainderSeconds = safeSeconds % 60;

  const paddedSeconds = String(remainderSeconds).padStart(2, '0');

  if (hours > 0) {
    return `${hours}:${String(minutes).padStart(2, '0')}:${paddedSeconds}`;
  }

  return `${String(minutes).padStart(2, '0')}:${paddedSeconds}`;
}

/**
 * Formats an integer `(year, month, day)` triple into a strict `YYYY-MM-DD` string.
 */
export function formatIsoDateParts(year: number, month: number, day: number): string {
  return (
    `${String(year).padStart(4, '0')}-` +
    `${String(month).padStart(2, '0')}-` +
    `${String(day).padStart(2, '0')}`
  );
}

/**
 * Shifts `referenceDate` by `offsetDays` and formats it as `YYYY-MM-DD`.
 */
export function formatOffsetIsoDate(referenceDate: Date, offsetDays: number): string {
  return dayjs(referenceDate).add(offsetDays, 'day').format('YYYY-MM-DD');
}
