package com.sctv.dl.core.database.dao

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Upsert
import com.sctv.dl.core.database.entity.SavedVideoEntity
import kotlinx.coroutines.flow.Flow

/**
 * Data access object for locally bookmarked single videos.
 *
 * Queries tie-break equal timestamps by `content_id ASC` so both [observeAll] and [trimToLimit]
 * agree on deterministic ordering.
 */
@Dao
interface SavedVideoDao {

    /**
     * Streams all bookmarked videos ordered most-recently-saved first.
     */
    @Query("SELECT * FROM saved_videos ORDER BY saved_at_epoch_ms DESC, content_id ASC")
    fun observeAll(): Flow<List<SavedVideoEntity>>

    /**
     * Streams whether [contentId] is currently present in the saved-videos table.
     */
    @Query("SELECT EXISTS(SELECT 1 FROM saved_videos WHERE content_id = :contentId)")
    fun observeIsSaved(contentId: String): Flow<Boolean>

    /**
     * Looks up a single saved video by its upstream content identifier.
     */
    @Query("SELECT * FROM saved_videos WHERE content_id = :contentId")
    suspend fun getByContentId(contentId: String): SavedVideoEntity?

    /**
     * Inserts or replaces [entry] without trimming older rows.
     *
     * Prefer [upsertAndTrim] from application code so the retention cap is enforced atomically.
     */
    @Upsert
    suspend fun upsert(entry: SavedVideoEntity)

    /**
     * Deletes all rows except the top [maxEntries] entries ordered most-recently-saved first.
     */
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
    suspend fun trimToLimit(maxEntries: Int)

    /**
     * Atomically upserts [entry] and evicts rows beyond the [maxEntries] most recently saved items.
     *
     * Negative limits are coerced to `0` because SQLite interprets `LIMIT -1` as unbounded.
     */
    @Transaction
    suspend fun upsertAndTrim(
        entry: SavedVideoEntity,
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
    ) {
        upsert(entry)
        trimToLimit(maxEntries.coerceAtLeast(0))
    }

    /**
     * Atomically toggles bookmark state for [entry].
     *
     * Returns `true` when [entry] was newly saved, or `false` when an existing bookmark was removed.
     */
    @Transaction
    suspend fun toggle(
        entry: SavedVideoEntity,
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
    ): Boolean {
        val existing = getByContentId(entry.contentId)
        if (existing != null) {
            deleteByContentId(entry.contentId)
            return false
        }

        upsertAndTrim(entry = entry, maxEntries = maxEntries)
        return true
    }

    /**
     * Deletes the saved video entry for [contentId], if present.
     */
    @Query("DELETE FROM saved_videos WHERE content_id = :contentId")
    suspend fun deleteByContentId(contentId: String)

    /**
     * Removes every row from the saved-videos table.
     */
    @Query("DELETE FROM saved_videos")
    suspend fun clearAll()

    companion object {
        /** Generous retention cap protecting on-device storage while keeping bookmarks durable. */
        const val DEFAULT_MAX_ENTRIES = 500
    }
}
