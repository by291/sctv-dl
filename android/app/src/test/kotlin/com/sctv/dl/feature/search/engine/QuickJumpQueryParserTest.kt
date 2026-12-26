package com.sctv.dl.feature.search.engine

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource
import java.time.LocalDate

class QuickJumpQueryParserTest {

    private val referenceDate: LocalDate = LocalDate.of(2026, 12, 25)

    @Test
    fun `blank or whitespace query returns empty parsed result`() {
        assertEquals(
            ParsedSearchQuery(raw = "", keyword = "", dateIntent = null),
            parseQuickJumpQuery("   \t  ", referenceDate),
        )
    }

    @Test
    fun `parses keyword combined with compact YYYYMMDD date`() {
        val result = parseQuickJumpQuery("xwlb 20251001", referenceDate)

        assertEquals("xwlb 20251001", result.raw)
        assertEquals("xwlb", result.keyword)
        assertEquals(ParsedDateIntent(isoDate = "2025-10-01", label = "2025-10-01"), result.dateIntent)
    }

    @Test
    fun `parses full delimited and Chinese dates`() {
        val cases = listOf(
            "2025-10-1" to "2025-10-01",
            "2025/09/05" to "2025-09-05",
            "2025.12.31" to "2025-12-31",
            "2025年10月1日" to "2025-10-01",
            "2025年10月1号" to "2025-10-01",
            "2024-02-29" to "2024-02-29",
        )

        for ((input, expectedIso) in cases) {
            val result = parseQuickJumpQuery("四川  $input  新闻", referenceDate)
            assertEquals("四川 新闻", result.keyword, "Unexpected keyword for $input")
            assertEquals(
                ParsedDateIntent(isoDate = expectedIso, label = expectedIso),
                result.dateIntent,
                "Unexpected dateIntent for $input",
            )
        }
    }

    @Test
    fun `resolves relative Chinese date keywords accurately`() {
        val janFirst = LocalDate.of(2026, 1, 1)

        assertEquals(
            ParsedDateIntent(isoDate = "2026-01-01", label = "今天"),
            parseQuickJumpQuery("今天", janFirst).dateIntent,
        )
        assertEquals(
            ParsedDateIntent(isoDate = "2025-12-31", label = "昨天"),
            parseQuickJumpQuery("昨天 xwlb", janFirst).dateIntent,
        )
        assertEquals(
            ParsedDateIntent(isoDate = "2025-12-30", label = "前天"),
            parseQuickJumpQuery("zasc 前天", janFirst).dateIntent,
        )
    }

    @Test
    fun `rolls back month-day without year when candidate is after reference date`() {
        val earlyJanuary = LocalDate.of(2026, 1, 10)

        assertEquals(
            ParsedDateIntent(isoDate = "2025-12-20", label = "2025-12-20"),
            parseQuickJumpQuery("12-20", earlyJanuary).dateIntent,
        )
        assertEquals(
            ParsedDateIntent(isoDate = "2026-01-10", label = "2026-01-10"),
            parseQuickJumpQuery("01/10", earlyJanuary).dateIntent,
        )
        assertEquals(
            ParsedDateIntent(isoDate = "2024-02-29", label = "2024-02-29"),
            parseQuickJumpQuery("2月29日", earlyJanuary).dateIntent,
        )
        assertEquals(
            ParsedDateIntent(isoDate = "2026-10-01", label = "2026-10-01"),
            parseQuickJumpQuery("10.1", referenceDate).dateIntent,
        )
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "2025-02-30",
            "2025-02-29",
            "2025-13-01",
            "1999-12-31",
            "2100-01-01",
            "99999999",
            "20250230",
            "13-01",
            "2025-10/01",
            "1234567890123456789",
        ],
    )
    fun `ignores invalid or out-of-range dates as ordinary keywords`(raw: String) {
        val result = parseQuickJumpQuery(raw, referenceDate)

        assertNull(result.dateIntent, "Expected null dateIntent for $raw")
        assertEquals(raw, result.keyword)
    }

    @Test
    fun `collapses repeated whitespace when no date is present`() {
        val result = parseQuickJumpQuery("  早安   四川  ", referenceDate)

        assertEquals("早安   四川", result.raw)
        assertEquals("早安 四川", result.keyword)
        assertNull(result.dateIntent)
    }
}
