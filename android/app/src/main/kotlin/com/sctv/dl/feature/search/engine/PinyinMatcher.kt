package com.sctv.dl.feature.search.engine

import java.util.Locale
import net.sourceforge.pinyin4j.PinyinHelper
import net.sourceforge.pinyin4j.format.HanyuPinyinCaseType
import net.sourceforge.pinyin4j.format.HanyuPinyinOutputFormat
import net.sourceforge.pinyin4j.format.HanyuPinyinToneType
import net.sourceforge.pinyin4j.format.HanyuPinyinVCharType
import net.sourceforge.pinyin4j.format.exception.BadHanyuPinyinOutputFormatCombination

/**
 * Pure-JVM Chinese and pinyin relevance scorer powered by `pinyin4j`, layered with an explicit
 * Sichuan/news polyphone override map and a bounded thread-safe LRU memoization cache.
 */
object PinyinMatcher {

    private const val MAX_CACHE_ENTRIES = 1_000

    private val WHITESPACE_REGEX = Regex("""\s+""")
    private val ASCII_QUERY_REGEX = Regex("""^[a-z0-9]+$""")

    private val PINYIN_FORMAT = HanyuPinyinOutputFormat().apply {
        caseType = HanyuPinyinCaseType.LOWERCASE
        toneType = HanyuPinyinToneType.WITHOUT_TONE
        vCharType = HanyuPinyinVCharType.WITH_V
    }

    // Explicit priority-ordered polyphone readings for common Sichuan and news terms so
    // queries match both colloquial place-name readings and alternate standard readings
    // (for example, `重庆` matches both `cq`/`chongqing` and `zq`/`zhongqing`).
    private val POLYPHONE_OVERRIDES: Map<Char, List<String>> = mapOf(
        '重' to listOf("chong", "zhong"),
        '长' to listOf("chang", "zhang"),
        '乐' to listOf("le", "yue"),
        '行' to listOf("xing", "hang"),
        '朝' to listOf("chao", "zhao"),
        '都' to listOf("du", "dou"),
        '藏' to listOf("zang", "cang"),
        '广' to listOf("guang")
    )

    private data class PinyinIndexEntry(
        val normalized: String,
        val primaryFullPinyin: String,
        val primaryInitials: String,
        val tokens: List<List<String>>,
        val hasPolyphone: Boolean
    )

    private val cacheLock = Any()

    // Access-ordered LinkedHashMap evicts the least-recently-used target once size exceeds
    // MAX_CACHE_ENTRIES, keeping memory strictly bounded across large broadcast caches.
    private val pinyinCache = object : LinkedHashMap<String, PinyinIndexEntry>(
        /* initialCapacity = */
        16,
        /* loadFactor = */
        0.75f,
        /* accessOrder = */
        true
    ) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, PinyinIndexEntry>): Boolean =
            size > MAX_CACHE_ENTRIES
    }

    /**
     * Computes a deterministic relevance score for [query] against [target].
     *
     * Score tiers (ordered `100..30`, `0` = no match):
     * - `100`: exact literal match
     * - `90`: literal prefix match
     * - `80`: literal substring match
     * - `70`: pinyin initials prefix match
     * - `60`: pinyin initials substring match
     * - `50`: full-pinyin prefix match
     * - `40`: full-pinyin substring match
     * - `30`: multi-token whitespace-separated AND match
     * - `0`: no match
     */
    fun scoreMatch(query: String, target: String): Int {
        val normalizedQuery = query.trim().lowercase(Locale.ROOT)
        if (normalizedQuery.isEmpty() || target.isEmpty()) {
            return 0
        }

        val entry = getOrBuildEntry(target)
        val directScore = scoreSingleTerm(normalizedQuery, entry)
        if (directScore > 0) {
            return directScore
        }

        val tokens = normalizedQuery.split(WHITESPACE_REGEX).filter { it.isNotEmpty() }
        if (tokens.size <= 1) {
            return 0
        }

        for (token in tokens) {
            if (scoreSingleTerm(token, entry) == 0) {
                return 0
            }
        }

        return 30
    }

    /**
     * Triggers one-time `pinyin4j` static dictionary initialization off the main thread so the
     * user's first ASCII keystroke never stalls waiting for classpath resource parsing.
     */
    fun warmUp() {
        readingsForChar('四')
    }

    internal fun cachedEntryCount(): Int = synchronized(cacheLock) { pinyinCache.size }

    internal fun clearCacheForTest() = synchronized(cacheLock) { pinyinCache.clear() }

    private fun getOrBuildEntry(target: String): PinyinIndexEntry {
        synchronized(cacheLock) {
            pinyinCache[target]?.let { return it }
        }

        // Compute pinyin tokenization outside the cache lock so concurrent threads never contend.
        val entry = buildEntry(target)

        return synchronized(cacheLock) {
            pinyinCache[target] ?: entry.also { pinyinCache[target] = it }
        }
    }

    private fun buildEntry(target: String): PinyinIndexEntry {
        val normalized = target.lowercase(Locale.ROOT)
        val tokens = ArrayList<List<String>>(target.length)
        val fullBuilder = StringBuilder(target.length * 4)
        val initialsBuilder = StringBuilder(target.length)
        var hasPolyphone = false

        for (ch in target) {
            val readings = readingsForChar(ch)
            if (readings.isEmpty()) {
                continue
            }

            if (readings.size > 1) {
                hasPolyphone = true
            }

            tokens.add(readings)
            val primary = readings[0]
            fullBuilder.append(primary)
            initialsBuilder.append(primary[0])
        }

        return PinyinIndexEntry(
            normalized = normalized,
            primaryFullPinyin = fullBuilder.toString(),
            primaryInitials = initialsBuilder.toString(),
            tokens = tokens,
            hasPolyphone = hasPolyphone
        )
    }

    private fun readingsForChar(ch: Char): List<String> {
        POLYPHONE_OVERRIDES[ch]?.let { return it }

        val lower = ch.lowercaseChar()
        if (lower in 'a'..'z' || lower in '0'..'9') {
            return listOf(lower.toString())
        }

        val rawReadings = try {
            PinyinHelper.toHanyuPinyinStringArray(ch, PINYIN_FORMAT)
        } catch (_: BadHanyuPinyinOutputFormatCombination) {
            null
        } ?: return emptyList()

        val unique = LinkedHashSet<String>(rawReadings.size)
        for (reading in rawReadings) {
            if (reading.isNotEmpty()) {
                unique.add(reading.lowercase(Locale.ROOT))
            }
        }

        return if (unique.isEmpty()) emptyList() else unique.toList()
    }

    private fun scoreSingleTerm(term: String, entry: PinyinIndexEntry): Int {
        if (entry.normalized == term) {
            return 100
        }

        if (entry.normalized.startsWith(term)) {
            return 90
        }

        if (entry.normalized.contains(term)) {
            return 80
        }

        val compactTerm = term.replace(WHITESPACE_REGEX, "")
        if (compactTerm.isEmpty() || !ASCII_QUERY_REGEX.matches(compactTerm)) {
            return 0
        }

        if (entry.primaryInitials.startsWith(compactTerm)) {
            return 70
        }

        if (entry.hasPolyphone && matchesInitials(entry.tokens, compactTerm, prefixOnly = true)) {
            return 70
        }

        if (entry.primaryInitials.contains(compactTerm)) {
            return 60
        }

        if (entry.hasPolyphone && matchesInitials(entry.tokens, compactTerm, prefixOnly = false)) {
            return 60
        }

        if (entry.primaryFullPinyin.startsWith(compactTerm)) {
            return 50
        }

        // Non-polyphone targets have a single reading per character, so primaryFullPinyin is exact.
        if (entry.hasPolyphone && matchesFullPinyin(entry.tokens, compactTerm, prefixOnly = true)) {
            return 50
        }

        if (entry.primaryFullPinyin.contains(compactTerm)) {
            return 40
        }

        if (entry.hasPolyphone && matchesFullPinyin(entry.tokens, compactTerm, prefixOnly = false)) {
            return 40
        }

        return 0
    }

    private fun matchesInitials(tokens: List<List<String>>, query: String, prefixOnly: Boolean): Boolean {
        if (query.length > tokens.size) {
            return false
        }

        val maxStart = if (prefixOnly) 0 else tokens.size - query.length
        for (startIndex in 0..maxStart) {
            if (matchesInitialsAt(tokens, startIndex, query)) {
                return true
            }
        }

        return false
    }

    private fun matchesInitialsAt(tokens: List<List<String>>, startIndex: Int, query: String): Boolean {
        for (offset in query.indices) {
            val expectedInitial = query[offset]
            val readings = tokens[startIndex + offset]
            if (readings.none { it[0] == expectedInitial }) {
                return false
            }
        }

        return true
    }

    private fun matchesFullPinyin(tokens: List<List<String>>, query: String, prefixOnly: Boolean): Boolean {
        if (tokens.isEmpty()) {
            return false
        }

        val maxStart = if (prefixOnly) 0 else tokens.lastIndex
        // Reuse a single memoization set across offsets to avoid per-character HashSet churn.
        val failedStates = HashSet<Long>()
        for (startIndex in 0..maxStart) {
            if (startIndex > 0) {
                failedStates.clear()
            }
            if (matchesFullPinyinAt(tokens, startIndex, query, queryPos = 0, failedStates)) {
                return true
            }
        }

        return false
    }

    // Backtracking with memoized failed `(tokenIdx, queryPos)` states prevents exponential
    // blowup on long news titles containing multiple polyphones.
    private fun matchesFullPinyinAt(
        tokens: List<List<String>>,
        tokenIdx: Int,
        query: String,
        queryPos: Int,
        failedStates: MutableSet<Long>
    ): Boolean {
        if (queryPos == query.length) {
            return true
        }

        if (tokenIdx >= tokens.size) {
            return false
        }

        val stateKey = tokenIdx.toLong() * (query.length + 1L) + queryPos.toLong()
        if (stateKey in failedStates) {
            return false
        }

        val remaining = query.length - queryPos
        for (reading in tokens[tokenIdx]) {
            if (reading.length <= remaining) {
                if (
                    query.regionMatches(queryPos, reading, 0, reading.length) &&
                    matchesFullPinyinAt(tokens, tokenIdx + 1, query, queryPos + reading.length, failedStates)
                ) {
                    return true
                }
            } else if (reading.regionMatches(0, query, queryPos, remaining)) {
                // Allow matching a partial trailing syllable during incremental typing (e.g. `chongq`).
                return true
            }
        }

        failedStates.add(stateKey)
        return false
    }
}
