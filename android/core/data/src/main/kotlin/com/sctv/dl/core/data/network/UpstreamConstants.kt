package com.sctv.dl.core.data.network

/**
 * Verified upstream API origin used for programme catalogue, broadcast date, and episode metadata.
 */
const val UPSTREAM_API_ORIGIN = "https://gw.scgchc.com"

/**
 * Default upstream origin used to resolve root-relative cover image paths (such as `/sctv/...`).
 */
const val DEFAULT_IMAGE_ORIGIN = "https://kscgc.scgchc.com"

/**
 * Required HTTP `Referer` header value for upstream media streaming, downloads, and image fetches.
 */
const val MEDIA_REFERER = "https://kscgc.scgchc.com/"

/**
 * Hard cap (2 MiB) on buffered upstream metadata responses to prevent unbounded memory growth.
 */
const val MAXIMUM_METADATA_BODY_BYTES = 2 * 1024 * 1024

/**
 * Default timeout in milliseconds for upstream metadata requests.
 */
const val DEFAULT_REQUEST_TIMEOUT_MS = 20_000L
