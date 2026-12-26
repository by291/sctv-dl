import { queryOptions } from '@tanstack/react-query';

import { programmeApi } from './client';

/**
 * Centralized TanStack Query key factory for all programme metadata queries.
 */
export const programmeKeys = {
  all: ['programmes'] as const,
  spotlight: (pinnedIds: readonly string[]) =>
    ['spotlight', pinnedIds.slice(0, 4).join(',')] as const,
  dates: (programmeId: string) => ['dates', programmeId] as const,
  contents: (programmeId: string, dateId: string | null) =>
    ['contents', programmeId, dateId] as const,
};

/**
 * Query options for the top-level SCTV programme catalogue.
 */
export function programmesQueryOptions(getRefresh?: () => boolean) {
  return queryOptions({
    queryKey: programmeKeys.all,
    queryFn: ({ signal }) =>
      programmeApi.getProgrammes({
        signal,
        refresh: getRefresh ? getRefresh() : false,
      }),
  });
}

/**
 * Query options for the single-round-trip Home spotlight carousel BFF endpoint.
 */
export function spotlightQueryOptions(pinnedIds: readonly string[]) {
  const normalized = pinnedIds.slice(0, 4);

  return queryOptions({
    queryKey: programmeKeys.spotlight(normalized),
    queryFn: ({ signal }) => programmeApi.getSpotlight(normalized, { signal }),
    staleTime: 60_000,
  });
}

/**
 * Query options for a programme's full historical broadcast date archive.
 */
export function datesQueryOptions(programmeId: string, getRefresh?: () => boolean) {
  return queryOptions({
    queryKey: programmeKeys.dates(programmeId),
    queryFn: ({ signal }) =>
      programmeApi.getDates(programmeId, {
        signal,
        refresh: getRefresh ? getRefresh() : false,
      }),
  });
}

/**
 * Query options for a specific broadcast edition's video clips and full episodes.
 */
export function contentsQueryOptions(
  programmeId: string,
  dateId: string | null,
  getRefresh?: () => boolean,
) {
  return queryOptions({
    queryKey: programmeKeys.contents(programmeId, dateId),
    enabled: Boolean(dateId),
    queryFn: ({ signal }) =>
      programmeApi.getContents(programmeId, dateId!, {
        signal,
        refresh: getRefresh ? getRefresh() : false,
      }),
  });
}
