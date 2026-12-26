package com.sctv.dl.core.data.network

import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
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
    fun `validateEntityId accepts Snowflake IDs underscores hyphens and 64-char IDs`() {
        val maxLengthId = "a".repeat(64)
        assertEquals("2136048946817183746", validateEntityId("2136048946817183746"))
        assertEquals("prog_01-ABC", validateEntityId("prog_01-ABC"))
        assertEquals(maxLengthId, validateEntityId(maxLengthId))
    }

    @ParameterizedTest
    @ValueSource(strings = ["../1", "", "a/b", "id\n", "has space", "id?x=1"])
    fun `validateEntityId rejects invalid identifiers`(invalidId: String) {
        val failure = assertThrows(ProgrammeFailure::class.java) {
            validateEntityId(invalidId)
        }
        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://fscgc.scgchc.com/NewsMedia/a.mp4",
            "https://fscgc.sctv-tf.com/a.mp4",
            "http://h264.sctv-tf.com/a.mp4",
            "https://scgchc.com/a.mp4",
            "https://sctv-tf.com/a.mp4",
            "https://fscgc.scgchc.com:443/a.mp4",
            "http://h264.sctv-tf.com:80/a.mp4",
        ],
    )
    fun `isTrustedMediaUrl accepts allowlisted domains and default ports`(url: String) {
        assertTrue(isTrustedMediaUrl(url))
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://example.com/a.mp4",
            "https://evilscgchc.com/a.mp4",
            "https://fscgc.scgchc.com@evil.com/a.mp4",
            "https://user:pass@fscgc.scgchc.com/a.mp4",
            "https://@fscgc.scgchc.com/a.mp4",
            "https://fscgc.scgchc.com:8443/a.mp4",
            "http://h264.sctv-tf.com:443/a.mp4",
            "https://fscgc.scgchc.com./a.mp4",
            "https://.scgchc.com/a.mp4",
            "https://a..scgchc.com/a.mp4",
            "http://127.0.0.1/a.mp4",
            "http://[::1]/a.mp4",
            "ftp://fscgc.scgchc.com/a.mp4",
            "javascript:alert(1)",
            "/relative/a.mp4",
            "",
            " https://fscgc.scgchc.com/a.mp4",
        ],
    )
    fun `isTrustedMediaUrl rejects untrusted or malformed media URLs`(url: String) {
        assertFalse(isTrustedMediaUrl(url))
    }

    @Test
    fun `normalizeCoverUrl resolves root-relative paths and rejects ambiguous protocols`() {
        assertEquals(
            "https://kscgc.scgchc.com/sctv/1/cover.jpg",
            normalizeCoverUrl("  /sctv/1/cover.jpg  "),
        )
        assertEquals(
            "https://kscgc.sctv-tf.com/a.jpg",
            normalizeCoverUrl("https://kscgc.sctv-tf.com/a.jpg"),
        )
        assertNull(normalizeCoverUrl("//evil.com/a.jpg"))
        assertNull(normalizeCoverUrl("ftp://kscgc.scgchc.com/a.jpg"))
        assertNull(normalizeCoverUrl(null))
    }
}
