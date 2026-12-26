package com.sctv.dl.core.data.network

import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

private const val DEFAULT_UPSTREAM_ERROR_MESSAGE = "节目服务暂时不可用"
private const val SUCCESS_RESULT_CODE = 200.0
private val ISO_DATE_PATTERN = Regex("""^\d{4}-\d{2}-\d{2}$""")

internal val UPSTREAM_JSON = Json {
    ignoreUnknownKeys = true
    isLenient = false
}

/**
 * Wire-format envelope shared by all upstream SCTV metadata endpoints.
 *
 * `rs` is decoded as [JsonPrimitive] so non-numeric strings (e.g. `"200"`) or non-finite values
 * are rejected strictly instead of coerced.
 */
@Serializable
internal data class UpstreamEnvelopeDto(
    val rs: JsonPrimitive? = null,
    val error: JsonElement? = null,
    val data: JsonElement? = null,
)

@Serializable
internal data class ProgrammesPageDto(
    val records: List<RawProgrammeDto>,
)

@Serializable
internal data class RawProgrammeDto(
    val id: String,
    val name: String,
    val cover: JsonElement? = null,
)

@Serializable
internal data class RawBroadcastDateDto(
    val id: String,
    val date: String,
)

@Serializable
internal data class RawContentDto(
    val id: String,
    val title: String,
    val cover: JsonElement? = null,
    val video: JsonElement? = null,
    val videoStandard: JsonElement? = null,
    val pubTime: JsonElement? = null,
)

/**
 * Parses and validates upstream SCTV JSON payloads using `kotlinx.serialization` DTOs while
 * preserving strict malformed vs business-error classification.
 */
internal object UpstreamEnvelopeParser {

    /**
     * Decodes and validates `{ rs, error?, data? }` from raw JSON text and returns the inner `data`.
     */
    fun parseEnvelope(rawJson: String): JsonElement {
        val envelope = decodeOrMalformed<UpstreamEnvelopeDto>(rawJson, "上游响应格式异常")
        val rsPrimitive = envelope.rs
        val rsNumber = rsPrimitive
            ?.takeIf { !it.isString }
            ?.doubleOrNull
            ?.takeIf(Double::isFinite)
            ?: throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, "上游响应格式异常")

        if (rsNumber != SUCCESS_RESULT_CODE) {
            val message = extractOptionalText(envelope.error) ?: DEFAULT_UPSTREAM_ERROR_MESSAGE
            throw ProgrammeFailure(ProgrammeFailureKind.BUSINESS, message)
        }

        return envelope.data
            ?: throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, "上游响应缺少数据字段")
    }

    /**
     * Parses `{ records: [...] }` into normalized [Programme] models preserving 19-digit string IDs.
     */
    fun parseProgrammes(data: JsonElement): List<Programme> {
        val page = decodeElementOrMalformed<ProgrammesPageDto>(data, "节目列表数据格式异常")

        return page.records.map { record ->
            val id = validateEntityId(record.id)
            val name = record.name.trim()
            if (name.isEmpty()) {
                throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, "节目列表数据格式异常")
            }

            Programme(
                id = id,
                name = name,
                coverUrl = normalizeCoverUrl(extractOptionalString(record.cover)),
            )
        }
    }

    /**
     * Parses broadcast-date rows in upstream order without deduplicating shared calendar dates.
     */
    fun parseDates(data: JsonElement): List<BroadcastDate> {
        val rows = decodeElementOrMalformed<List<RawBroadcastDateDto>>(data, "播出日期数据格式异常")

        return rows.map { row ->
            val id = validateEntityId(row.id)
            if (!ISO_DATE_PATTERN.matches(row.date)) {
                throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, "播出日期数据格式异常")
            }

            BroadcastDate(id = id, date = row.date)
        }
    }

    /**
     * Parses episode rows for a broadcast edition.
     *
     * Missing or untrusted `video`/`videoStandard` URLs degrade only the affected quality slot;
     * an entry stays `playable = true` whenever *either* original or standard video is valid.
     */
    fun parseContents(data: JsonElement): List<ProgrammeContent> {
        val rows = decodeElementOrMalformed<List<RawContentDto>>(data, "节目内容数据格式异常")

        return rows.map { row ->
            val id = validateEntityId(row.id)
            val title = row.title.trim()
            if (title.isEmpty()) {
                throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, "节目内容数据格式异常")
            }

            val videoUrl = normalizeOptionalMediaUrl(row.video)
            val standardVideoUrl = normalizeOptionalMediaUrl(row.videoStandard)

            ProgrammeContent(
                id = id,
                title = title,
                coverUrl = normalizeCoverUrl(extractOptionalString(row.cover)),
                videoUrl = videoUrl,
                standardVideoUrl = standardVideoUrl,
                pubTime = extractOptionalText(row.pubTime),
                playable = videoUrl != null || standardVideoUrl != null,
            )
        }
    }

    private inline fun <reified T> decodeOrMalformed(rawJson: String, errorMessage: String): T =
        try {
            UPSTREAM_JSON.decodeFromString<T>(rawJson)
        } catch (error: SerializationException) {
            throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, errorMessage, cause = error)
        } catch (error: IllegalArgumentException) {
            throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, errorMessage, cause = error)
        }

    private inline fun <reified T> decodeElementOrMalformed(
        element: JsonElement,
        errorMessage: String,
    ): T = try {
        UPSTREAM_JSON.decodeFromJsonElement(kotlinx.serialization.serializer<T>(), element)
    } catch (error: SerializationException) {
        throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, errorMessage, cause = error)
    } catch (error: IllegalArgumentException) {
        throw ProgrammeFailure(ProgrammeFailureKind.MALFORMED, errorMessage, cause = error)
    }

    private fun extractOptionalString(element: JsonElement?): String? {
        val primitive = element as? JsonPrimitive ?: return null
        return if (primitive.isString) primitive.content else null
    }

    private fun extractOptionalText(element: JsonElement?): String? =
        extractOptionalString(element)?.trim()?.takeIf(String::isNotEmpty)

    private fun normalizeOptionalMediaUrl(element: JsonElement?): String? {
        val trimmed = extractOptionalText(element) ?: return null
        return trimmed.takeIf(::isTrustedMediaUrl)
    }
}
