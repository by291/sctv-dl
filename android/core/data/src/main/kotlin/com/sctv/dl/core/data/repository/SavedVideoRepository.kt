package com.sctv.dl.core.data.repository

import com.sctv.dl.core.data.database.dao.SavedVideoDao
import com.sctv.dl.core.data.database.entity.SavedVideoEntity
import com.sctv.dl.core.data.database.entity.toDomain
import com.sctv.dl.core.data.database.entity.toEntity
import com.sctv.dl.core.model.SavedVideoEntry
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/**
 * Repository managing locally bookmarked single videos for later re-watching.
 */
interface SavedVideoRepository {

    /**
     * Streams all bookmarked videos ordered most-recently-saved first.
     */
    fun observeSavedVideos(): Flow<List<SavedVideoEntry>>

    /**
     * Streams whether [contentId] is currently bookmarked.
     */
    fun observeIsSaved(contentId: String): Flow<Boolean>

    /**
     * Toggles bookmark state for [entry].
     *
     * Returns `true` when newly saved, or `false` when removed or ignored due to missing IDs.
     */
    suspend fun toggle(entry: SavedVideoEntry): Boolean

    /**
     * Saves or restores [entry] while preserving its [SavedVideoEntry.savedAtMs] timestamp
     * (used by undo-delete snackbars).
     */
    suspend fun save(entry: SavedVideoEntry)

    /**
     * Removes the bookmark for [contentId], if present.
     */
    suspend fun remove(contentId: String)

    /**
     * Clears every persisted video bookmark.
     */
    suspend fun clearAll()
}

/**
 * Room-backed [SavedVideoRepository] delegating persistence and atomic retention trimming to
 * [SavedVideoDao].
 */
@Singleton
class DefaultSavedVideoRepository @Inject constructor(
    private val savedVideoDao: SavedVideoDao,
) : SavedVideoRepository {

    override fun observeSavedVideos(): Flow<List<SavedVideoEntry>> =
        savedVideoDao.observeAll().map { entities ->
            entities.map(SavedVideoEntity::toDomain)
        }

    override fun observeIsSaved(contentId: String): Flow<Boolean> =
        savedVideoDao.observeIsSaved(contentId)

    override suspend fun toggle(entry: SavedVideoEntry): Boolean {
        if (!hasValidRoutingKeys(entry)) {
            return false
        }

        return savedVideoDao.toggle(
            entry = entry.toEntity(),
            maxEntries = SavedVideoDao.DEFAULT_MAX_ENTRIES,
        )
    }

    override suspend fun save(entry: SavedVideoEntry) {
        if (!hasValidRoutingKeys(entry)) {
            return
        }

        savedVideoDao.upsertAndTrim(
            entry = entry.toEntity(),
            maxEntries = SavedVideoDao.DEFAULT_MAX_ENTRIES,
        )
    }

    override suspend fun remove(contentId: String) {
        savedVideoDao.deleteByContentId(contentId)
    }

    override suspend fun clearAll() {
        savedVideoDao.clearAll()
    }

    private fun hasValidRoutingKeys(entry: SavedVideoEntry): Boolean =
        entry.contentId.isNotBlank() &&
            entry.programmeId.isNotBlank() &&
            entry.dateId.isNotBlank()
}
