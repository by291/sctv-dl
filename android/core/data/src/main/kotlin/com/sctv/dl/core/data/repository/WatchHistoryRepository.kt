package com.sctv.dl.core.data.repository

import com.sctv.dl.core.data.database.dao.WatchHistoryDao
import com.sctv.dl.core.data.database.entity.WatchHistoryEntity
import com.sctv.dl.core.data.database.entity.toDomain
import com.sctv.dl.core.data.database.entity.toEntity
import com.sctv.dl.core.model.WatchHistoryEntry
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/**
 * Repository managing persisted playback history and resume positions.
 */
interface WatchHistoryRepository {

    /**
     * Streams all watch history entries ordered most-recently-watched first.
     */
    fun observeHistory(): Flow<List<WatchHistoryEntry>>

    /**
     * Loads a single watch history entry by [contentId], or `null` if absent.
     */
    suspend fun getEntry(contentId: String): WatchHistoryEntry?

    /**
     * Atomically records [entry] and maintains the LRU cap of stored history entries.
     */
    suspend fun recordProgress(entry: WatchHistoryEntry)

    /**
     * Removes the watch history record for [contentId], if present.
     */
    suspend fun delete(contentId: String)

    /**
     * Removes all persisted watch history entries.
     */
    suspend fun clearAll()
}

/**
 * Room-backed [WatchHistoryRepository] delegating persistence and atomic LRU trimming to
 * [WatchHistoryDao].
 */
@Singleton
class DefaultWatchHistoryRepository @Inject constructor(
    private val watchHistoryDao: WatchHistoryDao,
) : WatchHistoryRepository {

    override fun observeHistory(): Flow<List<WatchHistoryEntry>> =
        watchHistoryDao.observeAll().map { entities ->
            entities.map(WatchHistoryEntity::toDomain)
        }

    override suspend fun getEntry(contentId: String): WatchHistoryEntry? =
        watchHistoryDao.getByContentId(contentId)?.toDomain()

    override suspend fun recordProgress(entry: WatchHistoryEntry) {
        watchHistoryDao.upsertAndTrim(
            entry = entry.toEntity(),
            maxEntries = WatchHistoryDao.DEFAULT_MAX_ENTRIES,
        )
    }

    override suspend fun delete(contentId: String) {
        watchHistoryDao.deleteByContentId(contentId)
    }

    override suspend fun clearAll() {
        watchHistoryDao.clearAll()
    }
}
