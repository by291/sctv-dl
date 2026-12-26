package com.sctv.dl.core.media.download

import com.sctv.dl.core.data.di.MediaOkHttp
import com.sctv.dl.core.data.di.MonotonicClock
import com.sctv.dl.core.data.network.isTrustedMediaUrl
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Call
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.coroutines.executeAsync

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
 *
 * Non-[DownloadException] [IOException]s (for example socket resets or transient EOFs) are treated
 * as retryable transport errors by [DownloadQueueWorker], whereas subclasses of [DownloadException]
 * represent deterministic protocol or security rejections.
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
) : DownloadException("不受信任的媒体地址")

/**
 * Raised when an upstream server responds with any `3xx` redirect.
 *
 * Redirects are never followed automatically so requests cannot leave allowlisted origins.
 */
class RedirectRejectedException(
    val statusCode: Int,
    val location: String?,
) : DownloadException("不支持的重定向响应（HTTP $statusCode）")

/**
 * Raised when an upstream server responds with an unexpected or unrecoverable HTTP status.
 */
class HttpStatusException(
    val statusCode: Int,
    val detail: String,
) : DownloadException("服务器返回异常状态（HTTP $statusCode）")

/**
 * Streaming HTTP downloader backed by OkHttp 5 `Call.executeAsync()` with safe `Range` / `If-Range`
 * resume semantics.
 *
 * Safety and resilience guarantees:
 * - Rejects untrusted URLs before opening any socket or touching the staging `.part` file.
 * - Relies on `@MediaOkHttp` (which disables redirect following) and additionally rejects any `3xx`
 *   response immediately so transfers can never leave allowlisted origins.
 * - Sends `Accept-Encoding: identity` on ranged requests so intermediaries cannot apply transparent
 *   compression that shifts byte offsets.
 * - Streams directly to disk using a 64 KiB buffer so memory usage stays constant regardless of
 *   video size, cancelling the underlying OkHttp [Call] immediately on coroutine cancellation.
 * - Validates `Content-Range` on `206 Partial Content` before appending, truncates and rewrites
 *   cleanly on `200 OK`, and resets + retries once from byte 0 on `416 Range Not Satisfiable`.
 * - Throttles progress callbacks to ~500 ms monotonic intervals with exponentially smoothed speed.
 */
@Singleton
class ResumableHttpDownloader internal constructor(
    private val okHttpClient: OkHttpClient,
    private val nowMs: () -> Long,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {

    @Inject
    constructor(
        @MediaOkHttp okHttpClient: OkHttpClient,
        monotonicClock: MonotonicClock,
    ) : this(
        okHttpClient = okHttpClient,
        nowMs = monotonicClock::elapsedMs,
        ioDispatcher = Dispatchers.IO,
    )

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

            val call = okHttpClient.newCall(httpRequest)
            val response = try {
                call.executeAsync()
            } catch (error: IOException) {
                // Convert OkHttp cancellation failures into cooperative coroutine cancellation.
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
                    resetStagingAndNotify(request.stagingFile, onHeaders, onProgress)
                }
            }
        }
    }

    private suspend fun resetStagingAndNotify(
        stagingFile: File,
        onHeaders: suspend (ResumeHeaders) -> Unit,
        onProgress: suspend (DownloadProgress) -> Unit,
    ) {
        withContext(ioDispatcher) {
            stagingFile.delete()
        }

        // Clear persisted validators immediately so a failed retry restarts cleanly from byte 0.
        onHeaders(
            ResumeHeaders(
                eTag = null,
                lastModified = null,
                totalBytes = -1L,
                startOffset = 0L,
            ),
        )
        onProgress(
            DownloadProgress(
                downloadedBytes = 0L,
                totalBytes = -1L,
                speedBytesPerSec = 0L,
            ),
        )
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
                // Prevent transparent compression on ranged byte transfers.
                header(HEADER_ACCEPT_ENCODING, ENCODING_IDENTITY)
                header(HEADER_RANGE, "bytes=$offset-")
                selectIfRangeValidator(eTag, lastModified)?.let { validator ->
                    header(HEADER_IF_RANGE, validator)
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
        val plan = resolveResponsePlan(
            response = response,
            requestedOffset = requestedOffset,
            canRetryRangeReset = canRetryRangeReset,
        ) ?: return AttemptOutcome.ResetAndRetry

        val resolvedETag = response.header(HEADER_ETAG) ?: if (plan.append) previousETag else null
        val resolvedLastModified = response.header(HEADER_LAST_MODIFIED)
            ?: if (plan.append) previousLastModified else null

        onHeaders(
            ResumeHeaders(
                eTag = resolvedETag,
                lastModified = resolvedLastModified,
                totalBytes = plan.knownTotalBytes,
                startOffset = plan.startOffset,
            ),
        )

        val finalDownloadedBytes = streamBodyToFile(
            call = call,
            response = response,
            stagingFile = stagingFile,
            append = plan.append,
            startOffset = plan.startOffset,
            knownTotalBytes = plan.knownTotalBytes,
            onProgress = onProgress,
        )

        if (plan.knownTotalBytes >= 0L && finalDownloadedBytes != plan.knownTotalBytes) {
            throw IOException(
                "下载未完整完成（已下载 $finalDownloadedBytes / ${plan.knownTotalBytes} 字节）",
            )
        }

        val resolvedTotalBytes = if (plan.knownTotalBytes >= 0L) {
            plan.knownTotalBytes
        } else {
            finalDownloadedBytes
        }

        return AttemptOutcome.Completed(
            DownloadResult(
                file = stagingFile,
                totalBytes = resolvedTotalBytes,
                eTag = resolvedETag,
                lastModified = resolvedLastModified,
            ),
        )
    }

    /**
     * Validates HTTP status and Range response semantics, returning `null` only when a `416`
     * should trigger a single reset-and-retry from byte 0.
     */
    private fun resolveResponsePlan(
        response: Response,
        requestedOffset: Long,
        canRetryRangeReset: Boolean,
    ): StreamPlan? {
        val code = response.code

        if (code in HTTP_REDIRECT_START..HTTP_REDIRECT_END) {
            throw RedirectRejectedException(
                statusCode = code,
                location = response.header(HEADER_LOCATION),
            )
        }

        if (code == HTTP_RANGE_NOT_SATISFIABLE) {
            if (canRetryRangeReset) {
                return null
            }
            throw HttpStatusException(code, "Range not satisfiable")
        }

        val contentLength = response.body.contentLength()
        return when (code) {
            HttpURLConnection.HTTP_PARTIAL -> {
                if (requestedOffset <= 0L) {
                    throw HttpStatusException(code, "Unexpected 206 response without Range offset")
                }
                val totalBytes = parsePartialTotalBytes(
                    contentRangeHeader = response.header(HEADER_CONTENT_RANGE),
                    expectedOffset = requestedOffset,
                    contentLength = contentLength,
                )
                StreamPlan(append = true, startOffset = requestedOffset, knownTotalBytes = totalBytes)
            }

            HttpURLConnection.HTTP_OK -> {
                // Server ignored Range or If-Range failed; truncate and rewrite cleanly from 0.
                StreamPlan(append = false, startOffset = 0L, knownTotalBytes = contentLength)
            }

            else -> {
                val detail = response.message.ifBlank { "Unexpected response status" }
                throw HttpStatusException(code, detail)
            }
        }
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
        // Cancel the underlying socket as soon as coroutine cancellation arrives so blocking
        // reads unblock immediately rather than waiting for post-body completion callbacks.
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
                copyStreamWithProgress(
                    response = response,
                    stagingFile = stagingFile,
                    append = append,
                    startOffset = startOffset,
                    knownTotalBytes = knownTotalBytes,
                    onProgress = onProgress,
                )
            }
        } finally {
            streamCompleted.set(true)
            cancelWatcher.cancel()
        }
    }

    private suspend fun copyStreamWithProgress(
        response: Response,
        stagingFile: File,
        append: Boolean,
        startOffset: Long,
        knownTotalBytes: Long,
        onProgress: suspend (DownloadProgress) -> Unit,
    ): Long = try {
        val meter = ProgressMeter(startOffset = startOffset, knownTotalBytes = knownTotalBytes)

        response.body.byteStream().use { input ->
            FileOutputStream(stagingFile, append).use { output ->
                pumpBytes(input = input, output = output, meter = meter, onProgress = onProgress)
                output.flush()
            }
        }

        meter.buildFinalProgress()?.let { onProgress(it) }
        meter.downloadedBytes
    } catch (error: IOException) {
        // OkHttp's call.cancel() unblocks socket reads by throwing IOException; rethrow as
        // CancellationException whenever the coroutine itself was cancelled.
        currentCoroutineContext().ensureActive()
        throw error
    }

    private suspend fun pumpBytes(
        input: java.io.InputStream,
        output: FileOutputStream,
        meter: ProgressMeter,
        onProgress: suspend (DownloadProgress) -> Unit,
    ) {
        val buffer = ByteArray(BUFFER_SIZE_BYTES)
        var reading = true
        while (reading) {
            currentCoroutineContext().ensureActive()

            val bytesRead = input.read(buffer)
            if (bytesRead == -1) {
                reading = false
            } else if (bytesRead > 0) {
                output.write(buffer, 0, bytesRead)
                meter.recordBytes(bytesRead)?.let { onProgress(it) }
            }
        }
    }

    /**
     * Tracks streamed byte count and exponentially smoothed speed for a single transfer,
     * emitting throttled [DownloadProgress] snapshots every [PROGRESS_INTERVAL_MS].
     */
    private inner class ProgressMeter(
        startOffset: Long,
        private val knownTotalBytes: Long,
    ) {
        var downloadedBytes: Long = startOffset
            private set

        private var lastEmitMs: Long = nowMs()
        private var lastSampleMs: Long = lastEmitMs
        private var lastSampleBytes: Long = startOffset
        private var lastEmitBytes: Long = startOffset
        private var smoothedSpeed: Long = 0L
        private var emittedAny: Boolean = false

        fun recordBytes(bytesRead: Int): DownloadProgress? {
            downloadedBytes += bytesRead
            val currentMs = nowMs()
            if (currentMs - lastEmitMs < PROGRESS_INTERVAL_MS) {
                return null
            }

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

            return DownloadProgress(
                downloadedBytes = downloadedBytes,
                totalBytes = knownTotalBytes,
                speedBytesPerSec = smoothedSpeed,
            )
        }

        fun buildFinalProgress(): DownloadProgress? {
            if (emittedAny && downloadedBytes == lastEmitBytes) {
                return null
            }

            val endMs = nowMs()
            smoothedSpeed = computeSmoothedSpeed(
                previousSpeed = smoothedSpeed,
                deltaBytes = downloadedBytes - lastSampleBytes,
                elapsedMs = endMs - lastSampleMs,
            )
            val finalTotal = if (knownTotalBytes >= 0L) knownTotalBytes else downloadedBytes
            return DownloadProgress(
                downloadedBytes = downloadedBytes,
                totalBytes = finalTotal,
                speedBytesPerSec = smoothedSpeed,
            )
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

    private data class StreamPlan(
        val append: Boolean,
        val startOffset: Long,
        val knownTotalBytes: Long,
    )

    private sealed interface AttemptOutcome {
        data class Completed(val result: DownloadResult) : AttemptOutcome
        data object ResetAndRetry : AttemptOutcome
    }

    private companion object {
        const val BUFFER_SIZE_BYTES = 64 * 1024
        const val PROGRESS_INTERVAL_MS = 500L
        const val HTTP_REDIRECT_START = 300
        const val HTTP_REDIRECT_END = 399
        const val HTTP_RANGE_NOT_SATISFIABLE = 416
        const val HEADER_ACCEPT_ENCODING = "Accept-Encoding"
        const val ENCODING_IDENTITY = "identity"
        const val HEADER_RANGE = "Range"
        const val HEADER_IF_RANGE = "If-Range"
        const val HEADER_ETAG = "ETag"
        const val HEADER_LAST_MODIFIED = "Last-Modified"
        const val HEADER_LOCATION = "Location"
        const val HEADER_CONTENT_RANGE = "Content-Range"
        const val WEAK_ETAG_PREFIX = "W/"

        val CONTENT_RANGE_PATTERN = Regex("""^bytes\s+(\d+)-(\d+)/(\d+|\*)$""", RegexOption.IGNORE_CASE)
    }
}
