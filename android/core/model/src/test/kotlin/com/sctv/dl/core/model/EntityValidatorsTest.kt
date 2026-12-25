package com.sctv.dl.core.model

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

class EntityValidatorsTest {

    @Test
    fun `upstream constants match verified origins and limits`() {
        assertEquals("https://gw.scgchc.com", UPSTREAM_API_ORIGIN)
        assertEquals("https://kscgc.scgchc.com", DEFAULT_IMAGE_ORIGIN)
        assertEquals("https://kscgc.scgchc.com/", MEDIA_REFERER)
        assertEquals(2 * 1024 * 1024, MAXIMUM_METADATA_BODY_BYTES)
        assertEquals(20_000L, DEFAULT_REQUEST_TIMEOUT_MS)
        assertEquals(180, MAXIMUM_FILENAME_UTF8_BYTES)
    }

    @Test
    fun `validateEntityId accepts Snowflake IDs, underscores, hyphens, and 64-char strings`() {
        assertEquals("2136054622989758465", validateEntityId("2136054622989758465"))
        assertEquals("prog_01-ABC", validateEntityId("prog_01-ABC"))

        val maxLengthId = "a".repeat(64)
        assertEquals(maxLengthId, validateEntityId(maxLengthId))
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "../etc",
            "../1",
            "",
            "a/b",
            "has space",
            "id\n",
            "id?x=1",
        ],
    )
    fun `validateEntityId rejects invalid identifiers with malformed ProgrammeFailure`(invalidId: String) {
        val failure = assertThrows(ProgrammeFailure::class.java) {
            validateEntityId(invalidId)
        }

        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
    }

    @Test
    fun `validateEntityId rejects identifiers longer than 64 characters`() {
        val oversizedId = "a".repeat(65)

        val failure = assertThrows(ProgrammeFailure::class.java) {
            validateEntityId(oversizedId)
        }

        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://fscgc.scgchc.com/a.mp4",
            "https://fscgc.sctv-tf.com/a.mp4",
            "http://h264.sctv-tf.com/a.mp4",
            "https://scgchc.com/a.mp4",
            "https://sctv-tf.com/a.mp4",
            "https://fscgc.scgchc.com:443/a.mp4",
            "http://h264.sctv-tf.com:80/a.mp4",
            "HTTPS://FSCGC.SCGCHC.COM/a.mp4",
        ],
    )
    fun `isTrustedMediaUrl accepts allowlisted domains and default ports`(url: String) {
        assertTrue(isTrustedMediaUrl(url))
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://evil.com/a.mp4",
            "https://scgchc.com.evil.com/a.mp4",
            "https://evilscgchc.com/a.mp4",
            "https://user@fscgc.scgchc.com/a.mp4",
            "https://user:pass@fscgc.scgchc.com/a.mp4",
            "https://@fscgc.scgchc.com/a.mp4",
            "https://fscgc.scgchc.com@evil.com/a.mp4",
            "https://fscgc.scgchc.com:8443/a.mp4",
            "http://h264.sctv-tf.com:443/a.mp4",
            "https://fscgc.scgchc.com:/a.mp4",
            "https://fscgc.scgchc.com./a.mp4",
            "https://.scgchc.com/a.mp4",
            "https://..scgchc.com/a.mp4",
            "https://a..scgchc.com/a.mp4",
            "https://fscgc.scgchc.com\\@evil.com/a.mp4",
            "http://127.0.0.1/a.mp4",
            "http://[::1]/a.mp4",
            "ftp://fscgc.scgchc.com/a.mp4",
            "javascript:alert(1)",
            "/relative/a.mp4",
            "",
            " https://fscgc.scgchc.com/a.mp4",
            "https://fscgc.scgchc.com/a.mp4 ",
            "https://fscgc.scgchc.com/a\n.mp4",
            "https:///a.mp4",
        ],
    )
    fun `isTrustedMediaUrl rejects untrusted or malformed media URLs`(url: String) {
        assertFalse(isTrustedMediaUrl(url))
    }

    @Test
    fun `isTrustedMediaUrl rejects null`() {
        assertFalse(isTrustedMediaUrl(null))
    }

    @Test
    fun `normalizeCoverUrl resolves single-slash root-relative paths against DEFAULT_IMAGE_ORIGIN`() {
        assertEquals(
            "https://kscgc.scgchc.com/sctv/1/cover.jpg",
            normalizeCoverUrl("/sctv/1/cover.jpg"),
        )
        assertEquals(
            "https://kscgc.scgchc.com/sctv/1/cover.jpg",
            normalizeCoverUrl("  /sctv/1/cover.jpg  "),
        )
    }

    @Test
    fun `normalizeCoverUrl preserves valid absolute http and https URLs`() {
        assertEquals(
            "https://kscgc.sctv-tf.com/a.jpg",
            normalizeCoverUrl("https://kscgc.sctv-tf.com/a.jpg"),
        )
        assertEquals(
            "http://kscgc.sctv-tf.com/a.jpg",
            normalizeCoverUrl("http://kscgc.sctv-tf.com/a.jpg"),
        )
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "",
            "   ",
            "not-a-url",
            "//evil.com/a.jpg",
            "/\\evil.com/a.jpg",
            "ftp://kscgc.scgchc.com/a.jpg",
            "javascript:alert(1)",
            "https://kscgc.scgchc.com/\nfoo.jpg",
            "https:///missing-host.jpg",
        ],
    )
    fun `normalizeCoverUrl returns null for empty, ambiguous, or invalid cover URLs`(raw: String) {
        assertNull(normalizeCoverUrl(raw))
    }

    @Test
    fun `normalizeCoverUrl returns null for null input`() {
        assertNull(normalizeCoverUrl(null))
    }
}
