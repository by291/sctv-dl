package com.sctv.dl.core.data.repository

import com.sctv.dl.core.data.database.dao.SavedVideoDao
import com.sctv.dl.core.data.database.entity.SavedVideoEntity
import com.sctv.dl.core.model.SavedVideoEntry
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SavedVideoRepositoryTest {

    private class FakeSavedVideoDao : SavedVideoDao {
        private val rows = MutableStateFlow<List<SavedVideoEntity>>(emptyList())

        override fun observeAll(): Flow<List<SavedVideoEntity>> =
            rows.map { list ->
                list.sortedWith(
                    compareByDescending<SavedVideoEntity> { it.savedAtEpochMs }
                        .thenBy { it.contentId },
                )
            }

        override fun observeIsSaved(contentId: String): Flow<Boolean> =
            rows.map { list -> list.any { it.contentId == contentId } }

        override suspend fun getByContentIdInternal(contentId: String): SavedVideoEntity? =
            rows.value.firstOrNull { it.contentId == contentId }

        override suspend fun upsertInternal(entry: SavedVideoEntity) {
            rows.value = rows.value.filterNot { it.contentId == entry.contentId } + entry
        }

        override suspend fun trimToLimitInternal(maxEntries: Int) {
            rows.value = rows.value
                .sortedWith(
                    compareByDescending<SavedVideoEntity> { it.savedAtEpochMs }
                        .thenBy { it.contentId },
                )
                .take(maxEntries.coerceAtLeast(0))
        }

        override suspend fun deleteByContentId(contentId: String) {
            rows.value = rows.value.filterNot { it.contentId == contentId }
        }

        override suspend fun clearAll() {
            rows.value = emptyList()
        }
    }

    private fun entry(
        contentId: String,
        savedAtMs: Long = 1_000L,
        programmeId: String = "p1",
        dateId: String = "d1",
    ) = SavedVideoEntry(
        contentId = contentId,
        programmeId = programmeId,
        programmeName = "四川新闻联播",
        dateId = dateId,
        broadcastDate = "2026-12-26",
        title = "视频 $contentId",
        coverUrl = "https://img/$contentId.jpg",
        savedAtMs = savedAtMs,
    )

    @Test
    fun `toggle adds and removes bookmarks while observing reactive state`() = runTest {
        val repository = DefaultSavedVideoRepository(FakeSavedVideoDao())

        assertFalse(repository.observeIsSaved("c1").first())

        assertTrue(repository.toggle(entry(contentId = "c1", savedAtMs = 1_000L)))
        assertTrue(repository.observeIsSaved("c1").first())

        assertTrue(repository.toggle(entry(contentId = "c2", savedAtMs = 2_000L)))
        assertEquals(
            listOf("c2", "c1"),
            repository.observeSavedVideos().first().map { it.contentId },
        )

        assertFalse(repository.toggle(entry(contentId = "c1", savedAtMs = 3_000L)))
        assertFalse(repository.observeIsSaved("c1").first())
        assertEquals(
            listOf("c2"),
            repository.observeSavedVideos().first().map { it.contentId },
        )
    }

    @Test
    fun `ignores invalid routing keys and supports save restoration, remove, and clearAll`() = runTest {
        val repository = DefaultSavedVideoRepository(FakeSavedVideoDao())

        assertFalse(repository.toggle(entry(contentId = "")))
        assertFalse(repository.toggle(entry(contentId = "c1", programmeId = "")))
        assertFalse(repository.toggle(entry(contentId = "c1", dateId = "")))
        assertTrue(repository.observeSavedVideos().first().isEmpty())

        val original = entry(contentId = "c1", savedAtMs = 5_000L)
        repository.save(original)
        repository.save(entry(contentId = "c2", savedAtMs = 6_000L))

        // Removing and restoring preserves original timestamp ordering (`c2` still ahead of `c1`).
        repository.remove("c1")
        assertEquals(listOf("c2"), repository.observeSavedVideos().first().map { it.contentId })

        repository.save(original)
        assertEquals(
            listOf("c2", "c1"),
            repository.observeSavedVideos().first().map { it.contentId },
        )

        repository.clearAll()
        assertTrue(repository.observeSavedVideos().first().isEmpty())
    }
}
