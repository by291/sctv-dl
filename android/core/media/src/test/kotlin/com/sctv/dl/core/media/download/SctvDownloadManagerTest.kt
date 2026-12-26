package com.sctv.dl.core.media.download

import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.dao.DownloadTaskStatusRow
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.data.media.LiveTransferProgressStore
import com.sctv.dl.core.data.repository.LocalUriAvailabilityChecker
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.search.CachedSearchClip
import java.io.File
import java.io.IOException
import java.nio.file.Path
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class SctvDownloadManagerTest {

    @TempDir
    lateinit var tempDir: Path

    @Test
    fun `enqueueSingle uses ORIGINAL quality by default and sanitizes filename`() = runTest {
        val harness = createHarness()
        val content = sampleContent(
            id = "c1",
            title = "四川新闻联播: 第一集/测试",
            originalUrl = "https://fscgc.scgchc.com/c1-orig.mp4",
            standardUrl = "https://fscgc.scgchc.com/c1-sd.mp4",
        )

        val enqueued = harness.manager.enqueueSingle(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            content = content,
        )

        assertTrue(enqueued)
        val task = harness.dao.getByContentId("c1")
        assertNotNull(task)
        assertEquals("https://fscgc.scgchc.com/c1-orig.mp4", task!!.sourceUrl)
        assertEquals(DownloadQuality.ORIGINAL.name, task.quality)
        assertEquals(DownloadStatus.QUEUED.name, task.status)
        assertEquals("2026-12-25_四川新闻联播 第一集测试.mp4", task.sanitizedFilename)
        assertEquals(1, harness.scheduler.calls.size)
        assertFalse(harness.scheduler.calls.single())
    }

    @Test
    fun `enqueueSingle uses STANDARD when preferred and falls back to ORIGINAL when null`() = runTest {
        val harness = createHarness(
            initialPrefs = UserPreferences(
                defaultDownloadQuality = DownloadQuality.STANDARD,
                wifiOnlyDownloads = true,
            ),
        )
        val withStandard = sampleContent(
            id = "c-sd",
            title = "有标清",
            originalUrl = "https://fscgc.scgchc.com/sd-orig.mp4",
            standardUrl = "https://fscgc.scgchc.com/sd.mp4",
        )
        val withoutStandard = sampleContent(
            id = "c-orig-only",
            title = "仅原画",
            originalUrl = "https://fscgc.scgchc.com/only-orig.mp4",
            standardUrl = null,
        )

        assertTrue(
            harness.manager.enqueueSingle("p1", "节目", "d1", "2026-12-25", withStandard),
        )
        assertTrue(
            harness.manager.enqueueSingle("p1", "节目", "d1", "2026-12-25", withoutStandard),
        )

        val sdTask = harness.dao.getByContentId("c-sd")!!
        assertEquals(DownloadQuality.STANDARD.name, sdTask.quality)
        assertEquals("https://fscgc.scgchc.com/sd.mp4", sdTask.sourceUrl)

        val fallbackTask = harness.dao.getByContentId("c-orig-only")!!
        assertEquals(DownloadQuality.ORIGINAL.name, fallbackTask.quality)
        assertEquals("https://fscgc.scgchc.com/only-orig.mp4", fallbackTask.sourceUrl)
        assertEquals(listOf(true, true), harness.scheduler.calls)
    }

    @Test
    fun `enqueueBatch skips unplayable untrusted duplicates and active or completed items`() = runTest {
        val readableUri = "content://media/external/video/media/10"
        val harness = createHarness(readableUris = setOf(readableUri))
        harness.dao.upsert(
            sampleEntity(contentId = "already-active", status = DownloadStatus.DOWNLOADING),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "already-done",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = readableUri,
            ),
        )
        harness.dao.upsert(
            sampleEntity(contentId = "already-paused", status = DownloadStatus.PAUSED),
        )

        val contents = listOf(
            sampleContent("already-active", "活跃中"),
            sampleContent("already-done", "已完成"),
            sampleContent("already-paused", "已暂停"),
            sampleContent("unplayable", "不可播放", playable = false),
            sampleContent("untrusted", "不受信任", originalUrl = "https://evil.example/v.mp4", standardUrl = null),
            sampleContent("new-1", "新增一"),
            sampleContent("new-1", "批内重复"),
            sampleContent("new-2", "新增二"),
        )

        val addedCount = harness.manager.enqueueBatch(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            contents = contents,
        )

        assertEquals(2, addedCount)
        assertEquals(DownloadStatus.QUEUED.name, harness.dao.getByContentId("new-1")!!.status)
        assertEquals(DownloadStatus.QUEUED.name, harness.dao.getByContentId("new-2")!!.status)
        assertEquals(DownloadStatus.DOWNLOADING.name, harness.dao.getByContentId("already-active")!!.status)
        assertEquals(DownloadStatus.COMPLETED.name, harness.dao.getByContentId("already-done")!!.status)
        assertEquals(DownloadStatus.PAUSED.name, harness.dao.getByContentId("already-paused")!!.status)
        assertNull(harness.dao.getByContentId("unplayable"))
        assertNull(harness.dao.getByContentId("untrusted"))
        assertEquals(1, harness.scheduler.calls.size)
    }

    @Test
    fun `pause keeps staging file and clears live progress while cancel removes part file`() = runTest {
        val harness = createHarness()
        val partFile = harness.stagingDirectory.stagingFileFor("c1")
        partFile.parentFile?.mkdirs()
        partFile.writeBytes("PARTIAL_BYTES".toByteArray())

        harness.dao.upsert(
            sampleEntity(
                contentId = "c1",
                status = DownloadStatus.DOWNLOADING,
                stagingPath = partFile.absolutePath,
                downloadedBytes = 13L,
                eTag = "\"etag-1\"",
            ),
        )
        harness.liveProgressStore.update("c1", 13L, 100L, 50L)

        harness.manager.pause("c1")
        assertEquals(DownloadStatus.PAUSED.name, harness.dao.getByContentId("c1")!!.status)
        assertTrue(partFile.exists())
        assertNull(harness.liveProgressStore.progressByContentId.value["c1"])

        harness.manager.resume("c1")
        assertEquals(DownloadStatus.QUEUED.name, harness.dao.getByContentId("c1")!!.status)
        assertEquals(1, harness.scheduler.calls.size)

        harness.manager.cancel("c1")
        val canceled = harness.dao.getByContentId("c1")!!
        assertEquals(DownloadStatus.CANCELED.name, canceled.status)
        assertEquals(0L, canceled.downloadedBytes)
        assertNull(canceled.eTag)
        assertNull(canceled.stagingPath)
        assertFalse(partFile.exists())
    }

    @Test
    fun `cancelAll atomically cancels queued downloading and paused tasks and cleans part files`() = runTest {
        val harness = createHarness()
        val activePart = harness.stagingDirectory.stagingFileFor("d1")
        val pausedPart = harness.stagingDirectory.stagingFileFor("p1")
        activePart.parentFile?.mkdirs()
        activePart.writeBytes("ACTIVE".toByteArray())
        pausedPart.writeBytes("PAUSED".toByteArray())

        harness.dao.upsert(sampleEntity("q1", DownloadStatus.QUEUED))
        harness.dao.upsert(sampleEntity("d1", DownloadStatus.DOWNLOADING, stagingPath = activePart.absolutePath))
        harness.dao.upsert(sampleEntity("p1", DownloadStatus.PAUSED, stagingPath = pausedPart.absolutePath))
        harness.dao.upsert(sampleEntity("done", DownloadStatus.COMPLETED))
        harness.liveProgressStore.update("d1", 10L, 100L, 5L)

        harness.manager.cancelAll()

        assertEquals(DownloadStatus.CANCELED.name, harness.dao.getByContentId("q1")!!.status)
        assertEquals(DownloadStatus.CANCELED.name, harness.dao.getByContentId("d1")!!.status)
        assertEquals(DownloadStatus.CANCELED.name, harness.dao.getByContentId("p1")!!.status)
        assertEquals(DownloadStatus.COMPLETED.name, harness.dao.getByContentId("done")!!.status)
        assertFalse(activePart.exists())
        assertFalse(pausedPart.exists())
        assertTrue(harness.liveProgressStore.progressByContentId.value.isEmpty())
    }

    @Test
    fun `pauseAll and resumeAll transition active and paused rows atomically`() = runTest {
        val harness = createHarness()
        harness.dao.upsert(sampleEntity("q1", DownloadStatus.QUEUED))
        harness.dao.upsert(sampleEntity("d1", DownloadStatus.DOWNLOADING))
        harness.dao.upsert(sampleEntity("done", DownloadStatus.COMPLETED))
        harness.liveProgressStore.update("d1", 20L, 100L, 10L)

        harness.manager.pauseAll()
        assertEquals(DownloadStatus.PAUSED.name, harness.dao.getByContentId("q1")!!.status)
        assertEquals(DownloadStatus.PAUSED.name, harness.dao.getByContentId("d1")!!.status)
        assertEquals(DownloadStatus.COMPLETED.name, harness.dao.getByContentId("done")!!.status)
        assertTrue(harness.liveProgressStore.progressByContentId.value.isEmpty())

        harness.manager.resumeAll()
        assertEquals(DownloadStatus.QUEUED.name, harness.dao.getByContentId("q1")!!.status)
        assertEquals(DownloadStatus.QUEUED.name, harness.dao.getByContentId("d1")!!.status)
        assertEquals(DownloadStatus.COMPLETED.name, harness.dao.getByContentId("done")!!.status)
        assertEquals(1, harness.scheduler.calls.size)
    }

    @Test
    fun `deleteCompleted removes local MediaStore file only when deleteLocalFile is true`() = runTest {
        val harness = createHarness()
        harness.dao.upsert(
            sampleEntity(
                contentId = "done-keep",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = "content://media/external/video/media/1",
            ),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "done-delete",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = "content://media/external/video/media/2",
            ),
        )

        harness.manager.deleteCompleted("done-keep", deleteLocalFile = false)
        assertNull(harness.dao.getByContentId("done-keep"))
        assertTrue(harness.publisher.deletedUris.isEmpty())

        harness.manager.deleteCompleted("done-delete", deleteLocalFile = true)
        assertNull(harness.dao.getByContentId("done-delete"))
        assertEquals(
            listOf("content://media/external/video/media/2"),
            harness.publisher.deletedUris,
        )
    }

    @Test
    fun `retry re-queues failed and canceled tasks and clears stale state when canceled`() = runTest {
        val harness = createHarness()
        val failedPart = harness.stagingDirectory.stagingFileFor("failed-1")
        failedPart.parentFile?.mkdirs()
        failedPart.writeBytes("RESUME_ME".toByteArray())

        harness.dao.upsert(
            sampleEntity(
                contentId = "failed-1",
                status = DownloadStatus.FAILED,
                stagingPath = failedPart.absolutePath,
                downloadedBytes = 9L,
                eTag = "\"e1\"",
                errorMessage = "timeout",
            ),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "canceled-1",
                status = DownloadStatus.CANCELED,
                downloadedBytes = 50L,
                eTag = "\"old\"",
            ),
        )

        harness.manager.retry("failed-1")
        val retriedFailed = harness.dao.getByContentId("failed-1")!!
        assertEquals(DownloadStatus.QUEUED.name, retriedFailed.status)
        assertEquals(9L, retriedFailed.downloadedBytes)
        assertEquals("\"e1\"", retriedFailed.eTag)
        assertNull(retriedFailed.errorMessage)

        harness.manager.retry("canceled-1")
        val retriedCanceled = harness.dao.getByContentId("canceled-1")!!
        assertEquals(DownloadStatus.QUEUED.name, retriedCanceled.status)
        assertEquals(0L, retriedCanceled.downloadedBytes)
        assertNull(retriedCanceled.eTag)
        assertEquals(2, harness.scheduler.calls.size)
    }

    @Test
    fun `redownload refreshes upstream stream URL when available and falls back when offline`() = runTest {
        val freshContent = sampleContent(
            id = "c-refresh",
            title = "最新标题",
            originalUrl = "https://fscgc.scgchc.com/c-refresh-new-token.mp4",
        )
        val harness = createHarness(
            upstreamContents = mapOf(("p1" to "d1") to listOf(freshContent)),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "c-refresh",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = "content://media/external/video/media/deleted",
            ),
        )

        assertTrue(harness.manager.redownload("c-refresh"))
        val refreshed = harness.dao.getByContentId("c-refresh")!!
        assertEquals(DownloadStatus.QUEUED.name, refreshed.status)
        assertEquals("https://fscgc.scgchc.com/c-refresh-new-token.mp4", refreshed.sourceUrl)
        assertEquals("最新标题", refreshed.title)
        assertNull(refreshed.mediaStoreUri)
        assertEquals(1, harness.scheduler.calls.size)

        // When upstream fails, redownload falls back to the stored trusted URL.
        val offlineHarness = createHarness(upstreamError = IOException("offline"))
        offlineHarness.dao.upsert(
            sampleEntity(
                contentId = "c-fallback",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = "content://media/external/video/media/deleted2",
            ),
        )

        assertTrue(offlineHarness.manager.redownload("c-fallback"))
        val fallback = offlineHarness.dao.getByContentId("c-fallback")!!
        assertEquals(DownloadStatus.QUEUED.name, fallback.status)
        assertEquals("https://fscgc.scgchc.com/c-fallback.mp4", fallback.sourceUrl)
        assertNull(fallback.mediaStoreUri)
    }

    @Test
    fun `re-enqueueing failed task after quality change deletes stale part file`() = runTest {
        val harness = createHarness(
            initialPrefs = UserPreferences(defaultDownloadQuality = DownloadQuality.STANDARD),
        )
        val stalePart = harness.stagingDirectory.stagingFileFor("c-switch")
        stalePart.parentFile?.mkdirs()
        stalePart.writeBytes("STALE_ORIGINAL_BYTES".toByteArray())

        harness.dao.upsert(
            sampleEntity(
                contentId = "c-switch",
                status = DownloadStatus.FAILED,
                stagingPath = stalePart.absolutePath,
                downloadedBytes = 20L,
                eTag = "\"etag-orig\"",
                errorMessage = "network reset",
            ).copy(
                quality = DownloadQuality.ORIGINAL.name,
                sourceUrl = "https://fscgc.scgchc.com/c-switch-orig.mp4",
                lastModified = "Wed, 25 Dec 2026 10:00:00 GMT",
                totalBytes = 1_000L,
            ),
        )

        val enqueued = harness.manager.enqueueSingle(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            content = sampleContent(
                id = "c-switch",
                title = "切换清晰度",
                originalUrl = "https://fscgc.scgchc.com/c-switch-orig.mp4",
                standardUrl = "https://fscgc.scgchc.com/c-switch-sd.mp4",
            ),
        )

        assertTrue(enqueued)
        assertFalse(stalePart.exists(), "Stale .part file must be deleted when quality/URL changes")
        val updated = harness.dao.getByContentId("c-switch")!!
        assertEquals(DownloadStatus.QUEUED.name, updated.status)
        assertEquals(DownloadQuality.STANDARD.name, updated.quality)
        assertEquals("https://fscgc.scgchc.com/c-switch-sd.mp4", updated.sourceUrl)
        assertEquals(0L, updated.downloadedBytes)
        assertEquals(-1L, updated.totalBytes)
        assertNull(updated.eTag)
        assertNull(updated.lastModified)
    }

    @Test
    fun `enqueueSingle deletes orphaned part file when no database row exists`() = runTest {
        val harness = createHarness()
        val orphanPart = harness.stagingDirectory.stagingFileFor("c-orphan")
        orphanPart.parentFile?.mkdirs()
        orphanPart.writeBytes("ORPHAN_BYTES".toByteArray())

        val enqueued = harness.manager.enqueueSingle(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            content = sampleContent(id = "c-orphan", title = "孤立缓存"),
        )

        assertTrue(enqueued)
        assertFalse(orphanPart.exists(), "Orphaned .part file must be deleted on fresh enqueue")
    }

    @Test
    fun `enqueueSingle and enqueueBatch re-enqueue completed tasks removed externally`() = runTest {
        val readableUri = "content://media/external/video/media/alive"
        val missingUri = "content://media/external/video/media/deleted"
        val harness = createHarness(readableUris = setOf(readableUri))

        harness.dao.upsert(
            sampleEntity(
                contentId = "done-alive",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = readableUri,
            ),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "done-deleted-single",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = missingUri,
            ),
        )
        harness.dao.upsert(
            sampleEntity(
                contentId = "done-deleted-batch",
                status = DownloadStatus.COMPLETED,
                mediaStoreUri = missingUri,
            ),
        )

        assertFalse(
            harness.manager.enqueueSingle(
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                content = sampleContent(id = "done-alive", title = "本地完好"),
            ),
        )
        assertEquals(DownloadStatus.COMPLETED.name, harness.dao.getByContentId("done-alive")!!.status)

        assertTrue(
            harness.manager.enqueueSingle(
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                content = sampleContent(id = "done-deleted-single", title = "相册已删单集"),
            ),
        )
        val requeuedSingle = harness.dao.getByContentId("done-deleted-single")!!
        assertEquals(DownloadStatus.QUEUED.name, requeuedSingle.status)
        assertNull(requeuedSingle.mediaStoreUri)

        val batchAdded = harness.manager.enqueueBatch(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            contents = listOf(
                sampleContent(id = "done-alive", title = "本地完好"),
                sampleContent(id = "done-deleted-batch", title = "相册已删批量"),
            ),
        )
        assertEquals(1, batchAdded)
        val requeuedBatch = harness.dao.getByContentId("done-deleted-batch")!!
        assertEquals(DownloadStatus.QUEUED.name, requeuedBatch.status)
        assertNull(requeuedBatch.mediaStoreUri)
    }

    private fun createHarness(
        initialPrefs: UserPreferences = UserPreferences(),
        readableUris: Set<String> = emptySet(),
        upstreamContents: Map<Pair<String, String>, List<ProgrammeContent>> = emptyMap(),
        upstreamError: Throwable? = null,
    ): TestHarness {
        val dao = FakeDownloadTaskDao()
        val prefs = FakePreferencesRepository(initialPrefs)
        val programmeRepo = FakeProgrammeRepository(upstreamContents, upstreamError)
        val scheduler = FakeDownloadWorkScheduler()
        val publisher = FakeVideoPublisher()
        val liveProgressStore = LiveTransferProgressStore()
        val stagingDirectory = object : DownloadStagingDirectory {
            override fun stagingFileFor(contentId: String): File =
                tempDir.resolve("downloads/$contentId.part").toFile()
        }
        val uriAvailabilityChecker = object : LocalUriAvailabilityChecker {
            override fun isReadable(uri: String): Boolean = uri in readableUris
        }
        val clock = AtomicLong(1_000L)
        val manager = DefaultSctvDownloadManager(
            downloadTaskDao = dao,
            preferencesRepository = prefs,
            programmeRepository = programmeRepo,
            workScheduler = scheduler,
            videoPublisher = publisher,
            stagingDirectory = stagingDirectory,
            uriAvailabilityChecker = uriAvailabilityChecker,
            liveProgressStore = liveProgressStore,
            availabilityStore = null,
            nowMs = { clock.getAndIncrement() },
        )
        return TestHarness(manager, dao, scheduler, publisher, stagingDirectory, liveProgressStore)
    }

    private fun sampleContent(
        id: String,
        title: String,
        originalUrl: String? = "https://fscgc.scgchc.com/$id.mp4",
        standardUrl: String? = "https://fscgc.scgchc.com/$id-sd.mp4",
        playable: Boolean = true,
    ): ProgrammeContent = ProgrammeContent(
        id = id,
        title = title,
        coverUrl = "https://kscgc.scgchc.com/$id.jpg",
        videoUrl = originalUrl,
        standardVideoUrl = standardUrl,
        pubTime = "2026-12-25 18:30:00",
        playable = playable,
    )

    private fun sampleEntity(
        contentId: String,
        status: DownloadStatus,
        stagingPath: String? = null,
        mediaStoreUri: String? = null,
        downloadedBytes: Long = 0L,
        eTag: String? = null,
        errorMessage: String? = null,
    ): DownloadTaskEntity = DownloadTaskEntity(
        contentId = contentId,
        programmeId = "p1",
        programmeName = "四川新闻联播",
        dateId = "d1",
        broadcastDate = "2026-12-25",
        title = "标题 $contentId",
        coverUrl = null,
        sourceUrl = "https://fscgc.scgchc.com/$contentId.mp4",
        quality = DownloadQuality.ORIGINAL.name,
        sanitizedFilename = "2026-12-25_$contentId.mp4",
        status = status.name,
        downloadedBytes = downloadedBytes,
        totalBytes = -1L,
        speedBytesPerSec = 0L,
        eTag = eTag,
        lastModified = null,
        stagingPath = stagingPath,
        mediaStoreUri = mediaStoreUri,
        errorMessage = errorMessage,
        createdAtEpochMs = 100L,
        updatedAtEpochMs = 100L,
    )

    private data class TestHarness(
        val manager: DefaultSctvDownloadManager,
        val dao: FakeDownloadTaskDao,
        val scheduler: FakeDownloadWorkScheduler,
        val publisher: FakeVideoPublisher,
        val stagingDirectory: DownloadStagingDirectory,
        val liveProgressStore: LiveTransferProgressStore,
    )

    private class FakeProgrammeRepository(
        private val contentsByKey: Map<Pair<String, String>, List<ProgrammeContent>>,
        private val error: Throwable?,
    ) : ProgrammeRepository {
        override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
            MutableStateFlow(emptyList())

        override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> = emptyList()

        override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> =
            emptyList()

        override suspend fun getContents(
            programmeId: String,
            dateId: String,
            forceRefresh: Boolean,
        ): List<ProgrammeContent> {
            error?.let { throw it }
            return contentsByKey[programmeId to dateId].orEmpty()
        }

        override fun clearMetadataCache() = Unit
    }

    private class FakeDownloadWorkScheduler : DownloadWorkScheduler {
        val calls = mutableListOf<Boolean>()

        override suspend fun ensureQueueScheduled(wifiOnly: Boolean) {
            calls.add(wifiOnly)
        }
    }

    private class FakeVideoPublisher : VideoPublisher {
        val deletedUris = mutableListOf<String>()

        override suspend fun publish(stagingFile: File, sanitizedFilename: String): String =
            "content://media/external/video/media/99"

        override suspend fun deletePublished(mediaStoreUri: String): Boolean {
            deletedUris.add(mediaStoreUri)
            return true
        }
    }

    private class FakePreferencesRepository(
        initial: UserPreferences,
    ) : PreferencesRepository {
        private val state = MutableStateFlow(initial)
        override val preferences: Flow<UserPreferences> = state

        override suspend fun setThemeMode(mode: ThemeMode) {
            state.update { it.copy(themeMode = mode) }
        }

        override suspend fun setUseDynamicColor(enabled: Boolean) {
            state.update { it.copy(useDynamicColor = enabled) }
        }

        override suspend fun togglePinnedProgramme(programmeId: String) {
            state.update { current ->
                val updated = if (programmeId in current.pinnedProgrammeIds) {
                    current.pinnedProgrammeIds - programmeId
                } else {
                    current.pinnedProgrammeIds + programmeId
                }
                current.copy(pinnedProgrammeIds = updated)
            }
        }

        override suspend fun setDefaultPlaybackSpeed(speed: Float) {
            state.update { it.copy(defaultPlaybackSpeed = speed) }
        }

        override suspend fun setAutoPlay(enabled: Boolean) {
            state.update { it.copy(autoPlay = enabled) }
        }

        override suspend fun setAutoPlayNext(enabled: Boolean) {
            state.update { it.copy(autoPlayNext = enabled) }
        }

        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {
            state.update { it.copy(defaultDownloadQuality = quality) }
        }

        override suspend fun setWifiOnlyDownloads(enabled: Boolean) {
            state.update { it.copy(wifiOnlyDownloads = enabled) }
        }
    }

    private class FakeDownloadTaskDao : DownloadTaskDao {
        private val rows = MutableStateFlow<Map<String, DownloadTaskEntity>>(emptyMap())

        override fun observeAll(): Flow<List<DownloadTaskEntity>> = rows.map { map ->
            map.values.sortedWith(
                compareByDescending<DownloadTaskEntity> { it.createdAtEpochMs }
                    .thenBy { it.contentId },
            )
        }

        override fun observeStatuses(): Flow<List<DownloadTaskStatusRow>> = rows.map { map ->
            map.values
                .sortedBy { it.contentId }
                .map { DownloadTaskStatusRow(contentId = it.contentId, status = it.status) }
        }

        override fun observeCompleted(): Flow<List<DownloadTaskEntity>> = rows.map { map ->
            map.values.filter { it.status == DownloadStatus.COMPLETED.name }
                .sortedWith(
                    compareByDescending<DownloadTaskEntity> { it.updatedAtEpochMs }
                        .thenBy { it.contentId },
                )
        }

        override fun observeActiveCount(): Flow<Int> = rows.map { map ->
            map.values.count {
                it.status == DownloadStatus.QUEUED.name || it.status == DownloadStatus.DOWNLOADING.name
            }
        }

        override fun observeByContentId(contentId: String): Flow<DownloadTaskEntity?> =
            rows.map { it[contentId] }

        override suspend fun getByContentId(contentId: String): DownloadTaskEntity? =
            rows.value[contentId]

        override suspend fun getQueuedTasks(): List<DownloadTaskEntity> =
            rows.value.values
                .filter { it.status == DownloadStatus.QUEUED.name }
                .sortedWith(compareBy<DownloadTaskEntity> { it.createdAtEpochMs }.thenBy { it.contentId })

        override suspend fun getActiveTasks(): List<DownloadTaskEntity> =
            rows.value.values
                .filter {
                    it.status == DownloadStatus.QUEUED.name || it.status == DownloadStatus.DOWNLOADING.name
                }
                .sortedWith(compareBy<DownloadTaskEntity> { it.createdAtEpochMs }.thenBy { it.contentId })

        override suspend fun getInProgressOrPausedTasks(): List<DownloadTaskEntity> =
            rows.value.values.filter {
                it.status in setOf(
                    DownloadStatus.QUEUED.name,
                    DownloadStatus.DOWNLOADING.name,
                    DownloadStatus.PAUSED.name,
                )
            }

        override suspend fun upsert(task: DownloadTaskEntity) {
            rows.update { it + (task.contentId to task) }
        }

        override suspend fun upsertAll(tasks: List<DownloadTaskEntity>) {
            rows.update { current ->
                current + tasks.associateBy { it.contentId }
            }
        }

        override suspend fun updateProgress(
            contentId: String,
            downloadedBytes: Long,
            totalBytes: Long,
            speedBytesPerSec: Long,
            updatedAtEpochMs: Long,
        ) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        downloadedBytes = downloadedBytes,
                        totalBytes = totalBytes,
                        speedBytesPerSec = speedBytesPerSec,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun updateResumeHeaders(
            contentId: String,
            eTag: String?,
            lastModified: String?,
            stagingPath: String?,
            updatedAtEpochMs: Long,
        ) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        eTag = eTag,
                        lastModified = lastModified,
                        stagingPath = stagingPath,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun updateStatus(
            contentId: String,
            status: String,
            errorMessage: String?,
            updatedAtEpochMs: Long,
        ) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        status = status,
                        errorMessage = errorMessage,
                        speedBytesPerSec = 0L,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun cancelTaskAtomic(contentId: String, updatedAtEpochMs: Long) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        status = DownloadStatus.CANCELED.name,
                        downloadedBytes = 0L,
                        totalBytes = -1L,
                        speedBytesPerSec = 0L,
                        eTag = null,
                        lastModified = null,
                        stagingPath = null,
                        errorMessage = null,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun retryTaskAtomic(
            contentId: String,
            resetProgress: Boolean,
            updatedAtEpochMs: Long,
        ) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        status = DownloadStatus.QUEUED.name,
                        downloadedBytes = if (resetProgress) 0L else existing.downloadedBytes,
                        totalBytes = if (resetProgress) -1L else existing.totalBytes,
                        eTag = if (resetProgress) null else existing.eTag,
                        lastModified = if (resetProgress) null else existing.lastModified,
                        stagingPath = if (resetProgress) null else existing.stagingPath,
                        errorMessage = null,
                        speedBytesPerSec = 0L,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun pauseAllActive(updatedAtEpochMs: Long): Int {
            var count = 0
            rows.update { current ->
                current.mapValues { (_, row) ->
                    if (row.status == DownloadStatus.QUEUED.name || row.status == DownloadStatus.DOWNLOADING.name) {
                        count += 1
                        row.copy(
                            status = DownloadStatus.PAUSED.name,
                            errorMessage = null,
                            speedBytesPerSec = 0L,
                            updatedAtEpochMs = updatedAtEpochMs,
                        )
                    } else {
                        row
                    }
                }
            }
            return count
        }

        override suspend fun resumeAllPaused(updatedAtEpochMs: Long): Int {
            var count = 0
            rows.update { current ->
                current.mapValues { (_, row) ->
                    if (row.status == DownloadStatus.PAUSED.name) {
                        count += 1
                        row.copy(
                            status = DownloadStatus.QUEUED.name,
                            errorMessage = null,
                            speedBytesPerSec = 0L,
                            updatedAtEpochMs = updatedAtEpochMs,
                        )
                    } else {
                        row
                    }
                }
            }
            return count
        }

        override suspend fun cancelAllActive(updatedAtEpochMs: Long): Int {
            var count = 0
            rows.update { current ->
                current.mapValues { (_, row) ->
                    if (row.status in setOf(
                            DownloadStatus.QUEUED.name,
                            DownloadStatus.DOWNLOADING.name,
                            DownloadStatus.PAUSED.name,
                        )
                    ) {
                        count += 1
                        row.copy(
                            status = DownloadStatus.CANCELED.name,
                            downloadedBytes = 0L,
                            totalBytes = -1L,
                            speedBytesPerSec = 0L,
                            eTag = null,
                            lastModified = null,
                            stagingPath = null,
                            errorMessage = null,
                            updatedAtEpochMs = updatedAtEpochMs,
                        )
                    } else {
                        row
                    }
                }
            }
            return count
        }

        override suspend fun claimQueuedTask(
            contentId: String,
            updatedAtEpochMs: Long,
        ): Int {
            var claimed = 0
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                if (existing.status != DownloadStatus.QUEUED.name) {
                    return@update current
                }
                claimed = 1
                current + (
                    contentId to existing.copy(
                        status = DownloadStatus.DOWNLOADING.name,
                        errorMessage = null,
                        speedBytesPerSec = 0L,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
            return claimed
        }

        override suspend fun markCompleted(
            contentId: String,
            mediaStoreUri: String,
            totalBytes: Long,
            updatedAtEpochMs: Long,
        ) {
            rows.update { current ->
                val existing = current[contentId] ?: return@update current
                current + (
                    contentId to existing.copy(
                        status = DownloadStatus.COMPLETED.name,
                        mediaStoreUri = mediaStoreUri,
                        downloadedBytes = if (totalBytes > 0L) totalBytes else existing.downloadedBytes,
                        totalBytes = totalBytes,
                        speedBytesPerSec = 0L,
                        stagingPath = null,
                        errorMessage = null,
                        updatedAtEpochMs = updatedAtEpochMs,
                    )
                    )
            }
        }

        override suspend fun deleteByContentId(contentId: String) {
            rows.update { it - contentId }
        }
    }
}
