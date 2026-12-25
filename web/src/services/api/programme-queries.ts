/**
 * Centralized TanStack Query key factory for all programme metadata queries.
 *
 * Keeping keys in a single module guarantees that Home spotlight queries,
 * WatchView queries, and Quick Jump cache reads always address identical cache
 * entries without duplicating tuple literals across features.
 */
export const programmeKeys = {
  all: ['programmes'] as const,

  datesRoot: ['dates'] as const,
  dates: (programmeId: string, refreshNonce = 0) =>
    ['dates', programmeId, refreshNonce] as const,

  contentsRoot: ['contents'] as const,
  contents: (programmeId: string, dateId: string | null, refreshNonce = 0) =>
    ['contents', programmeId, dateId, refreshNonce] as const,
};
