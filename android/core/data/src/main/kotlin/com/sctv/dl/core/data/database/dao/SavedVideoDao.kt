package com.sctv.dl.core.data.database.dao

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Upsert
import com.sctv.dl.core.data.database.entity.SavedVideoEntity
import kotlinx.coroutines.flow.Flow

/**
 * Data access object for locally bookmarked single videos with atomic toggle & retention cap.
 */
@Dao
interface SavedVideoDao {

    /** Streams all bookmarked videos ordered most-recently-saved first. */
    @Query("SELECT * FROM saved_videos ORDER BY saved_at_epoch_ms DESC, content_id ASC")
    fun observeAll(): Flow<List<SavedVideoEntity>>

    /** Streams whether [contentId] is currently present in the saved-videos table. */
    @Query("SELECT EXISTS(SELECT 1 FROM saved_videos WHERE content_id = :contentId)")
    fun observeIsSaved(contentId: String): Flow<Boolean>

    /** Internal helper used by [toggle]. */
    @Query("SELECT * FROM saved_videos WHERE content_id = :contentId")
    suspend fun getByContentIdInternal(contentId: String): SavedVideoEntity?

    /** Internal helper used by [upsertAndTrim]. */
    @Upsert
    suspend fun upsertInternal(entry: SavedVideoEntity)

    /** Internal helper used by [upsertAndTrim]. */
    @Query(
        """
        DELETE FROM saved_videos
        WHERE content_id NOT IN (
            SELECT content_id FROM saved_videos
            ORDER BY saved_at_epoch_ms DESC, content_id ASC
            LIMIT :maxEntries
        )
        """,
    )
    suspend fun trimToLimitInternal(maxEntries: Int)

    /** Atomically upserts [entry] and evicts rows beyond [maxEntries]. */
    @Transaction
    suspend fun upsertAndTrim(
        entry: SavedVideoEntity,
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
    ) {
        upsertInternal(entry)
        trimToLimitInternal(maxEntries.coerceAtLeast(0))
    }

    /**
     * Atomically toggles bookmark state for [entry].
     * Returns `true` when newly saved, or `false` when an existing bookmark was removed.
     */
    @Transaction
    suspend fun toggle(
        entry: SavedVideoEntity,
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
    ): Boolean {
        val existing = getByContentIdInternal(entry.contentId)
        if (existing != null) {
            deleteByContentId(entry.contentId)
            return false
        }

        upsertAndTrim(entry = entry, maxEntries = maxEntries)
        return true
    }

    /** Deletes the saved video entry for [contentId], if present. */
    @Query("DELETE FROM saved_videos WHERE content_id = :contentId")
    suspend fun deleteByContentId(contentId: String)

    /** Removes every row from the saved-videos table. */
    @Query("DELETE FROM saved_videos")
    suspend fun clearAll()

    companion object {
        /** Generous retention cap protecting on-device storage while keeping bookmarks durable. */
        const val DEFAULT_MAX_ENTRIES = 500
    }
}
