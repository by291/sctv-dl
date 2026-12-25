package com.sctv.dl.core.network

import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ProgrammeFailure
import com.sctv.dl.core.model.ProgrammeFailureKind
import com.sctv.dl.core.model.isTrustedMediaUrl
import com.sctv.dl.core.model.normalizeCoverUrl
import com.sctv.dl.core.model.validateEntityId
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

/**
 * Strict validator and normalizer for the upstream SCTV metadata JSON payloads (`gw.scgchc.com`).
 *
 * All parsing operates directly on [JsonElement] trees so missing fields, explicit JSON `null`,
 * non-string numbers (e.g. numeric `rs: "200"` vs `200`, or numeric IDs), and unknown optional
 * fields can be distinguished accurately, matching `@sctv/core`.
 */
object UpstreamEnvelopeParser {

    private const val SUCCESS_STATUS_CODE = 200.0
    private const val DEFAULT_UPSTREAM_ERROR_MESSAGE = "节目服务暂时不可用"

    private val ISO_DATE_PATTERN = Regex("^\\d{4}-\\d{2}-\\d{2}$")

    /**
     * Validates the shared upstream `{ rs, error?, data? }` envelope and returns its `data` node.
     *
     * - Non-object payloads, missing/non-numeric `rs`, non-string/non-null `error`, or `rs == 200`
     *   without a `data` key throw [ProgrammeFailure] with [ProgrammeFailureKind.MALFORMED].
     * - Any `rs != 200` throws [ProgrammeFailure] with [ProgrammeFailureKind.BUSINESS], falling
     *   back to `"节目服务暂时不可用"` when `error` is missing, `null`, or blank.
     */
    fun parseEnvelope(raw: JsonElement): JsonElement {
        val envelope = raw as? JsonObject
            ?: throw malformed("上游响应格式异常")

        val rsElement = envelope["rs"] as? JsonPrimitive
            ?: throw malformed("上游响应格式异常")
        val rsValue = rsElement.strictFiniteDoubleOrNull()
            ?: throw malformed("上游响应格式异常")

        val errorMessage = parseOptionalErrorField(envelope["error"])

        if (rsValue != SUCCESS_STATUS_CODE) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.BUSINESS,
                message = errorMessage ?: DEFAULT_UPSTREAM_ERROR_MESSAGE,
            )
        }

        // Require an explicit `data` property so `{ "rs": 200 }` fails loudly while valid empty
        // collections such as `{ "rs": 200, "data": [] }` pass through.
        if (!envelope.containsKey("data")) {
            throw malformed("上游响应缺少数据字段")
        }

        return envelope.getValue("data")
    }

    /**
     * Parses the paginated programmes payload (`{ records, ... }`) into normalized [Programme]
     * entries while preserving 19-digit Snowflake string IDs verbatim.
     *
     * @throws ProgrammeFailure with [ProgrammeFailureKind.MALFORMED] when container or record shape is invalid.
     */
    fun parseProgrammes(data: JsonElement): List<Programme> {
        val container = data as? JsonObject
            ?: throw malformed("节目列表数据格式异常")
        val records = container["records"] as? JsonArray
            ?: throw malformed("节目列表数据格式异常")

        return records.map { entry ->
            val obj = entry as? JsonObject
                ?: throw malformed("节目列表数据格式异常")

            Programme(
                id = requireValidId(obj["id"], "节目列表数据格式异常"),
                name = requireNonBlankString(obj["name"], "节目列表数据格式异常"),
                coverUrl = normalizeCoverUrl(extractOptionalString(obj["cover"])),
            )
        }
    }

    /**
     * Parses the broadcast-dates array in upstream order without deduplicating calendar dates.
     * Duplicate calendar dates represent distinct broadcast editions in real SCTV archives.
     *
     * @throws ProgrammeFailure with [ProgrammeFailureKind.MALFORMED] when input is not a valid date array.
     */
    fun parseDates(data: JsonElement): List<BroadcastDate> {
        val entries = data as? JsonArray
            ?: throw malformed("播出日期数据格式异常")

        return entries.map { entry ->
            val obj = entry as? JsonObject
                ?: throw malformed("播出日期数据格式异常")
            val date = requireExactString(obj["date"], "播出日期数据格式异常")

            if (!ISO_DATE_PATTERN.matches(date)) {
                throw malformed("播出日期数据格式异常")
            }

            BroadcastDate(
                id = requireValidId(obj["id"], "播出日期数据格式异常"),
                date = date,
            )
        }
    }

    /**
     * Parses a broadcast edition's contents array into normalized [ProgrammeContent] entries.
     *
     * Container shape and required `id`/`title` fields are validated strictly, whereas missing or
     * untrusted `video` and `videoStandard` URLs degrade only the affected row to
     * `videoUrl = null, playable = false` so valid sibling items remain playable.
     *
     * @throws ProgrammeFailure with [ProgrammeFailureKind.MALFORMED] when container or required fields are invalid.
     */
    fun parseContents(data: JsonElement): List<ProgrammeContent> {
        val items = data as? JsonArray
            ?: throw malformed("节目内容数据格式异常")

        return items.map { entry ->
            val obj = entry as? JsonObject
                ?: throw malformed("节目内容数据格式异常")

            val videoUrl = normalizeOptionalMediaUrl(obj["video"])
            val standardVideoUrl = normalizeOptionalMediaUrl(obj["videoStandard"])

            ProgrammeContent(
                id = requireValidId(obj["id"], "节目内容数据格式异常"),
                title = requireNonBlankString(obj["title"], "节目内容数据格式异常"),
                coverUrl = normalizeCoverUrl(extractOptionalString(obj["cover"])),
                videoUrl = videoUrl,
                standardVideoUrl = standardVideoUrl,
                pubTime = extractOptionalTrimmedText(obj["pubTime"]),
                playable = videoUrl != null,
            )
        }
    }

    private fun parseOptionalErrorField(element: JsonElement?): String? {
        if (element == null || element is JsonNull) {
            return null
        }

        val primitive = element as? JsonPrimitive
            ?: throw malformed("上游响应格式异常")
        if (!primitive.isString) {
            throw malformed("上游响应格式异常")
        }

        val trimmed = primitive.content.trim()
        return trimmed.ifEmpty { null }
    }

    private fun requireValidId(element: JsonElement?, failureMessage: String): String {
        val rawId = requireExactString(element, failureMessage)
        return try {
            validateEntityId(rawId)
        } catch (failure: ProgrammeFailure) {
            throw ProgrammeFailure(
                kind = ProgrammeFailureKind.MALFORMED,
                message = failureMessage,
                cause = failure,
            )
        }
    }

    private fun requireNonBlankString(element: JsonElement?, failureMessage: String): String {
        val trimmed = requireExactString(element, failureMessage).trim()
        if (trimmed.isEmpty()) {
            throw malformed(failureMessage)
        }
        return trimmed
    }

    private fun requireExactString(element: JsonElement?, failureMessage: String): String {
        val primitive = element as? JsonPrimitive
            ?: throw malformed(failureMessage)
        if (!primitive.isString) {
            throw malformed(failureMessage)
        }
        return primitive.content
    }

    private fun extractOptionalString(element: JsonElement?): String? {
        val primitive = element as? JsonPrimitive ?: return null
        return if (primitive.isString) primitive.content else null
    }

    private fun extractOptionalTrimmedText(element: JsonElement?): String? {
        val raw = extractOptionalString(element) ?: return null
        val trimmed = raw.trim()
        return trimmed.ifEmpty { null }
    }

    private fun normalizeOptionalMediaUrl(element: JsonElement?): String? {
        val raw = extractOptionalString(element) ?: return null
        val trimmed = raw.trim()
        return if (isTrustedMediaUrl(trimmed)) trimmed else null
    }

    private fun JsonPrimitive.strictFiniteDoubleOrNull(): Double? {
        if (isString) {
            return null
        }
        val parsed = doubleOrNull ?: return null
        return if (parsed.isFinite()) parsed else null
    }

    private fun malformed(message: String): ProgrammeFailure = ProgrammeFailure(
        kind = ProgrammeFailureKind.MALFORMED,
        message = message,
    )
}
