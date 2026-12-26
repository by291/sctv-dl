/**
 * Conservative UTF-8 byte ceiling for generated `.mp4` filenames so downloads
 * fit comfortably inside common filesystem limits (255 bytes on APFS/ext4/NTFS,
 * leaving headroom for `.part` / `.aria2` temporary suffixes and path prefixes).
 */
export const MAXIMUM_FILENAME_UTF8_BYTES = 180;

const DEFAULT_FILENAME_STEM = 'video';
const VIDEO_EXTENSION = '.mp4';
const TRAILING_VIDEO_EXTENSION_PATTERN = /\.mp4$/i;

// oxlint-disable-next-line no-control-regex -- intentionally strips ASCII control characters from filenames
const CONTROL_CHARACTERS_PATTERN = /[\u0000-\u001f\u007f]/g;
const OS_ILLEGAL_CHARACTERS_PATTERN = /[\\/:*?"<>|]/g;
const REPEATED_SPACES_PATTERN = /[\u3000 ]+/g;
const EDGE_DOTS_AND_SPACES_PATTERN = /^[. ]+|[. ]+$/g;
const TRAILING_DOTS_AND_SPACES_PATTERN = /[. ]+$/g;
const ASCII_FALLBACK_DISALLOWED_PATTERN = /[^A-Za-z0-9._-]+/g;

const utf8Encoder = new TextEncoder();

/**
 * Returns true if a single-code-unit string yielded by `for...of` is an
 * unpaired UTF-16 surrogate (`0xD800`–`0xDFFF`). Valid surrogate pairs are
 * yielded by `for...of` as length-2 strings and return false.
 */
function isUnpairedSurrogate(codePointUnit: string): boolean {
  if (codePointUnit.length !== 1) {
    return false;
  }

  const codeUnit = codePointUnit.charCodeAt(0);
  return codeUnit >= 0xd800 && codeUnit <= 0xdfff;
}

/**
 * Strips unpaired UTF-16 surrogates (`0xD800`–`0xDFFF`) while keeping valid
 * surrogate pairs intact.
 */
function stripUnpairedSurrogates(raw: string): string {
  let result = '';

  for (const codePoint of raw) {
    if (!isUnpairedSurrogate(codePoint)) {
      result += codePoint;
    }
  }

  return result;
}

/**
 * Normalizes a raw title or date segment by removing unpaired surrogates,
 * control and OS-illegal characters, collapsing full-width and repeated spaces,
 * and trimming edge dots/spaces that Windows and some archive tools reject.
 */
function cleanFilenameSegment(raw: string): string {
  // Strip unpaired surrogates before trimming edge dots/spaces so inputs like
  // `"\uD800.abc"` do not leave a leading dot behind.
  return stripUnpairedSurrogates(raw)
    .replace(CONTROL_CHARACTERS_PATTERN, '')
    .replace(OS_ILLEGAL_CHARACTERS_PATTERN, '')
    .replace(REPEATED_SPACES_PATTERN, ' ')
    .replace(EDGE_DOTS_AND_SPACES_PATTERN, '');
}

/**
 * Clamps a string to at most `maxBytes` UTF-8 bytes by iterating Unicode code
 * points (`for...of`), guaranteeing we never slice inside a multi-byte UTF-8
 * sequence or split a UTF-16 surrogate pair.
 */
function clampToUtf8Bytes(text: string, maxBytes: number): string {
  if (maxBytes <= 0 || text.length === 0) {
    return '';
  }

  let usedBytes = 0;
  let result = '';

  for (const codePoint of text) {
    // Skip lone UTF-16 surrogates so TextEncoder never emits U+FFFD replacement bytes.
    if (isUnpairedSurrogate(codePoint)) {
      continue;
    }

    const charBytes = utf8Encoder.encode(codePoint).length;

    if (usedBytes + charBytes > maxBytes) {
      break;
    }

    result += codePoint;
    usedBytes += charBytes;
  }

  return result.replace(TRAILING_DOTS_AND_SPACES_PATTERN, '');
}

/**
 * Assembles a bounded `<date>_<stem>.mp4` (or `<stem>.mp4`) filename from
 * pre-cleaned date and stem strings, guaranteeing the final UTF-8 byte length
 * never exceeds {@link MAXIMUM_FILENAME_UTF8_BYTES} and always includes at
 * least the fallback stem and `.mp4` extension.
 */
function assembleBoundedFilename(cleanedDate: string, cleanedStem: string): string {
  const extensionBytes = utf8Encoder.encode(VIDEO_EXTENSION).length;
  const fallbackStemBytes = utf8Encoder.encode(DEFAULT_FILENAME_STEM).length;
  const maxPrefixBytes = MAXIMUM_FILENAME_UTF8_BYTES - extensionBytes - fallbackStemBytes;

  // Reserve 1 byte for the trailing underscore separator when a date prefix is present.
  const boundedDate =
    cleanedDate.length > 0 ? clampToUtf8Bytes(cleanedDate, Math.max(0, maxPrefixBytes - 1)) : '';
  const prefix = boundedDate.length > 0 ? `${boundedDate}_` : '';

  const stemBudget =
    MAXIMUM_FILENAME_UTF8_BYTES - utf8Encoder.encode(prefix).length - extensionBytes;
  const clampedStem = clampToUtf8Bytes(cleanedStem, stemBudget);
  const stem =
    clampedStem.length > 0 ? clampedStem : clampToUtf8Bytes(DEFAULT_FILENAME_STEM, stemBudget);

  return `${prefix}${stem}${VIDEO_EXTENSION}`;
}

/**
 * Produces a cross-platform, UTF-8 byte-bounded `.mp4` filename from a
 * programme episode title and optional broadcast date.
 *
 * - Strips one optional trailing `.mp4` (case-insensitive) from `title` so
 *   callers passing either a title stem or an existing `.mp4` filename never
 *   produce a doubled `.mp4.mp4` suffix.
 * - Prepends `<date>_` when a non-empty sanitized date is supplied.
 * - Removes control characters (`\x00-\x1f`, `\x7f`) and OS-illegal characters
 *   (`/ \ : * ? " < > |`).
 * - Collapses `\u3000` full-width spaces and repeated spaces into single spaces.
 * - Trims leading/trailing dots and spaces and falls back to `video.mp4`
 *   (or `<date>_video.mp4`) when the title reduces to an empty string.
 * - Clamps the final filename to {@link MAXIMUM_FILENAME_UTF8_BYTES} (180 bytes)
 *   along Unicode code-point boundaries.
 */
export function sanitizeVideoFilename(title: string, date?: string | null): string {
  const cleanedDate = typeof date === 'string' ? cleanFilenameSegment(date) : '';
  const strippedTitle = title.trim().replace(TRAILING_VIDEO_EXTENSION_PATTERN, '');
  const cleanedTitle = cleanFilenameSegment(strippedTitle);

  return assembleBoundedFilename(cleanedDate, cleanedTitle);
}

/**
 * Strips non-ASCII or punctuation-heavy characters down to safe ASCII filename
 * tokens (`[A-Za-z0-9._-]`) and trims edge dots.
 */
function cleanAsciiToken(raw: string | null | undefined): string {
  if (typeof raw !== 'string') {
    return '';
  }

  return raw.replace(ASCII_FALLBACK_DISALLOWED_PATTERN, '').replace(/^\.+|\.+$/g, '');
}

/**
 * Builds an ASCII-only fallback `.mp4` filename from optional broadcast date
 * and entity ID (for example `2026-12-24_2136054622989758465.mp4` or `video.mp4`).
 */
export function toAsciiFallbackFilename(date?: string | null, id?: string): string {
  return assembleBoundedFilename(cleanAsciiToken(date), cleanAsciiToken(id));
}
