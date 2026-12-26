package com.sctv.dl.core.data.database

import com.sctv.dl.core.data.database.entity.toDomain
import com.sctv.dl.core.data.database.entity.toEntity
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class EntityMappingTest {

    @Test
    fun `WatchHistoryEntry round-trips cleanly through WatchHistoryEntity`() {
        val original = WatchHistoryEntry(
            contentId = "2136054622989758465",
            programmeId = "1",
            programmeName = "四川新闻联播",
            dateId = "10790",
            broadcastDate = "2026-12-26",
            title = "完整版新闻",
            coverUrl = "https://kscgc.scgchc.com/sctv/a.jpg",
            positionMs = 45_000L,
            durationMs = 180_000L,
            watchedAtEpochMs = 1_700_000_000_000L,
        )

        assertEquals(original, original.toEntity().toDomain())
    }

    @Test
    fun `SavedVideoEntry round-trips cleanly through SavedVideoEntity`() {
        val original = SavedVideoEntry(
            contentId = "c-1",
            programmeId = "1",
            programmeName = "四川新闻联播",
            dateId = "10790",
            broadcastDate = "2026-12-26",
            title = "收藏视频",
            coverUrl = null,
            savedAtMs = 1_700_000_001_000L,
        )

        assertEquals(original, original.toEntity().toDomain())
    }

    @Test
    fun `DownloadTask round-trips and degrades unknown enum names safely`() {
        val original = DownloadTask(
            contentId = "c-1",
            programmeId = "1",
            programmeName = "四川新闻联播",
            dateId = "10790",
            broadcastDate = "2026-12-26",
            title = "下载视频",
            coverUrl = null,
            sourceUrl = "https://fscgc.scgchc.com/a.mp4",
            quality = DownloadQuality.STANDARD,
            sanitizedFilename = "2026-12-26_下载视频.mp4",
            status = DownloadStatus.COMPLETED,
            downloadedBytes = 1024L,
            totalBytes = 1024L,
            mediaStoreUri = "content://media/external/video/media/1",
            createdAtEpochMs = 100L,
            updatedAtEpochMs = 200L,
        )

        assertEquals(original, original.toEntity().toDomain())

        val degraded = original.toEntity()
            .copy(quality = "UNKNOWN_Q", status = "UNKNOWN_S")
            .toDomain()
        assertEquals(DownloadQuality.ORIGINAL, degraded.quality)
        assertEquals(DownloadStatus.FAILED, degraded.status)
    }
}
