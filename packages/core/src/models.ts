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
