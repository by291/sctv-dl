/**
 * Canonical client route patterns and query-parameter helpers for `react-router`.
 *
 * Route structure:
 * - `/` — Home discovery page (`HomePage`)
 * - `/programmes/:programmeId` — Watch page (`WatchPage`), carrying optional:
 *   - `?dateId=<id>` for an exact broadcast edition Snowflake ID
 *   - `?date=YYYY-MM-DD` for explicit calendar-date jumps (e.g. Quick Jump)
 *   - `?video=<contentId>` for a selected clip or full episode
 *   - `?refresh=1` for a one-shot server cache bypass on initial load
 */

export const HOME_PATH = '/';
export const WATCH_ROUTE_PATTERN = '/programmes/:programmeId';

/**
 * Parsed query-parameter state for `/programmes/:programmeId`.
 */
export interface WatchSearchState {
  /** Exact broadcast edition Snowflake ID (`?dateId=`). Takes precedence over `date`. */
  dateId: string | null;
  /** Explicit calendar-date jump target (`?date=YYYY-MM-DD`) when `dateId` is omitted. */
  date: string | null;
  /** Selected clip or full-episode content ID (`?video=`). */
  videoId: string | null;
}

/**
 * Parameters accepted when constructing a programme watch route.
 */
export interface WatchRouteInput {
  programmeId: string;
  dateId?: string | null | undefined;
  date?: string | null | undefined;
  videoId?: string | null | undefined;
  refresh?: boolean | undefined;
}

function normalizeParam(raw: string | null | undefined): string | null {
  if (typeof raw !== 'string') {
    return null;
  }

  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Extracts normalized watch-route query parameters from a search string or
 * `URLSearchParams` instance. When `dateId` is present it takes strict
 * precedence over `date` so multi-edition calendar days remain uniquely addressable.
 */
export function parseWatchSearchParams(search: string | URLSearchParams): WatchSearchState {
  const params = typeof search === 'string' ? new URLSearchParams(search) : search;

  const dateId = normalizeParam(params.get('dateId'));
  const date = dateId === null ? normalizeParam(params.get('date')) : null;
  const videoId = normalizeParam(params.get('video'));

  return {
    dateId,
    date,
    videoId,
  };
}

/**
 * Serializes normalized watch query parameters into a `?…` search string
 * (or `''` when no parameters are active).
 */
export function buildWatchSearchString(params: {
  dateId?: string | null | undefined;
  date?: string | null | undefined;
  videoId?: string | null | undefined;
  refresh?: boolean | undefined;
}): string {
  const search = new URLSearchParams();

  const dateId = normalizeParam(params.dateId);
  const date = normalizeParam(params.date);
  const videoId = normalizeParam(params.videoId);

  if (dateId !== null) {
    search.set('dateId', dateId);
  } else if (date !== null) {
    search.set('date', date);
  }

  if (videoId !== null) {
    search.set('video', videoId);
  }

  if (params.refresh) {
    search.set('refresh', '1');
  }

  const encoded = search.toString();
  return encoded.length > 0 ? `?${encoded}` : '';
}

/**
 * Builds the canonical `/programmes/:programmeId?...` route target for
 * `react-router` navigation, falling back to `/` if `programmeId` is blank.
 */
export function buildWatchPath(input: WatchRouteInput): string {
  const programmeId = normalizeParam(input.programmeId);

  if (programmeId === null) {
    return HOME_PATH;
  }

  const search = buildWatchSearchString({
    dateId: input.dateId,
    date: input.date,
    videoId: input.videoId,
    refresh: input.refresh,
  });

  return `/programmes/${encodeURIComponent(programmeId)}${search}`;
}
