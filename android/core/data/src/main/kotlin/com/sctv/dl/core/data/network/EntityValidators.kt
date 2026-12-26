package com.sctv.dl.core.data.network

import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import java.net.URI
import java.net.URISyntaxException
import java.util.Locale

/**
 * Restricts entity IDs (`programmeId`, `dateId`) to URL-safe identifier characters, blocking
 * path traversal (`..`, `/`), query injection, whitespace, and oversized values.
 */
val ENTITY_ID_PATTERN = Regex("""^[A-Za-z0-9_-]{1,64}$""")

/**
 * Root domains authorized for upstream media playback, image fetching, and offline downloading.
 * Both apex domains and proper subdomains are permitted.
 */
private val TRUSTED_MEDIA_ROOT_DOMAINS = listOf("scgchc.com", "sctv-tf.com")

private val IPV4_HOSTNAME_PATTERN = Regex("""^\d{1,3}(?:\.\d{1,3}){3}$""")
private val DNS_LABEL_PATTERN = Regex("""^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$""")
private val ASCII_CONTROL_PATTERN = Regex("""[\u0000-\u001F\u007F]""")
private val AUTHORITY_TERMINATOR_PATTERN = Regex("""[/?#]""")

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
 * Checks whether a candidate media URL is safe to play, display, or download.
 *
 * Security invariants enforced:
 * - Only `http` (required for legacy 2017 archives) and `https` schemes are allowed.
 * - `null`, empty strings, leading/trailing whitespace, and ASCII control characters are rejected.
 * - Embedded credentials (`user:pass@`, `trusted@evil`, or empty `@`), backslashes, and empty
 *   ports (`host:/path`) in the raw authority segment are rejected before URI normalization.
 * - Non-default ports are rejected (only scheme-default 80 for `http` and 443 for `https`).
 * - Leading/trailing/repeated dots, malformed DNS labels, and IPv4/IPv6 literals are rejected.
 * - Hostname must exactly match or be a proper subdomain of `scgchc.com` or `sctv-tf.com`.
 */
fun isTrustedMediaUrl(raw: String?): Boolean {
    if (!hasValidRawUrlEnvelope(raw)) {
        return false
    }

    val safeRaw = raw!!
    if (!hasSafeRawAuthority(safeRaw)) {
        return false
    }

    val parsed = parseUriOrNull(safeRaw) ?: return false
    val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: return false
    val hostname = parsed.host?.lowercase(Locale.ROOT) ?: return false

    return isSupportedHttpScheme(scheme) &&
        parsed.rawUserInfo == null &&
        isDefaultPortForScheme(scheme, parsed.port) &&
        isValidDnsHostname(hostname) &&
        isAllowlistedMediaHost(hostname)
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
    val trimmed = raw?.trim()?.takeIf { it.isNotEmpty() && !ASCII_CONTROL_PATTERN.containsMatchIn(it) }
        ?: return null

    if (trimmed.startsWith('/')) {
        return resolveRootRelativeCoverUrl(trimmed)
    }

    val parsed = parseUriOrNull(trimmed) ?: return null
    val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: return null

    if (!isSupportedHttpScheme(scheme) || parsed.host.isNullOrEmpty()) {
        return null
    }

    return trimmed
}

private fun resolveRootRelativeCoverUrl(trimmed: String): String? {
    if (trimmed.startsWith("//") || trimmed.startsWith("/\\")) {
        return null
    }

    val relativeUri = parseUriOrNull(trimmed) ?: return null
    val resolved = try {
        DEFAULT_IMAGE_BASE_URI.resolve(relativeUri)
    } catch (_: IllegalArgumentException) {
        return null
    }

    return resolved.toString().takeIf { hasSameOrigin(resolved, DEFAULT_IMAGE_BASE_URI) }
}

private fun hasValidRawUrlEnvelope(raw: String?): Boolean =
    !raw.isNullOrEmpty() &&
        raw.trim() == raw &&
        !ASCII_CONTROL_PATTERN.containsMatchIn(raw)

private fun hasSafeRawAuthority(raw: String): Boolean {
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

    return authority.isNotEmpty() &&
        !authority.contains('@') &&
        !authority.contains('\\') &&
        !authority.endsWith(':')
}

private fun isSupportedHttpScheme(scheme: String): Boolean =
    scheme == "https" || scheme == "http"

private fun isDefaultPortForScheme(scheme: String, port: Int): Boolean =
    port == -1 || (scheme == "https" && port == 443) || (scheme == "http" && port == 80)

private fun isValidDnsHostname(hostname: String): Boolean {
    val hasMalformedDelimiters =
        hostname.isEmpty() ||
            hostname.startsWith('.') ||
            hostname.endsWith('.') ||
            hostname.contains("..")

    val isIpLiteral =
        hostname.startsWith('[') ||
            hostname.contains(':') ||
            IPV4_HOSTNAME_PATTERN.matches(hostname)

    if (hasMalformedDelimiters || isIpLiteral) {
        return false
    }

    return hostname.split('.').all { label -> DNS_LABEL_PATTERN.matches(label) }
}

private fun isAllowlistedMediaHost(hostname: String): Boolean =
    TRUSTED_MEDIA_ROOT_DOMAINS.any { domain ->
        hostname == domain || hostname.endsWith(".$domain")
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

private fun effectivePort(scheme: String, port: Int): Int = when {
    port != -1 -> port
    scheme == "https" -> 443
    scheme == "http" -> 80
    else -> -1
}
