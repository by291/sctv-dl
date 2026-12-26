/**
 * Normalized SCTV programme entry returned by the catalogue endpoint.
 * All IDs remain strings because upstream serializes 19-digit Snowflake IDs as strings.
 */
export interface Programme {
  id: string;
  name: string;
  coverUrl: string | null;
}

/**
 * Single broadcast edition entry for a programme.
 * Multiple distinct `id` entries may legitimately share the same calendar `date`.
 */
export interface BroadcastDate {
  id: string;
  date: string;
}

/**
 * Normalized clip or full-episode entry within a broadcast edition.
 * When a historical row carries a missing or untrusted `video` URL, only that row
 * degrades to `videoUrl: null` and `playable: false` so sibling items remain usable.
 */
export interface ProgrammeContent {
  id: string;
  title: string;
  coverUrl: string | null;
  videoUrl: string | null;
  standardVideoUrl: string | null;
  pubTime: string | null;
  playable: boolean;
}

/**
 * Aggregated Home spotlight slide assembled by `@sctv/server` (`GET /api/v1/spotlight`),
 * combining a programme's latest broadcast edition with its visual lead clip and side queue.
 */
export interface SpotlightSlide {
  programme: Programme;
  dateId: string;
  broadcastDate: string;
  totalCount: number;
  lead: ProgrammeContent;
  sideClips: ProgrammeContent[];
}
