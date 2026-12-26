package com.sctv.dl.core.model

private const val DEFAULT_FILENAME_STEM = "video"
private const val VIDEO_EXTENSION = ".mp4"
private const val HIGH_SURROGATE_MIN = 0xD800
private const val LOW_SURROGATE_MAX = 0xDFFF

/**
 * Conservative UTF-8 byte ceiling for generated `.mp4` filenames so downloads fit comfortably
 * inside common filesystem limits (255 bytes on APFS/ext4/FAT/MediaStore), leaving headroom for
 * temporary suffixes such as `.part` and path prefixes.
 */
const val MAXIMUM_FILENAME_UTF8_BYTES = 180

private val CONTROL_CHARACTERS_PATTERN = Regex("""[\u0000-\u001F\u007F]""")
private val OS_ILLEGAL_CHARACTERS_PATTERN = Regex("""[\\/:*?"<>|]""")
private val REPEATED_SPACES_PATTERN = Regex("""[\u3000 ]+""")
private val EDGE_DOTS_AND_SPACES_PATTERN = Regex("""^[. ]+|[. ]+$""")
private val TRAILING_DOTS_AND_SPACES_PATTERN = Regex("""[. ]+$""")

private val EXTENSION_UTF8_BYTES = VIDEO_EXTENSION.toByteArray(Charsets.UTF_8).size
private val FALLBACK_STEM_UTF8_BYTES = DEFAULT_FILENAME_STEM.toByteArray(Charsets.UTF_8).size

/**
 * Produces a cross-platform, UTF-8 byte-bounded `.mp4` filename from a programme episode title
 * and optional broadcast date.
 *
 * Behavior (matching `@sctv/core`):
 * - Prepends `<date>_` when a non-empty sanitized date is supplied.
 * - Strips unpaired UTF-16 surrogates (`0xD800..0xDFFF`) while keeping valid surrogate pairs
 *   (such as emoji) intact so no `U+FFFD` replacement characters are ever emitted.
 * - Removes ASCII control characters (`\u0000..\u001F`, `\u007F`) and OS-illegal characters
 *   (`/ \ : * ? " < > |`).
 * - Collapses full-width spaces (`\u3000`) and repeated ASCII spaces into single ASCII spaces.
 * - Trims leading/trailing dots and spaces and falls back to `video.mp4` (or `<date>_video.mp4`)
 *   when the sanitized title becomes empty.
 * - Clamps the final filename to [MAXIMUM_FILENAME_UTF8_BYTES] (180 bytes) along Unicode
 *   code-point boundaries so multi-byte UTF-8 sequences and surrogate pairs are never split.
 */
fun sanitizeVideoFilename(title: String, date: String? = null): String {
    val cleanedDate = if (date != null) cleanFilenameSegment(date) else ""
    val cleanedTitle = cleanFilenameSegment(title)

    return assembleBoundedFilename(cleanedDate = cleanedDate, cleanedStem = cleanedTitle)
}

/**
 * Normalizes a raw title or date segment by stripping unpaired surrogates first (so inputs such
 * as `"\uD800.abc"` do not leave a leading dot behind), removing control and OS-illegal
 * characters, collapsing full-width and repeated spaces, and trimming edge dots/spaces.
 */
private fun cleanFilenameSegment(raw: String): String =
    stripUnpairedSurrogates(raw)
        .replace(CONTROL_CHARACTERS_PATTERN, "")
        .replace(OS_ILLEGAL_CHARACTERS_PATTERN, "")
        .replace(REPEATED_SPACES_PATTERN, " ")
        .replace(EDGE_DOTS_AND_SPACES_PATTERN, "")

/**
 * Strips lone UTF-16 surrogates while preserving valid surrogate pairs.
 */
private fun stripUnpairedSurrogates(raw: String): String = buildString(raw.length) {
    var index = 0

    while (index < raw.length) {
        val codePoint = raw.codePointAt(index)
        val charCount = Character.charCount(codePoint)

        if (codePoint !in HIGH_SURROGATE_MIN..LOW_SURROGATE_MAX) {
            appendCodePoint(codePoint)
        }

        index += charCount
    }
}

/**
 * Clamps [text] to at most [maxBytes] UTF-8 bytes by iterating Unicode code points so multi-byte
 * characters and UTF-16 surrogate pairs are never cut in half.
 */
fun clampToUtf8Bytes(text: String, maxBytes: Int): String {
    if (maxBytes <= 0 || text.isEmpty()) {
        return ""
    }

    var usedBytes = 0
    val clamped = buildString(text.length.coerceAtMost(maxBytes)) {
        var index = 0
        var budgetExceeded = false

        while (index < text.length && !budgetExceeded) {
            val codePoint = text.codePointAt(index)
            index += Character.charCount(codePoint)

            // Guard against unpaired surrogates so UTF-8 byte counting never accounts for U+FFFD.
            if (codePoint !in HIGH_SURROGATE_MIN..LOW_SURROGATE_MAX) {
                val codePointBytes = utf8ByteLength(codePoint)
                if (usedBytes + codePointBytes > maxBytes) {
                    budgetExceeded = true
                } else {
                    appendCodePoint(codePoint)
                    usedBytes += codePointBytes
                }
            }
        }
    }

    return clamped.replace(TRAILING_DOTS_AND_SPACES_PATTERN, "")
}

/**
 * Returns the exact UTF-8 encoded length (1..4 bytes) for a valid Unicode scalar value.
 */
private fun utf8ByteLength(codePoint: Int): Int = when {
    codePoint <= 0x7F -> 1
    codePoint <= 0x7FF -> 2
    codePoint <= 0xFFFF -> 3
    else -> 4
}

/**
 * Assembles a bounded `<date>_<stem>.mp4` (or `<stem>.mp4`) filename guaranteeing the final UTF-8
 * byte length never exceeds [MAXIMUM_FILENAME_UTF8_BYTES] and always keeps at least the fallback
 * stem and `.mp4` extension.
 */
private fun assembleBoundedFilename(cleanedDate: String, cleanedStem: String): String {
    val maxPrefixBytes = MAXIMUM_FILENAME_UTF8_BYTES - EXTENSION_UTF8_BYTES - FALLBACK_STEM_UTF8_BYTES

    // Reserve 1 byte for the underscore separator whenever a date prefix is included.
    val boundedDate = if (cleanedDate.isNotEmpty()) {
        clampToUtf8Bytes(cleanedDate, maxOf(0, maxPrefixBytes - 1))
    } else {
        ""
    }
    val prefix = if (boundedDate.isNotEmpty()) "${boundedDate}_" else ""

    val stemBudget = MAXIMUM_FILENAME_UTF8_BYTES -
        prefix.toByteArray(Charsets.UTF_8).size -
        EXTENSION_UTF8_BYTES
    val clampedStem = clampToUtf8Bytes(cleanedStem, stemBudget)
    val stem = clampedStem.ifEmpty { clampToUtf8Bytes(DEFAULT_FILENAME_STEM, stemBudget) }

    return "$prefix$stem$VIDEO_EXTENSION"
}
