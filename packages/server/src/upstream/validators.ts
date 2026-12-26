import { ProgrammeFailure } from '@sctv/core';

import { DEFAULT_IMAGE_ORIGIN } from './constants.js';

/**
 * Restricts entity IDs (`programmeId`, `dateId`) to URL-safe identifier characters,
 * blocking path traversal (`..`, `/`), query injection, and oversized values.
 */
export const ENTITY_ID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;

/**
 * Root domains authorized for upstream media proxying and playback.
 * Both apex domains and proper subdomains are permitted.
 */
const TRUSTED_MEDIA_ROOT_DOMAINS = ['scgchc.com', 'sctv-tf.com'] as const;

const IPV4_HOSTNAME_PATTERN = /^\d{1,3}(?:\.\d{1,3}){3}$/;
const DNS_LABEL_PATTERN = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/;
// oxlint-disable-next-line no-control-regex -- intentionally rejects ASCII control characters in URLs
const ASCII_CONTROL_PATTERN = /[\u0000-\u001f\u007f]/;
const AUTHORITY_TERMINATOR_PATTERN = /[/?#]/;

/**
 * Validates that a programme or broadcast-date identifier matches {@link ENTITY_ID_PATTERN}.
 *
 * @throws {ProgrammeFailure} With `kind: 'malformed'` if validation fails.
 */
export function validateEntityId(raw: string): string {
  if (typeof raw !== 'string' || !ENTITY_ID_PATTERN.test(raw)) {
    throw new ProgrammeFailure('malformed', '无效的节目标识符');
  }

  return raw;
}

/**
 * Checks whether a candidate media URL is safe to stream through the same-origin proxy.
 *
 * Security invariants enforced:
 * - Only `http:` (required for legacy 2017 archives) and `https:` schemes are allowed.
 * - Leading/trailing whitespace and ASCII control characters are rejected.
 * - Embedded credentials (`user:pass@`, `trusted@evil`, or empty `@`) and backslashes in the authority are rejected.
 * - Non-default ports are rejected (only scheme-default 80 for `http:` and 443 for `https:`).
 * - Leading/trailing/repeated dots, malformed DNS labels, and IPv4/IPv6 literals are rejected.
 * - Hostname must exactly match or be a proper subdomain of `scgchc.com` or `sctv-tf.com`.
 */
export function isTrustedMediaUrl(raw: string): boolean {
  if (
    typeof raw !== 'string' ||
    raw.length === 0 ||
    raw.trim() !== raw ||
    ASCII_CONTROL_PATTERN.test(raw)
  ) {
    return false;
  }

  // Inspect the raw authority segment before `URL` normalization so even empty
  // userinfo (`https://@host/...`) is rejected unambiguously.
  const schemeSeparatorIndex = raw.indexOf('://');

  if (schemeSeparatorIndex === -1) {
    return false;
  }

  const afterScheme = raw.slice(schemeSeparatorIndex + 3);
  const terminatorIndex = afterScheme.search(AUTHORITY_TERMINATOR_PATTERN);
  const authority = terminatorIndex === -1 ? afterScheme : afterScheme.slice(0, terminatorIndex);

  if (authority.length === 0 || authority.includes('@') || authority.includes('\\')) {
    return false;
  }

  let parsed: URL;

  try {
    parsed = new URL(raw);
  } catch {
    return false;
  }

  if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
    return false;
  }

  if (parsed.username !== '' || parsed.password !== '') {
    return false;
  }

  // WHATWG URL leaves `port` empty for default ports (443 on https, 80 on http)
  // and populates it for any non-default port (e.g. :8443 or http://...:443).
  if (parsed.port !== '') {
    return false;
  }

  const hostname = parsed.hostname.toLowerCase();

  if (
    hostname.length === 0 ||
    hostname.startsWith('.') ||
    hostname.endsWith('.') ||
    hostname.includes('..') ||
    hostname.startsWith('[') ||
    hostname.includes(':') ||
    IPV4_HOSTNAME_PATTERN.test(hostname) ||
    !hostname.split('.').every((label) => DNS_LABEL_PATTERN.test(label))
  ) {
    return false;
  }

  return TRUSTED_MEDIA_ROOT_DOMAINS.some(
    (domain) => hostname === domain || hostname.endsWith(`.${domain}`),
  );
}

/**
 * Normalizes upstream cover image references into usable `http`/`https` URLs.
 *
 * - Empty strings, whitespace-only strings, non-strings, and unparseable values return `null`.
 * - Single-slash root-relative paths (e.g. `/sctv/1/a.jpg`) resolve against {@link DEFAULT_IMAGE_ORIGIN}.
 * - Protocol-relative URLs (`//...`) return `null` to prevent ambiguous host resolution.
 * - Valid absolute `http:` and `https:` URLs are returned unchanged.
 */
export function normalizeCoverUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') {
    return null;
  }

  const trimmed = raw.trim();

  if (trimmed.length === 0 || ASCII_CONTROL_PATTERN.test(trimmed)) {
    return null;
  }

  if (trimmed.startsWith('/')) {
    if (trimmed.startsWith('//') || trimmed.startsWith('/\\')) {
      return null;
    }

    try {
      const resolved = new URL(trimmed, DEFAULT_IMAGE_ORIGIN);

      if (resolved.origin !== DEFAULT_IMAGE_ORIGIN) {
        return null;
      }

      return resolved.toString();
    } catch {
      return null;
    }
  }

  try {
    const parsed = new URL(trimmed);

    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
      return null;
    }

    return trimmed;
  } catch {
    return null;
  }
}
