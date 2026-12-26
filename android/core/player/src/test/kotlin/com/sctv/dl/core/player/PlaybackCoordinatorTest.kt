package com.sctv.dl.core.player

import androidx.media3.common.Player
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.WatchHistoryEntry
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class PlaybackCoordinatorTest {

    @Test
    fun `persists progress every 5 seconds while playing and immediately on pauseAndPersist`() = runTest {
        val harness = createHarness(this)
        val item = queueItem("c1")

        harness.coordinator.loadQueue(listOf(item), startIndex = 0)
        harness.engine.simulateReady(durationMs = 120_000L, positionMs = 0L)
        runCurrent()

        assertTrue(harness.history.recordedEntries.isEmpty())

        harness.engine.positionMs = 5_000L
        advanceTimeBy(5_000L)
        runCurrent()
        assertEquals(1, harness.history.recordedEntries.size)
        assertEquals(5_000L, harness.history.recordedEntries.last().positionMs)
        assertEquals(120_000L, harness.history.recordedEntries.last().durationMs)

        harness.engine.positionMs = 10_000L
        advanceTimeBy(5_000L)
        runCurrent()
        assertEquals(2, harness.history.recordedEntries.size)
        assertEquals(10_000L, harness.history.recordedEntries.last().positionMs)

        // Pausing immediately persists the current timestamp and stops periodic writes.
        harness.engine.positionMs = 13_400L
        harness.coordinator.pauseAndPersist()
        runCurrent()
        assertFalse(harness.engine.isPlaying)
        assertEquals(3, harness.history.recordedEntries.size)
        assertEquals(13_400L, harness.history.recordedEntries.last().positionMs)

        advanceTimeBy(15_000L)
        runCurrent()
        assertEquals(3, harness.history.recordedEntries.size)
    }

    @Test
    fun `immediately persists current episode progress when switching episodes`() = runTest {
        val harness = createHarness(this)
        val first = queueItem("c1")
        val second = queueItem("c2")

        harness.coordinator.loadQueue(listOf(first, second), startIndex = 0)
        harness.engine.simulateReady(durationMs = 90_000L, positionMs = 22_000L)
        runCurrent()

        harness.coordinator.playIndex(1)
        runCurrent()

        assertEquals(1, harness.history.recordedEntries.size)
        assertEquals("c1", harness.history.recordedEntries.single().contentId)
        assertEquals(22_000L, harness.history.recordedEntries.single().positionMs)
        assertEquals("c2", harness.coordinator.playbackState.value.currentItem?.content?.id)
        assertEquals(1, harness.coordinator.playbackState.value.currentIndex)
    }

    @Test
    fun `auto-resumes when history position is above 5s and below 95 percent and emits resumedFromMs`() = runTest {
        val harness = createHarness(this)
        val item = queueItem("c1")
        harness.history.seed(
            WatchHistoryEntry(
                contentId = "c1",
                programmeId = "p1",
                programmeName = "四川新闻联播",
                dateId = "d1",
                broadcastDate = "2026-12-25",
                title = "标题 c1",
                coverUrl = null,
                positionMs = 30_000L,
                durationMs = 100_000L,
                watchedAtEpochMs = 1_000L,
            ),
        )

        harness.coordinator.loadQueue(listOf(item), startIndex = 0, resumePositionMs = null)
        runCurrent()

        assertEquals(30_000L, harness.engine.lastStartPositionMs)
        assertEquals(30_000L, harness.coordinator.playbackState.value.resumedFromMs)

        harness.coordinator.clearResumedNotice()
        assertNull(harness.coordinator.playbackState.value.resumedFromMs)

        harness.coordinator.restartFromBeginning()
        assertEquals(0L, harness.engine.positionMs)
        assertEquals(0L, harness.coordinator.playbackState.value.positionMs)
    }

    @Test
    fun `skips auto-resume when position is at or above 95 percent or at or below 5 seconds`() = runTest {
        val harness = createHarness(this)
        harness.history.seed(
            historyEntry(contentId = "finished", positionMs = 95_000L, durationMs = 100_000L),
        )
        harness.history.seed(
            historyEntry(contentId = "too-early", positionMs = 5_000L, durationMs = 100_000L),
        )

        harness.coordinator.loadQueue(listOf(queueItem("finished")), startIndex = 0)
        runCurrent()
        assertEquals(0L, harness.engine.lastStartPositionMs)
        assertNull(harness.coordinator.playbackState.value.resumedFromMs)

        harness.coordinator.loadQueue(listOf(queueItem("too-early")), startIndex = 0)
        runCurrent()
        assertEquals(0L, harness.engine.lastStartPositionMs)
        assertNull(harness.coordinator.playbackState.value.resumedFromMs)
    }

    @Test
    fun `skips explicit resume position once engine reports duration making progress at least 95 percent`() = runTest {
        val harness = createHarness(this)
        val item = queueItem("c1")

        harness.coordinator.loadQueue(listOf(item), startIndex = 0, resumePositionMs = 96_000L)
        harness.engine.simulateReady(durationMs = 100_000L, positionMs = 96_000L)
        runCurrent()

        assertEquals(0L, harness.engine.positionMs)
        assertNull(harness.coordinator.playbackState.value.resumedFromMs)
    }

    @Test
    fun `loadQueue applies saved speed, autoPlay, and autoPlayNext and setters persist updates`() = runTest {
        val harness = createHarness(
            scope = this,
            initialPreferences = UserPreferences(
                defaultPlaybackSpeed = 1.5f,
                autoPlay = false,
                autoPlayNext = false,
            ),
        )

        harness.coordinator.loadQueue(listOf(queueItem("c1"), queueItem("c2")), startIndex = 0)
        runCurrent()

        assertEquals(1.5f, harness.engine.playbackSpeed)
        assertEquals(1.5f, harness.coordinator.playbackState.value.speed)
        assertFalse(harness.engine.lastPlayWhenReady)
        assertFalse(harness.coordinator.playbackState.value.autoPlay)
        assertFalse(harness.coordinator.playbackState.value.autoPlayNext)

        // Switching episodes manually also respects autoPlay = false.
        harness.coordinator.playIndex(1)
        runCurrent()
        assertFalse(harness.engine.lastPlayWhenReady)

        harness.coordinator.setSpeed(1.25f)
        harness.coordinator.setAutoPlay(true)
        harness.coordinator.setAutoPlayNext(true)
        runCurrent()

        assertEquals(1.25f, harness.engine.playbackSpeed)
        assertEquals(1.25f, harness.preferences.current.defaultPlaybackSpeed)
        assertTrue(harness.preferences.current.autoPlay)
        assertTrue(harness.coordinator.playbackState.value.autoPlay)
        assertTrue(harness.preferences.current.autoPlayNext)
        assertTrue(harness.coordinator.playbackState.value.autoPlayNext)
    }

    @Test
    fun `switchQuality preserves exact position and playWhenReady when switching local ORIGINAL to remote STANDARD`() = runTest {
        val harness = createHarness(this)
        val localUri = "content://media/external/video/media/42"
        val remoteStandardUri = "https://vod.sctv.com/c1-sd.mp4"
        harness.resolver.defaultSources["c1"] = ResolvedPlaybackSource(
            uri = localUri,
            quality = DownloadQuality.ORIGINAL,
            isLocal = true,
        )
        harness.resolver.qualitySources["c1" to DownloadQuality.STANDARD] = ResolvedPlaybackSource(
            uri = remoteStandardUri,
            quality = DownloadQuality.STANDARD,
            isLocal = false,
        )

        harness.coordinator.loadQueue(listOf(queueItem("c1")), startIndex = 0)
        harness.engine.simulateReady(durationMs = 180_000L, positionMs = 47_250L)
        runCurrent()

        assertEquals(DownloadQuality.ORIGINAL, harness.coordinator.playbackState.value.activeQuality)
        assertTrue(harness.coordinator.playbackState.value.isLocalPlayback)
        assertTrue(harness.coordinator.playbackState.value.hasStandardQuality)

        harness.coordinator.switchQuality(DownloadQuality.STANDARD)
        runCurrent()

        assertEquals(remoteStandardUri, harness.engine.lastSource?.uri)
        assertEquals(47_250L, harness.engine.lastStartPositionMs)
        assertTrue(harness.engine.lastPlayWhenReady)
        assertEquals(DownloadQuality.STANDARD, harness.coordinator.playbackState.value.activeQuality)
        assertFalse(harness.coordinator.playbackState.value.isLocalPlayback)
    }

    @Test
    fun `autoPlayNext advances past unplayable items when enabled and stops when disabled`() = runTest {
        val harness = createHarness(this, UserPreferences(autoPlayNext = true))
        val items = listOf(
            queueItem("c1", playable = true),
            queueItem("c2", playable = false),
            queueItem("c3", playable = true),
        )

        harness.coordinator.loadQueue(items, startIndex = 0)
        harness.engine.simulateReady(durationMs = 60_000L, positionMs = 59_500L)
        runCurrent()
        assertTrue(harness.coordinator.playbackState.value.hasNext)

        harness.engine.simulateEnded()
        runCurrent()

        assertEquals(2, harness.coordinator.playbackState.value.currentIndex)
        assertEquals("c3", harness.coordinator.playbackState.value.currentItem?.content?.id)
        assertFalse(harness.coordinator.playbackState.value.hasNext)

        // With autoPlayNext disabled, ending stops without advancing.
        harness.coordinator.setAutoPlayNext(false)
        harness.coordinator.loadQueue(listOf(queueItem("a"), queueItem("b")), startIndex = 0)
        harness.engine.simulateReady(durationMs = 60_000L, positionMs = 60_000L)
        harness.engine.simulateEnded()
        runCurrent()

        assertEquals(0, harness.coordinator.playbackState.value.currentIndex)
        assertEquals("a", harness.coordinator.playbackState.value.currentItem?.content?.id)
        assertFalse(harness.coordinator.playbackState.value.isPlaying)
    }

    @Test
    fun `player error exposes errorMessage and supports retryCurrent and playNext`() = runTest {
        val harness = createHarness(this)
        val items = listOf(queueItem("c1"), queueItem("c2"))

        harness.coordinator.loadQueue(items, startIndex = 0)
        harness.engine.simulateReady(durationMs = 120_000L, positionMs = 18_000L)
        runCurrent()

        harness.engine.simulateError("视频资源不存在 (HTTP 404)")
        runCurrent()

        val errorState = harness.coordinator.playbackState.value
        assertEquals("视频资源不存在 (HTTP 404)", errorState.errorMessage)
        assertFalse(errorState.isPlaying)
        assertFalse(errorState.isBuffering)
        assertTrue(errorState.hasNext)

        // Retrying clears the error and resumes from the last known position.
        harness.coordinator.retryCurrent()
        runCurrent()
        assertNull(harness.coordinator.playbackState.value.errorMessage)
        assertEquals("c1", harness.coordinator.playbackState.value.currentItem?.content?.id)
        assertEquals(18_000L, harness.engine.lastStartPositionMs)
        assertTrue(harness.engine.lastPlayWhenReady)

        // Failing again and advancing plays the next item cleanly.
        harness.engine.simulateError("网络断开")
        runCurrent()
        assertNotNull(harness.coordinator.playbackState.value.errorMessage)

        harness.coordinator.playNext()
        runCurrent()
        assertNull(harness.coordinator.playbackState.value.errorMessage)
        assertEquals("c2", harness.coordinator.playbackState.value.currentItem?.content?.id)
        assertEquals(1, harness.coordinator.playbackState.value.currentIndex)
    }

    @Test
    fun `offline-only item resolves strictly offline and disables standard quality switching`() = runTest {
        val harness = createHarness(this)
        val localUri = "content://media/external/video/media/99"
        harness.resolver.offlineSources["off1"] = ResolvedPlaybackSource(
            uri = localUri,
            quality = DownloadQuality.ORIGINAL,
            isLocal = true,
        )
        val item = queueItem("off1").copy(isOfflineOnly = true)

        harness.coordinator.loadQueue(listOf(item), startIndex = 0)
        runCurrent()

        assertEquals(localUri, harness.engine.lastSource?.uri)
        assertTrue(harness.coordinator.playbackState.value.isLocalPlayback)
        assertFalse(harness.coordinator.playbackState.value.hasStandardQuality)
        assertEquals(listOf("off1"), harness.resolver.offlineCalls)
    }

    @Test
    fun `unresolvable item exposes errorMessage without crashing`() = runTest {
        val harness = createHarness(this)
        val broken = queueItem("missing", playable = false)
        harness.resolver.defaultSources.clear()

        harness.coordinator.loadQueue(listOf(broken), startIndex = 0)
        runCurrent()

        assertNotNull(harness.coordinator.playbackState.value.errorMessage)
        assertFalse(harness.coordinator.playbackState.value.isPlaying)
    }

    @Test
    fun `external pause from notification persists immediately and stops ticker`() = runTest {
        val harness = createHarness(this)
        harness.coordinator.loadQueue(listOf(queueItem("c1")), startIndex = 0)
        harness.engine.simulateReady(durationMs = 100_000L, positionMs = 12_000L)
        runCurrent()

        harness.engine.simulateExternalPause(positionMs = 17_500L)
        runCurrent()

        assertFalse(harness.coordinator.playbackState.value.isPlaying)
        assertEquals(1, harness.history.recordedEntries.size)
        assertEquals(17_500L, harness.history.recordedEntries.single().positionMs)

        advanceTimeBy(10_000L)
        runCurrent()
        assertEquals(1, harness.history.recordedEntries.size)
    }

    @Test
    fun `temporary 2x speed hold preserves state speed and restores prior speed on release`() = runTest {
        val harness = createHarness(
            scope = this,
            initialPreferences = UserPreferences(defaultPlaybackSpeed = 1.25f),
        )
        harness.coordinator.loadQueue(listOf(queueItem("c1")), startIndex = 0)
        harness.engine.simulateReady(durationMs = 120_000L, positionMs = 10_000L)
        runCurrent()

        assertEquals(1.25f, harness.engine.playbackSpeed)
        assertEquals(1.25f, harness.coordinator.playbackState.value.speed)

        // Holding 2.0x must not overwrite state.speed or persisted preference.
        harness.coordinator.setTemporarySpeed(2.0f)
        runCurrent()
        assertEquals(2.0f, harness.engine.playbackSpeed)
        assertEquals(1.25f, harness.coordinator.playbackState.value.speed)
        assertEquals(1.25f, harness.preferences.current.defaultPlaybackSpeed)

        // Releasing restores the pre-hold 1.25x speed.
        harness.coordinator.setTemporarySpeed(null)
        runCurrent()
        assertEquals(1.25f, harness.engine.playbackSpeed)
        assertEquals(1.25f, harness.coordinator.playbackState.value.speed)
    }

    @Test
    fun `manual episode switch during suspended end persistence prevents stale auto-advance`() = runTest {
        val harness = createHarness(this, UserPreferences(autoPlayNext = true))
        val gate = CompletableDeferred<Unit>()
        harness.history.recordGate = gate
        harness.history.gateContentId = "c1"

        val items = listOf(queueItem("c1"), queueItem("c2"), queueItem("c3"))
        harness.coordinator.loadQueue(items, startIndex = 0)
        harness.engine.simulateReady(durationMs = 60_000L, positionMs = 60_000L)
        runCurrent()

        // Ending c1 suspends inside recordProgress("c1").
        harness.engine.simulateEnded()
        runCurrent()

        // Before persistence finishes, user manually jumps to c3.
        val switchJob = launch { harness.coordinator.playIndex(2) }
        runCurrent()
        assertEquals("c3", harness.coordinator.playbackState.value.currentItem?.content?.id)

        // Unblocking the suspended end write must NOT auto-advance to c2.
        gate.complete(Unit)
        switchJob.join()
        runCurrent()

        assertEquals(2, harness.coordinator.playbackState.value.currentIndex)
        assertEquals("c3", harness.coordinator.playbackState.value.currentItem?.content?.id)
    }

    @Test
    fun `failed switchQuality and playNext emit transientMessage without blocking errorMessage`() = runTest {
        val harness = createHarness(this)
        val originalOnly = queueItem("c1").copy(
            content = queueItem("c1").content.copy(standardVideoUrl = null),
        )
        harness.coordinator.loadQueue(listOf(originalOnly), startIndex = 0)
        harness.engine.simulateReady(durationMs = 120_000L, positionMs = 15_000L)
        runCurrent()

        harness.coordinator.switchQuality(DownloadQuality.STANDARD)
        runCurrent()

        val afterFailedQuality = harness.coordinator.playbackState.value
        assertNull(afterFailedQuality.errorMessage)
        assertEquals("当前清晰度暂不可用", afterFailedQuality.transientMessage)
        assertTrue(afterFailedQuality.isPlaying)
        assertEquals(DownloadQuality.ORIGINAL, afterFailedQuality.activeQuality)

        harness.coordinator.clearTransientMessage()
        assertNull(harness.coordinator.playbackState.value.transientMessage)

        harness.coordinator.playNext()
        runCurrent()

        val afterNoNext = harness.coordinator.playbackState.value
        assertNull(afterNoNext.errorMessage)
        assertEquals("暂无可播放的下一集", afterNoNext.transientMessage)
        assertTrue(afterNoNext.isPlaying)
        assertFalse(afterNoNext.hasNext)
    }

    @Test
    fun `player snapshot property mirrors playerFlow`() = runTest {
        val harness = createHarness(this)
        assertNull(harness.coordinator.player)
        assertEquals(harness.coordinator.playerFlow.value, harness.coordinator.player)
    }

    @Test
    fun `500ms position ticks update playbackProgress without emitting on playbackState`() = runTest {
        val harness = createHarness(this)
        harness.coordinator.loadQueue(listOf(queueItem("c1")), startIndex = 0)
        harness.engine.simulateReady(durationMs = 120_000L, positionMs = 0L)
        runCurrent()

        var metaEmissions = 0
        val metaJob = backgroundScope.launch {
            harness.coordinator.playbackState.collect { metaEmissions += 1 }
        }
        runCurrent()
        // Initial replay from StateFlow counts as 1 emission.
        assertEquals(1, metaEmissions)

        harness.engine.positionMs = 1_500L
        harness.engine.bufferedMs = 12_000L
        advanceTimeBy(500L)
        runCurrent()

        harness.engine.positionMs = 2_000L
        harness.engine.bufferedMs = 15_000L
        advanceTimeBy(500L)
        runCurrent()

        assertEquals(2_000L, harness.coordinator.playbackProgress.value.positionMs)
        assertEquals(120_000L, harness.coordinator.playbackProgress.value.durationMs)
        assertEquals(15_000L, harness.coordinator.playbackProgress.value.bufferedPositionMs)
        // Low-frequency playbackState must NOT emit during position ticks.
        assertEquals(1, metaEmissions)

        metaJob.cancel()
    }

    private fun createHarness(
        scope: TestScope,
        initialPreferences: UserPreferences = UserPreferences(),
    ): TestHarness {
        val resolver = FakeMediaSourceResolver()
        val history = FakeWatchHistoryRepository()
        val preferences = FakePreferencesRepository(initialPreferences)
        val engine = FakePlaybackEngine()
        val bridge = FakePlaybackServiceBridge(engine)
        val coordinator = PlaybackCoordinator(
            mediaSourceResolver = resolver,
            watchHistoryRepository = history,
            preferencesRepository = preferences,
            serviceBridge = bridge,
            scope = scope.backgroundScope,
            clock = { 1_700_000_000_000L },
        )
        return TestHarness(coordinator, resolver, history, preferences, engine)
    }

    private fun queueItem(id: String, playable: Boolean = true): PlaybackQueueItem =
        PlaybackQueueItem(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-25",
            content = ProgrammeContent(
                id = id,
                title = "标题 $id",
                coverUrl = "https://img.sctv.com/$id.jpg",
                videoUrl = if (playable) "https://vod.sctv.com/$id.mp4" else null,
                standardVideoUrl = if (playable) "https://vod.sctv.com/$id-sd.mp4" else null,
                pubTime = "2026-12-25 18:30:00",
                playable = playable,
            ),
        )

    private fun historyEntry(
        contentId: String,
        positionMs: Long,
        durationMs: Long,
    ): WatchHistoryEntry = WatchHistoryEntry(
        contentId = contentId,
        programmeId = "p1",
        programmeName = "四川新闻联播",
        dateId = "d1",
        broadcastDate = "2026-12-25",
        title = "标题 $contentId",
        coverUrl = null,
        positionMs = positionMs,
        durationMs = durationMs,
        watchedAtEpochMs = 1_000L,
    )

    private data class TestHarness(
        val coordinator: PlaybackCoordinator,
        val resolver: FakeMediaSourceResolver,
        val history: FakeWatchHistoryRepository,
        val preferences: FakePreferencesRepository,
        val engine: FakePlaybackEngine,
    )

    private class FakeMediaSourceResolver : MediaSourceResolver {
        val defaultSources = mutableMapOf<String, ResolvedPlaybackSource>()
        val qualitySources = mutableMapOf<Pair<String, DownloadQuality>, ResolvedPlaybackSource>()
        val offlineSources = mutableMapOf<String, ResolvedPlaybackSource>()
        val offlineCalls = mutableListOf<String>()

        override suspend fun resolvePlaybackSource(
            content: ProgrammeContent,
            preferredQuality: DownloadQuality?,
        ): ResolvedPlaybackSource? {
            if (preferredQuality != null) {
                qualitySources[content.id to preferredQuality]?.let { return it }
            } else {
                defaultSources[content.id]?.let { return it }
            }
            if (!content.playable) return null
            return when (preferredQuality) {
                null, DownloadQuality.ORIGINAL -> content.videoUrl?.let {
                    ResolvedPlaybackSource(it, DownloadQuality.ORIGINAL, isLocal = false)
                }

                DownloadQuality.STANDARD -> content.standardVideoUrl?.let {
                    ResolvedPlaybackSource(it, DownloadQuality.STANDARD, isLocal = false)
                }
            }
        }

        override suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource? {
            offlineCalls += contentId
            return offlineSources[contentId]
        }
    }

    private class FakeWatchHistoryRepository : WatchHistoryRepository {
        private val entries = mutableMapOf<String, WatchHistoryEntry>()
        private val flow = MutableStateFlow<List<WatchHistoryEntry>>(emptyList())
        val recordedEntries = mutableListOf<WatchHistoryEntry>()
        var recordGate: CompletableDeferred<Unit>? = null
        var gateContentId: String? = null

        fun seed(entry: WatchHistoryEntry) {
            entries[entry.contentId] = entry
            flow.value = entries.values.toList()
        }

        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = flow

        override suspend fun getEntry(contentId: String): WatchHistoryEntry? = entries[contentId]

        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            if (gateContentId == entry.contentId) {
                val activeGate = recordGate
                // Gate only the first matching call so a concurrent manual switch can proceed.
                recordGate = null
                activeGate?.await()
            }
            recordedEntries += entry
            entries[entry.contentId] = entry
            flow.value = entries.values.toList()
        }

        override suspend fun delete(contentId: String) {
            entries.remove(contentId)
            flow.value = entries.values.toList()
        }

        override suspend fun clearAll() {
            entries.clear()
            flow.value = emptyList()
        }
    }

    private class FakePreferencesRepository(initial: UserPreferences) : PreferencesRepository {
        private val state = MutableStateFlow(initial)
        val current: UserPreferences get() = state.value

        override val preferences: Flow<UserPreferences> = state

        override suspend fun setThemeMode(mode: ThemeMode) {
            state.update { it.copy(themeMode = mode) }
        }

        override suspend fun setUseDynamicColor(enabled: Boolean) {
            state.update { it.copy(useDynamicColor = enabled) }
        }

        override suspend fun togglePinnedProgramme(programmeId: String) {
            state.update { prefs ->
                val updated = if (programmeId in prefs.pinnedProgrammeIds) {
                    prefs.pinnedProgrammeIds - programmeId
                } else {
                    prefs.pinnedProgrammeIds + programmeId
                }
                prefs.copy(pinnedProgrammeIds = updated)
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

    private class FakePlaybackServiceBridge(
        private val engine: FakePlaybackEngine,
    ) : PlaybackServiceBridge {
        override val playerFlow: StateFlow<Player?> = MutableStateFlow<Player?>(null).asStateFlow()

        override suspend fun obtainEngine(): PlaybackEngine = engine
    }

    private class FakePlaybackEngine : PlaybackEngine {
        private var listener: PlaybackEngineListener? = null

        var positionMs: Long = 0L
        var durationValueMs: Long = 0L
        var bufferedMs: Long = 0L
        var playing: Boolean = false
        var wantPlay: Boolean = false
        var speed: Float = 1.0f

        var lastSource: ResolvedPlaybackSource? = null
        var lastStartPositionMs: Long = -1L
        var lastPlayWhenReady: Boolean = false

        override val currentPositionMs: Long get() = positionMs
        override val durationMs: Long get() = durationValueMs
        override val bufferedPositionMs: Long get() = bufferedMs
        override val isPlaying: Boolean get() = playing
        override val playWhenReady: Boolean get() = wantPlay
        override val playbackSpeed: Float get() = speed

        override fun setListener(listener: PlaybackEngineListener?) {
            this.listener = listener
        }

        override fun setMediaSource(
            item: PlaybackQueueItem,
            source: ResolvedPlaybackSource,
            startPositionMs: Long,
            playWhenReady: Boolean,
        ) {
            lastSource = source
            lastStartPositionMs = startPositionMs
            lastPlayWhenReady = playWhenReady
            positionMs = startPositionMs
            wantPlay = playWhenReady
            playing = playWhenReady
            listener?.onBufferingChanged(true)
        }

        override fun play() {
            wantPlay = true
            playing = true
            listener?.onIsPlayingChanged(true)
        }

        override fun pause() {
            wantPlay = false
            playing = false
            listener?.onIsPlayingChanged(false)
        }

        override fun seekTo(positionMs: Long) {
            this.positionMs = positionMs.coerceAtLeast(0L)
            listener?.onPositionChanged(this.positionMs, bufferedMs)
        }

        override fun setPlaybackSpeed(speed: Float) {
            this.speed = speed
            listener?.onSpeedChanged(speed)
        }

        override fun stop() {
            wantPlay = false
            playing = false
            listener?.onIsPlayingChanged(false)
        }

        fun simulateReady(durationMs: Long, positionMs: Long = this.positionMs) {
            this.durationValueMs = durationMs
            this.positionMs = positionMs
            this.playing = wantPlay
            listener?.onBufferingChanged(false)
            listener?.onDurationKnown(durationMs)
            listener?.onPositionChanged(positionMs, bufferedMs)
            listener?.onIsPlayingChanged(playing)
        }

        fun simulateEnded() {
            playing = false
            wantPlay = false
            listener?.onPlaybackEnded()
        }

        fun simulateError(message: String) {
            playing = false
            wantPlay = false
            listener?.onPlayerError(message)
        }

        fun simulateExternalPause(positionMs: Long) {
            this.positionMs = positionMs
            playing = false
            wantPlay = false
            listener?.onPositionChanged(positionMs, bufferedMs)
            listener?.onIsPlayingChanged(false)
        }
    }
}
