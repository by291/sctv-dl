package com.sctv.dl.core.database

import com.sctv.dl.core.database.dao.SavedVideoDao
import com.sctv.dl.core.database.dao.WatchHistoryDao
import com.sctv.dl.core.database.entity.DownloadTaskEntity
import com.sctv.dl.core.database.entity.SavedVideoEntity
import com.sctv.dl.core.database.entity.WatchHistoryEntity
import com.sctv.dl.core.database.entity.toDomain
import com.sctv.dl.core.database.entity.toEntity
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.SavedVideoEntry
import com.sctv.dl.core.model.WatchHistoryEntry
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.EnumSource

class EntityMappingTest {

    @Test
    fun `watch history entry round-trips all fields including 19-digit IDs`() {
        val domain = WatchHistoryEntry(
            contentId = "1890123456789012345",
            programmeId = "1890000000000000001",
            programmeName = "四川新闻联播",
            dateId = "1890111111111111111",
            broadcastDate = "2026-12-25",
            title = "20261225 四川新闻联播 完整版",
            coverUrl = "https://kscgc.scgchc.com/cover.jpg",
            positionMs = 45_200L,
            durationMs = 1_800_000L,
            watchedAtEpochMs = 1_798_200_000_000L,
        )

        val entity: WatchHistoryEntity = domain.toEntity()
        assertEquals(domain.contentId, entity.contentId)
        assertEquals(domain.programmeId, entity.programmeId)
        assertEquals(domain.dateId, entity.dateId)
        assertEquals(domain.watchedAtEpochMs, entity.watchedAtEpochMs)
        assertEquals(domain, entity.toDomain())
    }

    @Test
    fun `watch history entry preserves null optional metadata`() {
        val domain = WatchHistoryEntry(
            contentId = "1890123456789012346",
            programmeId = "1890000000000000002",
            programmeName = "黄金30分",
            dateId = "1890111111111111112",
            broadcastDate = null,
            title = "片段一",
            coverUrl = null,
            positionMs = 0L,
            durationMs = 0L,
            watchedAtEpochMs = 1_798_200_123_456L,
        )

        val mapped = domain.toEntity().toDomain()
        assertNull(mapped.broadcastDate)
        assertNull(mapped.coverUrl)
        assertEquals(domain, mapped)
    }

    @Test
    fun `download task round-trips all fields including resume headers and nullable URIs`() {
        val domain = DownloadTask(
            contentId = "1890987654321098765",
            programmeId = "1890000000000000003",
            programmeName = "今日视点",
            dateId = "1890222222222222222",
            broadcastDate = "2026-12-24",
            title = "专题报道",
            coverUrl = "https://kscgc.scgchc.com/thumb.png",
            sourceUrl = "https://fscgc.scgchc.com/video/1890987654321098765.mp4",
            quality = DownloadQuality.STANDARD,
            sanitizedFilename = "今日视点_2026-12-24_专题报道_1890987654321098765.mp4",
            status = DownloadStatus.COMPLETED,
            downloadedBytes = 104_857_600L,
            totalBytes = 104_857_600L,
            speedBytesPerSec = 0L,
            eTag = "\"abc123-def456\"",
            lastModified = "Thu, 24 Dec 2026 12:00:00 GMT",
            stagingPath = null,
            mediaStoreUri = "content://media/external/video/media/42",
            errorMessage = null,
            createdAtEpochMs = 1_798_100_000_000L,
            updatedAtEpochMs = 1_798_100_060_000L,
        )

        val entity: DownloadTaskEntity = domain.toEntity()
        assertEquals("STANDARD", entity.quality)
        assertEquals("COMPLETED", entity.status)
        assertEquals("content://media/external/video/media/42", entity.mediaStoreUri)
        assertNull(entity.stagingPath)
        assertNull(entity.errorMessage)
        assertEquals(domain, entity.toDomain())
    }

    @Test
    fun `download task preserves unknown content length and nullable fields`() {
        val domain = DownloadTask(
            contentId = "1890987654321098766",
            programmeId = "1890000000000000004",
            programmeName = "新闻现场",
            dateId = "1890333333333333333",
            broadcastDate = null,
            title = "现场直击",
            coverUrl = null,
            sourceUrl = "http://h264.sctv-tf.com/clip.mp4",
            quality = DownloadQuality.ORIGINAL,
            sanitizedFilename = "新闻现场_现场直击_1890987654321098766.mp4",
            status = DownloadStatus.QUEUED,
            downloadedBytes = 0L,
            totalBytes = -1L,
            speedBytesPerSec = 0L,
            eTag = null,
            lastModified = null,
            stagingPath = "/data/user/0/com.sctv.dl/cache/downloads/1890987654321098766.part",
            mediaStoreUri = null,
            errorMessage = null,
            createdAtEpochMs = 1_798_100_000_000L,
            updatedAtEpochMs = 1_798_100_000_000L,
        )

        val mapped = domain.toEntity().toDomain()
        assertEquals(-1L, mapped.totalBytes)
        assertNull(mapped.broadcastDate)
        assertNull(mapped.coverUrl)
        assertNull(mapped.eTag)
        assertNull(mapped.lastModified)
        assertNull(mapped.mediaStoreUri)
        assertNull(mapped.errorMessage)
        assertEquals(domain, mapped)
    }

    @ParameterizedTest
    @EnumSource(DownloadQuality::class)
    fun `all download qualities round-trip through entity`(quality: DownloadQuality) {
        val entity = sampleDownloadEntity(quality = quality.name, status = DownloadStatus.QUEUED.name)
        assertEquals(quality, entity.toDomain().quality)
    }

    @ParameterizedTest
    @EnumSource(DownloadStatus::class)
    fun `all download statuses round-trip through entity`(status: DownloadStatus) {
        val entity = sampleDownloadEntity(quality = DownloadQuality.ORIGINAL.name, status = status.name)
        assertEquals(status, entity.toDomain().status)
    }

    @Test
    fun `unknown persisted enums fall back safely`() {
        val entity = sampleDownloadEntity(quality = "ULTRA_LEGACY", status = "UNKNOWN_STATE")
        val domain = entity.toDomain()

        assertEquals(DownloadQuality.ORIGINAL, domain.quality)
        assertEquals(DownloadStatus.FAILED, domain.status)
    }

    @Test
    fun `default retention caps, migration versions, and database name are stable`() {
        assertEquals(100, WatchHistoryDao.DEFAULT_MAX_ENTRIES)
        assertEquals(500, SavedVideoDao.DEFAULT_MAX_ENTRIES)
        assertEquals(1, SctvDatabase.MIGRATION_1_2.startVersion)
        assertEquals(2, SctvDatabase.MIGRATION_1_2.endVersion)
        assertEquals("sctv_dl.db", SctvDatabase.DATABASE_NAME)
    }

    @Test
    fun `saved video entry round-trips all fields including nullable metadata and 19-digit IDs`() {
        val full = SavedVideoEntry(
            contentId = "1890123456789012345",
            programmeId = "1890000000000000001",
            programmeName = "四川新闻联播",
            dateId = "1890111111111111111",
            broadcastDate = "2026-12-26",
            title = "20261226 四川新闻联播 完整版",
            coverUrl = "https://kscgc.scgchc.com/cover.jpg",
            savedAtMs = 1_798_260_000_000L,
        )

        val entity: SavedVideoEntity = full.toEntity()
        assertEquals(full.contentId, entity.contentId)
        assertEquals(full.savedAtMs, entity.savedAtEpochMs)
        assertEquals(full, entity.toDomain())

        val minimal = full.copy(broadcastDate = null, coverUrl = null)
        val roundTripped = minimal.toEntity().toDomain()
        assertNull(roundTripped.broadcastDate)
        assertNull(roundTripped.coverUrl)
        assertEquals(minimal, roundTripped)
    }

    private fun sampleDownloadEntity(
        quality: String,
        status: String,
    ) = DownloadTaskEntity(
        contentId = "1890987654321098799",
        programmeId = "1890000000000000009",
        programmeName = "测试栏目",
        dateId = "1890444444444444444",
        broadcastDate = "2026-12-25",
        title = "测试视频",
        coverUrl = null,
        sourceUrl = "https://fscgc.scgchc.com/test.mp4",
        quality = quality,
        sanitizedFilename = "test.mp4",
        status = status,
        downloadedBytes = 1024L,
        totalBytes = 2048L,
        speedBytesPerSec = 512L,
        eTag = null,
        lastModified = null,
        stagingPath = null,
        mediaStoreUri = null,
        errorMessage = "sample error",
        createdAtEpochMs = 1_000L,
        updatedAtEpochMs = 2_000L,
    )
}
