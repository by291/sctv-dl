package com.sctv.dl.core.data.repository

import com.sctv.dl.core.data.cache.SingleflightTtlCache
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.search.CachedSearchClip
import com.sctv.dl.core.network.UpstreamProgrammeDataSource
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Repository serving normalized SCTV programmes, broadcast dates, and episode lists with
 * singleflight TTL caching and an in-memory clip index for zero-network Quick Jump search.
 */
interface ProgrammeRepository {

    /**
     * Loads the programme catalogue (cached for 5 minutes).
     */
    suspend fun getProgrammes(forceRefresh: Boolean = false): List<Programme>

    /**
     * Loads broadcast editions for [programmeId] (cached for 2 minutes).
     */
    suspend fun getDates(programmeId: String, forceRefresh: Boolean = false): List<BroadcastDate>

    /**
     * Loads clips/episodes for [programmeId] and [dateId] (cached for 1 minute) and publishes them
     * into [cachedSearchClips] using known programme name and broadcast date metadata.
     */
    suspend fun getContents(
        programmeId: String,
        dateId: String,
        forceRefresh: Boolean = false,
    ): List<ProgrammeContent>

    /**
     * Snapshot of currently cached broadcast clips ordered most-recently-accessed edition first.
     */
    val cachedSearchClips: StateFlow<List<CachedSearchClip>>

    /**
     * Clears all in-memory metadata caches and empties [cachedSearchClips].
     */
    fun clearMetadataCache()
}

/**
 * Composite cache key preserving distinct broadcast editions that share the same calendar date.
 */
internal data class ContentsCacheKey(
    val programmeId: String,
    val dateId: String,
)

/**
 * Default [ProgrammeRepository] backed by [UpstreamProgrammeDataSource] and per-resource
 * [SingleflightTtlCache] instances.
 */
@Singleton
class DefaultProgrammeRepository internal constructor(
    private val upstreamDataSource: UpstreamProgrammeDataSource,
    private val programmesCache: SingleflightTtlCache<String, List<Programme>>,
    private val datesCache: SingleflightTtlCache<String, List<BroadcastDate>>,
    private val contentsCache: SingleflightTtlCache<ContentsCacheKey, List<ProgrammeContent>>,
) : ProgrammeRepository {

    private val metadataLock = Any()
    private val programmeNames = HashMap<String, String>()
    private val broadcastDates = HashMap<ContentsCacheKey, String>()
    private var metadataEpoch = 0L

    private val _cachedSearchClips = MutableStateFlow<List<CachedSearchClip>>(emptyList())

    override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
        _cachedSearchClips.asStateFlow()

    @Inject
    constructor(
        upstreamDataSource: UpstreamProgrammeDataSource,
    ) : this(
        upstreamDataSource = upstreamDataSource,
        programmesCache = SingleflightTtlCache(maxEntries = PROGRAMMES_CACHE_MAX_ENTRIES),
        datesCache = SingleflightTtlCache(maxEntries = DATES_CACHE_MAX_ENTRIES),
        contentsCache = SingleflightTtlCache(maxEntries = CONTENTS_CACHE_MAX_ENTRIES),
    )

    override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> {
        val epoch = synchronized(metadataLock) { metadataEpoch }
        val programmes = programmesCache.getOrLoad(
            key = PROGRAMMES_CACHE_KEY,
            ttlMs = PROGRAMMES_TTL_MS,
            forceRefresh = forceRefresh,
        ) {
            upstreamDataSource.fetchProgrammes()
        }

        synchronized(metadataLock) {
            if (epoch == metadataEpoch) {
                programmes.forEach { programme ->
                    programmeNames[programme.id] = programme.name
                }
                rebuildCachedSearchClipsLocked()
            }
        }

        return programmes
    }

    override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> {
        val epoch = synchronized(metadataLock) { metadataEpoch }
        val dates = datesCache.getOrLoad(
            key = programmeId,
            ttlMs = DATES_TTL_MS,
            forceRefresh = forceRefresh,
        ) {
            upstreamDataSource.fetchDates(programmeId)
        }

        synchronized(metadataLock) {
            if (epoch == metadataEpoch) {
                dates.forEach { broadcastDate ->
                    broadcastDates[ContentsCacheKey(programmeId, broadcastDate.id)] =
                        broadcastDate.date
                }
                rebuildCachedSearchClipsLocked()
            }
        }

        return dates
    }

    override suspend fun getContents(
        programmeId: String,
        dateId: String,
        forceRefresh: Boolean,
    ): List<ProgrammeContent> {
        val epoch = synchronized(metadataLock) { metadataEpoch }
        val key = ContentsCacheKey(programmeId = programmeId, dateId = dateId)
        val contents = contentsCache.getOrLoad(
            key = key,
            ttlMs = CONTENTS_TTL_MS,
            forceRefresh = forceRefresh,
        ) {
            upstreamDataSource.fetchContents(programmeId, dateId)
        }

        synchronized(metadataLock) {
            if (epoch == metadataEpoch) {
                rebuildCachedSearchClipsLocked()
            }
        }

        return contents
    }

    override fun clearMetadataCache() {
        synchronized(metadataLock) {
            metadataEpoch += 1L
            programmesCache.clear()
            datesCache.clear()
            contentsCache.clear()
            programmeNames.clear()
            broadcastDates.clear()
            _cachedSearchClips.value = emptyList()
        }
    }

    private fun rebuildCachedSearchClipsLocked() {
        // Reverse LRU-to-MRU snapshot order so recently browsed editions rank ahead of older ones.
        val snapshot = contentsCache.snapshotValues()
        if (snapshot.isEmpty()) {
            _cachedSearchClips.value = emptyList()
            return
        }

        val clips = ArrayList<CachedSearchClip>()
        for ((key, contents) in snapshot.entries.toList().asReversed()) {
            val programmeName = programmeNames[key.programmeId] ?: key.programmeId
            val broadcastDate = broadcastDates[key]
            for (content in contents) {
                clips += CachedSearchClip(
                    programmeId = key.programmeId,
                    programmeName = programmeName,
                    dateId = key.dateId,
                    broadcastDate = broadcastDate,
                    content = content,
                )
            }
        }

        _cachedSearchClips.value = clips
    }

    companion object {
        internal const val PROGRAMMES_TTL_MS = 5 * 60 * 1_000L
        internal const val DATES_TTL_MS = 2 * 60 * 1_000L
        internal const val CONTENTS_TTL_MS = 1 * 60 * 1_000L

        private const val PROGRAMMES_CACHE_KEY = "all"
        private const val PROGRAMMES_CACHE_MAX_ENTRIES = 1
        private const val DATES_CACHE_MAX_ENTRIES = 128
        private const val CONTENTS_CACHE_MAX_ENTRIES = 256
    }
}
