import 'dart:convert';

/// Verified upstream API origin used for programme catalogue, dates, and contents.
const String sctvApiOrigin = 'https://gw.scgchc.com';

/// Default upstream origin used to resolve root-relative cover image paths (`/sctv/...`).
const String sctvDefaultImageOrigin = 'https://kscgc.scgchc.com';

/// Required HTTP `Referer` header value for trusted upstream media and image fetches.
const String sctvRefererOrigin = 'https://kscgc.scgchc.com/';

/// Hard cap (2 MiB) on buffered upstream metadata responses before decoding.
const int sctvMaxMetadataBytes = 2 * 1024 * 1024;

/// Conservative UTF-8 byte ceiling for generated `.mp4` filenames across filesystems.
const int sctvMaxFilenameUtf8Bytes = 180;

const String _defaultFilenameStem = 'video';
const String _videoExtension = '.mp4';
const int _surrogateMin = 0xD800;
const int _surrogateMax = 0xDFFF;

const List<String> _trustedMediaRootDomains = <String>[
  'scgchc.com',
  'sctv-tf.com',
];

final RegExp _entityIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
final RegExp _ipv4HostnamePattern = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');
final RegExp _dnsLabelPattern = RegExp(
  r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
);
final RegExp _asciiControlPattern = RegExp(r'[\u0000-\u001F\u007F]');
final RegExp _authorityTerminatorPattern = RegExp(r'[/?#]');
final RegExp _controlCharsGlobal = RegExp(r'[\u0000-\u001F\u007F]');
final RegExp _osIllegalCharsGlobal = RegExp(r'[\\/:*?"<>|]');
final RegExp _repeatedSpacesGlobal = RegExp(r'[\u3000 ]+');
final RegExp _edgeDotsAndSpaces = RegExp(r'^[. ]+|[. ]+$');
final RegExp _trailingDotsAndSpaces = RegExp(r'[. ]+$');

final Uri _defaultImageBaseUri = Uri.parse(sctvDefaultImageOrigin);
final int _extensionUtf8Bytes = utf8.encode(_videoExtension).length;
final int _fallbackStemUtf8Bytes = utf8.encode(_defaultFilenameStem).length;

/// Returns `true` if [id] is a safe non-empty entity identifier (`[A-Za-z0-9_-]{1,64}`).
///
/// Blocks path traversal (`..`, `/`), whitespace, control characters, query delimiters,
/// and oversized values.
bool validateEntityId(String id) => _entityIdPattern.hasMatch(id);

/// Checks whether [rawUrl] is a trusted SCTV media or image URL safe for `Referer`
/// injection, playback, and background download dispatch.
///
/// Security invariants enforced:
/// - Only `http` (required for 2017 upstream archives) and `https` schemes are allowed.
/// - `null`, empty strings, surrounding whitespace, and ASCII control chars are rejected.
/// - Embedded userinfo (`@`), backslashes (`\`), percent-encoding (`%`), and empty ports
///   (`host:`) inside the raw authority segment are rejected before URI normalization.
/// - Only scheme-default ports (`80` for `http`, `443` for `https`) are permitted.
/// - IPv4/IPv6 literals and malformed/empty DNS labels are rejected.
/// - Hostname must equal or be a proper subdomain of `scgchc.com` or `sctv-tf.com`.
bool isTrustedMediaUrl(String? rawUrl) {
  if (rawUrl == null ||
      rawUrl.isEmpty ||
      rawUrl.trim() != rawUrl ||
      _asciiControlPattern.hasMatch(rawUrl)) {
    return false;
  }

  // Inspect the raw authority before Uri parsing so ambiguous forms like empty
  // userinfo (`https://@host/...`), backslashes, and trailing colons fail strictly.
  final schemeSeparatorIndex = rawUrl.indexOf('://');
  if (schemeSeparatorIndex == -1) {
    return false;
  }

  final afterScheme = rawUrl.substring(schemeSeparatorIndex + 3);
  final terminatorIndex = afterScheme.indexOf(_authorityTerminatorPattern);
  final authority = terminatorIndex == -1
      ? afterScheme
      : afterScheme.substring(0, terminatorIndex);

  if (authority.isEmpty ||
      authority.contains('@') ||
      authority.contains(r'\') ||
      authority.contains('%') ||
      authority.endsWith(':')) {
    return false;
  }

  final parsed = Uri.tryParse(rawUrl);
  if (parsed == null) {
    return false;
  }

  final scheme = parsed.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    return false;
  }

  if (parsed.userInfo.isNotEmpty) {
    return false;
  }

  final isDefaultPort =
      !parsed.hasPort ||
      (scheme == 'https' && parsed.port == 443) ||
      (scheme == 'http' && parsed.port == 80);
  if (!isDefaultPort) {
    return false;
  }

  final hostname = parsed.host.toLowerCase();
  if (hostname.isEmpty ||
      hostname.startsWith('.') ||
      hostname.endsWith('.') ||
      hostname.contains('..') ||
      hostname.startsWith('[') ||
      hostname.contains(':') ||
      _ipv4HostnamePattern.hasMatch(hostname) ||
      !hostname.split('.').every(_dnsLabelPattern.hasMatch)) {
    return false;
  }

  return _trustedMediaRootDomains.any(
    (domain) => hostname == domain || hostname.endsWith('.$domain'),
  );
}

/// Normalizes an upstream cover image reference into a trusted `http`/`https` URL.
///
/// - `null`, blank strings, control characters, and unparseable values return `null`.
/// - Single-slash root-relative paths (for example, `/sctv/img.jpg`) resolve against
///   [sctvDefaultImageOrigin] and must keep that exact origin.
/// - Protocol-relative (`//...`) and backslash-prefixed (`/\...`) paths return `null`.
/// - Absolute URLs must satisfy [isTrustedMediaUrl]; untrusted domains return `null`.
String? normalizeCoverUrl(String? rawUrl) {
  if (rawUrl == null) {
    return null;
  }

  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty || _asciiControlPattern.hasMatch(trimmed)) {
    return null;
  }

  if (trimmed.startsWith('/')) {
    if (trimmed.startsWith('//') || trimmed.startsWith(r'/\')) {
      return null;
    }

    final relativeUri = Uri.tryParse(trimmed);
    if (relativeUri == null ||
        relativeUri.hasScheme ||
        relativeUri.hasAuthority) {
      return null;
    }

    final resolved = _defaultImageBaseUri.resolveUri(relativeUri);
    final resolvedString = resolved.toString();
    if (!_hasSameOrigin(resolved, _defaultImageBaseUri) ||
        !isTrustedMediaUrl(resolvedString)) {
      return null;
    }

    return resolvedString;
  }

  return isTrustedMediaUrl(trimmed) ? trimmed : null;
}

/// Produces a cross-platform, UTF-8 byte-bounded `.mp4` filename from [title] and
/// an optional broadcast [date].
///
/// - Prepends `<date>_` when a non-empty sanitized [date] is provided.
/// - Strips unpaired UTF-16 surrogates (`0xD800..0xDFFF`) while keeping valid
///   surrogate pairs intact so no `U+FFFD` replacement characters are emitted.
/// - Removes ASCII control characters and OS-illegal path characters.
/// - Collapses full-width spaces (`\u3000`) and repeated ASCII spaces into a single space.
/// - Trims leading/trailing dots and spaces and falls back to `video.mp4`
///   (or `<date>_video.mp4`) if the sanitized title is empty.
/// - Clamps the final filename to [sctvMaxFilenameUtf8Bytes] (180 bytes) along Unicode
///   code-point boundaries so multi-byte characters and emoji are never split.
String sanitizeVideoFilename({required String title, String? date}) {
  final cleanedDate = date == null ? '' : _cleanFilenameSegment(date);
  final cleanedTitle = _cleanFilenameSegment(title);

  return _assembleBoundedFilename(
    cleanedDate: cleanedDate,
    cleanedStem: cleanedTitle,
  );
}

/// Clamps [text] to at most [maxBytes] UTF-8 bytes by iterating Unicode scalar
/// values (`runes`), stripping unpaired UTF-16 surrogates and trailing dots/spaces
/// so multi-byte characters and filenames remain valid across all filesystems.
String clampToUtf8Bytes(String text, int maxBytes) {
  if (maxBytes <= 0 || text.isEmpty) {
    return '';
  }

  var usedBytes = 0;
  final buffer = StringBuffer();

  for (final rune in text.runes) {
    // Skip lone UTF-16 surrogates so byte accounting never reflects U+FFFD output.
    if (rune >= _surrogateMin && rune <= _surrogateMax) {
      continue;
    }

    final charBytes = _utf8ByteLength(rune);
    if (usedBytes + charBytes > maxBytes) {
      break;
    }

    buffer.writeCharCode(rune);
    usedBytes += charBytes;
  }

  return buffer.toString().replaceAll(_trailingDotsAndSpaces, '');
}

bool _hasSameOrigin(Uri candidate, Uri base) {
  final candidateScheme = candidate.scheme.toLowerCase();
  final baseScheme = base.scheme.toLowerCase();
  final candidateHost = candidate.host.toLowerCase();
  final baseHost = base.host.toLowerCase();

  if (candidateScheme != baseScheme ||
      candidateHost != baseHost ||
      candidate.userInfo.isNotEmpty) {
    return false;
  }

  return candidate.port == base.port;
}

/// Strips unpaired surrogates before trimming edge dots/spaces so inputs like
/// `"\uD800.abc"` do not leave a leading dot behind.
String _cleanFilenameSegment(String raw) {
  return _stripUnpairedSurrogates(raw)
      .replaceAll(_controlCharsGlobal, '')
      .replaceAll(_osIllegalCharsGlobal, '')
      .replaceAll(_repeatedSpacesGlobal, ' ')
      .replaceAll(_edgeDotsAndSpaces, '');
}

String _stripUnpairedSurrogates(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    if (rune < _surrogateMin || rune > _surrogateMax) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

int _utf8ByteLength(int codePoint) {
  if (codePoint <= 0x7F) {
    return 1;
  }
  if (codePoint <= 0x7FF) {
    return 2;
  }
  if (codePoint <= 0xFFFF) {
    return 3;
  }
  return 4;
}

String _assembleBoundedFilename({
  required String cleanedDate,
  required String cleanedStem,
}) {
  final maxPrefixBytes =
      sctvMaxFilenameUtf8Bytes - _extensionUtf8Bytes - _fallbackStemUtf8Bytes;

  // Reserve 1 byte for the underscore separator whenever a date prefix is included.
  final boundedDate = cleanedDate.isEmpty
      ? ''
      : clampToUtf8Bytes(
          cleanedDate,
          maxPrefixBytes > 1 ? maxPrefixBytes - 1 : 0,
        );
  final prefix = boundedDate.isEmpty ? '' : '${boundedDate}_';

  final stemBudget =
      sctvMaxFilenameUtf8Bytes -
      utf8.encode(prefix).length -
      _extensionUtf8Bytes;
  final clampedStem = clampToUtf8Bytes(cleanedStem, stemBudget);
  final stem = clampedStem.isEmpty
      ? clampToUtf8Bytes(_defaultFilenameStem, stemBudget)
      : clampedStem;

  return '$prefix$stem$_videoExtension';
}
