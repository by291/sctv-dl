package com.sctv.dl.core.data.media

import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class MediaSourceResolverTest {

    @Test
    fun `initial load returns readable completed local download preserving its quality`() = runTest {
        val localUri = "content://media/external/video/media/42"
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "c1",
                    quality = DownloadQuality.STANDARD,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = localUri,
                ),
            ),
            readableUris = setOf(localUri),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)

        val resolved = resolver.resolvePlaybackSource(sampleContent("c1"), preferredQuality = null)
        assertEquals(
            ResolvedPlaybackSource(uri = localUri, quality = DownloadQuality.STANDARD, isLocal = true),
            resolved,
        )
    }

    @Test
    fun `explicit quality switch chooses online stream when downloaded file quality differs`() = runTest {
        val localUri = "content://media/external/video/media/42"
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "c1",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = localUri,
                ),
            ),
            readableUris = setOf(localUri),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)
        val content = sampleContent("c1")

        val standardSource = resolver.resolvePlaybackSource(content, preferredQuality = DownloadQuality.STANDARD)
        assertEquals(
            ResolvedPlaybackSource(
                uri = content.standardVideoUrl!!,
                quality = DownloadQuality.STANDARD,
                isLocal = false,
            ),
            standardSource,
        )
        assertTrue(downloadRepo.checkedUris.isEmpty())

        val originalSource = resolver.resolvePlaybackSource(content, preferredQuality = DownloadQuality.ORIGINAL)
        assertEquals(
            ResolvedPlaybackSource(
                uri = localUri,
                quality = DownloadQuality.ORIGINAL,
                isLocal = true,
            ),
            originalSource,
        )
    }

    @Test
    fun `falls back to online URL when local file is unreadable or deleted externally`() = runTest {
        val deletedUri = "content://media/external/video/media/999"
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "c1",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = deletedUri,
                ),
            ),
            readableUris = emptySet(),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)
        val content = sampleContent("c1")

        assertEquals(
            ResolvedPlaybackSource(
                uri = content.videoUrl!!,
                quality = DownloadQuality.ORIGINAL,
                isLocal = false,
            ),
            resolver.resolvePlaybackSource(content, preferredQuality = null),
        )
        assertEquals(
            ResolvedPlaybackSource(
                uri = content.videoUrl!!,
                quality = DownloadQuality.ORIGINAL,
                isLocal = false,
            ),
            resolver.resolvePlaybackSource(content, preferredQuality = DownloadQuality.ORIGINAL),
        )
        assertNull(resolver.resolveOfflineOnly("c1"))
    }

    @Test
    fun `returns null when explicitly requested quality has neither matching local nor remote URL`() = runTest {
        val localUri = "content://media/external/video/media/77"
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "c1",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = localUri,
                ),
            ),
            readableUris = setOf(localUri),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)
        val originalOnlyContent = sampleContent("c1").copy(standardVideoUrl = null)

        assertNull(resolver.resolvePlaybackSource(originalOnlyContent, preferredQuality = DownloadQuality.STANDARD))
    }

    @Test
    fun `resolveOfflineOnly ignores non-completed and blank-uri tasks`() = runTest {
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "downloading",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.DOWNLOADING,
                    mediaStoreUri = "content://media/external/video/media/1",
                ),
                sampleTask(
                    contentId = "blank-uri",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = "   ",
                ),
                sampleTask(
                    contentId = "ready",
                    quality = DownloadQuality.STANDARD,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = "content://media/external/video/media/2",
                ),
            ),
            readableUris = setOf(
                "content://media/external/video/media/1",
                "content://media/external/video/media/2",
            ),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)

        assertNull(resolver.resolveOfflineOnly("missing"))
        assertNull(resolver.resolveOfflineOnly("downloading"))
        assertNull(resolver.resolveOfflineOnly("blank-uri"))
        assertEquals(
            ResolvedPlaybackSource(
                uri = "content://media/external/video/media/2",
                quality = DownloadQuality.STANDARD,
                isLocal = true,
            ),
            resolver.resolveOfflineOnly("ready"),
        )
    }

    @Test
    fun `initial load falls back to standardVideoUrl when videoUrl is null and still plays local for unplayable row`() = runTest {
        val localUri = "content://media/external/video/media/88"
        val downloadRepo = FakeDownloadRepository(
            tasks = listOf(
                sampleTask(
                    contentId = "offline-only",
                    quality = DownloadQuality.ORIGINAL,
                    status = DownloadStatus.COMPLETED,
                    mediaStoreUri = localUri,
                ),
            ),
            readableUris = setOf(localUri),
        )
        val resolver = DefaultMediaSourceResolver(downloadRepo)

        val standardOnly = sampleContent("sd-only").copy(videoUrl = null)
        assertEquals(
            ResolvedPlaybackSource(
                uri = standardOnly.standardVideoUrl!!,
                quality = DownloadQuality.STANDARD,
                isLocal = false,
            ),
            resolver.resolvePlaybackSource(standardOnly, preferredQuality = null),
        )

        val unplayableWithLocal = sampleContent("offline-only").copy(
            videoUrl = null,
            standardVideoUrl = null,
            playable = false,
        )
        assertEquals(
            ResolvedPlaybackSource(
                uri = localUri,
                quality = DownloadQuality.ORIGINAL,
                isLocal = true,
            ),
            resolver.resolvePlaybackSource(unplayableWithLocal, preferredQuality = null),
        )

        val unplayableRemote = sampleContent("dead").copy(
            videoUrl = "https://untrusted.example.com/bad.mp4",
            standardVideoUrl = null,
            playable = false,
        )
        assertNull(resolver.resolvePlaybackSource(unplayableRemote, preferredQuality = null))
    }

    private fun sampleContent(id: String): ProgrammeContent = ProgrammeContent(
        id = id,
        title = "测试内容 $id",
        coverUrl = "https://img.sctv.com/$id.jpg",
        videoUrl = "https://vod.sctv.com/$id.mp4",
        standardVideoUrl = "https://vod.sctv.com/$id-sd.mp4",
        pubTime = "2026-12-25 18:30:00",
        playable = true,
    )

    private fun sampleTask(
        contentId: String,
        quality: DownloadQuality,
        status: DownloadStatus,
        mediaStoreUri: String?,
    ): DownloadTask = DownloadTask(
        contentId = contentId,
        programmeId = "p1",
        programmeName = "四川新闻联播",
        dateId = "d1",
        broadcastDate = "2026-12-25",
        title = "测试内容 $contentId",
        coverUrl = null,
        sourceUrl = "https://vod.sctv.com/$contentId.mp4",
        quality = quality,
        sanitizedFilename = "$contentId.mp4",
        status = status,
        mediaStoreUri = mediaStoreUri,
    )

    private class FakeDownloadRepository(
        tasks: List<DownloadTask>,
        private val readableUris: Set<String>,
    ) : DownloadRepository {
        private val state = MutableStateFlow(tasks)
        val checkedUris: MutableList<String> = mutableListOf()

        override fun observeAllTasks(): Flow<List<DownloadTask>> = state

        override fun observeCompletedTasks(): Flow<List<DownloadTask>> =
            state.map { list -> list.filter { it.status == DownloadStatus.COMPLETED } }

        override fun observeActiveCount(): Flow<Int> =
            state.map { list ->
                list.count { it.status == DownloadStatus.QUEUED || it.status == DownloadStatus.DOWNLOADING }
            }

        override fun observeTask(contentId: String): Flow<DownloadTask?> =
            state.map { list -> list.firstOrNull { it.contentId == contentId } }

        override suspend fun getTask(contentId: String): DownloadTask? =
            state.value.firstOrNull { it.contentId == contentId }

        override suspend fun isLocalFileReadable(uri: String?): Boolean {
            if (uri.isNullOrBlank()) return false
            checkedUris += uri
            return uri in readableUris
        }
    }
}
