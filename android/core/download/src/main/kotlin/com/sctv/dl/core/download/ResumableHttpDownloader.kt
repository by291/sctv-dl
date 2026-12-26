package com.sctv.dl.core.download

import com.sctv.dl.core.data.di.MediaOkHttp
import com.sctv.dl.core.data.network.isTrustedMediaUrl
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.Call
import okhttp3.Callback
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response

/**
 * Input parameters for a single resumable HTTP MP4 transfer.
 */
data class DownloadRequest(
    val url: String,
    val stagingFile: File,
    val eTag: String? = null,
    val lastModified: String? = null,
    val totalBytesHint: Long = -1L,
)

/**
 * HTTP validator headers and resolved content length captured from a download response.
 */
data class ResumeHeaders(
    val eTag: String?,
    val lastModified: String?,
    val totalBytes: Long,
    val startOffset: Long = 0L,
)

/**
 * Throttled byte progress and smoothed transfer speed emitted during streaming.
 */
data class DownloadProgress(
    val downloadedBytes: Long,
    val totalBytes: Long,
    val speedBytesPerSec: Long,
)

/**
 * Metadata returned once the staging `.part` file has been streamed completely.
 */
data class DownloadResult(
    val file: File,
    val totalBytes: Long,
    val eTag: String?,
    val lastModified: String?,
)

/**
 * Base failure type for deterministic HTTP and validation errors during MP4 downloads.
 */
sealed class DownloadException(
    message: String,
    cause: Throwable? = null,
) : IOException(message, cause)

/**
 * Raised when a download target fails the upstream media origin allowlist check.
 */
class UntrustedUrlException(
    val url: String,
) : DownloadException("Untrusted media URL rejected")

/**
 * Raised when an upstream server responds with any `3xx` redirect.
 *
 * Redirects are never followed automatically so requests cannot leave allowlisted origins.
 */
class RedirectRejectedException(
    val statusCode: Int,
    val location: String?,
) : DownloadException("HTTP redirect $statusCode rejected")

/**
 * Raised when an upstream server responds with an unexpected or unrecoverable HTTP status.
 */
class HttpStatusException(
    val statusCode: Int,
    message: String,
) : DownloadException("HTTP $statusCode: $message")

/**
 * Streaming HTTP downloader with safe `Range` / `If-Range` resume semantics.
 *
 * Safety and resilience guarantees:
 * - Rejects untrusted URLs before opening any socket or touching the staging `.part` file.
 * - Disables redirect following and fails immediately on `3xx` responses.
 * - Streams directly to disk using a 64 KiB buffer so memory usage stays constant regardless of
 *   video size.
 * - Validates `Content-Range` on `206 Partial Content` before appending, truncates and rewrites
 *   cleanly on `200 OK`, and resets + retries once from byte 0 on `416 Range Not Satisfiable`.
 * - Throttles progress callbacks to ~500 ms intervals with exponentially smoothed byte/sec speed.
 */
@Singleton
class ResumableHttpDownloader internal constructor(
    private val okHttpClient: OkHttpClient,
    private val nowMs: () -> Long = System::currentTimeMillis,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {

    @Inject
    constructor(
        @MediaOkHttp okHttpClient: OkHttpClient,
    ) : this(
        okHttpClient = okHttpClient,
        nowMs = System::currentTimeMillis,
        ioDispatcher = Dispatchers.IO,
    )

    private val strictClient: OkHttpClient = okHttpClient.newBuilder()
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

    /**
     * Streams [request] into [DownloadRequest.stagingFile], resuming from the existing file size
     * when non-empty and validated by the server.
     */
    suspend fun download(
        request: DownloadRequest,
        onHeaders: suspend (ResumeHeaders) -> Unit = {},
        onProgress: suspend (DownloadProgress) -> Unit = {},
    ): DownloadResult {
        if (!isTrustedMediaUrl(request.url)) {
            throw UntrustedUrlException(request.url)
        }

        withContext(ioDispatcher) {
            request.stagingFile.parentFile?.mkdirs()
        }

        var retriedAfterRangeReset = false
        var currentETag = request.eTag
        var currentLastModified = request.lastModified

        while (true) {
            currentCoroutineContext().ensureActive()

            val existingOffset = withContext(ioDispatcher) {
                if (request.stagingFile.exists()) request.stagingFile.length() else 0L
            }
            val httpRequest = buildHttpRequest(
                url = request.url,
                offset = existingOffset,
                eTag = currentETag,
                lastModified = currentLastModified,
            )

            val call = strictClient.newCall(httpRequest)
            val response = try {
                executeCancellable(call)
            } catch (error: IOException) {
                // Convert OkHttp cancellation failures into coroutine cancellation.
                currentCoroutineContext().ensureActive()
                throw error
            }

            val outcome = response.use { activeResponse ->
                handleResponse(
                    response = activeResponse,
                    call = call,
                    stagingFile = request.stagingFile,
                    requestedOffset = existingOffset,
                    previousETag = currentETag,
                    previousLastModified = currentLastModified,
                    canRetryRangeReset = existingOffset > 0L && !retriedAfterRangeReset,
                    onHeaders = onHeaders,
                    onProgress = onProgress,
                )
            }

            when (outcome) {
                is AttemptOutcome.Completed -> return outcome.result
                AttemptOutcome.ResetAndRetry -> {
                    retriedAfterRangeReset = true
                    currentETag = null
                    currentLastModified = null
                    withContext(ioDispatcher) {
                        request.stagingFile.delete()
                    }
                    // Clear persisted validators immediately so a failed retry restarts cleanly.
                    onHeaders(
                        ResumeHeaders(
                            eTag = null,
                            lastModified = null,
                            totalBytes = -1L,
                            startOffset = 0L,
                        ),
                    )
                    onProgress(DownloadProgress(downloadedBytes = 0L, totalBytes = -1L, speedBytesPerSec = 0L))
                }
            }
        }
    }

    private fun buildHttpRequest(
        url: String,
        offset: Long,
        eTag: String?,
        lastModified: String?,
    ): Request = Request.Builder()
        .url(url)
        .apply {
            if (offset > 0L) {
                header(HEADER_RANGE, "bytes=$offset-")
                val ifRangeValidator = selectIfRangeValidator(eTag, lastModified)
                if (ifRangeValidator != null) {
                    header(HEADER_IF_RANGE, ifRangeValidator)
                }
            }
        }
        .build()

    /**
     * Selects a validator suitable for `If-Range`, skipping weak ETags because RFC 9110 forbids
     * them in conditional range requests.
     */
    private fun selectIfRangeValidator(eTag: String?, lastModified: String?): String? {
        val strongETag = eTag?.trim()?.takeIf { it.isNotEmpty() && !it.startsWith(WEAK_ETAG_PREFIX) }
        if (strongETag != null) {
            return strongETag
        }

        return lastModified?.trim()?.takeIf { it.isNotEmpty() }
    }

    private suspend fun handleResponse(
        response: Response,
        call: Call,
        stagingFile: File,
        requestedOffset: Long,
        previousETag: String?,
        previousLastModified: String?,
        canRetryRangeReset: Boolean,
        onHeaders: suspend (ResumeHeaders) -> Unit,
        onProgress: suspend (DownloadProgress) -> Unit,
    ): AttemptOutcome {
        val code = response.code

        if (code in 300..399) {
            throw RedirectRejectedException(
                statusCode = code,
                location = response.header(HEADER_LOCATION),
            )
        }

        if (code == HTTP_RANGE_NOT_SATISFIABLE) {
            if (canRetryRangeReset) {
                return AttemptOutcome.ResetAndRetry
            }
            throw HttpStatusException(code, "Range not satisfiable")
        }

        val body = response.body
        val append: Boolean
        val startOffset: Long
        val knownTotalBytes: Long

        when (code) {
            HttpURLConnection.HTTP_PARTIAL -> {
                if (requestedOffset <= 0L) {
                    throw HttpStatusException(code, "Unexpected 206 response without Range offset")
                }
                knownTotalBytes = parsePartialTotalBytes(
                    contentRangeHeader = response.header(HEADER_CONTENT_RANGE),
                    expectedOffset = requestedOffset,
                    contentLength = body.contentLength(),
                )
                append = true
                startOffset = requestedOffset
            }

            HttpURLConnection.HTTP_OK -> {
                // Server ignored Range or If-Range failed; truncate and rewrite cleanly from 0.
                append = false
                startOffset = 0L
                knownTotalBytes = body.contentLength()
            }

            else -> {
                val detail = response.message.ifBlank { "Unexpected response status" }
                throw HttpStatusException(code, detail)
            }
        }

        val resolvedETag = response.header(HEADER_ETAG) ?: if (append) previousETag else null
        val resolvedLastModified = response.header(HEADER_LAST_MODIFIED)
            ?: if (append) previousLastModified else null

        onHeaders(
            ResumeHeaders(
                eTag = resolvedETag,
                lastModified = resolvedLastModified,
                totalBytes = knownTotalBytes,
                startOffset = startOffset,
            ),
        )

        val finalDownloadedBytes = streamBodyToFile(
            call = call,
            response = response,
            stagingFile = stagingFile,
            append = append,
            startOffset = startOffset,
            knownTotalBytes = knownTotalBytes,
            onProgress = onProgress,
        )

        if (knownTotalBytes >= 0L && finalDownloadedBytes != knownTotalBytes) {
            throw IOException(
                "Incomplete download: expected $knownTotalBytes bytes, got $finalDownloadedBytes",
            )
        }

        val resolvedTotalBytes = if (knownTotalBytes >= 0L) knownTotalBytes else finalDownloadedBytes
        return AttemptOutcome.Completed(
            DownloadResult(
                file = stagingFile,
                totalBytes = resolvedTotalBytes,
                eTag = resolvedETag,
                lastModified = resolvedLastModified,
            ),
        )
    }

    private fun parsePartialTotalBytes(
        contentRangeHeader: String?,
        expectedOffset: Long,
        contentLength: Long,
    ): Long {
        if (contentRangeHeader.isNullOrBlank()) {
            return if (contentLength >= 0L) expectedOffset + contentLength else -1L
        }

        val match = CONTENT_RANGE_PATTERN.matchEntire(contentRangeHeader.trim())
            ?: throw HttpStatusException(
                HttpURLConnection.HTTP_PARTIAL,
                "Invalid Content-Range header: $contentRangeHeader",
            )

        val rangeStart = match.groupValues[1].toLongOrNull()
        val rangeEnd = match.groupValues[2].toLongOrNull()
        val rangeTotal = match.groupValues[3].takeIf { it != "*" }?.toLongOrNull() ?: -1L

        if (rangeStart != expectedOffset || rangeEnd == null || rangeEnd < rangeStart) {
            throw HttpStatusException(
                HttpURLConnection.HTTP_PARTIAL,
                "Mismatched Content-Range header: $contentRangeHeader (expected start $expectedOffset)",
            )
        }

        return when {
            rangeTotal >= 0L -> rangeTotal
            contentLength >= 0L -> expectedOffset + contentLength
            else -> -1L
        }
    }

    private suspend fun streamBodyToFile(
        call: Call,
        response: Response,
        stagingFile: File,
        append: Boolean,
        startOffset: Long,
        knownTotalBytes: Long,
        onProgress: suspend (DownloadProgress) -> Unit,
    ): Long = coroutineScope {
        // Cancel the underlying socket as soon as coroutine cancellation is requested so blocking
        // reads unblock immediately rather than waiting for invokeOnCompletion after body exit.
        val streamCompleted = AtomicBoolean(false)
        val cancelWatcher = launch(start = CoroutineStart.UNDISPATCHED) {
            try {
                awaitCancellation()
            } finally {
                if (!streamCompleted.get()) {
                    call.cancel()
                }
            }
        }

        try {
            withContext(ioDispatcher) {
                try {
                    val buffer = ByteArray(BUFFER_SIZE_BYTES)
                    var downloadedBytes = startOffset
                    var lastEmitMs = nowMs()
                    var lastSampleMs = lastEmitMs
                    var lastSampleBytes = startOffset
                    var lastEmitBytes = startOffset
                    var smoothedSpeed = 0L
                    var emittedAny = false

                    response.body.byteStream().use { input ->
                        FileOutputStream(stagingFile, append).use { output ->
                            while (true) {
                                currentCoroutineContext().ensureActive()

                                val bytesRead = input.read(buffer)
                                if (bytesRead == -1) {
                                    break
                                }

                                if (bytesRead == 0) {
                                    continue
                                }

                                output.write(buffer, 0, bytesRead)
                                downloadedBytes += bytesRead

                                val currentMs = nowMs()
                                val elapsedSinceEmitMs = currentMs - lastEmitMs
                                if (elapsedSinceEmitMs >= PROGRESS_INTERVAL_MS) {
                                    smoothedSpeed = computeSmoothedSpeed(
                                        previousSpeed = smoothedSpeed,
                                        deltaBytes = downloadedBytes - lastSampleBytes,
                                        elapsedMs = currentMs - lastSampleMs,
                                    )
                                    lastEmitMs = currentMs
                                    lastSampleMs = currentMs
                                    lastSampleBytes = downloadedBytes
                                    lastEmitBytes = downloadedBytes
                                    emittedAny = true

                                    onProgress(
                                        DownloadProgress(
                                            downloadedBytes = downloadedBytes,
                                            totalBytes = knownTotalBytes,
                                            speedBytesPerSec = smoothedSpeed,
                                        ),
                                    )
                                }
                            }

                            output.flush()
                        }
                    }

                    if (!emittedAny || downloadedBytes != lastEmitBytes) {
                        val endMs = nowMs()
                        smoothedSpeed = computeSmoothedSpeed(
                            previousSpeed = smoothedSpeed,
                            deltaBytes = downloadedBytes - lastSampleBytes,
                            elapsedMs = endMs - lastSampleMs,
                        )
                        val finalTotal = if (knownTotalBytes >= 0L) knownTotalBytes else downloadedBytes
                        onProgress(
                            DownloadProgress(
                                downloadedBytes = downloadedBytes,
                                totalBytes = finalTotal,
                                speedBytesPerSec = smoothedSpeed,
                            ),
                        )
                    }

                    downloadedBytes
                } catch (error: IOException) {
                    // OkHttp's call.cancel() unblocks socket reads by throwing IOException; rethrow as
                    // CancellationException when the coroutine itself was cancelled.
                    currentCoroutineContext().ensureActive()
                    throw error
                }
            }
        } finally {
            streamCompleted.set(true)
            cancelWatcher.cancel()
        }
    }

    private fun computeSmoothedSpeed(
        previousSpeed: Long,
        deltaBytes: Long,
        elapsedMs: Long,
    ): Long {
        if (elapsedMs <= 0L || deltaBytes <= 0L) {
            return previousSpeed
        }

        val instantSpeed = (deltaBytes * 1_000L) / elapsedMs
        return if (previousSpeed == 0L) {
            instantSpeed
        } else {
            ((previousSpeed * 7L) + (instantSpeed * 3L)) / 10L
        }
    }

    private suspend fun executeCancellable(call: Call): Response =
        suspendCancellableCoroutine { continuation ->
            continuation.invokeOnCancellation {
                call.cancel()
            }

            call.enqueue(
                object : Callback {
                    override fun onFailure(call: Call, e: IOException) {
                        if (continuation.isActive) {
                            continuation.resumeWithException(e)
                        }
                    }

                    override fun onResponse(call: Call, response: Response) {
                        if (continuation.isActive) {
                            continuation.resume(response) { _, value, _ ->
                                value.close()
                            }
                        } else {
                            response.close()
                        }
                    }
                },
            )
        }

    private sealed interface AttemptOutcome {
        data class Completed(val result: DownloadResult) : AttemptOutcome
        data object ResetAndRetry : AttemptOutcome
    }

    private companion object {
        const val BUFFER_SIZE_BYTES = 64 * 1024
        const val PROGRESS_INTERVAL_MS = 500L
        const val HTTP_RANGE_NOT_SATISFIABLE = 416
        const val HEADER_RANGE = "Range"
        const val HEADER_IF_RANGE = "If-Range"
        const val HEADER_ETAG = "ETag"
        const val HEADER_LAST_MODIFIED = "Last-Modified"
        const val HEADER_LOCATION = "Location"
        const val HEADER_CONTENT_RANGE = "Content-Range"
        const val WEAK_ETAG_PREFIX = "W/"

        val CONTENT_RANGE_PATTERN = Regex("^bytes\\s+(\\d+)-(\\d+)/(\\d+|\\*)$", RegexOption.IGNORE_CASE)
    }
}
