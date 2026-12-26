package com.sctv.dl.core.media.download

import java.io.IOException
import java.nio.file.Path
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okio.Buffer
import okio.BufferedSource
import okio.buffer
import okio.source
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

class ResumableHttpDownloaderTest {

    private lateinit var server: MockWebServer

    @TempDir
    lateinit var tempDir: Path

    @BeforeEach
    fun setUp() {
        server = MockWebServer()
        server.start()
    }

    @AfterEach
    fun tearDown() {
        server.shutdown()
    }

    @Test
    fun `fresh download streams full payload captures validators and emits throttled progress`() = runTest {
        val payload = ByteArray(512 * 1024) { index -> (index % 251).toByte() }
        val stagingFile = tempDir.resolve("fresh.part").toFile()
        val nowMs = AtomicLong(1_000L)
        val clockCalls = AtomicLong(0L)
        val headersCaptured = mutableListOf<ResumeHeaders>()
        val progressUpdates = mutableListOf<DownloadProgress>()
        val emissionTimesMs = mutableListOf<Long>()

        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setHeader("ETag", "\"etag-v1\"")
                .setHeader("Last-Modified", "Wed, 25 Dec 2026 10:00:00 GMT")
                .setBody(Buffer().write(payload))
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = {
                clockCalls.incrementAndGet()
                nowMs.addAndGet(150L)
            }
        )

        val result = downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile
            ),
            onHeaders = { headersCaptured.add(it) },
            onProgress = { progress ->
                progressUpdates.add(progress)
                emissionTimesMs.add(nowMs.get())
            }
        )

        val recorded = server.takeRequest()
        assertNull(recorded.getHeader("Range"))
        assertNull(recorded.getHeader("If-Range"))
        assertArrayEquals(payload, stagingFile.readBytes())
        assertEquals(payload.size.toLong(), result.totalBytes)
        assertEquals("\"etag-v1\"", result.eTag)
        assertEquals("Wed, 25 Dec 2026 10:00:00 GMT", result.lastModified)

        assertEquals(1, headersCaptured.size)
        assertEquals("\"etag-v1\"", headersCaptured.single().eTag)
        assertEquals("Wed, 25 Dec 2026 10:00:00 GMT", headersCaptured.single().lastModified)
        assertEquals(payload.size.toLong(), headersCaptured.single().totalBytes)

        assertTrue(progressUpdates.size >= 2)
        assertEquals(payload.size.toLong(), progressUpdates.last().downloadedBytes)
        assertEquals(payload.size.toLong(), progressUpdates.last().totalBytes)
        assertTrue(progressUpdates.last().speedBytesPerSec > 0L)
        // Intermediate emissions must respect the 500 ms throttle interval regardless of TCP chunking.
        for (i in 1 until emissionTimesMs.size - 1) {
            val delta = emissionTimesMs[i] - emissionTimesMs[i - 1]
            assertTrue(delta >= 500L, "Expected >= 500 ms between throttled emits, got $delta ms")
        }
        val readChecks = (clockCalls.get() - 1L).coerceAtLeast(1L)
        assertTrue(
            progressUpdates.size.toLong() <= (readChecks / 4L) + 1L,
            "Expected throttled progress updates (${progressUpdates.size}) for $readChecks read checks"
        )
    }

    @Test
    fun `resume sends identity encoding Range and If-Range ETag and appends 206 byte for byte`() = runTest {
        val fullPayload = ByteArray(150 * 1024) { index -> ((index * 31) % 256).toByte() }
        val splitOffset = 64 * 1024 + 123
        val stagingFile = tempDir.resolve("resume.part").toFile()
        stagingFile.writeBytes(fullPayload.copyOfRange(0, splitOffset))

        val remaining = fullPayload.copyOfRange(splitOffset, fullPayload.size)
        server.enqueue(
            MockResponse()
                .setResponseCode(206)
                .setHeader("Content-Range", "bytes $splitOffset-${fullPayload.size - 1}/${fullPayload.size}")
                .setHeader("ETag", "\"etag-v1\"")
                .setBody(Buffer().write(remaining))
        )

        val progressUpdates = mutableListOf<DownloadProgress>()
        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::nanoTime
        )

        val result = downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile,
                eTag = "\"etag-v1\"",
                lastModified = "Wed, 25 Dec 2026 10:00:00 GMT"
            ),
            onProgress = { progressUpdates.add(it) }
        )

        val recorded = server.takeRequest()
        assertEquals("identity", recorded.getHeader("Accept-Encoding"))
        assertEquals("bytes=$splitOffset-", recorded.getHeader("Range"))
        assertEquals("\"etag-v1\"", recorded.getHeader("If-Range"))
        assertArrayEquals(fullPayload, stagingFile.readBytes())
        assertEquals(fullPayload.size.toLong(), result.totalBytes)
        assertEquals(fullPayload.size.toLong(), progressUpdates.last().downloadedBytes)
        assertEquals(fullPayload.size.toLong(), progressUpdates.last().totalBytes)
    }

    @Test
    fun `resume falls back to Last-Modified for If-Range when ETag is absent or weak`() = runTest {
        val fullPayload = "0123456789abcdef".toByteArray()
        val stagingFile = tempDir.resolve("last-mod.part").toFile()
        stagingFile.writeBytes(fullPayload.copyOfRange(0, 6))

        server.enqueue(
            MockResponse()
                .setResponseCode(206)
                .setHeader("Content-Range", "bytes 6-15/16")
                .setBody(Buffer().write(fullPayload.copyOfRange(6, 16)))
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile,
                eTag = "W/\"weak\"",
                lastModified = "Wed, 25 Dec 2026 10:00:00 GMT"
            )
        )

        val recorded = server.takeRequest()
        assertEquals("bytes=6-", recorded.getHeader("Range"))
        assertEquals("Wed, 25 Dec 2026 10:00:00 GMT", recorded.getHeader("If-Range"))
        assertArrayEquals(fullPayload, stagingFile.readBytes())
    }

    @Test
    fun `200 OK on ranged request truncates existing part file and rewrites from byte 0`() = runTest {
        val stalePrefix = "STALE_CORRUPT_DATA_PREFIX".toByteArray()
        val freshPayload = "FRESH_SERVER_CONTENT_12345".toByteArray()
        val stagingFile = tempDir.resolve("ignored-range.part").toFile()
        stagingFile.writeBytes(stalePrefix)

        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setHeader("ETag", "\"etag-v2\"")
                .setBody(Buffer().write(freshPayload))
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        val result = downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile,
                eTag = "\"etag-v1\""
            )
        )

        assertEquals("bytes=${stalePrefix.size}-", server.takeRequest().getHeader("Range"))
        assertArrayEquals(freshPayload, stagingFile.readBytes())
        assertEquals(freshPayload.size.toLong(), result.totalBytes)
        assertEquals("\"etag-v2\"", result.eTag)
    }

    @Test
    fun `200 OK on ranged request reports startOffset 0 in onHeaders`() = runTest {
        val stagingFile = tempDir.resolve("offset-reset.part").toFile()
        stagingFile.writeBytes("OLD_PARTIAL".toByteArray())
        val freshPayload = "NEW_FULL_BODY".toByteArray()
        val capturedHeaders = mutableListOf<ResumeHeaders>()

        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setHeader("ETag", "\"etag-new\"")
                .setBody(Buffer().write(freshPayload))
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile,
                eTag = "\"etag-old\""
            ),
            onHeaders = { capturedHeaders.add(it) }
        )

        assertEquals(1, capturedHeaders.size)
        assertEquals(0L, capturedHeaders.single().startOffset)
        assertEquals(freshPayload.size.toLong(), capturedHeaders.single().totalBytes)
    }

    @Test
    fun `416 Range Not Satisfiable resets part file and retries exactly once from byte 0`() = runTest {
        val fullPayload = "RECOVERED_AFTER_416_PAYLOAD".toByteArray()
        val stagingFile = tempDir.resolve("stale-416.part").toFile()
        stagingFile.writeBytes(ByteArray(999) { 0x42 })

        server.enqueue(MockResponse().setResponseCode(416))
        server.enqueue(
            MockResponse()
                .setResponseCode(200)
                .setHeader("ETag", "\"etag-fresh\"")
                .setBody(Buffer().write(fullPayload))
        )

        val headersHistory = mutableListOf<ResumeHeaders>()
        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        val result = downloader.download(
            request = DownloadRequest(
                url = TRUSTED_URL,
                stagingFile = stagingFile,
                eTag = "\"etag-stale\""
            ),
            onHeaders = { headersHistory.add(it) }
        )

        val firstRequest = server.takeRequest()
        val retryRequest = server.takeRequest()
        assertEquals("bytes=999-", firstRequest.getHeader("Range"))
        assertEquals("\"etag-stale\"", firstRequest.getHeader("If-Range"))
        assertNull(retryRequest.getHeader("Range"))
        assertNull(retryRequest.getHeader("If-Range"))
        assertEquals(2, server.requestCount)
        assertArrayEquals(fullPayload, stagingFile.readBytes())
        assertEquals("\"etag-fresh\"", result.eTag)
        assertEquals(null, headersHistory.first().eTag)
        assertEquals("\"etag-fresh\"", headersHistory.last().eTag)
    }

    @Test
    fun `repeated 416 Range Not Satisfiable fails with Chinese message after single retry`() = runTest {
        val stagingFile = tempDir.resolve("double-416.part").toFile()
        stagingFile.writeBytes(ByteArray(128) { 0x11 })

        server.enqueue(MockResponse().setResponseCode(416))
        server.enqueue(MockResponse().setResponseCode(416))

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        val failure = assertThrows(HttpStatusException::class.java) {
            kotlinx.coroutines.runBlocking {
                downloader.download(
                    request = DownloadRequest(
                        url = TRUSTED_URL,
                        stagingFile = stagingFile
                    )
                )
            }
        }

        assertEquals(416, failure.statusCode)
        assertTrue(failure.message.orEmpty().contains("HTTP 416"))
        assertEquals(2, server.requestCount)
    }

    @Test
    fun `302 redirect fails immediately without following redirect or corrupting part file`() = runTest {
        val existingBytes = "KEEP_ME_INTACT".toByteArray()
        val stagingFile = tempDir.resolve("redirect.part").toFile()
        stagingFile.writeBytes(existingBytes)

        server.enqueue(
            MockResponse()
                .setResponseCode(302)
                .setHeader("Location", "https://evil.example/payload.mp4")
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        val failure = assertThrows(RedirectRejectedException::class.java) {
            kotlinx.coroutines.runBlocking {
                downloader.download(
                    request = DownloadRequest(
                        url = TRUSTED_URL,
                        stagingFile = stagingFile
                    )
                )
            }
        }

        assertEquals(302, failure.statusCode)
        assertTrue(failure.message.orEmpty().contains("重定向"))
        assertEquals(1, server.requestCount)
        assertArrayEquals(existingBytes, stagingFile.readBytes())
    }

    @ParameterizedTest
    @ValueSource(
        strings = [
            "https://evil.example/video.mp4",
            "https://scgchc.com.evil.com/video.mp4",
            "https://fscgc.scgchc.com:8443/video.mp4",
            "ftp://fscgc.scgchc.com/video.mp4"
        ]
    )
    fun `untrusted URL fails immediately without sending request or modifying part file`(untrustedUrl: String) =
        runTest {
            val existingBytes = "UNCHANGED".toByteArray()
            val stagingFile = tempDir.resolve("untrusted.part").toFile()
            stagingFile.writeBytes(existingBytes)

            val downloader = ResumableHttpDownloader(
                okHttpClient = buildRoutedClient(),
                nowMs = System::currentTimeMillis
            )
            val failure = assertThrows(UntrustedUrlException::class.java) {
                kotlinx.coroutines.runBlocking {
                    downloader.download(
                        request = DownloadRequest(
                            url = untrustedUrl,
                            stagingFile = stagingFile
                        )
                    )
                }
            }

            assertEquals("不受信任的媒体地址", failure.message)
            assertEquals(0, server.requestCount)
            assertArrayEquals(existingBytes, stagingFile.readBytes())
        }

    @Test
    fun `mismatched Content-Range start on 206 fails without appending corrupt bytes`() = runTest {
        val existingBytes = "0123456789".toByteArray()
        val stagingFile = tempDir.resolve("bad-range.part").toFile()
        stagingFile.writeBytes(existingBytes)

        server.enqueue(
            MockResponse()
                .setResponseCode(206)
                .setHeader("Content-Range", "bytes 0-19/20")
                .setBody("0123456789abcdefghij")
        )

        val downloader = ResumableHttpDownloader(
            okHttpClient = buildRoutedClient(),
            nowMs = System::currentTimeMillis
        )
        assertThrows(HttpStatusException::class.java) {
            kotlinx.coroutines.runBlocking {
                downloader.download(
                    request = DownloadRequest(
                        url = TRUSTED_URL,
                        stagingFile = stagingFile
                    )
                )
            }
        }

        assertArrayEquals(existingBytes, stagingFile.readBytes())
    }

    @Test
    fun `mid-stream cancellation converts OkHttp IOException to CancellationException`() =
        kotlinx.coroutines.runBlocking {
            val stagingFile = tempDir.resolve("cancel-mid-stream.part").toFile()
            val readEntered = CompletableDeferred<Unit>()
            val callCanceled = AtomicBoolean(false)

            val blockingClient = OkHttpClient.Builder()
                .followRedirects(false)
                .followSslRedirects(false)
                .addInterceptor(
                    Interceptor { chain ->
                        val call = chain.call()
                        val blockingStream = object : java.io.InputStream() {
                            override fun read(): Int {
                                val single = ByteArray(1)
                                return if (read(single, 0, 1) == -1) -1 else single[0].toInt() and 0xFF
                            }

                            override fun read(b: ByteArray, off: Int, len: Int): Int {
                                readEntered.complete(Unit)
                                val deadlineNanos = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
                                while (!call.isCanceled() && System.nanoTime() < deadlineNanos) {
                                    Thread.sleep(5)
                                }
                                callCanceled.set(call.isCanceled())
                                throw IOException("Canceled")
                            }
                        }

                        val body = object : okhttp3.ResponseBody() {
                            override fun contentType() = "video/mp4".toMediaType()
                            override fun contentLength() = 1024L
                            override fun source(): BufferedSource = blockingStream.source().buffer()
                        }

                        Response.Builder()
                            .request(chain.request())
                            .protocol(Protocol.HTTP_1_1)
                            .code(200)
                            .message("OK")
                            .body(body)
                            .build()
                    }
                )
                .build()

            val downloader = ResumableHttpDownloader(
                okHttpClient = blockingClient,
                nowMs = System::currentTimeMillis
            )
            var capturedFailure: Throwable? = null
            val job = async(Dispatchers.Default) {
                try {
                    downloader.download(
                        request = DownloadRequest(
                            url = TRUSTED_URL,
                            stagingFile = stagingFile
                        )
                    )
                } catch (throwable: Throwable) {
                    capturedFailure = throwable
                    throw throwable
                }
            }

            readEntered.await()
            job.cancel()
            job.join()

            assertTrue(callCanceled.get(), "Expected OkHttp call.cancel() to be invoked")
            assertTrue(
                capturedFailure is CancellationException,
                "Expected CancellationException on mid-stream cancel, got $capturedFailure"
            )
        }

    private fun buildRoutedClient(): OkHttpClient = OkHttpClient.Builder()
        .followRedirects(false)
        .followSslRedirects(false)
        .addInterceptor { chain ->
            val redirected = chain.request().newBuilder()
                .url(server.url(chain.request().url.encodedPath))
                .build()
            chain.proceed(redirected)
        }
        .build()

    private companion object {
        const val TRUSTED_URL = "https://fscgc.scgchc.com/episode-1.mp4"
    }
}
