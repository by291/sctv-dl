package com.sctv.dl.core.data.network

import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import kotlinx.coroutines.test.runTest
import okhttp3.OkHttpClient
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

class UpstreamProgrammeDataSourceTest {

    private lateinit var server: MockWebServer
    private lateinit var dataSource: OkHttpUpstreamProgrammeDataSource

    @BeforeEach
    fun setUp() {
        server = MockWebServer()
        server.start()
        val client = OkHttpClient.Builder()
            .followRedirects(false)
            .followSslRedirects(false)
            .build()
        dataSource = OkHttpUpstreamProgrammeDataSource(
            okHttpClient = client,
            origin = server.url("/").toString(),
        )
    }

    @AfterEach
    fun tearDown() {
        server.shutdown()
    }

    @Test
    fun `fetchProgrammes parses paginated catalogue and preserves 19-digit IDs`() = runTest {
        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setBody(
                    """
                    {
                      "rs": 200,
                      "data": {
                        "records": [
                          { "id": "2136048946817183746", "name": "四川新闻联播", "cover": "/sctv/1.jpg" },
                          { "id": "2", "name": "今日视点", "cover": null }
                        ]
                      }
                    }
                    """.trimIndent(),
                ),
        )

        val programmes = dataSource.fetchProgrammes()
        assertEquals(2, programmes.size)
        assertEquals("2136048946817183746", programmes[0].id)
        assertEquals("https://kscgc.scgchc.com/sctv/1.jpg", programmes[0].coverUrl)
        assertNull(programmes[1].coverUrl)
        assertEquals("/app/v1/programs?page=0&size=100", server.takeRequest().path)
    }

    @Test
    fun `fetchDates preserves duplicate calendar dates in upstream order`() = runTest {
        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setBody(
                    """
                    {
                      "rs": 200,
                      "data": [
                        { "id": "10790", "date": "2026-12-26" },
                        { "id": "10789", "date": "2026-12-26" }
                      ]
                    }
                    """.trimIndent(),
                ),
        )

        val dates = dataSource.fetchDates("1")
        assertEquals(listOf("10790", "10789"), dates.map { it.id })
        assertEquals("/app/v1/programs/1/dates/list", server.takeRequest().path)
    }

    @Test
    fun `fetchContents marks standard-only valid streams playable and rejects untrusted URLs`() = runTest {
        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setBody(
                    """
                    {
                      "rs": 200,
                      "data": [
                        {
                          "id": "c-full",
                          "title": "原画和标清均有",
                          "cover": "/sctv/c1.jpg",
                          "video": "https://fscgc.scgchc.com/full.mp4",
                          "videoStandard": "https://fscgc.scgchc.com/sd.mp4",
                          "pubTime": "2026-12-26 19:00:00"
                        },
                        {
                          "id": "c-sd-only",
                          "title": "仅标清历史条目",
                          "video": "",
                          "videoStandard": "http://h264.sctv-tf.com/old-sd.mp4"
                        },
                        {
                          "id": "c-untrusted",
                          "title": "非法外链条目",
                          "video": "https://evil.example.com/x.mp4",
                          "videoStandard": "https://evil.example.com/sd.mp4"
                        }
                      ]
                    }
                    """.trimIndent(),
                ),
        )

        val contents = dataSource.fetchContents("1", "10790")
        assertEquals(3, contents.size)

        assertTrue(contents[0].playable)
        assertEquals("https://fscgc.scgchc.com/full.mp4", contents[0].videoUrl)
        assertEquals("https://fscgc.scgchc.com/sd.mp4", contents[0].standardVideoUrl)

        // Standard-only historical rows must remain playable so MediaSourceResolver can fall back.
        assertTrue(contents[1].playable)
        assertNull(contents[1].videoUrl)
        assertEquals("http://h264.sctv-tf.com/old-sd.mp4", contents[1].standardVideoUrl)

        assertFalse(contents[2].playable)
        assertNull(contents[2].videoUrl)
        assertNull(contents[2].standardVideoUrl)
    }

    @Test
    fun `rejects redirects business errors and oversized responses with typed ProgrammeFailure`() = runTest {
        server.enqueue(MockResponse().setResponseCode(302).addHeader("Location", "https://evil.com"))
        val redirectError = assertThrows(ProgrammeFailure::class.java) {
            kotlinx.coroutines.runBlocking { dataSource.fetchProgrammes() }
        }
        assertEquals(ProgrammeFailureKind.HTTP, redirectError.kind)
        assertEquals(302, redirectError.httpStatus)

        server.enqueue(MockResponse().setResponseCode(200).setBody("""{"rs": 500, "error": "上游维护中"}"""))
        val businessError = assertThrows(ProgrammeFailure::class.java) {
            kotlinx.coroutines.runBlocking { dataSource.fetchProgrammes() }
        }
        assertEquals(ProgrammeFailureKind.BUSINESS, businessError.kind)
        assertEquals("上游维护中", businessError.message)

        val tinyClient = OkHttpUpstreamProgrammeDataSource(
            okHttpClient = OkHttpClient(),
            origin = server.url("/").toString(),
            maxBodyBytes = 16,
        )
        server.enqueue(MockResponse().setResponseCode(200).setBody("""{"rs":200,"data":{"records":[]}}"""))
        val sizeError = assertThrows(ProgrammeFailure::class.java) {
            kotlinx.coroutines.runBlocking { tinyClient.fetchProgrammes() }
        }
        assertEquals(ProgrammeFailureKind.MALFORMED, sizeError.kind)
    }
}
