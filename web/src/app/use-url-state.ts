import { useCallback, useEffect, useRef, useState } from 'react';

/**
 * Canonical client route state encoded in the browser query string so reloads,
 * shared links, and browser Back/Forward navigation preserve the active view.
 */
export interface RouteState {
  /** Active top-level surface: catalogue gallery (`'home'`) or player (`'watch'`). */
  view: 'home' | 'watch';
  /** Selected programme Snowflake ID when viewing the watch screen. */
  programmeId: string | null;
  /** Exact broadcast edition Snowflake ID (`?dateId=`). Takes precedence over `dateFallback`. */
  dateId: string | null;
  /** Legacy calendar-date query fallback (`?date=YYYY-MM-DD`) when `dateId` is omitted. */
  dateFallback: string | null;
  /** Selected clip or full-episode content ID (`?video=`). */
  videoId: string | null;
}

/**
 * Parameters accepted when navigating into the watch view.
 */
export interface WatchRouteInput {
  programmeId: string;
  dateId?: string | null | undefined;
  dateFallback?: string | null | undefined;
  videoId?: string | null | undefined;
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
 * History mutation behavior for URL state transitions.
 */
export interface RouteTransitionOptions {
  /** When true, uses `history.replaceState` instead of pushing a new history entry. */
  replace?: boolean | undefined;
}

/**
 * Public API returned by {@link useUrlState}.
 */
export interface UrlStateController {
  route: RouteState;
  goHome: (options?: RouteTransitionOptions) => void;
  openWatch: (input: WatchRouteInput, options?: RouteTransitionOptions) => void;
  updateWatch: (patch: WatchRoutePatch, options?: RouteTransitionOptions) => void;
}

const HOME_ROUTE: Readonly<RouteState> = {
  view: 'home',
  programmeId: null,
  dateId: null,
  dateFallback: null,
  videoId: null,
};

function normalizeQueryParam(raw: string | null | undefined): string | null {
  if (typeof raw !== 'string') {
    return null;
  }

  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Parses a URL query string into a normalized {@link RouteState}.
 *
 * When `dateId` is present it takes strict precedence over the legacy `date`
 * fallback parameter so duplicate broadcast editions sharing the same calendar
 * date remain uniquely addressable.
 */
export function parseRouteState(search: string): RouteState {
  const params = new URLSearchParams(search);
  const programmeId = normalizeQueryParam(params.get('programme'));

  if (programmeId === null) {
    return { ...HOME_ROUTE };
  }

  const dateId = normalizeQueryParam(params.get('dateId'));
  const dateFallback =
    dateId === null ? normalizeQueryParam(params.get('date')) : null;
  const videoId = normalizeQueryParam(params.get('video'));

  return {
    view: 'watch',
    programmeId,
    dateId,
    dateFallback,
    videoId,
  };
}

/**
 * Serializes a {@link RouteState} back to a canonical query string.
 * Returns `''` for the home view and `'?programme=...'` for watch views.
 */
export function serializeRouteState(state: RouteState): string {
  const programmeId = normalizeQueryParam(state.programmeId);

  if (state.view === 'home' || programmeId === null) {
    return '';
  }

  const params = new URLSearchParams();
  params.set('programme', programmeId);

  const dateId = normalizeQueryParam(state.dateId);
  const dateFallback = normalizeQueryParam(state.dateFallback);
  const videoId = normalizeQueryParam(state.videoId);

  if (dateId !== null) {
    params.set('dateId', dateId);
  } else if (dateFallback !== null) {
    params.set('date', dateFallback);
  }

  if (videoId !== null) {
    params.set('video', videoId);
  }

  const encoded = params.toString();
  return encoded.length > 0 ? `?${encoded}` : '';
}

function readCurrentRouteFromWindow(): RouteState {
  if (typeof window === 'undefined') {
    return { ...HOME_ROUTE };
  }

  return parseRouteState(window.location.search);
}

/**
 * React hook keeping SPA view state synchronized with `window.location.search`
 * via `history.pushState`, `history.replaceState`, and `popstate`.
 */
export function useUrlState(): UrlStateController {
  const [route, setRoute] = useState<RouteState>(readCurrentRouteFromWindow);
  // Track the latest committed route outside React state updaters so history
  // mutations never double-fire under React StrictMode and chained synchronous
  // updates merge cleanly.
  const routeRef = useRef<RouteState>(route);

  useEffect(() => {
    routeRef.current = route;
  }, [route]);

  useEffect(() => {
    const handlePopState = () => {
      const next = readCurrentRouteFromWindow();
      routeRef.current = next;
      setRoute(next);
    };

    window.addEventListener('popstate', handlePopState);
    return () => {
      window.removeEventListener('popstate', handlePopState);
    };
  }, []);

  const commitRoute = useCallback((next: RouteState, replace: boolean) => {
    routeRef.current = next;
    setRoute(next);

    if (typeof window === 'undefined') {
      return;
    }

    const nextSearch = serializeRouteState(next);

    // Avoid pushing redundant history entries when URL parameters are unchanged.
    if (!replace && window.location.search === nextSearch) {
      return;
    }

    const targetUrl = `${window.location.pathname}${nextSearch}${window.location.hash}`;

    if (replace) {
      window.history.replaceState(null, '', targetUrl);
    } else {
      window.history.pushState(null, '', targetUrl);
    }
  }, []);

  const goHome = useCallback(
    (options?: RouteTransitionOptions) => {
      commitRoute({ ...HOME_ROUTE }, options?.replace ?? false);
    },
    [commitRoute],
  );

  const openWatch = useCallback(
    (input: WatchRouteInput, options?: RouteTransitionOptions) => {
      const programmeId = normalizeQueryParam(input.programmeId);

      if (programmeId === null) {
        commitRoute({ ...HOME_ROUTE }, options?.replace ?? false);
        return;
      }

      const dateId = normalizeQueryParam(input.dateId);
      const dateFallback =
        dateId === null ? normalizeQueryParam(input.dateFallback) : null;
      const videoId = normalizeQueryParam(input.videoId);

      commitRoute(
        {
          view: 'watch',
          programmeId,
          dateId,
          dateFallback,
          videoId,
        },
        options?.replace ?? false,
      );
    },
    [commitRoute],
  );

  const updateWatch = useCallback(
    (patch: WatchRoutePatch, options?: RouteTransitionOptions) => {
      const current = routeRef.current;
      const nextProgrammeId =
        patch.programmeId !== undefined
          ? normalizeQueryParam(patch.programmeId)
          : current.programmeId;

      if (nextProgrammeId === null) {
        commitRoute({ ...HOME_ROUTE }, options?.replace ?? true);
        return;
      }

      const nextDateId =
        patch.dateId !== undefined
          ? normalizeQueryParam(patch.dateId)
          : current.dateId;

      // Clear any stale legacy calendar date once an exact edition `dateId` is known.
      let nextDateFallback: string | null;
      if (nextDateId !== null) {
        nextDateFallback = null;
      } else if (patch.dateFallback !== undefined) {
        nextDateFallback = normalizeQueryParam(patch.dateFallback);
      } else {
        nextDateFallback = current.dateFallback;
      }

      const nextVideoId =
        patch.videoId !== undefined
          ? normalizeQueryParam(patch.videoId)
          : current.videoId;

      commitRoute(
        {
          view: 'watch',
          programmeId: nextProgrammeId,
          dateId: nextDateId,
          dateFallback: nextDateFallback,
          videoId: nextVideoId,
        },
        // Default to replaceState so automatic date/clip resolution does not
        // trap users inside Back-button redirect loops.
        options?.replace ?? true,
      );
    },
    [commitRoute],
  );

  return { route, goHome, openWatch, updateWatch };
}
