package com.sctv.dl.core.model

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class BroadcastDateIndexTest {

    private val sampleDates = listOf(
        BroadcastDate(id = "10790", date = "2021-06-08"),
        BroadcastDate(id = "10789", date = "2021-06-08"),
        BroadcastDate(id = "10789", date = "2021-06-08"), // duplicate identical ID skipped
        BroadcastDate(id = "10780", date = "2021-06-05"),
        BroadcastDate(id = "10001", date = "2017-07-01"),
        BroadcastDate(id = "invalid-cal", date = "2021-02-30"),
        BroadcastDate(id = "bad-fmt", date = "2021/06/08"),
        BroadcastDate(id = "", date = "2021-06-09"),
    )

    @Test
    fun `preserves duplicate calendar dates in upstream order and deduplicates identical IDs`() {
        val index = BroadcastDateIndex.from(sampleDates)

        assertEquals(
            listOf(
                BroadcastDate(id = "10790", date = "2021-06-08"),
                BroadcastDate(id = "10789", date = "2021-06-08"),
            ),
            index.byDate["2021-06-08"],
        )
        assertEquals(index.byDate["2021-06-08"], index.editionsFor("2021-06-08"))
        assertEquals(emptyList<BroadcastDate>(), index.editionsFor("2020-01-01"))
    }

    @Test
    fun `sorts uniqueDates descending and exposes earliest and latest dates`() {
        val unsorted = listOf(
            BroadcastDate(id = "10001", date = "2017-07-01"),
            BroadcastDate(id = "10790", date = "2021-06-08"),
            BroadcastDate(id = "10780", date = "2021-06-05"),
        )
        val index = BroadcastDateIndex.from(unsorted)

        assertEquals(listOf("2021-06-08", "2021-06-05", "2017-07-01"), index.uniqueDates)
        assertEquals(setOf("2021-06-08", "2021-06-05", "2017-07-01"), index.availableDates)
        assertEquals("2021-06-08", index.latestDate)
        assertEquals("2017-07-01", index.earliestDate)
    }

    @Test
    fun `rejects invalid calendar dates like Feb 30 while accepting leap day`() {
        val index = BroadcastDateIndex.from(
            listOf(
                BroadcastDate(id = "leap", date = "2024-02-29"),
                BroadcastDate(id = "non-leap", date = "2025-02-29"),
                BroadcastDate(id = "feb-30", date = "2024-02-30"),
            ),
        )

        assertEquals(listOf("2024-02-29"), index.uniqueDates)
        assertTrue(index.availableDates.contains("2024-02-29"))
        assertNull(index.findClosestBroadcastDate("2025-02-29"))
    }

    @Test
    fun `previousDateId steps to older day and nextDateId steps to newer day`() {
        val index = BroadcastDateIndex.from(sampleDates)

        // From latest day (either edition)
        assertEquals("10780", index.previousDateId("10790"))
        assertEquals("10780", index.previousDateId("10789"))
        assertNull(index.nextDateId("10790"))
        assertNull(index.nextDateId("10789"))

        // From middle day
        assertEquals("10001", index.previousDateId("10780"))
        assertEquals("10790", index.nextDateId("10780"))

        // From earliest day
        assertNull(index.previousDateId("10001"))
        assertEquals("10780", index.nextDateId("10001"))

        // Unknown ID
        assertNull(index.previousDateId("does-not-exist"))
        assertNull(index.nextDateId("does-not-exist"))
    }

    @Test
    fun `findClosestBroadcastDate returns exact match first, snaps mid-range earlier, and snaps pre-archive to earliest`() {
        val index = BroadcastDateIndex.from(sampleDates)

        // Exact match returns first edition in upstream order
        assertEquals(
            BroadcastDate(id = "10790", date = "2021-06-08"),
            index.findClosestBroadcastDate("2021-06-08"),
        )

        // Missing mid-range date snaps to nearest earlier broadcast date
        assertEquals(
            BroadcastDate(id = "10780", date = "2021-06-05"),
            index.findClosestBroadcastDate("2021-06-07"),
        )

        // Date after latest broadcast snaps to latest broadcast date
        assertEquals(
            BroadcastDate(id = "10790", date = "2021-06-08"),
            index.findClosestBroadcastDate("2026-12-25"),
        )

        // Pre-archive date snaps to earliestDate
        assertEquals(
            BroadcastDate(id = "10001", date = "2017-07-01"),
            index.findClosestBroadcastDate("2015-01-01"),
        )
    }

    @Test
    fun `empty index returns empty collections and nulls`() {
        val empty = BroadcastDateIndex.from(emptyList())

        assertTrue(empty.uniqueDates.isEmpty())
        assertTrue(empty.byDate.isEmpty())
        assertTrue(empty.availableDates.isEmpty())
        assertNull(empty.earliestDate)
        assertNull(empty.latestDate)
        assertNull(empty.previousDateId("1"))
        assertNull(empty.nextDateId("1"))
        assertNull(empty.findClosestBroadcastDate("2026-12-25"))
    }

    @Test
    fun `findLatestEdition picks first edition of newest valid date in one pass`() {
        assertNull(BroadcastDateIndex.findLatestEdition(emptyList()))

        assertEquals(
            BroadcastDate(id = "10790", date = "2021-06-08"),
            BroadcastDateIndex.findLatestEdition(sampleDates),
        )

        val unsortedWithImpossibleFuture = listOf(
            BroadcastDate(id = "bad-future", date = "2099-02-30"),
            BroadcastDate(id = "older", date = "2025-12-31"),
            BroadcastDate(id = "newest-1", date = "2026-01-02"),
            BroadcastDate(id = "newest-2", date = "2026-01-02"),
        )
        assertEquals(
            BroadcastDate(id = "newest-1", date = "2026-01-02"),
            BroadcastDateIndex.findLatestEdition(unsortedWithImpossibleFuture),
        )

        val allInvalid = listOf(
            BroadcastDate(id = "first-bad", date = "invalid"),
            BroadcastDate(id = "second-bad", date = "2025-02-29"),
        )
        assertEquals(
            BroadcastDate(id = "first-bad", date = "invalid"),
            BroadcastDateIndex.findLatestEdition(allInvalid),
        )
    }
}
