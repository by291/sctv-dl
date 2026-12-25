package com.sctv.dl.core.network

import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.DEFAULT_REQUEST_TIMEOUT_MS
import com.sctv.dl.core.model.MAXIMUM_METADATA_BODY_BYTES
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import com.sctv.dl.core.model.UPSTREAM_API_ORIGIN
import com.sctv.dl.core.model.validateEntityId
import io.ktor.client.HttpClient
import io.ktor.client.network.sockets.ConnectTimeoutException
import io.ktor.client.network.sockets.SocketTimeoutException as KtorSocketTimeoutException
import io.ktor.client.plugins.HttpRequestTimeoutException
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.pluginOrNull
import io.ktor.client.plugins.timeout
import io.ktor.client.request.header
import io.ktor.client.request.prepareGet
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.readAvailable
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.SocketTimeoutException
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement

/**
 * Contract for fetching normalized SCTV programme catalogue, broadcast editions, and episode lists
 * from the upstream metadata service (`gw.scgchc.com`).
 */
interface UpstreamProgrammeDataSource {

    /**
     * Fetches and normalizes the programme catalogue (`page=0&size=100`).
     */
    suspend fun fetchProgrammes(): List<Programme>

    /**
     * Fetches and normalizes broadcast dates for [programmeId] in upstream order, preserving
     * duplicate calendar dates that correspond to distinct editions.
     */
    suspend fun fetchDates(programmeId: String): List<BroadcastDate>

    /**
     * Fetches and normalizes video items for the specified [programmeId] and [dateId] edition.
     */
    suspend fun fetchContents(programmeId: String, dateId: String): List<ProgrammeContent>
}

/**
 * Ktor-backed [UpstreamProgrammeDataSource] that shares the application's `@BaseOkHttp` client.
 *
 * Security and reliability invariants:
 * - Entity IDs are validated via [validateEntityId] before URL assembly.
 * - All 3xx redirect responses are rejected explicitly with [ProgrammeFailureKind.HTTP].
 * - Response bodies are capped at [maxBodyBytes] both via `Content-Length` pre-check and during
 *   streaming reads from [ByteReadChannel] before strict UTF-8 and JSON decoding.
 * - Timeouts map to [ProgrammeFailureKind.TIMEOUT] while genuine caller cancellations propagate.
 */
class KtorUpstreamProgrammeDataSource(
    private val httpClient: HttpClient,
    origin: String = UPSTREAM_API_ORIGIN,
    private val maxBodyBytes: Int = MAXIMUM_METADATA_BODY_BYTES,
    private val requestTimeoutMs: Long = DEFAULT_REQUEST_TIMEOUT_MS,
) : UpstreamProgrammeDataSource {

    private val normalizedOrigin: String = origin.trimEnd('/')

    init {
        require(maxBodyBytes >= 1) { "maxBodyBytes must be at least 1" }
        require(requestTimeoutMs > 0L) { "requestTimeoutMs must be positive" }
    }

    override suspend fun fetchProgrammes(): List<Programme> {
        val payload = requestJson("$normalizedOrigin/app/v1/programs?page=0&size=100")
        return UpstreamEnvelopeParser.parseProgrammes(UpstreamEnvelopeParser.parseEnvelope(payload))
    }

    override suspend fun fetchDates(programmeId: String): List<BroadcastDate> {
        val safeProgrammeId = validateEntityId(programmeId)
        val payload = requestJson("$normalizedOrigin/app/v1/programs/$safeProgrammeId/dates/list")
        return UpstreamEnvelopeParser.parseDates(UpstreamEnvelopeParser.parseEnvelope(payload))
    }

    override suspend fun fetchContents(
        programmeId: String,
        dateId: String,
    ): List<ProgrammeContent> {
        val safeProgrammeId = validateEntityId(programmeId)
        val safeDateId = validateEntityId(dateId)
        val payload = requestJson(
            "$normalizedOrigin/app/v1/programs/$safeProgrammeId/dates/$safeDateId/contents/list",
        )
        return UpstreamEnvelopeParser.parseContents(UpstreamEnvelopeParser.parseEnvelope(payload))
    }

    /**
     * Executes a non-redirecting, timeout-bounded GET request and decodes the response body as a
     * strict UTF-8 JSON tree without buffering more than [maxBodyBytes] bytes.
     */
    private suspend fun requestJson(url: String): JsonElement {
        val rawBytes = try {
            httpClient.prepareGet(url) {
                header(HttpHeaders.Accept, ContentType.Application.Json.toString())
                if (httpClient.pluginOrNull(HttpTimeout) != null) {
                    timeout {
                        requestTimeoutMillis = requestTimeoutMs
                    }
                }
            }.execute { response ->
                validateResponseStatus(response)
                assertDeclaredContentLengthWithinLimit(response)
                readBodyWithinLimit(response.bodyAsChannel())
            }
        } catch (failure: ProgrammeFailure) {
            throw failure
        } catch (timeout: HttpRequestTimeoutException) {
            throw timeoutFailure(timeout)
        } catch (timeout: ConnectTimeoutException) {
            throw timeoutFailure(timeout)
        } catch (timeout: KtorSocketTimeoutException) {
            throw timeoutFailure(timeout)
        } catch (timeout: SocketTimeoutException) {
            throw timeoutFailure(timeout)
        } catch (cancellation: CancellationException) {
            // Preserve structured concurrency for non-timeout coroutine cancellations.
            throw cancellation
        } catch (error: IOException) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.NETWORK,
                message = "上游网络连接失败",
                cause = error,
            )
        }

        val text = decodeUtf8Strict(rawBytes)
        return parseJsonElement(text)
    }

    private fun validateResponseStatus(response: HttpResponse) {
        val statusCode = response.status.value

        if (statusCode in 300..399) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.HTTP,
                message = "上游返回了不允许的重定向",
                httpStatus = statusCode,
            )
        }

        if (statusCode !in 200..299) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.HTTP,
                message = "上游请求失败（HTTP $statusCode）",
                httpStatus = statusCode,
            )
        }
    }

    private fun assertDeclaredContentLengthWithinLimit(response: HttpResponse) {
        val rawLength = response.headers[HttpHeaders.ContentLength]?.trim() ?: return
        if (rawLength.isEmpty() || !CONTENT_LENGTH_PATTERN.matches(rawLength)) {
            return
        }

        val declaredBytes = rawLength.toLongOrNull()
        if (declaredBytes == null || declaredBytes > maxBodyBytes.toLong()) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.MALFORMED,
                message = "上游响应体积超过限制",
            )
        }
    }

    /**
     * Streams bytes from [channel] up to `maxBodyBytes + 1` so an oversized chunked or misdeclared
     * response aborts immediately before UTF-8 decoding or JSON parsing begins.
     */
    private suspend fun readBodyWithinLimit(channel: ByteReadChannel): ByteArray {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(READ_BUFFER_SIZE_BYTES)
        val maxAllowedBytes = maxBodyBytes.toLong()
        var totalBytes = 0L

        while (true) {
            val remainingToExceedLimit = (maxAllowedBytes + 1L) - totalBytes
            val readLength = minOf(buffer.size.toLong(), remainingToExceedLimit).toInt()
            val bytesRead = channel.readAvailable(buffer, 0, readLength)

            if (bytesRead == -1) {
                break
            }

            if (bytesRead == 0) {
                if (channel.isClosedForRead) {
                    break
                }
                continue
            }

            totalBytes += bytesRead.toLong()
            if (totalBytes > maxAllowedBytes) {
                channel.cancel(null)
                throw ProgrammeFailure(
                    kind = ProgrammeFailureKind.MALFORMED,
                    message = "上游响应体积超过限制",
                )
            }

            output.write(buffer, 0, bytesRead)
        }

        return output.toByteArray()
    }

    private fun decodeUtf8Strict(bytes: ByteArray): String {
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)

        return try {
            decoder.decode(ByteBuffer.wrap(bytes)).toString()
        } catch (error: CharacterCodingException) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.MALFORMED,
                message = "上游响应包含无效的 UTF-8 字节",
                cause = error,
            )
        }
    }

    private fun parseJsonElement(text: String): JsonElement = try {
        Json.parseToJsonElement(text)
    } catch (error: SerializationException) {
        throw ProgrammeFailure(
            kind = ProgrammeFailureKind.MALFORMED,
            message = "上游响应不是有效的 JSON",
            cause = error,
        )
    } catch (error: IllegalArgumentException) {
        throw ProgrammeFailure(
            kind = ProgrammeFailureKind.MALFORMED,
            message = "上游响应不是有效的 JSON",
            cause = error,
        )
    }

    private fun timeoutFailure(cause: Throwable): ProgrammeFailure = ProgrammeFailure(
        kind = ProgrammeFailureKind.TIMEOUT,
        message = "上游请求超时",
        cause = cause,
    )

    private companion object {
        const val READ_BUFFER_SIZE_BYTES = 8 * 1024
        val CONTENT_LENGTH_PATTERN = Regex("^\\d+$")
    }
}
