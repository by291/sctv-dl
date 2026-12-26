package com.sctv.dl.feature.search.engine

import com.sctv.dl.core.model.CachedSearchClip

import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.time.LocalDate

class QuickJumpEngineTest {

    private val referenceDate: LocalDate = LocalDate.of(2026, 12, 25)

    private val sampleProgrammes = listOf(
        Programme(id = "p1", name = "四川新闻联播", coverUrl = "https://img/p1.jpg"),
        Programme(id = "p2", name = "早安四川", coverUrl = "https://img/p2.jpg"),
        Programme(id = "p3", name = "今日视线", coverUrl = "https://img/p3.jpg"),
        Programme(id = "p4", name = "阳光政务", coverUrl = "https://img/p4.jpg"),
        Programme(id = "p5", name = "重庆观察", coverUrl = "https://img/p5.jpg"),
        Programme(id = "p6", name = "成都夜话", coverUrl = "https://img/p6.jpg"),
        Programme(id = "p7", name = "四川观察", coverUrl = "https://img/p7.jpg"),
    )

    private fun historyEntry(
        contentId: String,
        programmeId: String = "p1",
        programmeName: String = "四川新闻联播",
        title: String = "头条新闻",
        broadcastDate: String? = "2026-12-24",
        positionMs: Long = 30_000L,
        durationMs: Long = 120_000L,
    ) = WatchHistoryEntry(
        contentId = contentId,
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = "d-$contentId",
        broadcastDate = broadcastDate,
        title = title,
        coverUrl = "https://img/$contentId.jpg",
        positionMs = positionMs,
        durationMs = durationMs,
        watchedAtEpochMs = 1_700_000_000_000L,
    )

    private fun savedEntry(
        contentId: String,
        programmeId: String = "p1",
        programmeName: String = "四川新闻联播",
        title: String = "收藏头条",
        broadcastDate: String? = "2026-12-24",
    ) = SavedVideoEntry(
        contentId = contentId,
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = "d-$contentId",
        broadcastDate = broadcastDate,
        title = title,
        coverUrl = "https://img/$contentId.jpg",
        savedAtMs = 1_700_000_500_000L,
    )

    private fun cachedClip(
        contentId: String,
        title: String,
        programmeId: String = "p1",
        programmeName: String = "四川新闻联播",
        dateId: String = "d1",
        broadcastDate: String? = "2026-12-25",
        playable: Boolean = true,
    ) = CachedSearchClip(
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = dateId,
        broadcastDate = broadcastDate,
        content = ProgrammeContent(
            id = contentId,
            title = title,
            coverUrl = "https://img/$contentId.jpg",
            videoUrl = if (playable) "https://mp4.sctv.com/$contentId.mp4" else null,
            standardVideoUrl = null,
            pubTime = "2026-12-25 18:30:00",
            playable = playable,
        ),
    )

    @Test
    fun `empty query returns pinned programmes first capped at 6 and top 3 history entries`() {
        val history = listOf(
            historyEntry(contentId = "h1", positionMs = 120_000L, durationMs = 120_000L),
            historyEntry(contentId = "h2", positionMs = 30_000L, durationMs = 120_000L),
            historyEntry(contentId = "h3", positionMs = 0L, durationMs = 0L),
            historyEntry(contentId = "h4", positionMs = 10_000L, durationMs = 60_000L),
        )

        val groups = QuickJumpEngine.search(
            query = "   ",
            programmes = sampleProgrammes,
            pinnedIds = setOf("p5", "p2"),
            historyEntries = history,
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        assertEquals(
            listOf(QuickJumpGroupKind.PROGRAMME, QuickJumpGroupKind.HISTORY),
            groups.map { it.kind },
        )

        val programmeGroup = groups[0]
        assertEquals("节目", programmeGroup.title)
        assertEquals(6, programmeGroup.items.size)
        // Pinned items come first while preserving catalogue relative order.
        assertEquals(listOf("p2", "p5", "p1", "p3", "p4", "p6"), programmeGroup.items.map {
            (it.action as QuickJumpAction.OpenProgramme).programme.id
        })
        assertEquals("置顶", programmeGroup.items[0].badge)
        assertEquals("置顶", programmeGroup.items[1].badge)
        assertNull(programmeGroup.items[2].badge)

        val historyGroup = groups[1]
        assertEquals("最近观看", historyGroup.title)
        assertEquals(3, historyGroup.items.size)
        assertEquals("已看完", historyGroup.items[0].badge)
        assertEquals("剩 01:30", historyGroup.items[1].badge)
        assertNull(historyGroup.items[2].badge)
    }

    @Test
    fun `empty query with empty inputs returns empty list`() {
        val groups = QuickJumpEngine.search(
            query = "",
            programmes = emptyList(),
            pinnedIds = emptySet(),
            historyEntries = emptyList(),
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        assertTrue(groups.isEmpty())
    }

    @Test
    fun `date-only query places DATE_JUMP first capped at 4 with relative subtitle`() {
        val groups = QuickJumpEngine.search(
            query = "昨天",
            programmes = sampleProgrammes,
            pinnedIds = setOf("p3"),
            historyEntries = emptyList(),
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        assertEquals(listOf(QuickJumpGroupKind.DATE_JUMP), groups.map { it.kind })
        val dateGroup = groups.single()
        assertEquals("日期直达", dateGroup.title)
        assertEquals(4, dateGroup.items.size)
        assertEquals("四川新闻联播 · 2026-12-24", dateGroup.items[1].title)
        assertEquals("昨天", dateGroup.items[0].subtitle)
        assertEquals(
            QuickJumpAction.OpenDate(
                programmeId = "p3",
                programmeName = "今日视线",
                isoDate = "2026-12-24",
            ),
            dateGroup.items[0].action,
        )
    }

    @Test
    fun `combined keyword and date query puts DATE_JUMP first followed by matching PROGRAMME group`() {
        val groups = QuickJumpEngine.search(
            query = "xwlb 20251001",
            programmes = sampleProgrammes,
            pinnedIds = emptySet(),
            historyEntries = emptyList(),
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        assertEquals(
            listOf(QuickJumpGroupKind.DATE_JUMP, QuickJumpGroupKind.PROGRAMME),
            groups.map { it.kind },
        )

        val dateItem = groups[0].items.single()
        assertEquals("四川新闻联播 · 2025-10-01", dateItem.title)
        assertNull(dateItem.subtitle)
        assertEquals(
            QuickJumpAction.OpenDate(
                programmeId = "p1",
                programmeName = "四川新闻联播",
                isoDate = "2025-10-01",
            ),
            dateItem.action,
        )

        val programmeItem = groups[1].items.single()
        assertEquals("四川新闻联播", programmeItem.title)
    }

    @Test
    fun `deduplicates cached clips already in history and marks unplayable clips disabled`() {
        val history = listOf(
            historyEntry(
                contentId = "dup-1",
                title = "成都地铁新线开通",
                broadcastDate = "2026-12-24",
            ),
        )
        val cached = listOf(
            cachedClip(contentId = "dup-1", title = "成都地铁新线开通"),
            cachedClip(contentId = "dead-1", title = "成都历史回顾", playable = false),
            cachedClip(contentId = "live-1", title = "成都气象预报", playable = true),
            cachedClip(contentId = "live-1", title = "成都气象预报", playable = true),
        )

        val groups = QuickJumpEngine.search(
            query = "成都",
            programmes = sampleProgrammes,
            pinnedIds = emptySet(),
            historyEntries = history,
            cachedClips = cached,
            referenceDate = referenceDate,
        )

        assertEquals(
            listOf(
                QuickJumpGroupKind.PROGRAMME,
                QuickJumpGroupKind.HISTORY,
                QuickJumpGroupKind.CACHED_CLIP,
            ),
            groups.map { it.kind },
        )

        assertEquals("观看历史", groups[1].title)
        assertEquals(listOf("history:dup-1"), groups[1].items.map { it.id })

        val clipGroup = groups[2]
        assertEquals("最新播出", clipGroup.title)
        assertEquals(2, clipGroup.items.size)
        // Playable clips rank ahead of unplayable ones.
        assertEquals("cached-clip:p1:d1:live-1", clipGroup.items[0].id)
        assertTrue(clipGroup.items[0].playable)
        assertNull(clipGroup.items[0].badge)
        assertEquals(
            QuickJumpAction.PlayClip(programmeId = "p1", dateId = "d1", videoId = "live-1"),
            clipGroup.items[0].action,
        )

        assertEquals("cached-clip:p1:d1:dead-1", clipGroup.items[1].id)
        assertFalse(clipGroup.items[1].playable)
        assertEquals("暂无视频", clipGroup.items[1].badge)
    }

    @Test
    fun `pinned bonus breaks prefix ties while staying below exact match`() {
        val programmes = listOf(
            Programme(id = "prefix-pinned", name = "四川晚间新闻", coverUrl = null),
            Programme(id = "exact-unpinned", name = "四川", coverUrl = null),
            Programme(id = "prefix-unpinned", name = "四川观察", coverUrl = null),
        )

        val groups = QuickJumpEngine.search(
            query = "四川",
            programmes = programmes,
            pinnedIds = setOf("prefix-pinned"),
            historyEntries = emptyList(),
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        val ids = groups.single().items.map {
            (it.action as QuickJumpAction.OpenProgramme).programme.id
        }
        // exact (100) > prefix + pinned bonus (90 + 5 = 95) > prefix (90).
        assertEquals(listOf("exact-unpinned", "prefix-pinned", "prefix-unpinned"), ids)
    }

    @Test
    fun `history search ranks title match ahead of programmeName-only match`() {
        val history = listOf(
            historyEntry(
                contentId = "prog-only",
                programmeName = "四川新闻联播",
                title = "天气预报",
            ),
            historyEntry(
                contentId = "title-match",
                programmeName = "今日视线",
                title = "四川新闻联播",
            ),
        )

        val groups = QuickJumpEngine.search(
            query = "四川新闻联播",
            programmes = emptyList(),
            pinnedIds = emptySet(),
            historyEntries = history,
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        val historyGroup = groups.single()
        assertEquals(QuickJumpGroupKind.HISTORY, historyGroup.kind)
        // Title exact (100) beats programmeName exact minus penalty (100 - 10 = 90).
        assertEquals(
            listOf("history:title-match", "history:prog-only"),
            historyGroup.items.map { it.id },
        )
    }

    @Test
    fun `history progress badge handles hours and ignores unstarted or zero-duration entries`() {
        val history = listOf(
            historyEntry(contentId = "long", positionMs = 300_000L, durationMs = 4_200_000L),
            historyEntry(contentId = "unstarted", positionMs = 0L, durationMs = 120_000L),
            historyEntry(contentId = "no-duration", positionMs = 60_000L, durationMs = 0L),
        )

        val groups = QuickJumpEngine.search(
            query = "",
            programmes = emptyList(),
            pinnedIds = emptySet(),
            historyEntries = history,
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        val items = groups.single().items
        // Remaining 3900s = 1h 05m 00s.
        assertEquals("剩 1:05:00", items[0].badge)
        assertNull(items[1].badge)
        assertNull(items[2].badge)
    }

    @Test
    fun `pinned bonus never promotes substring above prefix match`() {
        val programmes = listOf(
            Programme(id = "substring-pinned", name = "聚焦四川", coverUrl = null),
            Programme(id = "prefix-unpinned", name = "四川观察", coverUrl = null),
        )

        val groups = QuickJumpEngine.search(
            query = "四川",
            programmes = programmes,
            pinnedIds = setOf("substring-pinned"),
            historyEntries = emptyList(),
            cachedClips = emptyList(),
            referenceDate = referenceDate,
        )

        val ids = groups.single().items.map {
            (it.action as QuickJumpAction.OpenProgramme).programme.id
        }
        // prefix (90) > substring + pinned bonus (80 + 5 = 85).
        assertEquals(listOf("prefix-unpinned", "substring-pinned"), ids)
    }

    @Test
    fun `enforces keyword group caps and returns empty list when nothing matches`() {
        val manyProgrammes = (1..10).map { Programme(id = "p$it", name = "四川节目$it", coverUrl = null) }
        val manyHistory = (1..8).map { historyEntry(contentId = "h$it", title = "四川新闻$it") }
        val manyClips = (1..8).map { cachedClip(contentId = "c$it", title = "四川报道$it") }

        val groups = QuickJumpEngine.search(
            query = "四川",
            programmes = manyProgrammes,
            pinnedIds = emptySet(),
            historyEntries = manyHistory,
            cachedClips = manyClips,
            referenceDate = referenceDate,
        )

        assertEquals(6, groups[0].items.size)
        assertEquals(4, groups[1].items.size)
        assertEquals(5, groups[2].items.size)

        val emptyGroups = QuickJumpEngine.search(
            query = "完全不匹配zzz",
            programmes = manyProgrammes,
            pinnedIds = emptySet(),
            historyEntries = manyHistory,
            cachedClips = manyClips,
            referenceDate = referenceDate,
        )
        assertTrue(emptyGroups.isEmpty())
    }

    @Test
    fun `surfaces saved videos ahead of history in empty and keyword queries while deduplicating`() {
        val saved = listOf(
            savedEntry(contentId = "dup-1", title = "成都地铁新线开通"),
            savedEntry(contentId = "s-2", programmeId = "p3", programmeName = "今日视线", title = "蓉城非遗手艺"),
        )
        val history = listOf(
            historyEntry(contentId = "dup-1", title = "成都地铁新线开通"),
            historyEntry(contentId = "h-2", title = "成都冬季文旅活动"),
        )
        val cached = listOf(
            cachedClip(contentId = "dup-1", title = "成都地铁新线开通"),
            cachedClip(contentId = "live-3", title = "成都灯会抢先看"),
        )

        val defaultGroups = QuickJumpEngine.search(
            query = "",
            programmes = sampleProgrammes,
            pinnedIds = emptySet(),
            savedVideos = saved,
            historyEntries = history,
            cachedClips = cached,
            referenceDate = referenceDate,
        )

        assertEquals(
            listOf(
                QuickJumpGroupKind.PROGRAMME,
                QuickJumpGroupKind.SAVED,
                QuickJumpGroupKind.HISTORY,
            ),
            defaultGroups.map { it.kind },
        )
        assertEquals("我的收藏", defaultGroups[1].title)
        assertEquals(listOf("saved:dup-1", "saved:s-2"), defaultGroups[1].items.map { it.id })
        assertEquals("已收藏", defaultGroups[1].items[0].badge)
        // `dup-1` is already listed in `我的收藏`, so default `最近观看` only keeps `h-2`.
        assertEquals(listOf("history:h-2"), defaultGroups[2].items.map { it.id })

        val keywordGroups = QuickJumpEngine.search(
            query = "cd",
            programmes = emptyList(),
            pinnedIds = emptySet(),
            savedVideos = saved,
            historyEntries = history,
            cachedClips = cached,
            referenceDate = referenceDate,
        )

        assertEquals(
            listOf(
                QuickJumpGroupKind.SAVED,
                QuickJumpGroupKind.HISTORY,
                QuickJumpGroupKind.CACHED_CLIP,
            ),
            keywordGroups.map { it.kind },
        )
        assertEquals(listOf("saved:dup-1"), keywordGroups[0].items.map { it.id })
        assertEquals(
            QuickJumpAction.PlayClip(
                programmeId = "p1",
                dateId = "d-dup-1",
                videoId = "dup-1",
            ),
            keywordGroups[0].items.single().action,
        )
        assertEquals(listOf("history:h-2"), keywordGroups[1].items.map { it.id })
        assertEquals(listOf("cached-clip:p1:d1:live-3"), keywordGroups[2].items.map { it.id })
    }
}
