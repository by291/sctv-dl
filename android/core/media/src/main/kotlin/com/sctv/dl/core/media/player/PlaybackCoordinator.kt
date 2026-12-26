package com.sctv.dl.core.media.player

import androidx.media3.common.Player
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.media.di.PlaybackScope
import com.sctv.dl.core.model.DownloadQuality
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Singleton playback state coordinator backed by [SctvPlaybackService].
 *
 * Delegates queue indexing & upgrades to [PlaybackQueueManager] and auto-resume / history entry
 * assembly to [WatchProgressTracker]. All asynchronous engine callbacks (`onDurationKnown`,
 * `onPlayerError`, `onPlaybackEnded`) are guarded by a monotonic [playbackGeneration] token, and
 * one-shot notifications are emitted on [playbackEvents] (`Channel.BUFFERED`).
 */
@Singleton
class PlaybackCoordinator internal constructor(
    private val mediaSourceResolver: MediaSourceResolver,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
    private val serviceBridge: PlaybackServiceBridge,
    private val scope: CoroutineScope,
    private val clock: () -> Long
) : PlaybackController {
    @Inject
    constructor(
        mediaSourceResolver: MediaSourceResolver,
        watchHistoryRepository: WatchHistoryRepository,
        preferencesRepository: PreferencesRepository,
        serviceConnection: PlaybackServiceConnection,
        @PlaybackScope scope: CoroutineScope
    ) : this(
        mediaSourceResolver = mediaSourceResolver,
        watchHistoryRepository = watchHistoryRepository,
        preferencesRepository = preferencesRepository,
        serviceBridge = object : PlaybackServiceBridge {
            override val playerFlow: StateFlow<Player?> = serviceConnection.playerFlow
            override suspend fun obtainEngine(): PlaybackEngine = serviceConnection.obtainEngine()
            override fun releaseBindingIfIdle() = serviceConnection.unbindIfBound()
        },
        scope = scope,
        clock = System::currentTimeMillis
    )

    private val _playbackState = MutableStateFlow(ActivePlaybackState())

    /** Low-frequency playback metadata and control state observed by Watch, PiP, and MediaSession. */
    override val playbackState: StateFlow<ActivePlaybackState> = _playbackState.asStateFlow()

    private val _playbackProgress = MutableStateFlow(PlaybackProgress())

    /** High-frequency timeline progress (`positionMs`, `durationMs`, `bufferedPositionMs`). */
    override val playbackProgress: StateFlow<PlaybackProgress> = _playbackProgress.asStateFlow()

    private val _playbackEvents = Channel<PlaybackEvent>(capacity = Channel.BUFFERED)

    /** One-shot events (`ResumedFrom`, `TransientMessage`) consumed by the active Watch UI. */
    override val playbackEvents: Flow<PlaybackEvent> = _playbackEvents.receiveAsFlow()

    /** Live in-process [Player] hosted by [SctvPlaybackService], or `null` before first load. */
    override val playerFlow: StateFlow<Player?> = serviceBridge.playerFlow

    /** Current in-process [Player] snapshot matching [playerFlow], or `null` before first load. */
    val player: Player?
        get() = playerFlow.value

    private val commandMutex = Mutex()
    private var activeEngine: PlaybackEngine? = null
    private var positionTickerJob: Job? = null
    private var persistTickerJob: Job? = null

    private var explicitQualityOverride: DownloadQuality? = null
    private var pendingResumeCheckMs: Long? = null
    private var temporarySpeedOverride: Float? = null

    // Monotonic token incremented on every queue/episode/source transition to reject stale callbacks.
    private var playbackGeneration: Long = 0L

    // Generation captured whenever an intentional source swap or `pauseAndPersist` runs so async
    // `onIsPlayingChanged(false)` callbacks from that transition never double-write watch history.
    private var suppressedPauseGeneration: Long = -1L

    private val engineListener = object : PlaybackEngineListener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            val wasPlaying = _playbackState.value.isPlaying
            val engine = activeEngine
            val durationMs = engine?.durationMs?.takeIf { it > 0L } ?: _playbackProgress.value.durationMs
            val positionMs = engine?.currentPositionMs ?: _playbackProgress.value.positionMs
            val bufferedMs = engine?.bufferedPositionMs ?: _playbackProgress.value.bufferedPositionMs

            _playbackProgress.update { progress ->
                progress.copy(
                    positionMs = positionMs.coerceAtLeast(0L),
                    durationMs = durationMs.coerceAtLeast(0L),
                    bufferedPositionMs = bufferedMs.coerceAtLeast(0L)
                )
            }
            _playbackState.update { state ->
                state.copy(
                    isPlaying = isPlaying,
                    durationMs = durationMs.coerceAtLeast(0L)
                )
            }

            if (isPlaying) {
                suppressedPauseGeneration = -1L
                startTickers()
            } else {
                stopTickers()
                val shouldPersistExternalPause = wasPlaying &&
                    suppressedPauseGeneration != playbackGeneration &&
                    _playbackState.value.errorMessage == null
                if (shouldPersistExternalPause) {
                    persistProgressNow()
                }
            }
        }

        override fun onBufferingChanged(isBuffering: Boolean) {
            _playbackState.update { it.copy(isBuffering = isBuffering) }
        }

        override fun onDurationKnown(durationMs: Long) {
            if (durationMs <= 0L) {
                return
            }

            val callbackGeneration = playbackGeneration
            val pendingResume = pendingResumeCheckMs
            pendingResumeCheckMs = null

            if (pendingResume != null && !WatchProgressTracker.shouldAutoResume(pendingResume, durationMs)) {
                if (playbackGeneration != callbackGeneration) {
                    return
                }
                activeEngine?.seekTo(0L)
                _playbackProgress.update { it.copy(durationMs = durationMs, positionMs = 0L) }
                _playbackState.update { it.copy(durationMs = durationMs) }
                return
            }

            _playbackProgress.update { it.copy(durationMs = durationMs) }
            _playbackState.update { it.copy(durationMs = durationMs) }
            if (pendingResume != null) {
                _playbackEvents.trySend(PlaybackEvent.ResumedFrom(pendingResume))
            }
        }

        override fun onPositionChanged(positionMs: Long, bufferedPositionMs: Long) {
            _playbackProgress.update { progress ->
                progress.copy(
                    positionMs = positionMs.coerceAtLeast(0L),
                    bufferedPositionMs = bufferedPositionMs.coerceAtLeast(0L)
                )
            }
        }

        override fun onSpeedChanged(speed: Float) {
            if (temporarySpeedOverride != null) {
                return
            }
            _playbackState.update { it.copy(speed = speed) }
        }

        override fun onPlaybackEnded() {
            stopTickers()
            val snapshot = _playbackState.value
            val progressSnapshot = _playbackProgress.value
            val endedGeneration = playbackGeneration
            val endedIndex = snapshot.currentIndex
            val endedAutoPlayNext = snapshot.autoPlayNext
            val finalPositionMs = progressSnapshot.durationMs.takeIf { it > 0L }
                ?: progressSnapshot.positionMs
            val endedEntry = buildHistoryEntry(overridePositionMs = finalPositionMs)

            _playbackProgress.update { it.copy(positionMs = finalPositionMs) }
            _playbackState.update { it.copy(isPlaying = false, isBuffering = false) }

            scope.launch {
                endedEntry?.let { watchHistoryRepository.recordProgress(it) }

                if (!endedAutoPlayNext) {
                    return@launch
                }

                commandMutex.withLock {
                    if (playbackGeneration != endedGeneration || !_playbackState.value.autoPlayNext) {
                        return@withLock
                    }
                    playNextPlayableLocked(
                        queue = _playbackState.value.queue,
                        startIndex = endedIndex + 1,
                        persistCurrent = false
                    )
                }
            }
        }

        override fun onPlayerError(message: String) {
            val errorGeneration = playbackGeneration
            stopTickers()
            val currentPos = activeEngine?.currentPositionMs ?: _playbackProgress.value.positionMs

            if (playbackGeneration != errorGeneration) {
                return
            }

            _playbackProgress.update { it.copy(positionMs = currentPos.coerceAtLeast(0L)) }
            _playbackState.update {
                it.copy(
                    isPlaying = false,
                    isBuffering = false,
                    errorMessage = message
                )
            }
            persistProgressNow()
        }
    }

    /**
     * Loads [items] and starts playback at [startIndex], applying saved speed/auto-next
     * preferences and auto-resuming when progress sits between 5 seconds and 95% of duration.
     */
    override suspend fun loadQueue(items: List<PlaybackQueueItem>, startIndex: Int, resumePositionMs: Long?) =
        commandMutex.withLock {
            playbackGeneration += 1L
            temporarySpeedOverride = null

            if (items.isEmpty()) {
                stopTickers()
                suppressedPauseGeneration = playbackGeneration
                activeEngine?.stop()
                explicitQualityOverride = null
                pendingResumeCheckMs = null
                _playbackProgress.value = PlaybackProgress()
                _playbackState.value = ActivePlaybackState()
                return@withLock
            }

            persistCurrentProgressSuspend()

            val prefs = preferencesRepository.preferences.first()
            val safeIndex = startIndex.coerceIn(0, items.lastIndex)
            explicitQualityOverride = null

            _playbackState.update { state ->
                state.copy(
                    queue = items,
                    speed = prefs.defaultPlaybackSpeed,
                    autoPlay = prefs.autoPlay,
                    autoPlayNext = prefs.autoPlayNext
                )
            }

            loadIndexLocked(
                queue = items,
                index = safeIndex,
                explicitResumePositionMs = resumePositionMs,
                preferredQuality = null,
                playWhenReady = prefs.autoPlay,
                applySpeed = prefs.defaultPlaybackSpeed,
                autoPlay = prefs.autoPlay,
                autoPlayNext = prefs.autoPlayNext
            )
        }

    /**
     * Seamlessly replaces the active queue with [items] while keeping the currently playing
     * episode undisturbed (fixing local-first 1-item queues once the full online edition arrives).
     *
     * Returns `true` when upgraded in place, or `false` if the current item is not in [items].
     */
    override suspend fun upgradeQueueKeepingCurrent(items: List<PlaybackQueueItem>): Boolean = commandMutex.withLock {
        val upgraded = PlaybackQueueManager.upgradeKeepingCurrent(_playbackState.value, items)
            ?: return@withLock false
        _playbackState.value = upgraded
        true
    }

    /** Seeks the current episode back to `00:00`. */
    override fun restartFromBeginning() {
        pendingResumeCheckMs = null
        activeEngine?.seekTo(0L)
        _playbackProgress.update { it.copy(positionMs = 0L) }
    }

    /** Switches the active stream to [quality] while preserving position and `playWhenReady`. */
    override suspend fun switchQuality(quality: DownloadQuality) = commandMutex.withLock {
        val state = _playbackState.value
        val item = state.currentItem ?: return@withLock

        if (item.isOfflineOnly) {
            return@withLock
        }

        val resolved = mediaSourceResolver.resolvePlaybackSource(
            content = item.content,
            preferredQuality = quality
        ) ?: run {
            _playbackEvents.trySend(PlaybackEvent.TransientMessage("当前清晰度暂不可用"))
            return@withLock
        }

        val engine = ensureEngine()
        val preservePositionMs = engine.currentPositionMs.takeIf { it > 0L }
            ?: _playbackProgress.value.positionMs
        val wasPlayWhenReady = engine.playWhenReady || state.isPlaying

        playbackGeneration += 1L
        suppressedPauseGeneration = playbackGeneration
        explicitQualityOverride = resolved.quality
        pendingResumeCheckMs = null
        temporarySpeedOverride = null

        _playbackProgress.update { it.copy(positionMs = preservePositionMs) }
        _playbackState.update { current ->
            current.copy(
                isPlaying = false,
                isBuffering = true,
                activeQuality = resolved.quality,
                isLocalPlayback = resolved.isLocal,
                errorMessage = null
            )
        }

        engine.setMediaSource(
            item = item,
            source = resolved,
            startPositionMs = preservePositionMs,
            playWhenReady = wasPlayWhenReady
        )
        engine.setPlaybackSpeed(state.speed)
    }

    /** Updates active playback speed and persists it as the default preference. */
    override suspend fun setSpeed(speed: Float) {
        temporarySpeedOverride = null
        activeEngine?.setPlaybackSpeed(speed)
        _playbackState.update { it.copy(speed = speed) }
        preferencesRepository.setDefaultPlaybackSpeed(speed)
    }

    /** Temporarily overrides playback speed without mutating persisted preferences. */
    override fun setTemporarySpeed(speed: Float?) {
        temporarySpeedOverride = speed
        val targetSpeed = speed ?: _playbackState.value.speed
        activeEngine?.setPlaybackSpeed(targetSpeed)
    }

    /** Persists whether opening or switching episodes starts playback automatically. */
    override suspend fun setAutoPlay(enabled: Boolean) {
        _playbackState.update { it.copy(autoPlay = enabled) }
        preferencesRepository.setAutoPlay(enabled)
    }

    /** Persists whether playback automatically advances to the next episode on completion. */
    override suspend fun setAutoPlayNext(enabled: Boolean) {
        _playbackState.update { it.copy(autoPlayNext = enabled) }
        preferencesRepository.setAutoPlayNext(enabled)
    }

    /** Toggles between playing and paused states. */
    override fun togglePlayPause() {
        val engine = activeEngine ?: return
        if (engine.isPlaying || _playbackState.value.isPlaying) {
            engine.pause()
        } else {
            engine.play()
        }
    }

    /** Seeks to an absolute timestamp clamped to the known duration when available. */
    override fun seekTo(positionMs: Long) {
        val duration = _playbackProgress.value.durationMs
        val clamped = if (duration > 0L) {
            positionMs.coerceIn(0L, duration)
        } else {
            positionMs.coerceAtLeast(0L)
        }
        activeEngine?.seekTo(clamped)
        _playbackProgress.update { it.copy(positionMs = clamped) }
    }

    /** Seeks relative to the current playback position by [deltaMs]. */
    override fun seekBy(deltaMs: Long) {
        val base = activeEngine?.currentPositionMs ?: _playbackProgress.value.positionMs
        seekTo(base + deltaMs)
    }

    /** Persists progress for the active item and switches to queue entry [index]. */
    override suspend fun playIndex(index: Int) = commandMutex.withLock {
        val state = _playbackState.value
        if (index !in state.queue.indices) {
            return@withLock
        }

        playbackGeneration += 1L
        temporarySpeedOverride = null
        persistCurrentProgressSuspend()
        explicitQualityOverride = null

        loadIndexLocked(
            queue = state.queue,
            index = index,
            explicitResumePositionMs = null,
            preferredQuality = null,
            playWhenReady = state.autoPlay,
            applySpeed = state.speed,
            autoPlay = state.autoPlay,
            autoPlayNext = state.autoPlayNext
        )
    }

    /** Advances to the next playable item in the queue, skipping unplayable entries. */
    override suspend fun playNext() = commandMutex.withLock {
        val state = _playbackState.value
        val advanced = playNextPlayableLocked(
            queue = state.queue,
            startIndex = state.currentIndex + 1,
            persistCurrent = true
        )
        if (!advanced && state.currentItem != null) {
            _playbackState.update { it.copy(hasNext = false) }
            _playbackEvents.trySend(PlaybackEvent.TransientMessage("暂无可播放的下一集"))
        }
    }

    /** Re-resolves the current item's source and restarts playback after an error. */
    override suspend fun retryCurrent() = commandMutex.withLock {
        val state = _playbackState.value
        val item = state.currentItem ?: return@withLock
        val retryPositionMs = _playbackProgress.value.positionMs.coerceAtLeast(0L)
        val resolved = resolveSource(item, explicitQualityOverride)

        if (resolved == null) {
            _playbackState.update {
                it.copy(
                    isPlaying = false,
                    isBuffering = false,
                    errorMessage = PlaybackQueueManager.unresolvableMessage(item)
                )
            }
            return@withLock
        }

        val engine = ensureEngine()
        playbackGeneration += 1L
        suppressedPauseGeneration = playbackGeneration
        temporarySpeedOverride = null

        _playbackState.update { current ->
            current.copy(
                activeQuality = resolved.quality,
                isLocalPlayback = resolved.isLocal,
                hasStandardQuality = PlaybackQueueManager.hasStandardQuality(item),
                errorMessage = null,
                isBuffering = true
            )
        }

        engine.setMediaSource(
            item = item,
            source = resolved,
            startPositionMs = retryPositionMs,
            playWhenReady = true
        )
        engine.setPlaybackSpeed(state.speed)
    }

    /** Pauses playback cleanly and immediately persists the latest watch-history position. */
    override fun pauseAndPersist() {
        stopTickers()
        val engine = activeEngine
        val snapshotPosition = engine?.currentPositionMs ?: _playbackProgress.value.positionMs

        suppressedPauseGeneration = playbackGeneration
        engine?.pause()

        _playbackProgress.update { it.copy(positionMs = snapshotPosition.coerceAtLeast(0L)) }
        _playbackState.update { it.copy(isPlaying = false) }
        persistProgressNow(overridePositionMs = snapshotPosition)
    }

    /** Captures the current playback position synchronously and schedules an immediate DB write. */
    fun persistProgressNow(overridePositionMs: Long? = null) {
        val entry = buildHistoryEntry(overridePositionMs = overridePositionMs) ?: return
        scope.launch {
            watchHistoryRepository.recordProgress(entry)
        }
    }

    private suspend fun playNextPlayableLocked(
        queue: List<PlaybackQueueItem>,
        startIndex: Int,
        persistCurrent: Boolean
    ): Boolean {
        if (persistCurrent) {
            persistCurrentProgressSuspend()
        }

        val state = _playbackState.value
        for (index in startIndex until queue.size) {
            val candidate = queue[index]
            val resolved = resolveSource(candidate, preferredQuality = null) ?: continue
            explicitQualityOverride = null
            applyResolvedItemLocked(
                queue = queue,
                index = index,
                item = candidate,
                resolved = resolved,
                explicitResumePositionMs = null,
                playWhenReady = true,
                applySpeed = state.speed,
                autoPlay = state.autoPlay,
                autoPlayNext = state.autoPlayNext
            )
            return true
        }

        return false
    }

    private suspend fun loadIndexLocked(
        queue: List<PlaybackQueueItem>,
        index: Int,
        explicitResumePositionMs: Long?,
        preferredQuality: DownloadQuality?,
        playWhenReady: Boolean,
        applySpeed: Float,
        autoPlay: Boolean,
        autoPlayNext: Boolean
    ) {
        val item = queue[index]
        val resolved = resolveSource(item, preferredQuality)
        if (resolved == null) {
            stopTickers()
            pendingResumeCheckMs = null
            suppressedPauseGeneration = playbackGeneration
            activeEngine?.stop()
            _playbackProgress.value = PlaybackProgress()
            _playbackState.value = ActivePlaybackState(
                currentItem = item,
                queue = queue,
                currentIndex = index,
                isPlaying = false,
                isBuffering = false,
                speed = applySpeed,
                autoPlay = autoPlay,
                autoPlayNext = autoPlayNext,
                hasStandardQuality = false,
                hasNext = PlaybackQueueManager.hasPlayableNext(queue, index),
                errorMessage = PlaybackQueueManager.unresolvableMessage(item)
            )
            return
        }

        applyResolvedItemLocked(
            queue = queue,
            index = index,
            item = item,
            resolved = resolved,
            explicitResumePositionMs = explicitResumePositionMs,
            playWhenReady = playWhenReady,
            applySpeed = applySpeed,
            autoPlay = autoPlay,
            autoPlayNext = autoPlayNext
        )
    }

    private suspend fun applyResolvedItemLocked(
        queue: List<PlaybackQueueItem>,
        index: Int,
        item: PlaybackQueueItem,
        resolved: ResolvedPlaybackSource,
        explicitResumePositionMs: Long?,
        playWhenReady: Boolean,
        applySpeed: Float,
        autoPlay: Boolean,
        autoPlayNext: Boolean
    ) {
        val historyEntry = watchHistoryRepository.getEntry(item.content.id)
        val knownDurationMs = historyEntry?.durationMs?.takeIf { it > 0L } ?: 0L
        val resolution = WatchProgressTracker.resolveInitialResume(
            explicitResumePositionMs = explicitResumePositionMs,
            historyEntry = historyEntry
        )
        pendingResumeCheckMs = resolution.pendingDurationCheckMs

        val engine = ensureEngine()
        playbackGeneration += 1L
        suppressedPauseGeneration = playbackGeneration
        temporarySpeedOverride = null
        stopTickers()

        _playbackProgress.value = PlaybackProgress(
            positionMs = resolution.startPositionMs,
            durationMs = knownDurationMs,
            bufferedPositionMs = 0L
        )
        _playbackState.value = ActivePlaybackState(
            currentItem = item,
            queue = queue,
            currentIndex = index,
            isPlaying = false,
            isBuffering = true,
            durationMs = knownDurationMs,
            speed = applySpeed,
            autoPlay = autoPlay,
            autoPlayNext = autoPlayNext,
            activeQuality = resolved.quality,
            hasStandardQuality = PlaybackQueueManager.hasStandardQuality(item),
            isLocalPlayback = resolved.isLocal,
            hasNext = PlaybackQueueManager.hasPlayableNext(queue, index),
            errorMessage = null
        )

        if (resolution.resumedFromMs != null && resolution.pendingDurationCheckMs == null) {
            _playbackEvents.trySend(PlaybackEvent.ResumedFrom(resolution.resumedFromMs))
        }

        engine.setMediaSource(
            item = item,
            source = resolved,
            startPositionMs = resolution.startPositionMs,
            playWhenReady = playWhenReady
        )
        engine.setPlaybackSpeed(applySpeed)
    }

    private suspend fun resolveSource(
        item: PlaybackQueueItem,
        preferredQuality: DownloadQuality?
    ): ResolvedPlaybackSource? = if (item.isOfflineOnly) {
        mediaSourceResolver.resolveOfflineOnly(item.content.id)
    } else {
        mediaSourceResolver.resolvePlaybackSource(
            content = item.content,
            preferredQuality = preferredQuality
        )
    }

    private suspend fun ensureEngine(): PlaybackEngine {
        val engine = serviceBridge.obtainEngine()
        if (activeEngine !== engine) {
            activeEngine?.setListener(null)
            activeEngine = engine
            engine.setListener(engineListener)
        }
        return engine
    }

    private suspend fun persistCurrentProgressSuspend() {
        val entry = buildHistoryEntry() ?: return
        watchHistoryRepository.recordProgress(entry)
    }

    private fun buildHistoryEntry(overridePositionMs: Long? = null) = WatchProgressTracker.buildHistoryEntry(
        item = _playbackState.value.currentItem,
        positionMs = overridePositionMs ?: activeEngine?.currentPositionMs
            ?: _playbackProgress.value.positionMs,
        durationMs = activeEngine?.durationMs?.takeIf { it > 0L }
            ?: _playbackProgress.value.durationMs,
        watchedAtEpochMs = clock()
    )

    private fun startTickers() {
        if (positionTickerJob?.isActive != true) {
            positionTickerJob = scope.launch {
                while (isActive) {
                    delay(WatchProgressTracker.POSITION_TICK_INTERVAL_MS)
                    val engine = activeEngine ?: continue
                    _playbackProgress.update { progress ->
                        progress.copy(
                            positionMs = engine.currentPositionMs.coerceAtLeast(0L),
                            durationMs = engine.durationMs.takeIf { it > 0L } ?: progress.durationMs,
                            bufferedPositionMs = engine.bufferedPositionMs.coerceAtLeast(0L)
                        )
                    }
                }
            }
        }

        if (persistTickerJob?.isActive != true) {
            persistTickerJob = scope.launch {
                while (isActive) {
                    delay(WatchProgressTracker.PERSIST_INTERVAL_MS)
                    persistCurrentProgressSuspend()
                }
            }
        }
    }

    private fun stopTickers() {
        positionTickerJob?.cancel()
        positionTickerJob = null
        persistTickerJob?.cancel()
        persistTickerJob = null
    }
}
