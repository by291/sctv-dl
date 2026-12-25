package com.sctv.dl.core.network

import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.client.plugins.HttpRequestTimeoutException
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.SocketTimeoutException as ktorPluginSocketTimeoutException
import io.ktor.client.network.sockets.SocketTimeoutException
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import io.ktor.utils.io.ByteChannel
import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.InternalAPI
import io.ktor.utils.io.writeFully
import java.io.IOException
import java.net.SocketTimeoutException as JavaSocketTimeoutException
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertSame
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import com.sctv.dl.core.network.di.NetworkModule

class UpstreamProgrammeDataSourceTest {

    @Test
    fun `fetchProgrammes parses real-shaped paginated payload preserving 19-digit string IDs and relative covers`() = runTest {
        var requestedUrl: String? = null
        var acceptHeader: String? = null

        val dataSource = createDataSource(
            MockEngine { request ->
                requestedUrl = request.url.toString()
                acceptHeader = request.headers[HttpHeaders.Accept]
                respond(
                    content = """
                        {
                          "rs": 200,
                          "data": {
                            "records": [
                              {
                                "id": "1",
                                "name": " 四川新闻联播 ",
                                "cover": "/sctv/a.jpg",
                                "allowComment": 1
                              },
                              {
                                "id": "2136048946817183746",
                                "name": "今日视点",
                                "cover": null
                              }
                            ],
                            "total": 40
                          }
                        }
                    """.trimIndent(),
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )

        val programmes = dataSource.fetchProgrammes()

        assertEquals("https://gw.scgchc.com/app/v1/programs?page=0&size=100", requestedUrl)
        assertEquals("application/json", acceptHeader)
        assertEquals(
            listOf(
                Programme(
                    id = "1",
                    name = "四川新闻联播",
                    coverUrl = "https://kscgc.scgchc.com/sctv/a.jpg",
                ),
                Programme(
                    id = "2136048946817183746",
                    name = "今日视点",
                    coverUrl = null,
                ),
            ),
            programmes,
        )
    }

    @Test
    fun `fetchDates preserves duplicate calendar dates in upstream order`() = runTest {
        var requestedUrl: String? = null

        val dataSource = createDataSource(
            MockEngine { request ->
                requestedUrl = request.url.toString()
                respond(
                    content = """
                        {
                          "rs": 200,
                          "data": [
                            { "id": "10790", "date": "2021-06-08" },
                            { "id": "10789", "date": "2021-06-08" },
                            { "id": "10788", "date": "2021-06-07" }
                          ]
                        }
                    """.trimIndent(),
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )

        val dates = dataSource.fetchDates("2136048946817183746")

        assertEquals(
            "https://gw.scgchc.com/app/v1/programs/2136048946817183746/dates/list",
            requestedUrl,
        )
        assertEquals(
            listOf(
                BroadcastDate(id = "10790", date = "2021-06-08"),
                BroadcastDate(id = "10789", date = "2021-06-08"),
                BroadcastDate(id = "10788", date = "2021-06-07"),
            ),
            dates,
        )
    }

    @Test
    fun `fetchContents parses 19-digit IDs and degrades only dirty rows with missing or untrusted video URLs`() = runTest {
        var requestedUrl: String? = null

        val dataSource = createDataSource(
            MockEngine { request ->
                requestedUrl = request.url.toString()
                respond(
                    content = """
                        {
                          "rs": 200,
                          "data": [
                            {
                              "id": "2136054622989758465",
                              "title": "完整版新闻",
                              "cover": "/sctv/cover.jpg",
                              "video": "https://fscgc.scgchc.com/NewsMedia/full.mp4",
                              "videoStandard": "https://fscgc.scgchc.com/NewsMedia/sd.mp4",
                              "pubTime": "2026-12-24 18:30:00"
                            },
                            {
                              "id": "2",
                              "title": "外链异常条目",
                              "cover": "",
                              "video": "https://evil.com/x.mp4",
                              "videoStandard": "https://evil.com/sd.mp4",
                              "pubTime": "   "
                            },
                            {
                              "id": "3",
                              "title": "缺少视频条目",
                              "video": ""
                            },
                            {
                              "id": "4",
                              "title": "标清异常但原画正常",
                              "video": "http://h264.sctv-tf.com/old.mp4",
                              "videoStandard": "https://evil.com/sd.mp4"
                            }
                          ]
                        }
                    """.trimIndent(),
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )

        val contents = dataSource.fetchContents("1", "10790")

        assertEquals(
            "https://gw.scgchc.com/app/v1/programs/1/dates/10790/contents/list",
            requestedUrl,
        )
        assertEquals(
            listOf(
                ProgrammeContent(
                    id = "2136054622989758465",
                    title = "完整版新闻",
                    coverUrl = "https://kscgc.scgchc.com/sctv/cover.jpg",
                    videoUrl = "https://fscgc.scgchc.com/NewsMedia/full.mp4",
                    standardVideoUrl = "https://fscgc.scgchc.com/NewsMedia/sd.mp4",
                    pubTime = "2026-12-24 18:30:00",
                    playable = true,
                ),
                ProgrammeContent(
                    id = "2",
                    title = "外链异常条目",
                    coverUrl = null,
                    videoUrl = null,
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = false,
                ),
                ProgrammeContent(
                    id = "3",
                    title = "缺少视频条目",
                    coverUrl = null,
                    videoUrl = null,
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = false,
                ),
                ProgrammeContent(
                    id = "4",
                    title = "标清异常但原画正常",
                    coverUrl = null,
                    videoUrl = "http://h264.sctv-tf.com/old.mp4",
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = true,
                ),
            ),
            contents,
        )
    }

    @Test
    fun `rejects invalid entity IDs before making any upstream request`() = runTest {
        val requestSent = AtomicBoolean(false)
        val dataSource = createDataSource(
            MockEngine {
                requestSent.set(true)
                respond(content = """{"rs":200,"data":[]}""", headers = jsonHeaders())
            },
        )

        val dateFailure = assertFailure { dataSource.fetchDates("../etc") }
        val contentFailure = assertFailure { dataSource.fetchContents("1", "bad/id") }

        assertEquals(ProgrammeFailureKind.MALFORMED, dateFailure.kind)
        assertEquals(ProgrammeFailureKind.MALFORMED, contentFailure.kind)
        assertFalse(requestSent.get())
    }

    @Test
    fun `maps rs not equal to 200 to BUSINESS failure with upstream error message or default fallback`() = runTest {
        val messageSource = createDataSource(
            MockEngine {
                respond(
                    content = """{"rs":500,"error":"上游错误"}""",
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )
        val messageFailure = assertFailure { messageSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.BUSINESS, messageFailure.kind)
        assertEquals("上游错误", messageFailure.message)

        val blankErrorSource = createDataSource(
            MockEngine {
                respond(
                    content = """{"rs":503,"error":"   "}""",
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )
        val fallbackFailure = assertFailure { blankErrorSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.BUSINESS, fallbackFailure.kind)
        assertEquals("节目服务暂时不可用", fallbackFailure.message)
    }

    @Test
    fun `maps missing data field on rs 200 to MALFORMED failure`() = runTest {
        val dataSource = createDataSource(
            MockEngine {
                respond(
                    content = """{"rs":200}""",
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )

        val failure = assertFailure { dataSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
    }

    @Test
    fun `maps HTTP 302 redirect and HTTP 500 error to HTTP failures without following redirects`() = runTest {
        var callCount = 0
        val redirectSource = createDataSource(
            MockEngine {
                callCount++
                respond(
                    content = "",
                    status = HttpStatusCode.Found,
                    headers = headersOf(HttpHeaders.Location, "https://evil.com/redirect"),
                )
            },
        )

        val redirectFailure = assertFailure { redirectSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.HTTP, redirectFailure.kind)
        assertEquals(302, redirectFailure.httpStatus)
        assertEquals(1, callCount)

        val serverErrorSource = createDataSource(
            MockEngine {
                respond(
                    content = "boom",
                    status = HttpStatusCode.InternalServerError,
                )
            },
        )

        val serverErrorFailure = assertFailure { serverErrorSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.HTTP, serverErrorFailure.kind)
        assertEquals(500, serverErrorFailure.httpStatus)
    }

    @OptIn(InternalAPI::class)
    @Test
    fun `rejects oversized Content-Length before reading body stream`() = runTest {
        val readAttempted = AtomicBoolean(false)
        val oversizedChannel = object : ByteReadChannel {
            override val closedCause: Throwable? = null
            override val isClosedForRead: Boolean = false
            override val readBuffer: kotlinx.io.Source
                get() {
                    readAttempted.set(true)
                    error("Should not inspect body when Content-Length exceeds cap")
                }

            override suspend fun awaitContent(min: Int): Boolean {
                readAttempted.set(true)
                return false
            }

            override fun cancel(cause: Throwable?) {
                // No-op for test sentinel channel.
            }
        }

        val dataSource = createDataSource(
            engine = MockEngine {
                respond(
                    content = oversizedChannel,
                    status = HttpStatusCode.OK,
                    headers = headersOf(
                        HttpHeaders.ContentType to listOf(ContentType.Application.Json.toString()),
                        HttpHeaders.ContentLength to listOf("129"),
                    ),
                )
            },
            maxBodyBytes = 128,
        )

        val failure = assertFailure { dataSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
        assertFalse(readAttempted.get())
    }

    @Test
    fun `aborts streamed response exceeding maxBodyBytes even without Content-Length header`() = runTest {
        val canceled = AtomicBoolean(false)
        val stream = object : ByteReadChannel by ByteReadChannel(ByteArray(200) { 'x'.code.toByte() }) {
            override fun cancel(cause: Throwable?) {
                canceled.set(true)
            }
        }

        val dataSource = createDataSource(
            engine = MockEngine {
                respond(
                    content = stream,
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
            maxBodyBytes = 64,
        )

        val failure = assertFailure { dataSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind)
        assertTrue(canceled.get())
    }

    @Test
    fun `maps socket timeout and HttpTimeout request timeout to TIMEOUT failure`() = runTest {
        val socketTimeoutSource = createDataSource(
            MockEngine {
                throw JavaSocketTimeoutException("read timed out")
            },
        )
        assertEquals(
            ProgrammeFailureKind.TIMEOUT,
            assertFailure { socketTimeoutSource.fetchProgrammes() }.kind,
        )

        val ktorSocketTimeoutSource = createDataSource(
            MockEngine {
                throw SocketTimeoutException("socket timed out")
            },
        )
        assertEquals(
            ProgrammeFailureKind.TIMEOUT,
            assertFailure { ktorSocketTimeoutSource.fetchProgrammes() }.kind,
        )

        val ktorPluginSocketTimeoutSource = createDataSource(
            MockEngine { request ->
                throw ktorPluginSocketTimeoutException(request)
            },
        )
        assertEquals(
            ProgrammeFailureKind.TIMEOUT,
            assertFailure { ktorPluginSocketTimeoutSource.fetchProgrammes() }.kind,
        )

        val slowEngineSource = createDataSource(
            engine = MockEngine {
                delay(500)
                respond(content = """{"rs":200,"data":{"records":[]}}""", headers = jsonHeaders())
            },
            requestTimeoutMs = 50L,
        )
        val requestTimeoutFailure = assertFailure { slowEngineSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.TIMEOUT, requestTimeoutFailure.kind)
        assertTrue(requestTimeoutFailure.cause is HttpRequestTimeoutException)
    }

    @Test
    fun `maps general transport IOException to NETWORK failure`() = runTest {
        val dataSource = createDataSource(
            MockEngine {
                throw IOException("connection reset")
            },
        )

        val failure = assertFailure { dataSource.fetchProgrammes() }
        assertEquals(ProgrammeFailureKind.NETWORK, failure.kind)
    }

    @Test
    fun `rejects invalid UTF-8 bytes and malformed JSON with MALFORMED failure`() = runTest {
        val invalidUtf8Source = createDataSource(
            MockEngine {
                respond(
                    content = ByteReadChannel(byteArrayOf(0xFF.toByte(), 0xFE.toByte())),
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )
        assertEquals(
            ProgrammeFailureKind.MALFORMED,
            assertFailure { invalidUtf8Source.fetchProgrammes() }.kind,
        )

        val invalidJsonSource = createDataSource(
            MockEngine {
                respond(
                    content = "{not valid json",
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
        )
        assertEquals(
            ProgrammeFailureKind.MALFORMED,
            assertFailure { invalidJsonSource.fetchProgrammes() }.kind,
        )
    }

    @Test
    fun `strictly validates required ID and title fields in UpstreamEnvelopeParser`() {
        val invalidCases = listOf(
            """{"rs":"200","data":[]}""",
            """{"rs":200,"data":{"records":"bad"}}""",
            """{"rs":200,"data":[{"id":"10790","date":"2021/06/08"}]}""",
            """{"rs":200,"data":[{"id":"1"}]}""",
            """{"rs":200,"data":[{"id":"","title":"bad"}]}""",
        )

        for (payload in invalidCases) {
            val element = kotlinx.serialization.json.Json.parseToJsonElement(payload)
            val failure = assertThrows(ProgrammeFailure::class.java) {
                val data = UpstreamEnvelopeParser.parseEnvelope(element)
                when {
                    payload.contains("records") -> UpstreamEnvelopeParser.parseProgrammes(data)
                    payload.contains("date") -> UpstreamEnvelopeParser.parseDates(data)
                    else -> UpstreamEnvelopeParser.parseContents(data)
                }
            }
            assertEquals(ProgrammeFailureKind.MALFORMED, failure.kind, "Failed for payload: $payload")
        }
    }

    @Test
    fun `decodes multi-byte UTF-8 characters split across streamed chunks and accepts exact size cap`() = runTest {
        val bodyBytes = """{"rs":200,"data":{"records":[{"id":"1","name":"四川新闻"}]}}""".toByteArray(Charsets.UTF_8)
        val splitChannel = ByteChannel(autoFlush = true)
        val splitPoint = bodyBytes.indexOf("川".toByteArray(Charsets.UTF_8)[0]) + 1

        val writerJob = launch {
            splitChannel.writeFully(bodyBytes, 0, splitPoint)
            splitChannel.flush()
            yield()
            splitChannel.writeFully(bodyBytes, splitPoint, bodyBytes.size)
            splitChannel.flush()
            splitChannel.close()
        }

        val dataSource = createDataSource(
            engine = MockEngine {
                respond(
                    content = splitChannel,
                    status = HttpStatusCode.OK,
                    headers = jsonHeaders(),
                )
            },
            maxBodyBytes = bodyBytes.size,
        )

        val programmes = dataSource.fetchProgrammes()
        writerJob.join()
        assertEquals(listOf(Programme(id = "1", name = "四川新闻", coverUrl = null)), programmes)
    }

    @Test
    fun `NetworkModule derives MediaOkHttp sharing ConnectionPool and Dispatcher with BaseOkHttp`() {
        val baseClient = NetworkModule.provideBaseOkHttpClient()
        val mediaClient = NetworkModule.provideMediaOkHttpClient(baseClient)

        assertSame(baseClient.connectionPool, mediaClient.connectionPool)
        assertSame(baseClient.dispatcher, mediaClient.dispatcher)

        assertEquals(15_000, baseClient.connectTimeoutMillis)
        assertEquals(20_000, baseClient.readTimeoutMillis)
        assertFalse(baseClient.followRedirects)
        assertFalse(baseClient.followSslRedirects)
        assertTrue(baseClient.interceptors.none { it is TrustedRefererInterceptor })

        assertEquals(15_000, mediaClient.connectTimeoutMillis)
        assertEquals(30_000, mediaClient.readTimeoutMillis)
        assertFalse(mediaClient.followRedirects)
        assertFalse(mediaClient.followSslRedirects)
        assertTrue(mediaClient.interceptors.any { it is TrustedRefererInterceptor })
    }

    private fun createDataSource(
        engine: MockEngine,
        maxBodyBytes: Int = 2 * 1024 * 1024,
        requestTimeoutMs: Long = 20_000L,
    ): UpstreamProgrammeDataSource {
        val client = HttpClient(engine) {
            followRedirects = false
            expectSuccess = false
            install(HttpTimeout) {
                requestTimeoutMillis = requestTimeoutMs
                connectTimeoutMillis = requestTimeoutMs
                socketTimeoutMillis = requestTimeoutMs
            }
        }
        return KtorUpstreamProgrammeDataSource(
            httpClient = client,
            maxBodyBytes = maxBodyBytes,
            requestTimeoutMs = requestTimeoutMs,
        )
    }

    private fun jsonHeaders() = headersOf(
        HttpHeaders.ContentType,
        ContentType.Application.Json.toString(),
    )

    private suspend fun assertFailure(block: suspend () -> Unit): ProgrammeFailure {
        try {
            block()
        } catch (failure: ProgrammeFailure) {
            return failure
        }
        throw AssertionError("Expected ProgrammeFailure to be thrown")
    }
}
