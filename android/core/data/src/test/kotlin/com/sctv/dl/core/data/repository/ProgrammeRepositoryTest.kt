package com.sctv.dl.core.data.repository

import com.sctv.dl.core.data.cache.SingleflightTtlCache
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.search.QuickJumpEngine
import com.sctv.dl.core.model.search.QuickJumpGroupKind
import com.sctv.dl.core.data.network.UpstreamProgrammeDataSource
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ProgrammeRepositoryTest {

    @Test
    fun `caches programmes dates and contents with 5m 2m 1m TTLs and supports forceRefresh`() = runTest {
        val now = AtomicLong(1_000L)
        val fakeUpstream = FakeUpstreamProgrammeDataSource()
        val repository = createRepository(fakeUpstream, now)

        repository.getProgrammes()
        repository.getProgrammes()
        assertEquals(1, fakeUpstream.programmeCalls.get())

        now.set(1_000L + 5 * 60 * 1_000L - 1L)
        repository.getProgrammes()
        assertEquals(1, fakeUpstream.programmeCalls.get())

        now.set(1_000L + 5 * 60 * 1_000L)
        repository.getProgrammes()
        assertEquals(2, fakeUpstream.programmeCalls.get())

        repository.getProgrammes(forceRefresh = true)
        assertEquals(3, fakeUpstream.programmeCalls.get())

        repository.getDates("p1")
        now.set(now.get() + 2 * 60 * 1_000L - 1L)
        repository.getDates("p1")
        assertEquals(1, fakeUpstream.dateCalls.get())

        now.set(now.get() + 1L)
        repository.getDates("p1")
        assertEquals(2, fakeUpstream.dateCalls.get())

        repository.getDates("p1", forceRefresh = true)
        assertEquals(3, fakeUpstream.dateCalls.get())

        repository.getContents("p1", "d1")
        now.set(now.get() + 60 * 1_000L - 1L)
        repository.getContents("p1", "d1")
        assertEquals(1, fakeUpstream.contentCalls.get())

        now.set(now.get() + 1L)
        repository.getContents("p1", "d1")
        assertEquals(2, fakeUpstream.contentCalls.get())

        repository.getContents("p1", "d1", forceRefresh = true)
        assertEquals(3, fakeUpstream.contentCalls.get())
    }

    @Test
    fun `publishes loaded contents into cachedSearchClips with programme name and broadcast date`() = runTest {
        val now = AtomicLong(1_000L)
        val fakeUpstream = FakeUpstreamProgrammeDataSource().apply {
            programmes = listOf(
                Programme(id = "p1", name = "四川新闻联播", coverUrl = "https://img.sctv.com/p1.jpg"),
            )
            datesByProgramme["p1"] = listOf(
                BroadcastDate(id = "d-evening", date = "2026-12-25"),
                BroadcastDate(id = "d-morning", date = "2026-12-25"),
            )
            contentsByKey["p1" to "d-evening"] = listOf(
                sampleContent(id = "c1", title = "成渝高铁新进展"),
            )
            contentsByKey["p1" to "d-morning"] = listOf(
                sampleContent(id = "c2", title = "晨间早报快讯"),
            )
        }
        val repository = createRepository(fakeUpstream, now)

        repository.getProgrammes()
        repository.getDates("p1")
        repository.getContents("p1", "d-evening")
        repository.getContents("p1", "d-morning")

        val clips = repository.cachedSearchClips.value
        assertEquals(2, clips.size)

        val eveningClip = clips.first { it.content.id == "c1" }
        assertEquals("p1", eveningClip.programmeId)
        assertEquals("四川新闻联播", eveningClip.programmeName)
        assertEquals("d-evening", eveningClip.dateId)
        assertEquals("2026-12-25", eveningClip.broadcastDate)

        val morningClip = clips.first { it.content.id == "c2" }
        assertEquals("d-morning", morningClip.dateId)
        assertEquals("2026-12-25", morningClip.broadcastDate)

        val groups = QuickJumpEngine.search(
            query = "高铁",
            programmes = fakeUpstream.programmes,
            cachedClips = clips,
        )
        val clipGroup = groups.first { it.kind == QuickJumpGroupKind.CACHED_CLIP }
        assertEquals(listOf("成渝高铁新进展"), clipGroup.items.map { it.title })
        assertEquals("四川新闻联播 · 2026-12-25", clipGroup.items.first().subtitle)
    }

    @Test
    fun `upgrades fallback metadata when programmes and dates load after contents`() = runTest {
        val now = AtomicLong(1_000L)
        val fakeUpstream = FakeUpstreamProgrammeDataSource().apply {
            programmes = listOf(Programme(id = "p1", name = "今日视线", coverUrl = null))
            datesByProgramme["p1"] = listOf(BroadcastDate(id = "d1", date = "2026-12-24"))
            contentsByKey["p1" to "d1"] = listOf(sampleContent(id = "c1", title = "夜间巡查"))
        }
        val repository = createRepository(fakeUpstream, now)

        repository.getContents("p1", "d1")
        assertEquals("p1", repository.cachedSearchClips.value.single().programmeName)
        assertEquals(null, repository.cachedSearchClips.value.single().broadcastDate)

        repository.getProgrammes()
        repository.getDates("p1")
        val upgraded = repository.cachedSearchClips.value.single()
        assertEquals("今日视线", upgraded.programmeName)
        assertEquals("2026-12-24", upgraded.broadcastDate)
    }

    @Test
    fun `clearMetadataCache empties caches and cachedSearchClips and blocks stale in-flight writes`() = runTest {
        val now = AtomicLong(1_000L)
        val started = CompletableDeferred<Unit>()
        val gate = CompletableDeferred<List<ProgrammeContent>>()
        val fakeUpstream = FakeUpstreamProgrammeDataSource().apply {
            programmes = listOf(Programme(id = "p1", name = "四川新闻联播", coverUrl = null))
            datesByProgramme["p1"] = listOf(BroadcastDate(id = "d1", date = "2026-12-25"))
            contentsByKey["p1" to "d1"] = listOf(sampleContent(id = "c1", title = "首条新闻"))
        }
        val repository = createRepository(fakeUpstream, now)

        repository.getProgrammes()
        repository.getDates("p1")
        repository.getContents("p1", "d1")
        assertEquals(1, repository.cachedSearchClips.value.size)

        fakeUpstream.contentInterceptor = { _, _ ->
            started.complete(Unit)
            gate.await()
        }
        val inFlight = async(Dispatchers.Default) {
            repository.getContents("p1", "d2", forceRefresh = true)
        }
        started.await()

        repository.clearMetadataCache()
        assertTrue(repository.cachedSearchClips.value.isEmpty())

        gate.complete(listOf(sampleContent(id = "stale", title = "过期内容")))
        assertEquals("stale", inFlight.await().single().id)
        assertTrue(repository.cachedSearchClips.value.isEmpty())

        fakeUpstream.contentInterceptor = null
        repository.getProgrammes()
        assertEquals(2, fakeUpstream.programmeCalls.get())
    }

    @Test
    fun `pruneExpiredSearchClips removes clips once contents TTL expires`() = runTest {
        val now = AtomicLong(1_000L)
        val fakeUpstream = FakeUpstreamProgrammeDataSource().apply {
            programmes = listOf(Programme(id = "p1", name = "四川新闻联播", coverUrl = null))
            datesByProgramme["p1"] = listOf(BroadcastDate(id = "d1", date = "2026-12-25"))
            contentsByKey["p1" to "d1"] = listOf(sampleContent(id = "c1", title = "限时新闻"))
        }
        val repository = createRepository(fakeUpstream, now)

        repository.getContents("p1", "d1")
        assertEquals(1, repository.cachedSearchClips.value.size)

        now.set(1_000L + DefaultProgrammeRepository.CONTENTS_TTL_MS + 1L)
        repository.pruneExpiredSearchClips()
        assertTrue(repository.cachedSearchClips.value.isEmpty())
    }

    private fun createRepository(
        upstream: UpstreamProgrammeDataSource,
        now: AtomicLong,
    ): DefaultProgrammeRepository = DefaultProgrammeRepository(
        upstreamDataSource = upstream,
        programmesCache = SingleflightTtlCache(maxEntries = 1, nowMs = now::get),
        datesCache = SingleflightTtlCache(maxEntries = 16, nowMs = now::get),
        contentsCache = SingleflightTtlCache(maxEntries = 16, nowMs = now::get),
    )

    private fun sampleContent(id: String, title: String): ProgrammeContent = ProgrammeContent(
        id = id,
        title = title,
        coverUrl = "https://img.sctv.com/$id.jpg",
        videoUrl = "https://vod.sctv.com/$id.mp4",
        standardVideoUrl = "https://vod.sctv.com/$id-sd.mp4",
        pubTime = "2026-12-25 18:30:00",
        playable = true,
    )

    private class FakeUpstreamProgrammeDataSource : UpstreamProgrammeDataSource {
        val programmeCalls = AtomicInteger(0)
        val dateCalls = AtomicInteger(0)
        val contentCalls = AtomicInteger(0)

        var programmes: List<Programme> = emptyList()
        val datesByProgramme: MutableMap<String, List<BroadcastDate>> = mutableMapOf()
        val contentsByKey: MutableMap<Pair<String, String>, List<ProgrammeContent>> = mutableMapOf()
        var contentInterceptor: (suspend (String, String) -> List<ProgrammeContent>)? = null

        override suspend fun fetchProgrammes(): List<Programme> {
            programmeCalls.incrementAndGet()
            return programmes
        }

        override suspend fun fetchDates(programmeId: String): List<BroadcastDate> {
            dateCalls.incrementAndGet()
            return datesByProgramme[programmeId].orEmpty()
        }

        override suspend fun fetchContents(
            programmeId: String,
            dateId: String,
        ): List<ProgrammeContent> {
            contentCalls.incrementAndGet()
            val interceptor = contentInterceptor
            if (interceptor != null) {
                return interceptor(programmeId, dateId)
            }
            return contentsByKey[programmeId to dateId].orEmpty()
        }
    }
}
