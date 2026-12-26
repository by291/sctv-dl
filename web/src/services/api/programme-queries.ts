/**
 * Centralized TanStack Query key factory for all programme metadata queries.
 *
 * Keeping keys in a single module guarantees that Home spotlight queries,
 * WatchView queries, and Quick Jump cache reads always address identical cache
 * entries without duplicating tuple literals across features.
 *
 * Manual refreshes use `refetch()` with one-shot cache-bypass refs instead of
 * incrementing a nonce in the query key so 3,400-row archive date arrays are
 * never duplicated in TanStack Query's cache.
 */
export const programmeKeys = {
  all: ['programmes'] as const,

  datesRoot: ['dates'] as const,
  dates: (programmeId: string) => ['dates', programmeId] as const,
  /**
   * Non-colliding key for `?limit=N` latest-date projections (e.g. Home
   * spotlight carousel) that still lives under `datesRoot` (`queryKey[1]` is
   * `programmeId`) so Quick Jump can read its broadcast date label from cache.
   */
  latestDates: (programmeId: string, limit = 1) =>
    ['dates', programmeId, 'limit', limit] as const,

  contentsRoot: ['contents'] as const,
  contents: (programmeId: string, dateId: string | null) =>
    ['contents', programmeId, dateId] as const,
};
