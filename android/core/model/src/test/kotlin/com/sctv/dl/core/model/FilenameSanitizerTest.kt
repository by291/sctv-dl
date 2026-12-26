package com.sctv.dl.core.model

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class FilenameSanitizerTest {

    @Test
    fun `formats standard Chinese title with broadcast date prefix and mp4 extension`() {
        assertEquals(
            "2026-12-25_四川新闻联播（2026.12.25）.mp4",
            sanitizeVideoFilename("四川新闻联播（2026.12.25）", "2026-12-25"),
        )
    }

    @Test
    fun `omits date prefix when date is omitted, null, or blank`() {
        assertEquals("四川新闻联播.mp4", sanitizeVideoFilename("四川新闻联播"))
        assertEquals("四川新闻联播.mp4", sanitizeVideoFilename("四川新闻联播", null))
        assertEquals("四川新闻联播.mp4", sanitizeVideoFilename("四川新闻联播", "   "))
    }

    @Test
    fun `collapses full-width spaces and repeated spaces into a single ASCII space`() {
        assertEquals(
            "2026-12-25_四川 新闻 联播 2026.mp4",
            sanitizeVideoFilename("四川\u3000\u3000新闻   联播\u30002026", "2026-12-25"),
        )
    }

    @Test
    fun `strips OS-illegal characters and ASCII control characters`() {
        val rawTitle = """新闻/\:*?"<>|联播""" + "\u0000\n\r\u001F\u007F直播"

        assertEquals(
            "2026-12-25_新闻联播直播.mp4",
            sanitizeVideoFilename(rawTitle, "2026-12-25"),
        )
    }

    @Test
    fun `trims leading and trailing dots and spaces`() {
        assertEquals(
            "2026-12-25_四川新闻联播.mp4",
            sanitizeVideoFilename(" . .. 四川新闻联播 .. . ", "2026-12-25"),
        )
    }

    @Test
    fun `falls back to video mp4 with optional date prefix when title becomes empty`() {
        assertEquals("2026-12-25_video.mp4", sanitizeVideoFilename("", "2026-12-25"))
        assertEquals("2026-12-25_video.mp4", sanitizeVideoFilename("///:*?\"<>|...", "2026-12-25"))
        assertEquals("video.mp4", sanitizeVideoFilename("\u0000\u001F   ...  "))
    }

    @Test
    fun `strips unpaired UTF-16 surrogates without leaving edge dots or replacement chars`() {
        val result = sanitizeVideoFilename("新闻\uD800联播\uDC00", "2026-12-25")

        assertEquals("2026-12-25_新闻联播.mp4", result)
        assertFalse(result.contains('\uFFFD'))
        assertFalse(result.any { it.isSurrogate() })

        assertEquals("abc.mp4", sanitizeVideoFilename("\uD800.abc"))
        assertEquals("abc.mp4", sanitizeVideoFilename("abc.\uDC00"))
    }

    @Test
    fun `clamps 120-character Chinese title to at most 180 UTF-8 bytes without splitting code points`() {
        val filename = sanitizeVideoFilename("王".repeat(120), "2026-12-25")
        val utf8Size = filename.toByteArray(Charsets.UTF_8).size

        assertTrue(filename.startsWith("2026-12-25_"))
        assertTrue(filename.endsWith(".mp4"))
        assertTrue(utf8Size <= MAXIMUM_FILENAME_UTF8_BYTES)
        assertFalse(filename.contains('\uFFFD'))
        assertFalse(filename.any { it.isSurrogate() })
        assertTrue(filename.length < "2026-12-25_".length + 120 + ".mp4".length)

        val body = filename.removePrefix("2026-12-25_").removeSuffix(".mp4")
        assertTrue(body.all { it == '王' })
    }

    @Test
    fun `clamps 4-byte emoji surrogate pairs to at most 180 UTF-8 bytes without splitting pairs`() {
        val emoji = "\uD83C\uDFAC" // 🎬 (U+1F3AC)
        val filename = sanitizeVideoFilename(emoji.repeat(60), "2026-12-25")
        val utf8Size = filename.toByteArray(Charsets.UTF_8).size

        assertTrue(filename.startsWith("2026-12-25_"))
        assertTrue(filename.endsWith(".mp4"))
        assertTrue(utf8Size <= MAXIMUM_FILENAME_UTF8_BYTES)
        assertFalse(filename.contains('\uFFFD'))

        val body = filename.removePrefix("2026-12-25_").removeSuffix(".mp4")
        assertEquals(0, body.length % 2)
        val codePoints = body.codePoints().toArray()
        assertTrue(codePoints.all { it == 0x1F3AC })
    }
}
