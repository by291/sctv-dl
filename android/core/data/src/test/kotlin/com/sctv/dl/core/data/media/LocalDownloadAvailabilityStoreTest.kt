package com.sctv.dl.core.data.media

import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class LocalDownloadAvailabilityStoreTest {

    @Test
    fun `caches URI readability probes and supports markUnavailable and forceRecheck`() = runTest {
        val probeCount = AtomicInteger(0)
        var uri1Readable = true
        val repo = object : DownloadRepository {
            override fun observeAllTasks(): Flow<List<DownloadTask>> = emptyFlow()
            override fun observeCompletedTasks(): Flow<List<DownloadTask>> = emptyFlow()
            override fun observeActiveCount(): Flow<Int> = emptyFlow()
            override fun observeTask(contentId: String): Flow<DownloadTask?> = emptyFlow()
            override suspend fun getTask(contentId: String): DownloadTask? = null
            override suspend fun isLocalFileReadable(uri: String?): Boolean {
                probeCount.incrementAndGet()
                return uri == "content://media/1" && uri1Readable
            }
        }
        val store = LocalDownloadAvailabilityStore(repo)
        val tasks = listOf(
            sampleCompleted("c1", "content://media/1"),
            sampleCompleted("c2", "content://media/2"),
        )

        val first = store.filterReadable(tasks)
        assertEquals(listOf("c1"), first.map { it.contentId })
        assertEquals(2, probeCount.get())

        // Cached pass should not hit ContentResolver again.
        val cached = store.filterReadable(tasks)
        assertEquals(listOf("c1"), cached.map { it.contentId })
        assertEquals(2, probeCount.get())

        // Marking unavailable updates state immediately without probing.
        store.markUnavailable("content://media/1")
        assertEquals(false, store.availabilityByUri.value["content://media/1"])

        // Force recheck re-probes all current URIs.
        uri1Readable = false
        val rechecked = store.filterReadable(tasks, forceRecheck = true)
        assertTrue(rechecked.isEmpty())
        assertEquals(4, probeCount.get())
    }

    @Test
    fun `LiveTransferProgressStore publishes and clears transfer metrics`() {
        val store = LiveTransferProgressStore()
        store.update("c1", downloadedBytes = 500L, totalBytes = 1_000L, speedBytesPerSec = 250L)
        assertEquals(500L, store.progressByContentId.value["c1"]?.downloadedBytes)

        store.clear("c1")
        assertTrue(store.progressByContentId.value.isEmpty())
    }

    private fun sampleCompleted(contentId: String, uri: String) = DownloadTask(
        contentId = contentId,
        programmeId = "p1",
        programmeName = "四川新闻联播",
        dateId = "d1",
        broadcastDate = "2026-12-26",
        title = "视频 $contentId",
        coverUrl = null,
        sourceUrl = "https://fscgc.scgchc.com/$contentId.mp4",
        quality = DownloadQuality.ORIGINAL,
        sanitizedFilename = "$contentId.mp4",
        status = DownloadStatus.COMPLETED,
        mediaStoreUri = uri,
    )
}
