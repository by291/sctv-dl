/**
 * Canonical client route patterns and query-parameter helpers used with
 * `react-router`.
 *
 * Route structure:
 * - `/` — Home programme gallery (`HomeView`)
 * - `/programmes/:programmeId` — Watch page (`WatchView`), carrying optional
 *   `?dateId=<id>` (or legacy `?date=YYYY-MM-DD`) and `?video=<contentId>`
 *   query parameters so shared links and reloads preserve the exact clip.
 */

export const HOME_PATH = '/';
export const WATCH_ROUTE_PATTERN = '/programmes/:programmeId';

/**
 * Parsed query-parameter state for the `/programmes/:programmeId` watch route.
 */
export interface WatchSearchState {
  /** Exact broadcast edition Snowflake ID (`?dateId=`). Takes precedence over `dateFallback`. */
  dateId: string | null;
  /** Legacy calendar-date query fallback (`?date=YYYY-MM-DD`) when `dateId` is omitted. */
  dateFallback: string | null;
  /** Selected clip or full-episode content ID (`?video=`). */
  videoId: string | null;
}

/**
 * Parameters accepted when navigating to a programme watch route.
 */
export interface WatchRouteInput {
  programmeId: string;
  dateId?: string | null | undefined;
  dateFallback?: string | null | undefined;
  videoId?: string | null | undefined;
  refresh?: boolean | undefined;
}

/**
 * Partial watch route update used when auto-resolving dates or switching clips.
 */
export interface WatchRoutePatch {
  programmeId?: string | null | undefined;
  dateId?: string | null | undefined;
  dateFallback?: string | null | undefined;
  videoId?: string | null | undefined;
}

/**
 * History mutation behavior forwarded to `react-router`'s `navigate()`.
 */
export interface RouteTransitionOptions {
  /** When true, replaces the current history entry instead of pushing a new one. */
  replace?: boolean | undefined;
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
 * `URLSearchParams` instance.
 *
 * When `dateId` is present it takes strict precedence over the legacy `date`
 * parameter so duplicate broadcast editions sharing the same calendar day
 * remain uniquely addressable.
 */
export function parseWatchSearchParams(
  search: string | URLSearchParams,
): WatchSearchState {
  const params =
    typeof search === 'string' ? new URLSearchParams(search) : search;

  const dateId = normalizeParam(params.get('dateId'));
  const dateFallback =
    dateId === null ? normalizeParam(params.get('date')) : null;
  const videoId = normalizeParam(params.get('video'));

  return {
    dateId,
    dateFallback,
    videoId,
  };
}

/**
 * Serializes normalized watch query parameters into a `?…` search string
 * (or `''` when no parameters are active).
 */
export function buildWatchSearchString(params: {
  dateId?: string | null | undefined;
  dateFallback?: string | null | undefined;
  videoId?: string | null | undefined;
  refresh?: boolean | undefined;
}): string {
  const search = new URLSearchParams();

  const dateId = normalizeParam(params.dateId);
  const dateFallback = normalizeParam(params.dateFallback);
  const videoId = normalizeParam(params.videoId);

  if (dateId !== null) {
    search.set('dateId', dateId);
  } else if (dateFallback !== null) {
    search.set('date', dateFallback);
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
    dateFallback: input.dateFallback,
    videoId: input.videoId,
    refresh: input.refresh,
  });

  return `/programmes/${encodeURIComponent(programmeId)}${search}`;
}

/**
 * Translates legacy root query-string links (`/?programme=1&dateId=...`) into
 * the canonical `/programmes/:programmeId?...` path so old bookmarks continue
 * working seamlessly after migrating to `react-router`.
 */
export function parseLegacyRootWatchRedirect(
  search: string | URLSearchParams,
): string | null {
  const params =
    typeof search === 'string' ? new URLSearchParams(search) : search;

  const programmeId = normalizeParam(params.get('programme'));

  if (programmeId === null) {
    return null;
  }

  const watchSearch = parseWatchSearchParams(params);
  const refresh = params.get('refresh') === '1';

  return buildWatchPath({
    programmeId,
    dateId: watchSearch.dateId,
    dateFallback: watchSearch.dateFallback,
    videoId: watchSearch.videoId,
    refresh,
  });
}
