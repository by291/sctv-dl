package com.sctv.dl.core.model.search

import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import java.time.LocalDate
import java.util.Locale

/**
 * Snapshot of a cached broadcast clip supplied by the repository cache for instant offline search.
 */
data class CachedSearchClip(
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val content: ProgrammeContent,
)

/**
 * Section category used to group and render Quick Jump search results.
 */
enum class QuickJumpGroupKind {
    DATE_JUMP,
    PROGRAMME,
    SAVED,
    HISTORY,
    CACHED_CLIP,
}

/**
 * Typed navigation action carried by a selectable [QuickJumpItem].
 */
sealed interface QuickJumpAction {
    data class OpenProgramme(val programme: Programme) : QuickJumpAction

    data class OpenDate(
        val programmeId: String,
        val programmeName: String,
        val isoDate: String,
    ) : QuickJumpAction

    data class PlayClip(
        val programmeId: String,
        val dateId: String,
        val videoId: String,
    ) : QuickJumpAction

    data class ResumeHistory(val entry: WatchHistoryEntry) : QuickJumpAction
}

/**
 * Display-ready selectable row rendered inside a [QuickJumpGroup].
 */
data class QuickJumpItem(
    val id: String,
    val kind: QuickJumpGroupKind,
    val title: String,
    val subtitle: String? = null,
    val coverUrl: String? = null,
    val badge: String? = null,
    val playable: Boolean = true,
    val action: QuickJumpAction,
)

/**
 * Named section of Quick Jump search results.
 */
data class QuickJumpGroup(
    val kind: QuickJumpGroupKind,
    val title: String,
    val items: List<QuickJumpItem>,
)

/**
 * Pure-JVM ranking engine powering Quick Jump search across date intents, programmes,
 * watch history, and cached broadcast clips.
 */
object QuickJumpEngine {

    private const val MAX_DEFAULT_PROGRAMMES = 6
    private const val MAX_DEFAULT_SAVED = 3
    private const val MAX_DEFAULT_HISTORY = 3
    private const val MAX_DATE_JUMP_ITEMS = 4
    private const val MAX_PROGRAMME_MATCHES = 6
    private const val MAX_PROGRAMME_WITH_DATE_MATCHES = 4
    private const val MAX_SAVED_MATCHES = 4
    private const val MAX_HISTORY_MATCHES = 4
    private const val MAX_CACHED_CLIP_MATCHES = 5

    // Smaller than the 10-point gap between match tiers so pinning breaks ties without
    // promoting a weaker substring match above a stronger prefix or exact match.
    private const val PINNED_SCORE_BONUS = 5

    // Keeps direct clip-title matches ahead of entries that only matched via programme name.
    private const val HISTORY_PROGRAMME_SCORE_PENALTY = 10

    private data class ScoredItem<T>(
        val value: T,
        val score: Int,
        val originalIndex: Int,
    )

    /**
     * Evaluates [query] against [programmes], [savedVideos], [historyEntries], and [cachedClips]
     * and returns ordered non-empty [QuickJumpGroup] sections.
     */
    fun search(
        query: String,
        programmes: List<Programme>,
        pinnedIds: Collection<String> = emptyList(),
        savedVideos: List<SavedVideoEntry> = emptyList(),
        historyEntries: List<WatchHistoryEntry> = emptyList(),
        cachedClips: List<CachedSearchClip> = emptyList(),
        referenceDate: LocalDate = LocalDate.now(),
    ): List<QuickJumpGroup> {
        val pinnedSet = if (pinnedIds is Set<String>) pinnedIds else pinnedIds.toSet()
        val orderedProgrammes = orderProgrammesWithPins(programmes, pinnedSet)
        val parsed = parseQuickJumpQuery(query, referenceDate)

        if (parsed.raw.isEmpty()) {
            return buildEmptyQueryGroups(
                orderedProgrammes = orderedProgrammes,
                pinnedSet = pinnedSet,
                savedVideos = savedVideos,
                historyEntries = historyEntries,
            )
        }

        val dateIntent = parsed.dateIntent
        if (dateIntent != null) {
            return buildDateIntentGroups(
                dateIntent = dateIntent,
                keyword = parsed.keyword,
                orderedProgrammes = orderedProgrammes,
                pinnedSet = pinnedSet,
            )
        }

        return buildKeywordGroups(
            keyword = parsed.keyword,
            orderedProgrammes = orderedProgrammes,
            pinnedSet = pinnedSet,
            savedVideos = savedVideos,
            historyEntries = historyEntries,
            cachedClips = cachedClips,
        )
    }

    private fun buildEmptyQueryGroups(
        orderedProgrammes: List<Programme>,
        pinnedSet: Set<String>,
        savedVideos: List<SavedVideoEntry>,
        historyEntries: List<WatchHistoryEntry>,
    ): List<QuickJumpGroup> {
        val groups = mutableListOf<QuickJumpGroup>()
        val seenDefaultContentIds = HashSet<String>()

        if (orderedProgrammes.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.PROGRAMME,
                title = "节目",
                items = orderedProgrammes
                    .take(MAX_DEFAULT_PROGRAMMES)
                    .map { toProgrammeItem(it, pinnedSet) },
            )
        }

        if (savedVideos.isNotEmpty()) {
            val topSaved = savedVideos.take(MAX_DEFAULT_SAVED)
            topSaved.forEach { seenDefaultContentIds += it.contentId }
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.SAVED,
                title = "我的收藏",
                items = topSaved.map(::toSavedVideoItem),
            )
        }

        val dedupedHistory = historyEntries
            .filter { it.contentId !in seenDefaultContentIds }
            .take(MAX_DEFAULT_HISTORY)

        if (dedupedHistory.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.HISTORY,
                title = "最近观看",
                items = dedupedHistory.map(::toHistoryItem),
            )
        }

        return groups
    }

    private fun buildDateIntentGroups(
        dateIntent: ParsedDateIntent,
        keyword: String,
        orderedProgrammes: List<Programme>,
        pinnedSet: Set<String>,
    ): List<QuickJumpGroup> {
        val groups = mutableListOf<QuickJumpGroup>()
        val targetProgrammes = if (keyword.isNotEmpty()) {
            scoreAndRankProgrammes(keyword, orderedProgrammes, pinnedSet, MAX_DATE_JUMP_ITEMS)
        } else {
            orderedProgrammes.distinctBy { it.id }.take(MAX_DATE_JUMP_ITEMS)
        }

        if (targetProgrammes.isNotEmpty()) {
            val subtitle = dateIntent.label.takeIf { it != dateIntent.isoDate }
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.DATE_JUMP,
                title = "日期直达",
                items = targetProgrammes.map { programme ->
                    QuickJumpItem(
                        id = "date-jump:${programme.id}:${dateIntent.isoDate}",
                        kind = QuickJumpGroupKind.DATE_JUMP,
                        title = "${programme.name} · ${dateIntent.isoDate}",
                        subtitle = subtitle,
                        playable = true,
                        action = QuickJumpAction.OpenDate(
                            programmeId = programme.id,
                            programmeName = programme.name,
                            isoDate = dateIntent.isoDate,
                        ),
                    )
                },
            )
        }

        if (keyword.isNotEmpty()) {
            val matchedProgrammes = scoreAndRankProgrammes(
                keyword = keyword,
                programmes = orderedProgrammes,
                pinnedSet = pinnedSet,
                limit = MAX_PROGRAMME_WITH_DATE_MATCHES,
            )

            if (matchedProgrammes.isNotEmpty()) {
                groups += QuickJumpGroup(
                    kind = QuickJumpGroupKind.PROGRAMME,
                    title = "节目",
                    items = matchedProgrammes.map { toProgrammeItem(it, pinnedSet) },
                )
            }
        }

        return groups
    }

    private fun buildKeywordGroups(
        keyword: String,
        orderedProgrammes: List<Programme>,
        pinnedSet: Set<String>,
        savedVideos: List<SavedVideoEntry>,
        historyEntries: List<WatchHistoryEntry>,
        cachedClips: List<CachedSearchClip>,
    ): List<QuickJumpGroup> {
        val groups = mutableListOf<QuickJumpGroup>()
        val seenContentIds = HashSet<String>()

        val matchedProgrammes = scoreAndRankProgrammes(
            keyword = keyword,
            programmes = orderedProgrammes,
            pinnedSet = pinnedSet,
            limit = MAX_PROGRAMME_MATCHES,
        )
        if (matchedProgrammes.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.PROGRAMME,
                title = "节目",
                items = matchedProgrammes.map { toProgrammeItem(it, pinnedSet) },
            )
        }

        // Rank intentionally bookmarked videos ahead of passive watch history and cached clips.
        val scoredSaved = mutableListOf<ScoredItem<SavedVideoEntry>>()
        savedVideos.forEachIndexed { index, entry ->
            val titleScore = PinyinMatcher.scoreMatch(keyword, entry.title)
            val programmeScore = PinyinMatcher.scoreMatch(keyword, entry.programmeName)
            val bestScore = maxOf(
                titleScore,
                if (programmeScore > 0) programmeScore - HISTORY_PROGRAMME_SCORE_PENALTY else 0,
            )

            if (bestScore > 0) {
                scoredSaved += ScoredItem(value = entry, score = bestScore, originalIndex = index)
            }
        }

        scoredSaved.sortWith(
            compareByDescending<ScoredItem<SavedVideoEntry>> { it.score }
                .thenBy { it.originalIndex },
        )

        val topSaved = mutableListOf<SavedVideoEntry>()
        for (candidate in scoredSaved) {
            if (topSaved.size >= MAX_SAVED_MATCHES) {
                break
            }
            if (seenContentIds.add(candidate.value.contentId)) {
                topSaved += candidate.value
            }
        }

        if (topSaved.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.SAVED,
                title = "我的收藏",
                items = topSaved.map(::toSavedVideoItem),
            )
        }

        val scoredHistory = mutableListOf<ScoredItem<WatchHistoryEntry>>()
        historyEntries.forEachIndexed { index, entry ->
            if (entry.contentId in seenContentIds) {
                return@forEachIndexed
            }

            val titleScore = PinyinMatcher.scoreMatch(keyword, entry.title)
            val programmeScore = PinyinMatcher.scoreMatch(keyword, entry.programmeName)
            val bestScore = maxOf(
                titleScore,
                if (programmeScore > 0) programmeScore - HISTORY_PROGRAMME_SCORE_PENALTY else 0,
            )

            if (bestScore > 0) {
                scoredHistory += ScoredItem(value = entry, score = bestScore, originalIndex = index)
            }
        }

        scoredHistory.sortWith(
            compareByDescending<ScoredItem<WatchHistoryEntry>> { it.score }
                .thenBy { it.originalIndex },
        )

        val topHistory = mutableListOf<WatchHistoryEntry>()
        for (candidate in scoredHistory) {
            if (topHistory.size >= MAX_HISTORY_MATCHES) {
                break
            }
            if (seenContentIds.add(candidate.value.contentId)) {
                topHistory += candidate.value
            }
        }

        if (topHistory.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.HISTORY,
                title = "观看历史",
                items = topHistory.map(::toHistoryItem),
            )
        }

        val scoredClips = mutableListOf<ScoredItem<CachedSearchClip>>()
        cachedClips.forEachIndexed { index, clip ->
            if (clip.content.id in seenContentIds) {
                return@forEachIndexed
            }

            val score = PinyinMatcher.scoreMatch(keyword, clip.content.title)
            if (score > 0) {
                scoredClips += ScoredItem(value = clip, score = score, originalIndex = index)
            }
        }

        // Keep playable clips ahead of unavailable rows so dead sources never crowd top slots.
        scoredClips.sortWith(
            compareByDescending<ScoredItem<CachedSearchClip>> { it.value.content.playable }
                .thenByDescending { it.score }
                .thenBy { it.originalIndex },
        )

        val topClips = mutableListOf<CachedSearchClip>()
        for (candidate in scoredClips) {
            if (topClips.size >= MAX_CACHED_CLIP_MATCHES) {
                break
            }
            if (seenContentIds.add(candidate.value.content.id)) {
                topClips += candidate.value
            }
        }

        if (topClips.isNotEmpty()) {
            groups += QuickJumpGroup(
                kind = QuickJumpGroupKind.CACHED_CLIP,
                title = "最新播出",
                items = topClips.map { clip ->
                    val subtitle = listOfNotNull(
                        clip.programmeName,
                        clip.broadcastDate?.takeIf { it.isNotBlank() },
                    ).joinToString(" · ")

                    QuickJumpItem(
                        id = "cached-clip:${clip.programmeId}:${clip.dateId}:${clip.content.id}",
                        kind = QuickJumpGroupKind.CACHED_CLIP,
                        title = clip.content.title,
                        subtitle = subtitle,
                        coverUrl = clip.content.coverUrl,
                        badge = if (clip.content.playable) null else "暂无视频",
                        playable = clip.content.playable,
                        action = QuickJumpAction.PlayClip(
                            programmeId = clip.programmeId,
                            dateId = clip.dateId,
                            videoId = clip.content.id,
                        ),
                    )
                },
            )
        }

        return groups
    }

    private fun orderProgrammesWithPins(
        programmes: List<Programme>,
        pinnedSet: Set<String>,
    ): List<Programme> {
        if (pinnedSet.isEmpty()) {
            return programmes
        }

        val pinned = mutableListOf<Programme>()
        val regular = mutableListOf<Programme>()
        for (programme in programmes) {
            if (programme.id in pinnedSet) {
                pinned += programme
            } else {
                regular += programme
            }
        }

        return pinned + regular
    }

    private fun scoreAndRankProgrammes(
        keyword: String,
        programmes: List<Programme>,
        pinnedSet: Set<String>,
        limit: Int,
    ): List<Programme> {
        val scored = mutableListOf<ScoredItem<Programme>>()

        programmes.forEachIndexed { index, programme ->
            val baseScore = PinyinMatcher.scoreMatch(keyword, programme.name)
            if (baseScore == 0) {
                return@forEachIndexed
            }

            val bonus = if (programme.id in pinnedSet) PINNED_SCORE_BONUS else 0
            scored += ScoredItem(value = programme, score = baseScore + bonus, originalIndex = index)
        }

        scored.sortWith(
            compareByDescending<ScoredItem<Programme>> { it.score }
                .thenBy { it.originalIndex },
        )

        return scored
            .distinctBy { it.value.id }
            .take(limit)
            .map { it.value }
    }

    private fun toProgrammeItem(
        programme: Programme,
        pinnedSet: Set<String>,
    ): QuickJumpItem = QuickJumpItem(
        id = "programme:${programme.id}",
        kind = QuickJumpGroupKind.PROGRAMME,
        title = programme.name,
        coverUrl = programme.coverUrl,
        badge = if (programme.id in pinnedSet) "置顶" else null,
        playable = true,
        action = QuickJumpAction.OpenProgramme(programme),
    )

    private fun toSavedVideoItem(entry: SavedVideoEntry): QuickJumpItem {
        val subtitle = listOfNotNull(
            entry.programmeName,
            entry.broadcastDate?.takeIf { it.isNotBlank() },
        ).joinToString(" · ")

        return QuickJumpItem(
            id = "saved:${entry.contentId}",
            kind = QuickJumpGroupKind.SAVED,
            title = entry.title.ifBlank { entry.programmeName },
            subtitle = subtitle,
            coverUrl = entry.coverUrl,
            badge = "已收藏",
            playable = true,
            action = QuickJumpAction.PlayClip(
                programmeId = entry.programmeId,
                dateId = entry.dateId,
                videoId = entry.contentId,
            ),
        )
    }

    private fun toHistoryItem(entry: WatchHistoryEntry): QuickJumpItem {
        val subtitle = listOfNotNull(
            entry.programmeName,
            entry.broadcastDate?.takeIf { it.isNotBlank() },
        ).joinToString(" · ")

        return QuickJumpItem(
            id = "history:${entry.contentId}",
            kind = QuickJumpGroupKind.HISTORY,
            title = entry.title.ifBlank { entry.programmeName },
            subtitle = subtitle,
            coverUrl = entry.coverUrl,
            badge = formatProgressBadge(positionMs = entry.positionMs, durationMs = entry.durationMs),
            playable = true,
            action = QuickJumpAction.ResumeHistory(entry),
        )
    }

    private fun formatProgressBadge(positionMs: Long, durationMs: Long): String? {
        if (durationMs <= 0L) {
            return null
        }

        val safePositionMs = positionMs.coerceAtLeast(0L)
        if (safePositionMs >= durationMs) {
            return "已看完"
        }

        if (safePositionMs == 0L) {
            return null
        }

        val remainingSeconds = (durationMs - safePositionMs) / 1_000L
        return "剩 ${formatPlaybackDuration(remainingSeconds)}"
    }

    private fun formatPlaybackDuration(totalSeconds: Long): String {
        val safeSeconds = totalSeconds.coerceAtLeast(0L)
        val hours = safeSeconds / 3_600L
        val minutes = (safeSeconds % 3_600L) / 60L
        val seconds = safeSeconds % 60L

        return if (hours > 0L) {
            String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            String.format(Locale.ROOT, "%02d:%02d", minutes, seconds)
        }
    }
}
