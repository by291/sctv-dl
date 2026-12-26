import { z } from 'zod';

/**
 * Verified upstream origins, media referer, and safety limits shared across packages.
 */
export const UPSTREAM_API_ORIGIN = 'https://gw.scgchc.com';
export const DEFAULT_IMAGE_ORIGIN = 'https://kscgc.scgchc.com';
export const MEDIA_REFERER = 'https://kscgc.scgchc.com/';

/**
 * Hard cap on buffered upstream metadata responses (2 MiB) to guard against
 * unexpectedly large or abusive payloads.
 */
export const MAXIMUM_METADATA_BODY_BYTES = 2 * 1024 * 1024;

/**
 * Default timeout in milliseconds for upstream metadata requests.
 */
export const DEFAULT_REQUEST_TIMEOUT_MS = 20_000;

/**
 * Normalized SCTV programme entry returned by the catalogue endpoint.
 * All IDs remain strings because upstream serializes 19-digit Snowflake IDs as strings.
 */
export const programmeSchema = z.object({
  id: z.string().min(1),
  name: z.string().min(1),
  coverUrl: z.string().nullable(),
});

export type Programme = z.infer<typeof programmeSchema>;

/**
 * Single broadcast edition entry for a programme.
 * Multiple distinct `id` entries may legitimately share the same calendar `date`.
 */
export const broadcastDateSchema = z.object({
  id: z.string().min(1),
  date: z.string().min(1),
});

export type BroadcastDate = z.infer<typeof broadcastDateSchema>;

/**
 * Normalized clip or full-episode entry within a broadcast edition.
 * When a historical row carries a missing or untrusted `video` URL, only that row
 * degrades to `videoUrl: null` and `playable: false` so sibling items remain usable.
 */
export const programmeContentSchema = z.object({
  id: z.string().min(1),
  title: z.string().min(1),
  coverUrl: z.string().nullable(),
  videoUrl: z.string().nullable(),
  standardVideoUrl: z.string().nullable(),
  pubTime: z.string().nullable(),
  playable: z.boolean(),
});

export type ProgrammeContent = z.infer<typeof programmeContentSchema>;

/**
 * Aggregated Home spotlight slide assembled by `@sctv/server` (`GET /api/v1/spotlight`),
 * combining a programme's latest broadcast edition with its visual lead clip and side queue.
 */
export const spotlightSlideSchema = z.object({
  programme: programmeSchema,
  dateId: z.string().min(1),
  broadcastDate: z.string(),
  totalCount: z.number().int().nonnegative(),
  lead: programmeContentSchema,
  sideClips: z.array(programmeContentSchema),
});

export type SpotlightSlide = z.infer<typeof spotlightSlideSchema>;

/**
 * Builds the canonical `{ data: T }` wire-format response schema shared by
 * `@sctv/server` responses and `@sctv/web` runtime verification.
 */
export function apiDataResponseSchema<T extends z.ZodType>(dataSchema: T) {
  return z.object({
    data: dataSchema,
  });
}
