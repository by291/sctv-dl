package com.sctv.dl.core.media.player

import androidx.media3.common.Player
import app.cash.turbine.test
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import com.sctv.dl.core.model.WatchHistoryEntry
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class PlaybackCoordinatorTest {

    @Test
    fun `loadQueue auto-resumes inside 5s to 95 percent and emits ResumedFrom event`() = runTest {
        val engine = FakePlaybackEngine()
        val historyRepo = FakeWatchHistoryRepository(
            initial = mapOf(
                "c1" to WatchHistoryEntry(
                    contentId = "c1",
                    programmeId = "p1",
                    programmeName = "四川新闻联播",
                    dateId = "d1",
                    broadcastDate = "2026-12-26",
                    title = "第一条",
                    coverUrl = null,
                    positionMs = 30_000L,
                    durationMs = 100_000L,
                    watchedAtEpochMs = 1_000L
                )
            )
        )
        val coordinator = createCoordinator(engine = engine, historyRepo = historyRepo)

        coordinator.playbackEvents.test {
            coordinator.loadQueue(listOf(sampleItem("c1"), sampleItem("c2")), startIndex = 0)
            assertEquals(30_000L, engine.lastStartPositionMs)
            assertEquals(PlaybackEvent.ResumedFrom(30_000L), awaitItem())
            assertTrue(coordinator.playbackState.value.hasNext)
            assertTrue(coordinator.playbackState.value.hasStandardQuality)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `upgradeQueueKeepingCurrent upgrades single-item local-first queue without restarting engine`() = runTest {
        val engine = FakePlaybackEngine()
        val coordinator = createCoordinator(engine = engine)

        val synthetic = sampleItem("c1", standardUrl = null)
        coordinator.loadQueue(listOf(synthetic), startIndex = 0)
        assertEquals(1, engine.setMediaSourceCalls)
        assertFalse(coordinator.playbackState.value.hasNext)
        assertFalse(coordinator.playbackState.value.hasStandardQuality)

        val fullQueue = listOf(
            sampleItem("c0"),
            sampleItem("c1", standardUrl = "https://fscgc.scgchc.com/c1-sd.mp4"),
            sampleItem("c2")
        )
        val upgraded = coordinator.upgradeQueueKeepingCurrent(fullQueue)
        assertTrue(upgraded)

        // Engine must not be restarted, yet queue index, hasNext, and hasStandardQuality update.
        assertEquals(1, engine.setMediaSourceCalls)
        assertEquals(1, coordinator.playbackState.value.currentIndex)
        assertTrue(coordinator.playbackState.value.hasNext)
        assertTrue(coordinator.playbackState.value.hasStandardQuality)
    }

    @Test
    fun `switchQuality suppresses async pause persistence while preserving position`() = runTest {
        val engine = FakePlaybackEngine()
        val historyRepo = FakeWatchHistoryRepository()
        val coordinator = createCoordinator(engine = engine, historyRepo = historyRepo)

        coordinator.loadQueue(listOf(sampleItem("c1")), startIndex = 0)
        engine.positionMs = 45_000L
        engine.duration = 120_000L
        engine.playing = true
        engine.engineListener?.onIsPlayingChanged(true)

        val writesBefore = historyRepo.recordCalls
        coordinator.switchQuality(DownloadQuality.STANDARD)

        // Simulate async ExoPlayer callback arriving after setMediaSource returns.
        engine.playing = false
        engine.engineListener?.onIsPlayingChanged(false)
        advanceUntilIdle()

        assertEquals(writesBefore, historyRepo.recordCalls)
        assertEquals(DownloadQuality.STANDARD, coordinator.playbackState.value.activeQuality)
        assertEquals(45_000L, engine.lastStartPositionMs)
    }

    @Test
    fun `pauseAndPersist pauses immediately and persists watch history`() = runTest {
        val engine = FakePlaybackEngine()
        val historyRepo = FakeWatchHistoryRepository()
        val coordinator = createCoordinator(engine = engine, historyRepo = historyRepo)

        coordinator.loadQueue(listOf(sampleItem("c1")), startIndex = 0)
        engine.positionMs = 20_000L
        engine.duration = 100_000L
        engine.playing = true
        engine.engineListener?.onIsPlayingChanged(true)

        coordinator.pauseAndPersist()
        advanceUntilIdle()

        assertFalse(coordinator.playbackState.value.isPlaying)
        assertEquals(1, historyRepo.recordCalls)
        assertEquals(20_000L, historyRepo.entries["c1"]?.positionMs)
        assertNull(coordinator.playbackState.value.errorMessage)
    }

    private fun TestScope.createCoordinator(
        engine: FakePlaybackEngine,
        historyRepo: FakeWatchHistoryRepository = FakeWatchHistoryRepository()
    ): PlaybackCoordinator {
        val resolver = object : MediaSourceResolver {
            override suspend fun resolvePlaybackSource(
                content: ProgrammeContent,
                preferredQuality: DownloadQuality?
            ): ResolvedPlaybackSource? {
                val url = when (preferredQuality) {
                    DownloadQuality.STANDARD -> content.standardVideoUrl
                    else -> content.videoUrl ?: content.standardVideoUrl
                } ?: return null
                return ResolvedPlaybackSource(
                    uri = url,
                    quality = preferredQuality ?: DownloadQuality.ORIGINAL,
                    isLocal = false
                )
            }

            override suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource? = null
        }

        val bridge = object : PlaybackServiceBridge {
            override val playerFlow: StateFlow<Player?> = MutableStateFlow(null)
            override suspend fun obtainEngine(): PlaybackEngine = engine
        }

        return PlaybackCoordinator(
            mediaSourceResolver = resolver,
            watchHistoryRepository = historyRepo,
            preferencesRepository = FakePreferencesRepository(),
            serviceBridge = bridge,
            scope = this,
            clock = { 10_000L }
        )
    }

    private fun sampleItem(id: String, standardUrl: String? = "https://fscgc.scgchc.com/$id-sd.mp4") =
        PlaybackQueueItem(
            programmeId = "p1",
            programmeName = "四川新闻联播",
            dateId = "d1",
            broadcastDate = "2026-12-26",
            content = ProgrammeContent(
                id = id,
                title = "标题 $id",
                coverUrl = null,
                videoUrl = "https://fscgc.scgchc.com/$id.mp4",
                standardVideoUrl = standardUrl,
                pubTime = null,
                playable = true
            )
        )

    private class FakePlaybackEngine : PlaybackEngine {
        var engineListener: PlaybackEngineListener? = null
        var positionMs: Long = 0L
        var duration: Long = 100_000L
        var bufferedMs: Long = 0L
        var playing: Boolean = false
        var pwr: Boolean = false
        var speed: Float = 1.0f
        var setMediaSourceCalls: Int = 0
        var lastStartPositionMs: Long = 0L

        override val currentPositionMs: Long get() = positionMs
        override val durationMs: Long get() = duration
        override val bufferedPositionMs: Long get() = bufferedMs
        override val isPlaying: Boolean get() = playing
        override val playWhenReady: Boolean get() = pwr
        override val playbackSpeed: Float get() = speed

        override fun setListener(listener: PlaybackEngineListener?) {
            this.engineListener = listener
        }

        override fun setMediaSource(
            item: PlaybackQueueItem,
            source: ResolvedPlaybackSource,
            startPositionMs: Long,
            playWhenReady: Boolean
        ) {
            setMediaSourceCalls += 1
            lastStartPositionMs = startPositionMs
            positionMs = startPositionMs
            pwr = playWhenReady
        }

        override fun play() {
            playing = true
            pwr = true
        }

        override fun pause() {
            playing = false
            pwr = false
        }

        override fun seekTo(positionMs: Long) {
            this.positionMs = positionMs
        }

        override fun setPlaybackSpeed(speed: Float) {
            this.speed = speed
        }

        override fun stop() {
            playing = false
            pwr = false
        }
    }

    private class FakeWatchHistoryRepository(initial: Map<String, WatchHistoryEntry> = emptyMap()) :
        WatchHistoryRepository {
        val entries = initial.toMutableMap()
        var recordCalls = 0
        private val flow = MutableStateFlow(entries.values.toList())

        override fun observeHistory(): Flow<List<WatchHistoryEntry>> = flow
        override suspend fun getEntry(contentId: String): WatchHistoryEntry? = entries[contentId]
        override suspend fun recordProgress(entry: WatchHistoryEntry) {
            recordCalls += 1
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

    private class FakePreferencesRepository : PreferencesRepository {
        private val state = MutableStateFlow(UserPreferences())
        override val preferences: Flow<UserPreferences> = state
        override suspend fun setThemeMode(mode: ThemeMode) = Unit
        override suspend fun setUseDynamicColor(enabled: Boolean) = Unit
        override suspend fun togglePinnedProgramme(programmeId: String) = Unit
        override suspend fun setDefaultPlaybackSpeed(speed: Float) {
            state.value = state.value.copy(defaultPlaybackSpeed = speed)
        }

        override suspend fun setAutoPlay(enabled: Boolean) {
            state.value = state.value.copy(autoPlay = enabled)
        }

        override suspend fun setAutoPlayNext(enabled: Boolean) {
            state.value = state.value.copy(autoPlayNext = enabled)
        }

        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) = Unit
        override suspend fun setWifiOnlyDownloads(enabled: Boolean) = Unit
    }
}
