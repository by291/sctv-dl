package com.sctv.dl.core.model

import java.net.URI
import java.net.URISyntaxException
import java.util.Locale

/**
 * Restricts entity IDs (`programmeId`, `dateId`) to URL-safe identifier characters, blocking
 * path traversal (`..`, `/`), query injection, whitespace, and oversized values.
 */
val ENTITY_ID_PATTERN = Regex("^[A-Za-z0-9_-]{1,64}$")

/**
 * Root domains authorized for upstream media playback and offline downloading.
 * Both apex domains and proper subdomains are permitted.
 */
private val TRUSTED_MEDIA_ROOT_DOMAINS = listOf("scgchc.com", "sctv-tf.com")

private val IPV4_HOSTNAME_PATTERN = Regex("^\\d{1,3}(?:\\.\\d{1,3}){3}$")
private val DNS_LABEL_PATTERN = Regex("^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
private val ASCII_CONTROL_PATTERN = Regex("[\\u0000-\\u001F\\u007F]")
private val AUTHORITY_TERMINATOR_PATTERN = Regex("[/?#]")

private val DEFAULT_IMAGE_BASE_URI = URI(DEFAULT_IMAGE_ORIGIN)

/**
 * Validates that a programme or broadcast-date identifier matches [ENTITY_ID_PATTERN].
 *
 * @throws ProgrammeFailure with [ProgrammeFailureKind.MALFORMED] if validation fails.
 */
fun validateEntityId(raw: String): String {
    if (!ENTITY_ID_PATTERN.matches(raw)) {
        throw ProgrammeFailure(
            kind = ProgrammeFailureKind.MALFORMED,
            message = "无效的节目标识符",
        )
    }

    return raw
}

/**
 * Checks whether a candidate media URL is safe to play or download.
 *
 * Security invariants enforced (matching `@sctv/core`):
 * - Only `http` (required for legacy 2017 archives) and `https` schemes are allowed.
 * - `null`, empty strings, leading/trailing whitespace, and ASCII control characters are rejected.
 * - Embedded credentials (`user:pass@`, `trusted@evil`, or empty `@`), backslashes, and empty
 *   ports (`host:/path`) in the raw authority segment are rejected before URI normalization.
 * - Non-default ports are rejected (only scheme-default 80 for `http` and 443 for `https`).
 * - Leading/trailing/repeated dots, malformed DNS labels, and IPv4/IPv6 literals are rejected.
 * - Hostname must exactly match or be a proper subdomain of `scgchc.com` or `sctv-tf.com`.
 */
fun isTrustedMediaUrl(raw: String?): Boolean {
    if (
        raw.isNullOrEmpty() ||
        raw.trim() != raw ||
        ASCII_CONTROL_PATTERN.containsMatchIn(raw)
    ) {
        return false
    }

    // Inspect the raw authority segment before URI parsing so ambiguous forms such as empty
    // userinfo (`https://@host/...`), backslashes, and empty ports are rejected unambiguously.
    val schemeSeparatorIndex = raw.indexOf("://")
    if (schemeSeparatorIndex == -1) {
        return false
    }

    val afterScheme = raw.substring(schemeSeparatorIndex + 3)
    val terminatorMatch = AUTHORITY_TERMINATOR_PATTERN.find(afterScheme)
    val authority = if (terminatorMatch == null) {
        afterScheme
    } else {
        afterScheme.substring(0, terminatorMatch.range.first)
    }

    if (
        authority.isEmpty() ||
        authority.contains('@') ||
        authority.contains('\\') ||
        authority.endsWith(':')
    ) {
        return false
    }

    val parsed = parseUriOrNull(raw) ?: return false
    val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: return false

    if (scheme != "https" && scheme != "http") {
        return false
    }

    if (parsed.rawUserInfo != null) {
        return false
    }

    val isDefaultPort = parsed.port == -1 ||
        (scheme == "https" && parsed.port == 443) ||
        (scheme == "http" && parsed.port == 80)

    if (!isDefaultPort) {
        return false
    }

    val hostname = parsed.host?.lowercase(Locale.ROOT) ?: return false

    if (
        hostname.isEmpty() ||
        hostname.startsWith('.') ||
        hostname.endsWith('.') ||
        hostname.contains("..") ||
        hostname.startsWith('[') ||
        hostname.contains(':') ||
        IPV4_HOSTNAME_PATTERN.matches(hostname) ||
        !hostname.split('.').all { label -> DNS_LABEL_PATTERN.matches(label) }
    ) {
        return false
    }

    return TRUSTED_MEDIA_ROOT_DOMAINS.any { domain ->
        hostname == domain || hostname.endsWith(".$domain")
    }
}

/**
 * Normalizes upstream cover image references into usable `http`/`https` URLs.
 *
 * - `null`, blank strings, control characters, and unparseable values return `null`.
 * - Single-slash root-relative paths (e.g. `/sctv/1/cover.jpg`) resolve against
 *   [DEFAULT_IMAGE_ORIGIN] and must preserve that exact origin.
 * - Protocol-relative (`//...`) and backslash-prefixed (`/\...`) paths return `null` to prevent
 *   ambiguous host resolution.
 * - Valid absolute `http` and `https` URLs with a non-empty host are returned unchanged.
 */
fun normalizeCoverUrl(raw: String?): String? {
    if (raw == null) {
        return null
    }

    val trimmed = raw.trim()
    if (trimmed.isEmpty() || ASCII_CONTROL_PATTERN.containsMatchIn(trimmed)) {
        return null
    }

    if (trimmed.startsWith('/')) {
        if (trimmed.startsWith("//") || trimmed.startsWith("/\\")) {
            return null
        }

        val relativeUri = parseUriOrNull(trimmed) ?: return null
        val resolved = try {
            DEFAULT_IMAGE_BASE_URI.resolve(relativeUri)
        } catch (_: IllegalArgumentException) {
            return null
        }

        if (!hasSameOrigin(resolved, DEFAULT_IMAGE_BASE_URI)) {
            return null
        }

        return resolved.toString()
    }

    val parsed = parseUriOrNull(trimmed) ?: return null
    val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: return null
    val host = parsed.host

    if ((scheme != "https" && scheme != "http") || host.isNullOrEmpty()) {
        return null
    }

    return trimmed
}

private fun parseUriOrNull(raw: String): URI? = try {
    URI(raw)
} catch (_: URISyntaxException) {
    null
}

private fun hasSameOrigin(candidate: URI, base: URI): Boolean {
    val candidateScheme = candidate.scheme?.lowercase(Locale.ROOT) ?: return false
    val baseScheme = base.scheme?.lowercase(Locale.ROOT) ?: return false
    val candidateHost = candidate.host?.lowercase(Locale.ROOT) ?: return false
    val baseHost = base.host?.lowercase(Locale.ROOT) ?: return false

    if (candidateScheme != baseScheme || candidateHost != baseHost || candidate.rawUserInfo != null) {
        return false
    }

    return effectivePort(candidateScheme, candidate.port) == effectivePort(baseScheme, base.port)
}

private fun effectivePort(scheme: String, port: Int): Int {
    if (port != -1) {
        return port
    }

    return when (scheme) {
        "https" -> 443
        "http" -> 80
        else -> -1
    }
}
