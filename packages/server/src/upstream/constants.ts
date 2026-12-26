/**
 * Verified upstream origins, media referer, and safety limits owned by `@sctv/server`.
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
