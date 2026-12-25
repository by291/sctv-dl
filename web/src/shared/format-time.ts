export type PublishTimeFormat = 'full' | 'short' | 'time';

const FULL_DATETIME_RE = /^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}:\d{2})/;
const CLOCK_TIME_RE = /(\d{2}:\d{2})/;

/**
 * Formats an upstream `pubTime` string (`YYYY-MM-DD HH:MM:SS`) into a display
 * preset:
 * - `'full'`: trimmed raw timestamp
 * - `'short'`: compact `MM-DD HH:MM`
 * - `'time'`: compact `HH:MM`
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

  if (format === 'time') {
    const timeMatch = CLOCK_TIME_RE.exec(trimmed);
    return timeMatch?.[1] ?? trimmed;
  }

  const fullMatch = FULL_DATETIME_RE.exec(trimmed);
  if (fullMatch) {
    return `${fullMatch[2]}-${fullMatch[3]} ${fullMatch[4]}`;
  }

  return trimmed;
}
