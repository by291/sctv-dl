package com.sctv.dl.core.model

/**
 * Exhaustive failure categories shared across all Android layers, matching the web/server
 * `@sctv/core` taxonomy.
 */
enum class ProgrammeFailureKind {
    /** Upstream request exceeded its configured deadline or timed out. */
    TIMEOUT,

    /** Upstream returned a non-2xx HTTP status or a disallowed 3xx redirect. */
    HTTP,

    /** Upstream HTTP succeeded, but its JSON envelope reported a business error (`rs != 200`). */
    BUSINESS,

    /** Payload failed schema validation, exceeded size caps, or violated identifier constraints. */
    MALFORMED,

    /** Transport-level error prevented receiving a valid HTTP response. */
    NETWORK,

    /** Local persistence or MediaStore storage error prevented saving or reading data. */
    STORAGE,
}

/**
 * Typed domain exception carrying a structured [ProgrammeFailureKind] and optional upstream
 * HTTP status code or underlying cause.
 */
class ProgrammeFailure(
    val kind: ProgrammeFailureKind,
    override val message: String,
    val httpStatus: Int? = null,
    override val cause: Throwable? = null,
) : RuntimeException(message, cause)
