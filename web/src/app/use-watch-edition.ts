import { useQuery } from '@tanstack/react-query';
import type { BroadcastDate, ProgrammeContent } from '@sctv/core';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';

import {
  buildDateIndex,
  findClosestBroadcastDate,
  getLatestBroadcastDate,
} from '../features/dates/date-index.js';
import type { BroadcastDateIndex } from '../features/dates/date-index.js';
import type { ActiveWatchContext } from '../features/search/quick-jump-engine.js';
import { programmeApi } from '../services/api/programme-api.js';
import { programmeKeys } from '../services/api/programme-queries.js';
import { appToaster } from '../ui/Toaster.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './routes.js';

export interface UseWatchEditionParams {
  programmeId: string;
  programmeName: string;
  dateId: string | null;
  dateFallback: string | null;
  videoId: string | null;
  initialRefresh: boolean;
  onInitialRefreshConsumed?: (() => void) | undefined;
  onUpdateWatch: (
    patch: WatchRoutePatch,
    options?: RouteTransitionOptions,
  ) => void;
  onEditionChange: () => void;
  onActiveWatchContextChange?:
    | ((context: ActiveWatchContext | null) => void)
    | undefined;
}

export interface UseWatchEditionResult {
  dates: readonly BroadcastDate[];
  dateIndex: BroadcastDateIndex;
  resolvedDateId: string | null;
  activeDate: string | null;
  contents: readonly ProgrammeContent[];
  activeContent: ProgrammeContent | null;
  nextPlayableContent: ProgrammeContent | null;
  datesPending: boolean;
  datesError: unknown;
  contentsPending: boolean;
  contentsError: unknown;
  isRefreshing: boolean;
  refetchDates: () => void;
  refetchContents: () => void;
  refreshAll: () => void;
}

/**
 * Manages WatchView's data fetching, edition/video URL resolution, missing-date
 * fallback notices, one-shot refresh bypassing, and live Quick Jump context sync.
 */
export function useWatchEdition({
  programmeId,
  programmeName,
  dateId,
  dateFallback,
  videoId,
  initialRefresh,
  onInitialRefreshConsumed,
  onUpdateWatch,
  onEditionChange,
  onActiveWatchContextChange,
}: UseWatchEditionParams): UseWatchEditionResult {
  // One-shot cache-bypass flags consumed by their respective queries so manual
  // refresh or `?refresh=1` never stays sticky on subsequent navigations.
  const [refreshNonce, setRefreshNonce] = useState<number>(
    initialRefresh ? 1 : 0,
  );
  const datesBypassRef = useRef<boolean>(initialRefresh);
  const contentsBypassRef = useRef<boolean>(initialRefresh);
  const lastProgrammeIdRef = useRef<string>(programmeId);
  const notifiedFallbackKeyRef = useRef<string | null>(null);

  if (lastProgrammeIdRef.current !== programmeId) {
    lastProgrammeIdRef.current = programmeId;
    datesBypassRef.current = false;
    contentsBypassRef.current = false;
  }

  useEffect(() => {
    if (initialRefresh) {
      onInitialRefreshConsumed?.();
    }
  }, [initialRefresh, onInitialRefreshConsumed]);

  const datesQuery = useQuery({
    queryKey: programmeKeys.dates(programmeId, refreshNonce),
    queryFn: ({ signal }) => {
      const refresh = datesBypassRef.current;
      datesBypassRef.current = false;
      return programmeApi.getDates(programmeId, { signal, refresh });
    },
  });

  const dates = useMemo(() => datesQuery.data ?? [], [datesQuery.data]);
  const dateIndex = useMemo(() => buildDateIndex(dates), [dates]);

  // Resolve the active broadcast `dateId`:
  // 1. Exact `?dateId=` match in `dateIndex.byId`
  // 2. `?date=YYYY-MM-DD` query -> exact day or closest earlier broadcast edition
  // 3. Latest available broadcast edition for the programme
  const resolvedDateId = useMemo<string | null>(() => {
    if (dates.length === 0) {
      return null;
    }

    if (dateId && dateIndex.byId.has(dateId)) {
      return dateId;
    }

    if (dateFallback) {
      const closestEdition = findClosestBroadcastDate(dateIndex, dateFallback);
      if (closestEdition) {
        return closestEdition.id;
      }
    }

    return getLatestBroadcastDate(dateIndex)?.id ?? null;
  }, [dates, dateIndex, dateId, dateFallback]);

  const activeDate = resolvedDateId
    ? (dateIndex.byId.get(resolvedDateId)?.date ?? null)
    : null;

  // Replace the URL silently once `?date=` fallback or default date resolves.
  useEffect(() => {
    if (!resolvedDateId) {
      return;
    }

    if (dateFallback && activeDate && activeDate !== dateFallback) {
      const noticeKey = `${programmeId}:${dateFallback}:${activeDate}`;
      if (notifiedFallbackKeyRef.current !== noticeKey) {
        notifiedFallbackKeyRef.current = noticeKey;
        appToaster.create({
          type: 'info',
          title: `${dateFallback} 无播出，已定位至 ${activeDate}`,
        });
      }
    }

    if (dateId !== resolvedDateId || dateFallback !== null) {
      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
        },
        { replace: true },
      );
    }
  }, [
    resolvedDateId,
    dateId,
    dateFallback,
    activeDate,
    programmeId,
    onUpdateWatch,
  ]);

  useEffect(() => {
    onEditionChange();
  }, [resolvedDateId, onEditionChange]);

  const contentsQuery = useQuery({
    queryKey: programmeKeys.contents(programmeId, resolvedDateId, refreshNonce),
    enabled: Boolean(resolvedDateId),
    queryFn: ({ signal }) => {
      const refresh = contentsBypassRef.current;
      contentsBypassRef.current = false;
      return programmeApi.getContents(programmeId, resolvedDateId!, {
        signal,
        refresh,
      });
    },
  });

  const contents = useMemo(
    () => contentsQuery.data ?? [],
    [contentsQuery.data],
  );

  const activeContent = useMemo<ProgrammeContent | null>(() => {
    if (contents.length === 0) {
      return null;
    }

    if (videoId) {
      const exact = contents.find((item) => item.id === videoId);
      if (exact) {
        return exact;
      }
    }

    return contents.find((item) => item.playable) ?? contents[0] ?? null;
  }, [contents, videoId]);

  // Sync the resolved video ID into the URL via `replace` so reloads/shares match.
  useEffect(() => {
    if (!resolvedDateId || !activeContent) {
      return;
    }

    if (videoId !== activeContent.id) {
      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
          videoId: activeContent.id,
        },
        { replace: true },
      );
    }
  }, [resolvedDateId, activeContent, videoId, onUpdateWatch]);

  const nextPlayableContent = useMemo<ProgrammeContent | null>(() => {
    if (!activeContent) {
      return null;
    }

    const currentIndex = contents.findIndex(
      (item) => item.id === activeContent.id,
    );
    if (currentIndex === -1) {
      return null;
    }

    for (let i = currentIndex + 1; i < contents.length; i += 1) {
      const candidate = contents[i];
      if (candidate?.playable) {
        return candidate;
      }
    }

    return null;
  }, [contents, activeContent]);

  // Publish live watch context upward so Quick Jump prioritizes current clips
  // and date jumps without guessing internal query keys or refresh nonces.
  useEffect(() => {
    if (!onActiveWatchContextChange) {
      return;
    }

    onActiveWatchContextChange({
      programmeId,
      programmeName,
      dateId: resolvedDateId,
      broadcastDate: activeDate,
      activeVideoId: activeContent?.id ?? null,
      contents,
    });
  }, [
    onActiveWatchContextChange,
    programmeId,
    programmeName,
    resolvedDateId,
    activeDate,
    activeContent?.id,
    contents,
  ]);

  useEffect(() => {
    return () => {
      onActiveWatchContextChange?.(null);
    };
  }, [onActiveWatchContextChange]);

  const refreshAll = useCallback(() => {
    datesBypassRef.current = true;
    contentsBypassRef.current = true;
    setRefreshNonce((prev) => prev + 1);
  }, []);

  const refetchDates = useCallback(() => {
    void datesQuery.refetch();
  }, [datesQuery]);

  const refetchContents = useCallback(() => {
    void contentsQuery.refetch();
  }, [contentsQuery]);

  return {
    dates,
    dateIndex,
    resolvedDateId,
    activeDate,
    contents,
    activeContent,
    nextPlayableContent,
    datesPending: datesQuery.isPending,
    datesError: datesQuery.isError ? datesQuery.error : null,
    contentsPending: contentsQuery.isPending,
    contentsError: contentsQuery.isError ? contentsQuery.error : null,
    isRefreshing: datesQuery.isFetching || contentsQuery.isFetching,
    refetchDates,
    refetchContents,
    refreshAll,
  };
}
