package com.sctv.dl.feature.search.engine

import java.time.DateTimeException
import java.time.LocalDate

private const val MIN_ARCHIVE_YEAR = 2000
private const val MAX_ARCHIVE_YEAR = 2099

private val WHITESPACE_REGEX = Regex("""\s+""")

// Full 4-digit year with matching `-`, `/`, `.`, or Chinese `年月日` delimiters.
private val FULL_DELIMITED_DATE_REGEX =
    Regex("""(?:^|(?<=[^\d]))(\d{4})(?:([-/.])(\d{1,2})\2(\d{1,2})|年(\d{1,2})月(\d{1,2})[日号]?)(?=$|[^\d])""")

// Guard against mixed-delimiter 3-part dates such as `2025-10/01` so they do not
// partially match the fallback month-day regex as `10/01`.
private val MIXED_FULL_DATE_REGEX =
    Regex("""(?:^|(?<=[^\d]))\d{4}[-/.]\d{1,2}[-/.]\d{1,2}(?=$|[^\d])""")

// Compact 8-digit `YYYYMMDD` bounded away from longer numeric Snowflake IDs.
private val COMPACT_DATE_REGEX =
    Regex("""(?:^|(?<=[^\d]))(\d{4})(\d{2})(\d{2})(?=$|[^\d])""")

// Month-day with `-`, `/`, `.`, or `M月D日` delimiters.
private val MONTH_DAY_DATE_REGEX =
    Regex("""(?:^|(?<=[^\d]))(\d{1,2})(?:([-/.])(\d{1,2})|月(\d{1,2})[日号]?)(?=$|[^\d])""")

private data class RelativeDateToken(
    val token: String,
    val offsetDays: Long,
)

private val RELATIVE_OFFSETS = listOf(
    RelativeDateToken(token = "今天", offsetDays = 0L),
    RelativeDateToken(token = "昨天", offsetDays = -1L),
    RelativeDateToken(token = "前天", offsetDays = -2L),
)

private data class MatchedDateSpan(
    val start: Int,
    val endExclusive: Int,
    val intent: ParsedDateIntent,
)

/**
 * Normalized calendar date extracted from a Quick Jump search query.
 */
data class ParsedDateIntent(
    /** Normalized `YYYY-MM-DD` calendar date string. */
    val isoDate: String,
    /** Concise label shown in UI badges (for example, `'昨天'` or `'2025-10-01'`). */
    val label: String,
)

/**
 * Structured representation of a user's Quick Jump search input.
 */
data class ParsedSearchQuery(
    /** Trimmed raw query string. */
    val raw: String,
    /** Remaining non-date keyword tokens collapsed to single spaces. */
    val keyword: String,
    /** Valid calendar date intent extracted from the query, if any. */
    val dateIntent: ParsedDateIntent?,
)

/**
 * Parses a Quick Jump input string into an optional calendar [ParsedDateIntent]
 * and the remaining normalized keyword string.
 *
 * Parity notes with the web query parser:
 * - Supports full delimited (`2025-10-01`, `2025/10/1`, `2025.10.1`, `2025年10月1日/号`),
 *   compact (`20251001`), month-day (`12-20`, `12/20`, `12.20`, `12月20日/号`), and relative
 *   Chinese keywords (`今天`, `昨天`, `前天`).
 * - Rejects impossible Gregorian dates, mixed delimiters, and years outside `2000..2099`
 *   so they fall through as ordinary keywords instead of partially matching.
 */
fun parseQuickJumpQuery(
    rawQuery: String,
    referenceDate: LocalDate = LocalDate.now(),
): ParsedSearchQuery {
    val raw = rawQuery.trim()
    if (raw.isEmpty()) {
        return ParsedSearchQuery(raw = "", keyword = "", dateIntent = null)
    }

    val span = extractDateSpan(raw = raw, referenceDate = referenceDate)
        ?: return ParsedSearchQuery(
            raw = raw,
            keyword = raw.replace(WHITESPACE_REGEX, " "),
            dateIntent = null,
        )

    val remaining = (raw.substring(0, span.start) + " " + raw.substring(span.endExclusive))
        .replace(WHITESPACE_REGEX, " ")
        .trim()

    return ParsedSearchQuery(
        raw = raw,
        keyword = remaining,
        dateIntent = span.intent,
    )
}

private fun parseArchiveDate(year: Int, month: Int, day: Int): LocalDate? {
    if (year !in MIN_ARCHIVE_YEAR..MAX_ARCHIVE_YEAR) {
        return null
    }

    return try {
        LocalDate.of(year, month, day)
    } catch (_: DateTimeException) {
        null
    }
}

private fun extractDateSpan(
    raw: String,
    referenceDate: LocalDate,
): MatchedDateSpan? {
    val fullMatch = FULL_DELIMITED_DATE_REGEX.find(raw)
    if (fullMatch != null) {
        val year = fullMatch.groupValues[1].toInt()
        val month = fullMatch.groupValues[3].ifEmpty { fullMatch.groupValues[5] }.toInt()
        val day = fullMatch.groupValues[4].ifEmpty { fullMatch.groupValues[6] }.toInt()
        val date = parseArchiveDate(year, month, day) ?: return null
        val isoDate = date.toString()

        return MatchedDateSpan(
            start = fullMatch.range.first,
            endExclusive = fullMatch.range.last + 1,
            intent = ParsedDateIntent(isoDate = isoDate, label = isoDate),
        )
    }

    // Do not let a malformed 3-part date such as `2025-10/01` fall through to month-day matching.
    if (MIXED_FULL_DATE_REGEX.containsMatchIn(raw)) {
        return null
    }

    val compactMatch = COMPACT_DATE_REGEX.find(raw)
    if (compactMatch != null) {
        val year = compactMatch.groupValues[1].toInt()
        val month = compactMatch.groupValues[2].toInt()
        val day = compactMatch.groupValues[3].toInt()
        val date = parseArchiveDate(year, month, day) ?: return null
        val isoDate = date.toString()

        return MatchedDateSpan(
            start = compactMatch.range.first,
            endExclusive = compactMatch.range.last + 1,
            intent = ParsedDateIntent(isoDate = isoDate, label = isoDate),
        )
    }

    val monthDayMatch = MONTH_DAY_DATE_REGEX.find(raw)
    if (monthDayMatch != null) {
        val month = monthDayMatch.groupValues[1].toInt()
        val day = monthDayMatch.groupValues[3].ifEmpty { monthDayMatch.groupValues[4] }.toInt()
        val resolvedDate = resolveMonthDay(month = month, day = day, referenceDate = referenceDate)
            ?: return null
        val isoDate = resolvedDate.toString()

        return MatchedDateSpan(
            start = monthDayMatch.range.first,
            endExclusive = monthDayMatch.range.last + 1,
            intent = ParsedDateIntent(isoDate = isoDate, label = isoDate),
        )
    }

    for (relative in RELATIVE_OFFSETS) {
        val index = raw.indexOf(relative.token)
        if (index != -1) {
            val isoDate = referenceDate.plusDays(relative.offsetDays).toString()
            return MatchedDateSpan(
                start = index,
                endExclusive = index + relative.token.length,
                intent = ParsedDateIntent(isoDate = isoDate, label = relative.token),
            )
        }
    }

    return null
}

private fun resolveMonthDay(
    month: Int,
    day: Int,
    referenceDate: LocalDate,
): LocalDate? {
    val refYear = referenceDate.year
    val currentYearCandidate = parseArchiveDate(refYear, month, day)

    if (currentYearCandidate != null) {
        // Roll back one year when a month-day token would point into the future relative to
        // `referenceDate` (for example, searching `12-20` on `2026-01-10` resolves to `2025-12-20`).
        return if (currentYearCandidate.isAfter(referenceDate)) {
            parseArchiveDate(refYear - 1, month, day)
        } else {
            currentYearCandidate
        }
    }

    // Allow searching Feb 29 in non-leap years by rolling back to the previous leap year.
    if (month == 2 && day == 29) {
        var probeYear = refYear - 1
        while (probeYear >= MIN_ARCHIVE_YEAR) {
            val leapCandidate = parseArchiveDate(probeYear, 2, 29)
            if (leapCandidate != null) {
                return leapCandidate
            }
            probeYear -= 1
        }
    }

    return null
}
