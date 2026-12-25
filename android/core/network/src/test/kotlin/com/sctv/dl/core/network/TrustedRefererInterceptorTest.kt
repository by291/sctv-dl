package com.sctv.dl.core.network

import com.sctv.dl.core.model.MEDIA_REFERER
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

class TrustedRefererInterceptorTest {

    private lateinit var server: MockWebServer

    @BeforeEach
    fun setUp() {
        server = MockWebServer()
        server.start()
    }

    @AfterEach
    fun tearDown() {
        server.shutdown()
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://fscgc.scgchc.com/v.mp4",
            "http://h264.sctv-tf.com/v.mp4",
        ],
    )
    fun `adds MEDIA_REFERER header to trusted media URLs`(targetUrl: String) {
        server.enqueue(MockResponse().setResponseCode(200).setBody("ok"))

        val client = buildTestClient()
        client.newCall(Request.Builder().url(targetUrl).build()).execute().use { response ->
            assertEquals(200, response.code)
        }

        val recorded = server.takeRequest()
        assertEquals(MEDIA_REFERER, recorded.getHeader("Referer"))
        assertEquals("https://kscgc.scgchc.com/", recorded.getHeader("Referer"))
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://example.com/v.mp4",
            "https://fscgc.scgchc.com:8443/v.mp4",
            "https://scgchc.com.evil.com/v.mp4",
        ],
    )
    fun `omits Referer header on untrusted media URLs`(targetUrl: String) {
        server.enqueue(MockResponse().setResponseCode(200).setBody("ok"))

        val client = buildTestClient()
        client.newCall(Request.Builder().url(targetUrl).build()).execute().use { response ->
            assertEquals(200, response.code)
        }

        val recorded = server.takeRequest()
        assertNull(recorded.getHeader("Referer"))
    }

    @Test
    fun `replaces pre-existing Referer header with MEDIA_REFERER on trusted host without duplicating`() {
        server.enqueue(MockResponse().setResponseCode(200).setBody("ok"))

        val client = buildTestClient()
        val request = Request.Builder()
            .url("https://fscgc.scgchc.com/v.mp4")
            .header("Referer", "https://other.example/")
            .build()

        client.newCall(request).execute().use { response ->
            assertEquals(200, response.code)
        }

        val recorded = server.takeRequest()
        assertEquals(listOf(MEDIA_REFERER), recorded.headers.values("Referer"))
    }

    /**
     * Runs [TrustedRefererInterceptor] against the original target URL before redirecting the
     * transport leg into the local [MockWebServer], so header decisions are evaluated on the
     * exact production host/scheme/port with zero external network traffic.
     */
    private fun buildTestClient(): OkHttpClient = OkHttpClient.Builder()
        .followRedirects(false)
        .followSslRedirects(false)
        .addInterceptor(TrustedRefererInterceptor())
        .addInterceptor { chain ->
            val redirected = chain.request().newBuilder()
                .url(server.url(chain.request().url.encodedPath))
                .build()
            chain.proceed(redirected)
        }
        .build()
}
