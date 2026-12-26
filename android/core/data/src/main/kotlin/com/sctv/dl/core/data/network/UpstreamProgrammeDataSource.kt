package com.sctv.dl.core.data.network

import com.sctv.dl.core.data.di.BaseOkHttp
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import java.net.URLEncoder
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.coroutines.executeAsync

/**
 * Low-level HTTP data source talking directly to the upstream SCTV metadata API (`gw.scgchc.com`).
 */
interface UpstreamProgrammeDataSource {

    /** Fetches and normalizes the programme catalogue (`page=0&size=100`). */
    suspend fun fetchProgrammes(): List<Programme>

    /** Fetches and normalizes all broadcast editions for [programmeId] in upstream order. */
    suspend fun fetchDates(programmeId: String): List<BroadcastDate>

    /** Fetches and normalizes all clips/episodes for [programmeId] and [dateId]. */
    suspend fun fetchContents(programmeId: String, dateId: String): List<ProgrammeContent>
}

/**
 * OkHttp 5 coroutine-backed [UpstreamProgrammeDataSource] replacing Ktor with zero redundant
 * client abstraction layers.
 *
 * Security & reliability invariants:
 * - Entity IDs are validated via [validateEntityId] before URL assembly.
 * - Redirects remain disabled on the shared `@BaseOkHttp` client and any `3xx` status fails loudly.
 * - Every request enforces both coroutine `withTimeout` and OkHttp call timeout budgets.
 * - Response bodies are streamed with a strict byte cap ([maxBodyBytes]) before strict UTF-8
 *   decoding so abusive payloads cannot trigger OOM.
 */
@Singleton
class OkHttpUpstreamProgrammeDataSource internal constructor(
    private val okHttpClient: OkHttpClient,
    origin: String = UPSTREAM_API_ORIGIN,
    private val maxBodyBytes: Int = MAXIMUM_METADATA_BODY_BYTES,
    private val requestTimeoutMs: Long = DEFAULT_REQUEST_TIMEOUT_MS,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : UpstreamProgrammeDataSource {

    @Inject
    constructor(
        @BaseOkHttp okHttpClient: OkHttpClient,
    ) : this(
        okHttpClient = okHttpClient,
        origin = UPSTREAM_API_ORIGIN,
        maxBodyBytes = MAXIMUM_METADATA_BODY_BYTES,
        requestTimeoutMs = DEFAULT_REQUEST_TIMEOUT_MS,
        ioDispatcher = Dispatchers.IO,
    )

    private val normalizedOrigin: String = origin.trimEnd('/')

    init {
        require(maxBodyBytes >= 1) { "maxBodyBytes must be a positive integer" }
        require(requestTimeoutMs > 0L) { "requestTimeoutMs must be positive" }
    }

    override suspend fun fetchProgrammes(): List<Programme> {
        val body = requestJsonText("/app/v1/programs?page=0&size=$PROGRAMMES_PAGE_SIZE")
        return UpstreamEnvelopeParser.parseProgrammes(UpstreamEnvelopeParser.parseEnvelope(body))
    }

    override suspend fun fetchDates(programmeId: String): List<BroadcastDate> {
        val safeProgrammeId = validateEntityId(programmeId)
        val encodedId = encodePathSegment(safeProgrammeId)
        val body = requestJsonText("/app/v1/programs/$encodedId/dates/list")
        return UpstreamEnvelopeParser.parseDates(UpstreamEnvelopeParser.parseEnvelope(body))
    }

    override suspend fun fetchContents(programmeId: String, dateId: String): List<ProgrammeContent> {
        val safeProgrammeId = validateEntityId(programmeId)
        val safeDateId = validateEntityId(dateId)
        val encodedProgrammeId = encodePathSegment(safeProgrammeId)
        val encodedDateId = encodePathSegment(safeDateId)
        val body = requestJsonText(
            "/app/v1/programs/$encodedProgrammeId/dates/$encodedDateId/contents/list",
        )
        return UpstreamEnvelopeParser.parseContents(UpstreamEnvelopeParser.parseEnvelope(body))
    }

    private suspend fun requestJsonText(path: String): String {
        val request = Request.Builder()
            .url("$normalizedOrigin$path")
            .get()
            .header("Accept", "application/json")
            .build()

        return try {
            val call = okHttpClient.newCall(request)
            call.timeout().timeout(requestTimeoutMs, TimeUnit.MILLISECONDS)

            call.executeAsync().use { response ->
                validateMetadataResponse(response)
                withContext(ioDispatcher) {
                    readBoundedUtf8Body(response.body.byteStream())
                }
            }
        } catch (failure: ProgrammeFailure) {
            throw failure
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (timeout: SocketTimeoutException) {
            throw ProgrammeFailure(ProgrammeFailureKind.TIMEOUT, "上游请求超时", cause = timeout)
        } catch (interrupted: InterruptedIOException) {
            throw ProgrammeFailure(ProgrammeFailureKind.TIMEOUT, "上游请求超时", cause = interrupted)
        } catch (ioError: IOException) {
            throw ProgrammeFailure(ProgrammeFailureKind.NETWORK, "上游网络连接失败", cause = ioError)
        }
    }

    private fun validateMetadataResponse(response: okhttp3.Response) {
        val statusCode = response.code

        if (statusCode in HTTP_REDIRECT_RANGE) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.HTTP,
                message = "上游返回了不允许的重定向",
                httpStatus = statusCode,
            )
        }

        if (!response.isSuccessful) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.HTTP,
                message = "上游请求失败（HTTP $statusCode）",
                httpStatus = statusCode,
            )
        }

        if (response.body.contentLength() > maxBodyBytes) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.MALFORMED,
                message = "上游响应体积超过限制",
            )
        }
    }

    private suspend fun readBoundedUtf8Body(stream: InputStream): String {
        val buffer = ByteArray(STREAM_BUFFER_SIZE)
        val output = ByteArrayOutputStream()
        var totalBytes = 0

        stream.use { input ->
            while (true) {
                kotlinx.coroutines.currentCoroutineContext().ensureActive()
                val readCount = input.read(buffer)
                if (readCount == -1) {
                    break
                }

                totalBytes += readCount
                if (totalBytes > maxBodyBytes) {
                    throw ProgrammeFailure(
                        kind = ProgrammeFailureKind.MALFORMED,
                        message = "上游响应体积超过限制",
                    )
                }

                output.write(buffer, 0, readCount)
            }
        }

        return decodeStrictUtf8(output.toByteArray())
    }

    private fun decodeStrictUtf8(bytes: ByteArray): String {
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)

        return try {
            decoder.decode(ByteBuffer.wrap(bytes)).toString()
        } catch (error: CharacterCodingException) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.MALFORMED,
                message = "上游响应不是有效的 UTF-8 文本",
                cause = error,
            )
        }
    }

    private fun encodePathSegment(segment: String): String =
        URLEncoder.encode(segment, Charsets.UTF_8.name()).replace("+", "%20")

    private companion object {
        const val PROGRAMMES_PAGE_SIZE = 100
        const val STREAM_BUFFER_SIZE = 16 * 1024
        val HTTP_REDIRECT_RANGE = 300..399
    }
}
