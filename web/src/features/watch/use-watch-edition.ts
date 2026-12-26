import { useQuery } from '@tanstack/react-query';
import type { BroadcastDate, ProgrammeContent } from '@sctv/core';
import { useCallback, useEffect, useMemo, useRef } from 'react';
import { useSearchParams } from 'react-router';

import { programmeApi } from '@/api/client';
import { programmeKeys } from '@/api/queries';
import { buildWatchSearchString, parseWatchSearchParams } from '@/app/routes';
import { useWatchContextStore } from '@/stores/watch-context-store';
import type { ActiveWatchContext } from '@/stores/watch-context-store';
import { appToaster } from '@/ui/Toaster';
import { buildDateIndex, findClosestBroadcastDate, getLatestBroadcastDate } from './date-index';
import type { BroadcastDateIndex } from './date-index';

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
  selectDateId: (nextDateId: string) => void;
  selectVideoId: (nextVideoId: string) => void;
  refetchDates: () => void;
  refetchContents: () => void;
  refreshAll: () => void;
}

/**
 * Self-contained WatchPage data & URL controller reading `useSearchParams`
 * directly without an intermediate `WatchRouteView` adapter or `latestRouteRef`.
 *
 * Resolves `?dateId=` / `?date=YYYY-MM-DD` / `?video=` cleanly, replaces the
 * URL once canonical edition/video IDs resolve, and publishes live watch
 * context into `useWatchContextStore` for Quick Jump.
 */
export function useWatchEdition(programmeId: string, programmeName: string): UseWatchEditionResult {
  const [searchParams, setSearchParams] = useSearchParams();
  const watchSearch = useMemo(() => parseWatchSearchParams(searchParams), [searchParams]);

  // One-shot cache-bypass flags consumed by `datesQuery` / `contentsQuery`.
  const initialRefresh = searchParams.get('refresh') === '1';
  const datesBypassRef = useRef<boolean>(initialRefresh);
  const contentsBypassRef = useRef<boolean>(initialRefresh);
  const notifiedFallbackKeyRef = useRef<string | null>(null);

  const datesQuery = useQuery({
    queryKey: programmeKeys.dates(programmeId),
    queryFn: ({ signal }) => {
      const refresh = datesBypassRef.current;
      datesBypassRef.current = false;
      return programmeApi.getDates(programmeId, { signal, refresh });
    },
  });

  const dates = useMemo(() => datesQuery.data ?? [], [datesQuery.data]);
  const dateIndex = useMemo(() => buildDateIndex(dates), [dates]);

  const resolvedDateId = useMemo<string | null>(() => {
    if (dates.length === 0) {
      return null;
    }

    if (watchSearch.dateId && dateIndex.byId.has(watchSearch.dateId)) {
      return watchSearch.dateId;
    }

    if (watchSearch.date) {
      const closest = findClosestBroadcastDate(dateIndex, watchSearch.date);
      if (closest) {
        return closest.id;
      }
    }

    return getLatestBroadcastDate(dateIndex)?.id ?? null;
  }, [dates, dateIndex, watchSearch.dateId, watchSearch.date]);

  const activeDate = resolvedDateId ? (dateIndex.byId.get(resolvedDateId)?.date ?? null) : null;

  const contentsQuery = useQuery({
    queryKey: programmeKeys.contents(programmeId, resolvedDateId),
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

  const contents = useMemo(() => contentsQuery.data ?? [], [contentsQuery.data]);

  const activeContent = useMemo<ProgrammeContent | null>(() => {
    if (contents.length === 0) {
      return null;
    }

    if (watchSearch.videoId) {
      const exact = contents.find((item) => item.id === watchSearch.videoId);
      if (exact) {
        return exact;
      }
    }

    return contents.find((item) => item.playable) ?? contents[0] ?? null;
  }, [contents, watchSearch.videoId]);

  const activeContentId = activeContent?.id ?? null;

  // Normalize URL search params in a single replace step once edition/video
  // resolve (and notify when a calendar-date jump snapped to an earlier date).
  useEffect(() => {
    if (!resolvedDateId) {
      return;
    }

    if (watchSearch.date && activeDate && activeDate !== watchSearch.date) {
      const noticeKey = `${programmeId}:${watchSearch.date}:${activeDate}`;
      if (notifiedFallbackKeyRef.current !== noticeKey) {
        notifiedFallbackKeyRef.current = noticeKey;
        appToaster.create({
          type: 'info',
          title: `${watchSearch.date} 无播出，已定位至 ${activeDate}`,
        });
      }
    }

    const targetVideoId = activeContentId ?? watchSearch.videoId;
    const needsSync =
      watchSearch.dateId !== resolvedDateId ||
      watchSearch.date !== null ||
      (activeContentId !== null && watchSearch.videoId !== activeContentId) ||
      searchParams.has('refresh');

    if (needsSync) {
      const canonical = buildWatchSearchString({
        dateId: resolvedDateId,
        videoId: targetVideoId,
      });
      setSearchParams(new URLSearchParams(canonical), { replace: true });
    }
  }, [
    programmeId,
    resolvedDateId,
    activeDate,
    activeContentId,
    watchSearch.dateId,
    watchSearch.date,
    watchSearch.videoId,
    searchParams,
    setSearchParams,
  ]);

  const nextPlayableContent = useMemo<ProgrammeContent | null>(() => {
    if (!activeContent) {
      return null;
    }

    const currentIndex = contents.findIndex((item) => item.id === activeContent.id);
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

  // Publish live watch context for Quick Jump without re-rendering RootLayout.
  useEffect(() => {
    const nextContext: ActiveWatchContext = {
      programmeId,
      programmeName,
      dateId: resolvedDateId,
      broadcastDate: activeDate,
      activeVideoId: activeContentId,
      contents,
    };

    useWatchContextStore.getState().setContext(nextContext);
  }, [programmeId, programmeName, resolvedDateId, activeDate, activeContentId, contents]);

  useEffect(() => {
    return () => {
      useWatchContextStore.getState().setContext(null);
    };
  }, []);

  const selectDateId = useCallback(
    (nextDateId: string) => {
      const next = new URLSearchParams();
      next.set('dateId', nextDateId);
      setSearchParams(next, { replace: false });
    },
    [setSearchParams],
  );

  const selectVideoId = useCallback(
    (nextVideoId: string) => {
      if (!resolvedDateId) {
        return;
      }

      const next = new URLSearchParams();
      next.set('dateId', resolvedDateId);
      next.set('video', nextVideoId);
      setSearchParams(next, { replace: false });
    },
    [resolvedDateId, setSearchParams],
  );

  const refetchDatesQuery = datesQuery.refetch;
  const refetchContentsQuery = contentsQuery.refetch;

  const refreshAll = useCallback(() => {
    datesBypassRef.current = true;
    contentsBypassRef.current = true;
    void refetchDatesQuery();
    if (resolvedDateId) {
      void refetchContentsQuery();
    }
  }, [refetchDatesQuery, refetchContentsQuery, resolvedDateId]);

  const refetchDates = useCallback(() => {
    void refetchDatesQuery();
  }, [refetchDatesQuery]);

  const refetchContents = useCallback(() => {
    void refetchContentsQuery();
  }, [refetchContentsQuery]);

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
    selectDateId,
    selectVideoId,
    refetchDates,
    refetchContents,
    refreshAll,
  };
}
