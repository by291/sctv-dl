package com.sctv.dl.core.data.database.dao

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Upsert
import com.sctv.dl.core.data.database.entity.WatchHistoryEntity
import kotlinx.coroutines.flow.Flow

/**
 * Data access object for persisted playback history and atomic LRU eviction.
 */
@Dao
interface WatchHistoryDao {

    /** Streams all watch history entries ordered most-recently-watched first. */
    @Query("SELECT * FROM watch_history ORDER BY watched_at_epoch_ms DESC, content_id ASC")
    fun observeAll(): Flow<List<WatchHistoryEntity>>

    /** Looks up a single watch history entry by its upstream content identifier. */
    @Query("SELECT * FROM watch_history WHERE content_id = :contentId")
    suspend fun getByContentId(contentId: String): WatchHistoryEntity?

    /** Internal helper used by [upsertAndTrim]. */
    @Upsert
    suspend fun upsertInternal(entry: WatchHistoryEntity)

    /** Internal helper used by [upsertAndTrim]. */
    @Query(
        """
        DELETE FROM watch_history
        WHERE content_id NOT IN (
            SELECT content_id FROM watch_history
            ORDER BY watched_at_epoch_ms DESC, content_id ASC
            LIMIT :maxEntries
        )
        """,
    )
    suspend fun trimToLimitInternal(maxEntries: Int)

    /**
     * Atomically upserts [entry] and evicts rows beyond the [maxEntries] most recent entries.
     * Negative limits are coerced to `0` because SQLite interprets `LIMIT -1` as unbounded.
     */
    @Transaction
    suspend fun upsertAndTrim(
        entry: WatchHistoryEntity,
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
    ) {
        upsertInternal(entry)
        trimToLimitInternal(maxEntries.coerceAtLeast(0))
    }

    /** Deletes the watch history entry for [contentId], if present. */
    @Query("DELETE FROM watch_history WHERE content_id = :contentId")
    suspend fun deleteByContentId(contentId: String)

    /** Removes every row from the watch history table. */
    @Query("DELETE FROM watch_history")
    suspend fun clearAll()

    companion object {
        /** Default maximum number of watch history rows retained by the LRU cap. */
        const val DEFAULT_MAX_ENTRIES = 100
    }
}
