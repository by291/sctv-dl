package com.sctv.dl.feature.search.engine

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.concurrent.Callable
import java.util.concurrent.Executors

class PinyinMatcherTest {

    @Test
    fun `empty or blank query and empty target return zero`() {
        assertEquals(0, PinyinMatcher.scoreMatch("", "四川新闻联播"))
        assertEquals(0, PinyinMatcher.scoreMatch("   ", "四川新闻联播"))
        assertEquals(0, PinyinMatcher.scoreMatch("xwlb", ""))
        assertEquals(0, PinyinMatcher.scoreMatch("不存在", "四川新闻联播"))
    }

    @Test
    fun `matches Sichuan programme initials and case-insensitive queries`() {
        assertEquals(70, PinyinMatcher.scoreMatch("scxwlb", "四川新闻联播"))
        assertEquals(70, PinyinMatcher.scoreMatch("SCXWLB", "四川新闻联播"))
        assertEquals(60, PinyinMatcher.scoreMatch("xwlb", "四川新闻联播"))
        assertEquals(70, PinyinMatcher.scoreMatch("zasc", "早安四川"))
    }

    @Test
    fun `ranks exact, raw prefix, raw substring, initials, full pinyin, and multi-token strictly`() {
        val target = "四川新闻联播"

        val exact = PinyinMatcher.scoreMatch("四川新闻联播", target)
        val rawPrefix = PinyinMatcher.scoreMatch("四川", target)
        val rawSubstring = PinyinMatcher.scoreMatch("新闻", target)
        val initialsPrefix = PinyinMatcher.scoreMatch("scxwlb", target)
        val initialsSubstring = PinyinMatcher.scoreMatch("xwlb", target)
        val fullPrefix = PinyinMatcher.scoreMatch("sichuan", target)
        val fullSubstring = PinyinMatcher.scoreMatch("xinwen", target)
        val multiToken = PinyinMatcher.scoreMatch("sc 联播", target)

        assertEquals(100, exact)
        assertEquals(90, rawPrefix)
        assertEquals(80, rawSubstring)
        assertEquals(70, initialsPrefix)
        assertEquals(60, initialsSubstring)
        assertEquals(50, fullPrefix)
        assertEquals(40, fullSubstring)
        assertEquals(30, multiToken)

        assertTrue(exact > rawPrefix)
        assertTrue(rawPrefix > rawSubstring)
        assertTrue(rawSubstring > initialsPrefix)
        assertTrue(initialsPrefix > initialsSubstring)
        assertTrue(initialsSubstring > fullPrefix)
        assertTrue(fullPrefix > fullSubstring)
        assertTrue(fullSubstring > multiToken)
        assertTrue(multiToken > 0)
    }

    @Test
    fun `supports Sichuan and news polyphones for both common readings`() {
        // 重
        assertEquals(70, PinyinMatcher.scoreMatch("cq", "重庆"))
        assertEquals(50, PinyinMatcher.scoreMatch("chongqing", "重庆"))
        assertEquals(70, PinyinMatcher.scoreMatch("zq", "重庆"))
        assertEquals(50, PinyinMatcher.scoreMatch("zhongqing", "重庆"))
        assertEquals(50, PinyinMatcher.scoreMatch("ChongQing", "重庆"))
        assertEquals(50, PinyinMatcher.scoreMatch("chongq", "重庆"))
        assertEquals(50, PinyinMatcher.scoreMatch("zhongyao", "重要"))

        // 长
        assertEquals(70, PinyinMatcher.scoreMatch("cj", "长江"))
        assertEquals(50, PinyinMatcher.scoreMatch("changjiang", "长江"))
        assertEquals(70, PinyinMatcher.scoreMatch("sz", "市长"))
        assertEquals(40, PinyinMatcher.scoreMatch("zhang", "市长"))

        // 乐
        assertEquals(70, PinyinMatcher.scoreMatch("ls", "乐山"))
        assertEquals(50, PinyinMatcher.scoreMatch("leshan", "乐山"))
        assertEquals(70, PinyinMatcher.scoreMatch("yy", "音乐"))
        assertEquals(50, PinyinMatcher.scoreMatch("yinyue", "音乐"))

        // 行
        assertEquals(70, PinyinMatcher.scoreMatch("yh", "银行"))
        assertEquals(50, PinyinMatcher.scoreMatch("yinhang", "银行"))
        assertEquals(70, PinyinMatcher.scoreMatch("xd", "行动"))
        assertEquals(50, PinyinMatcher.scoreMatch("xingdong", "行动"))

        // 朝
        assertEquals(70, PinyinMatcher.scoreMatch("cy", "朝阳"))
        assertEquals(50, PinyinMatcher.scoreMatch("chaoyang", "朝阳"))
        assertEquals(70, PinyinMatcher.scoreMatch("jz", "今朝"))
        assertEquals(40, PinyinMatcher.scoreMatch("zhao", "今朝"))

        // 都
        assertEquals(70, PinyinMatcher.scoreMatch("cd", "成都"))
        assertEquals(50, PinyinMatcher.scoreMatch("chengdu", "成都"))
        assertEquals(70, PinyinMatcher.scoreMatch("dy", "都有"))
        assertEquals(50, PinyinMatcher.scoreMatch("douyou", "都有"))

        // 藏
        assertEquals(70, PinyinMatcher.scoreMatch("xz", "西藏"))
        assertEquals(50, PinyinMatcher.scoreMatch("xizang", "西藏"))
        assertEquals(70, PinyinMatcher.scoreMatch("gzzz", "甘孜藏族"))
        assertEquals(70, PinyinMatcher.scoreMatch("sc", "收藏"))
        assertEquals(50, PinyinMatcher.scoreMatch("shoucang", "收藏"))

        // 广
        assertEquals(70, PinyinMatcher.scoreMatch("gy", "广元"))
        assertEquals(50, PinyinMatcher.scoreMatch("guangyuan", "广元"))
    }

    @Test
    fun `maps umlaut u to v and skips punctuation during pinyin matching`() {
        assertEquals(50, PinyinMatcher.scoreMatch("lvyou", "旅游"))
        assertEquals(70, PinyinMatcher.scoreMatch("scxw", "四川·新闻"))
    }

    @Test
    fun `requires all tokens to match for multi-token AND scoring`() {
        assertEquals(30, PinyinMatcher.scoreMatch("联播 四川", "四川新闻联播"))
        assertEquals(30, PinyinMatcher.scoreMatch("sc 联播", "四川新闻联播"))
        assertEquals(0, PinyinMatcher.scoreMatch("sc 未知", "四川新闻联播"))
    }

    @Test
    fun `keeps memoization cache bounded and thread safe`() {
        PinyinMatcher.clearCacheForTest()

        repeat(1_250) { index ->
            PinyinMatcher.scoreMatch("sc", "四川测试节目$index")
        }

        assertTrue(
            PinyinMatcher.cachedEntryCount() <= 1_000,
            "Cache exceeded 1000 entries: ${PinyinMatcher.cachedEntryCount()}",
        )

        val pool = Executors.newFixedThreadPool(4)
        try {
            val futures = (0 until 8).map { worker ->
                pool.submit(
                    Callable {
                        repeat(100) { i ->
                            val score = PinyinMatcher.scoreMatch("cq", "重庆新闻${worker}_$i")
                            assertEquals(70, score)
                        }
                    },
                )
            }
            futures.forEach { it.get() }
        } finally {
            pool.shutdownNow()
        }

        assertTrue(PinyinMatcher.cachedEntryCount() <= 1_000)
    }
}
