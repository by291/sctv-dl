package com.sctv.dl.core.model

import java.time.DateTimeException
import java.time.LocalDate

private val ISO_DATE_PATTERN = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$")

/**
 * Precomputed immutable O(1) lookup structure for a programme's full broadcast archive.
 *
 * Programmes such as `四川新闻联播` span 10+ years (3,400+ rows) and may contain multiple distinct
 * [BroadcastDate.id] editions sharing the same calendar [BroadcastDate.date]. Calendar strings are
 * strictly validated via [LocalDate.of] so impossible dates (such as `2021-02-30` or non-leap
 * `2025-02-29`) are never indexed.
 */
class BroadcastDateIndex private constructor(
    /** Immutable list of accepted entries with unique, non-blank IDs. */
    val entries: List<BroadcastDate>,
    /** O(1) lookup from upstream `dateId` to its [BroadcastDate] record. */
    val byId: Map<String, BroadcastDate>,
    /** O(1) lookup from `YYYY-MM-DD` date string to all editions aired that day in upstream order. */
    val byDate: Map<String, List<BroadcastDate>>,
    /** Distinct valid `YYYY-MM-DD` dates sorted descending (newest broadcast first). */
    val uniqueDates: List<String>,
    /** O(1) availability set of valid `YYYY-MM-DD` dates that contain at least one edition. */
    val availableDates: Set<String>,
    private val uniqueDatePosition: Map<String, Int>,
) {
    /** Most recent valid broadcast date (`YYYY-MM-DD`), or `null` when empty. */
    val latestDate: String? = uniqueDates.firstOrNull()

    /** Earliest valid broadcast date (`YYYY-MM-DD`), or `null` when empty. */
    val earliestDate: String? = uniqueDates.lastOrNull()

    /**
     * Returns all broadcast editions aired on [isoDate] in upstream order, or an empty list if
     * none exist.
     */
    fun editionsFor(isoDate: String): List<BroadcastDate> = byDate[isoDate].orEmpty()

    /**
     * Returns the first edition `id` of the adjacent older (chronologically previous) broadcast
     * day relative to [currentDateId], or `null` if unknown or already at [earliestDate].
     *
     * Because [uniqueDates] is sorted newest-first, stepping older advances the index by `+1`.
     */
    fun previousDateId(currentDateId: String): String? =
        adjacentDateId(currentDateId = currentDateId, offset = 1)

    /**
     * Returns the first edition `id` of the adjacent newer (chronologically next) broadcast day
     * relative to [currentDateId], or `null` if unknown or already at [latestDate].
     *
     * Because [uniqueDates] is sorted newest-first, stepping newer decrements the index by `-1`.
     */
    fun nextDateId(currentDateId: String): String? =
        adjacentDateId(currentDateId = currentDateId, offset = -1)

    /**
     * Resolves the first edition for an exact valid [targetIsoDate], or snaps to the nearest
     * earlier broadcast date when that calendar day had no broadcast.
     *
     * Falls back to [earliestDate]'s first edition when [targetIsoDate] precedes the entire
     * archive, and returns `null` when the index is empty or [targetIsoDate] fails strict
     * `YYYY-MM-DD` calendar validation.
     */
    fun findClosestBroadcastDate(targetIsoDate: String): BroadcastDate? {
        if (uniqueDates.isEmpty()) {
            return null
        }

        // Strict validation prevents silent smart-resolution of impossible dates like 2025-02-29.
        parseStrictIsoDate(targetIsoDate) ?: return null

        val exactMatch = byDate[targetIsoDate]?.firstOrNull()
        if (exactMatch != null) {
            return exactMatch
        }

        // `uniqueDates` is sorted descending (newest first), so the first date strictly less
        // than `targetIsoDate` is the closest earlier broadcast day.
        for (isoDate in uniqueDates) {
            if (isoDate < targetIsoDate) {
                return byDate[isoDate]?.firstOrNull()
            }
        }

        return earliestDate?.let { earliest -> byDate[earliest]?.firstOrNull() }
    }

    private fun adjacentDateId(currentDateId: String, offset: Int): String? {
        val activeDate = byId[currentDateId]?.date ?: return null
        val currentPosition = uniqueDatePosition[activeDate] ?: return null
        val targetDate = uniqueDates.getOrNull(currentPosition + offset) ?: return null

        return byDate[targetDate]?.firstOrNull()?.id
    }

    companion object {

        /**
         * Builds an immutable [BroadcastDateIndex] from raw upstream broadcast date records.
         *
         * Entries with blank or duplicate `id` values are skipped defensively. Distinct `id`
         * records sharing the same calendar date are preserved in upstream order so multi-edition
         * selectors stay stable.
         */
        fun from(dates: List<BroadcastDate>): BroadcastDateIndex {
            val entries = mutableListOf<BroadcastDate>()
            val byId = LinkedHashMap<String, BroadcastDate>()
            val mutableByDate = LinkedHashMap<String, MutableList<BroadcastDate>>()

            for (entry in dates) {
                if (entry.id.isBlank() || byId.containsKey(entry.id)) {
                    continue
                }

                entries += entry
                byId[entry.id] = entry

                if (parseStrictIsoDate(entry.date) == null) {
                    continue
                }

                mutableByDate.getOrPut(entry.date) { mutableListOf() }.add(entry)
            }

            // Sort descending so index 0 is always the newest broadcast regardless of input order.
            val uniqueDates = mutableByDate.keys.sortedDescending()
            val availableDates = LinkedHashSet<String>(uniqueDates)
            val uniqueDatePosition = buildMap(uniqueDates.size) {
                uniqueDates.forEachIndexed { position, isoDate ->
                    put(isoDate, position)
                }
            }
            val byDate = mutableByDate.mapValues { (_, editions) -> editions.toList() }

            return BroadcastDateIndex(
                entries = entries.toList(),
                byId = byId.toMap(),
                byDate = byDate,
                uniqueDates = uniqueDates,
                availableDates = availableDates,
                uniqueDatePosition = uniqueDatePosition,
            )
        }

        /**
         * Finds the first edition of the newest valid broadcast date in a single `O(N)` pass
         * without building full lookup maps or sorting the entire 10-year archive.
         *
         * Preserves the exact semantics of `BroadcastDateIndex.from(dates)` for latest-edition
         * lookups (such as Home spotlight cards), validating strict ISO calendar dates only when a
         * candidate could strictly beat the current newest date. Falls back to `dates.firstOrNull()`
         * when no entry has a valid ISO date.
         */
        fun findLatestEdition(dates: List<BroadcastDate>): BroadcastDate? {
            if (dates.isEmpty()) {
                return null
            }

            var best: BroadcastDate? = null
            for (entry in dates) {
                if (entry.id.isBlank()) {
                    continue
                }

                // Short-circuit regex + LocalDate parsing for rows older than or equal to current best.
                if (best != null && entry.date <= best.date) {
                    continue
                }

                if (parseStrictIsoDate(entry.date) != null) {
                    best = entry
                }
            }

            return best ?: dates.first()
        }

        private fun parseStrictIsoDate(value: String): LocalDate? {
            val match = ISO_DATE_PATTERN.matchEntire(value) ?: return null
            val year = match.groupValues[1].toInt()
            val month = match.groupValues[2].toInt()
            val day = match.groupValues[3].toInt()

            return try {
                LocalDate.of(year, month, day)
            } catch (_: DateTimeException) {
                null
            }
        }
    }
}
