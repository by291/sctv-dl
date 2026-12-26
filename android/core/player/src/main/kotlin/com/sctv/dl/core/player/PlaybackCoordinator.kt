package com.sctv.dl.core.player

import androidx.media3.common.Player
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.media.ResolvedPlaybackSource
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.player.di.PlaybackScope
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Singleton playback state coordinator backed by [SctvPlaybackService].
 *
 * Manages the active playback queue, local-first / offline-only media resolution, auto-resume
 * thresholding, 5-second periodic and immediate watch-history persistence, seamless quality
 * switching, speed/auto-next preferences, error recovery, and external MediaSession events.
 */
@Singleton
class PlaybackCoordinator internal constructor(
    private val mediaSourceResolver: MediaSourceResolver,
    private val watchHistoryRepository: WatchHistoryRepository,
    private val preferencesRepository: PreferencesRepository,
    private val serviceBridge: PlaybackServiceBridge,
    private val scope: CoroutineScope,
    private val clock: () -> Long,
) {
    @Inject
    constructor(
        mediaSourceResolver: MediaSourceResolver,
        watchHistoryRepository: WatchHistoryRepository,
        preferencesRepository: PreferencesRepository,
        serviceBridge: AndroidPlaybackServiceBridge,
        @PlaybackScope scope: CoroutineScope,
    ) : this(
        mediaSourceResolver = mediaSourceResolver,
        watchHistoryRepository = watchHistoryRepository,
        preferencesRepository = preferencesRepository,
        serviceBridge = object : PlaybackServiceBridge {
            override val playerFlow: StateFlow<Player?> = serviceBridge.playerFlow
            override suspend fun obtainEngine(): PlaybackEngine = serviceBridge.obtainEngine()
        },
        scope = scope,
        clock = System::currentTimeMillis,
    )

    private val _playbackState = MutableStateFlow(ActivePlaybackState())

    /**
     * Low-frequency playback metadata and control state observed by Watch, MainActivity, and
     * MediaSession without waking up on 500ms position ticks.
     */
    val playbackState: StateFlow<ActivePlaybackState> = _playbackState.asStateFlow()

    private val _playbackProgress = MutableStateFlow(PlaybackProgress())

    /**
     * High-frequency timeline progress (`positionMs`, `durationMs`, `bufferedPositionMs`) updated
     * every 500ms while playing and on seeks, collected strictly by visible seekbar/clock chrome.
     */
    val playbackProgress: StateFlow<PlaybackProgress> = _playbackProgress.asStateFlow()

    /** Live in-process [Player] hosted by [SctvPlaybackService], or `null` before first load. */
    val playerFlow: StateFlow<Player?> = serviceBridge.playerFlow

    /** Current in-process [Player] snapshot matching [playerFlow], or `null` before first load. */
    val player: Player?
        get() = playerFlow.value

    private val commandMutex = Mutex()
    private var activeEngine: PlaybackEngine? = null
    private var positionTickerJob: Job? = null
    private var persistTickerJob: Job? = null
    private var delayedPersistJob: Job? = null

    // Tracks explicit quality switches so retryCurrent() honors the user's selected stream.
    private var explicitQualityOverride: DownloadQuality? = null

    // Stores an explicit resume position until the engine reports media duration for 95% checks.
    private var pendingResumeCheckMs: Long? = null

    // Tracks temporary press-and-hold speed boost so engine speed callbacks do not overwrite state.speed.
    private var temporarySpeedOverride: Float? = null

    // Monotonic token incremented on every queue/episode/source transition to reject stale callbacks.
    private var playbackGeneration: Long = 0L

    // Prevents duplicate watch-history writes during intentional pauseAndPersist / source swaps.
    private var suppressPausePersist: Boolean = false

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
                    bufferedPositionMs = bufferedMs.coerceAtLeast(0L),
                )
            }
            _playbackState.update { state ->
                state.copy(
                    isPlaying = isPlaying,
                    durationMs = durationMs.coerceAtLeast(0L),
                )
            }

            if (isPlaying) {
                startTickers()
            } else {
                stopTickers()
                val shouldPersistExternalPause = wasPlaying &&
                    !suppressPausePersist &&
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
            if (durationMs <= 0L) return

            val pendingResume = pendingResumeCheckMs
            pendingResumeCheckMs = null

            if (pendingResume != null && !shouldAutoResume(pendingResume, durationMs)) {
                activeEngine?.seekTo(0L)
                _playbackProgress.update { progress ->
                    progress.copy(
                        durationMs = durationMs,
                        positionMs = 0L,
                    )
                }
                _playbackState.update { state ->
                    state.copy(
                        durationMs = durationMs,
                        positionMs = 0L,
                        resumedFromMs = null,
                    )
                }
                return
            }

            _playbackProgress.update { progress ->
                progress.copy(durationMs = durationMs)
            }
            _playbackState.update { state ->
                state.copy(
                    durationMs = durationMs,
                    resumedFromMs = pendingResume ?: state.resumedFromMs,
                )
            }
        }

        override fun onPositionChanged(positionMs: Long, bufferedPositionMs: Long) {
            // Update only the high-frequency progress stream so low-frequency observers stay idle.
            _playbackProgress.update { progress ->
                progress.copy(
                    positionMs = positionMs.coerceAtLeast(0L),
                    bufferedPositionMs = bufferedPositionMs.coerceAtLeast(0L),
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

            _playbackProgress.update { progress ->
                progress.copy(positionMs = finalPositionMs)
            }
            _playbackState.update { state ->
                state.copy(
                    isPlaying = false,
                    isBuffering = false,
                )
            }

            scope.launch {
                endedEntry?.let { entry ->
                    watchHistoryRepository.recordProgress(entry)
                }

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
                        persistCurrent = false,
                    )
                }
            }
        }

        override fun onPlayerError(message: String) {
            stopTickers()
            val currentPos = activeEngine?.currentPositionMs ?: _playbackProgress.value.positionMs
            _playbackProgress.update { progress ->
                progress.copy(positionMs = currentPos.coerceAtLeast(0L))
            }
            _playbackState.update { state ->
                state.copy(
                    isPlaying = false,
                    isBuffering = false,
                    errorMessage = message,
                )
            }
            persistProgressNow()
        }
    }

    /**
     * Loads [items] and starts playback at [startIndex], applying saved speed/auto-next
     * preferences and auto-resuming when progress sits between 5 seconds and 95% of duration.
     */
    suspend fun loadQueue(
        items: List<PlaybackQueueItem>,
        startIndex: Int,
        resumePositionMs: Long? = null,
    ) = commandMutex.withLock {
        playbackGeneration += 1L
        temporarySpeedOverride = null

        if (items.isEmpty()) {
            stopTickers()
            withSuppressedPausePersist { activeEngine?.stop() }
            explicitQualityOverride = null
            pendingResumeCheckMs = null
            _playbackProgress.value = PlaybackProgress()
            _playbackState.value = ActivePlaybackState()
            return@withLock
        }

        // Persist the outgoing episode before replacing the queue.
        persistCurrentProgressSuspend()

        val prefs = preferencesRepository.preferences.first()
        val safeIndex = startIndex.coerceIn(0, items.lastIndex)
        explicitQualityOverride = null

        _playbackState.update { state ->
            state.copy(
                queue = items,
                speed = prefs.defaultPlaybackSpeed,
                autoPlay = prefs.autoPlay,
                autoPlayNext = prefs.autoPlayNext,
                transientMessage = null,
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
            autoPlayNext = prefs.autoPlayNext,
        )
    }

    /**
     * Dismisses the transient "已从 MM:SS 恢复播放" snackbar trigger.
     */
    fun clearResumedNotice() {
        _playbackState.update { it.copy(resumedFromMs = null) }
    }

    /**
     * Dismisses a non-blocking one-shot message emitted by failed mid-playback actions such as
     * unavailable quality switches or missing next episodes.
     */
    fun clearTransientMessage() {
        _playbackState.update { it.copy(transientMessage = null) }
    }

    /**
     * Seeks the current episode back to `00:00` and clears any pending resume banner.
     */
    fun restartFromBeginning() {
        pendingResumeCheckMs = null
        activeEngine?.seekTo(0L)
        _playbackProgress.update { progress ->
            progress.copy(positionMs = 0L)
        }
        _playbackState.update { state ->
            state.copy(
                positionMs = 0L,
                resumedFromMs = null,
            )
        }
    }

    /**
     * Switches the active stream to [quality] while preserving exact playback position and
     * `playWhenReady` state (for example, switching from a local `ORIGINAL` download to an online
     * `STANDARD` stream when qualities differ).
     */
    suspend fun switchQuality(quality: DownloadQuality) = commandMutex.withLock {
        val state = _playbackState.value
        val item = state.currentItem ?: return@withLock

        if (item.isOfflineOnly) {
            return@withLock
        }

        val resolved = mediaSourceResolver.resolvePlaybackSource(
            content = item.content,
            preferredQuality = quality,
        ) ?: run {
            _playbackState.update { it.copy(transientMessage = "当前清晰度暂不可用") }
            return@withLock
        }

        val engine = ensureEngine()
        val preservePositionMs = engine.currentPositionMs.takeIf { it > 0L }
            ?: _playbackProgress.value.positionMs
        val wasPlayWhenReady = engine.playWhenReady || state.isPlaying

        playbackGeneration += 1L
        explicitQualityOverride = resolved.quality
        pendingResumeCheckMs = null
        temporarySpeedOverride = null

        _playbackProgress.update { progress ->
            progress.copy(positionMs = preservePositionMs)
        }
        _playbackState.update { current ->
            current.copy(
                activeQuality = resolved.quality,
                isLocalPlayback = resolved.isLocal,
                errorMessage = null,
                transientMessage = null,
                resumedFromMs = null,
            )
        }

        withSuppressedPausePersist {
            engine.setMediaSource(
                item = item,
                source = resolved,
                startPositionMs = preservePositionMs,
                playWhenReady = wasPlayWhenReady,
            )
        }
        engine.setPlaybackSpeed(state.speed)
    }

    /**
     * Updates the active playback speed and persists it as the default preference.
     */
    suspend fun setSpeed(speed: Float) {
        temporarySpeedOverride = null
        activeEngine?.setPlaybackSpeed(speed)
        _playbackState.update { it.copy(speed = speed) }
        preferencesRepository.setDefaultPlaybackSpeed(speed)
    }

    /**
     * Temporarily overrides playback speed (for example, press-and-hold `2.0x`) without mutating
     * [ActivePlaybackState.speed] or saved preferences. Passing `null` restores the active speed.
     */
    fun setTemporarySpeed(speed: Float?) {
        temporarySpeedOverride = speed
        val targetSpeed = speed ?: _playbackState.value.speed
        activeEngine?.setPlaybackSpeed(targetSpeed)
    }

    /**
     * Updates whether opening or switching videos begins playback automatically and persists it.
     */
    suspend fun setAutoPlay(enabled: Boolean) {
        _playbackState.update { it.copy(autoPlay = enabled) }
        preferencesRepository.setAutoPlay(enabled)
    }

    /**
     * Updates auto-advance-to-next behavior and persists it in user preferences.
     */
    suspend fun setAutoPlayNext(enabled: Boolean) {
        _playbackState.update { it.copy(autoPlayNext = enabled) }
        preferencesRepository.setAutoPlayNext(enabled)
    }

    /**
     * Toggles between playing and paused states.
     */
    fun togglePlayPause() {
        val engine = activeEngine ?: return
        if (engine.isPlaying || _playbackState.value.isPlaying) {
            engine.pause()
        } else {
            engine.play()
        }
    }

    /**
     * Seeks to an absolute timestamp clamped to the known duration when available.
     */
    fun seekTo(positionMs: Long) {
        val duration = _playbackProgress.value.durationMs
        val clamped = if (duration > 0L) {
            positionMs.coerceIn(0L, duration)
        } else {
            positionMs.coerceAtLeast(0L)
        }
        activeEngine?.seekTo(clamped)
        _playbackProgress.update { it.copy(positionMs = clamped) }
    }

    /**
     * Seeks relative to the current playback position by [deltaMs].
     */
    fun seekBy(deltaMs: Long) {
        val base = activeEngine?.currentPositionMs ?: _playbackProgress.value.positionMs
        seekTo(base + deltaMs)
    }

    /**
     * Persists progress for the active item and switches to queue entry [index].
     */
    suspend fun playIndex(index: Int) = commandMutex.withLock {
        val state = _playbackState.value
        if (index !in state.queue.indices) return@withLock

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
            autoPlayNext = state.autoPlayNext,
        )
    }

    /**
     * Advances to the next playable item in the queue, skipping unplayable entries.
     */
    suspend fun playNext() = commandMutex.withLock {
        val state = _playbackState.value
        val advanced = playNextPlayableLocked(
            queue = state.queue,
            startIndex = state.currentIndex + 1,
            persistCurrent = true,
        )
        if (!advanced && state.currentItem != null) {
            _playbackState.update { current ->
                current.copy(
                    hasNext = false,
                    transientMessage = "暂无可播放的下一集",
                )
            }
        }
    }

    /**
     * Re-resolves the current item's source (preserving explicit quality selection and last known
     * playback position) and restarts playback after an error.
     */
    suspend fun retryCurrent() = commandMutex.withLock {
        val state = _playbackState.value
        val item = state.currentItem ?: return@withLock
        val retryPositionMs = _playbackProgress.value.positionMs.coerceAtLeast(0L)
        val resolved = resolveSource(item, explicitQualityOverride)

        if (resolved == null) {
            _playbackState.update {
                it.copy(
                    isPlaying = false,
                    isBuffering = false,
                    errorMessage = unresolvableMessage(item),
                )
            }
            return@withLock
        }

        val engine = ensureEngine()
        playbackGeneration += 1L
        temporarySpeedOverride = null
        _playbackState.update { current ->
            current.copy(
                activeQuality = resolved.quality,
                isLocalPlayback = resolved.isLocal,
                hasStandardQuality = computeHasStandardQuality(item),
                errorMessage = null,
                transientMessage = null,
                isBuffering = true,
            )
        }

        withSuppressedPausePersist {
            engine.setMediaSource(
                item = item,
                source = resolved,
                startPositionMs = retryPositionMs,
                playWhenReady = true,
            )
        }
        engine.setPlaybackSpeed(state.speed)
    }

    /**
     * Pauses playback cleanly and persists the latest watch-history position.
     * Invoked when navigating back from the Watch screen or dismissing PiP via `×`.
     *
     * Pass a non-zero [persistDelayMs] when popping Watch so the Room DB write does not trigger
     * a mid-transition `ContinueWatchingRow` recomposition while the pop animation is running.
     */
    fun pauseAndPersist(persistDelayMs: Long = 0L) {
        stopTickers()
        val engine = activeEngine
        val snapshotPosition = engine?.currentPositionMs ?: _playbackProgress.value.positionMs

        withSuppressedPausePersist {
            engine?.pause()
        }

        _playbackProgress.update { progress ->
            progress.copy(positionMs = snapshotPosition.coerceAtLeast(0L))
        }
        _playbackState.update { state ->
            state.copy(isPlaying = false)
        }

        if (persistDelayMs > 0L) {
            val entry = buildHistoryEntry(overridePositionMs = snapshotPosition) ?: return
            delayedPersistJob?.cancel()
            delayedPersistJob = scope.launch {
                delay(persistDelayMs)
                watchHistoryRepository.recordProgress(entry)
            }
        } else {
            delayedPersistJob?.cancel()
            persistProgressNow(overridePositionMs = snapshotPosition)
        }
    }

    /**
     * Captures the current playback position synchronously and schedules an immediate write to
     * [WatchHistoryRepository].
     */
    fun persistProgressNow(overridePositionMs: Long? = null) {
        val entry = buildHistoryEntry(overridePositionMs = overridePositionMs) ?: return
        scope.launch {
            watchHistoryRepository.recordProgress(entry)
        }
    }

    private suspend fun playNextPlayableLocked(
        queue: List<PlaybackQueueItem>,
        startIndex: Int,
        persistCurrent: Boolean,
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
                autoPlayNext = state.autoPlayNext,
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
        autoPlayNext: Boolean,
    ) {
        val item = queue[index]
        val resolved = resolveSource(item, preferredQuality)
        if (resolved == null) {
            stopTickers()
            pendingResumeCheckMs = null
            withSuppressedPausePersist { activeEngine?.stop() }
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
                hasNext = hasPlayableNext(queue, index),
                errorMessage = unresolvableMessage(item),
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
            autoPlayNext = autoPlayNext,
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
        autoPlayNext: Boolean,
    ) {
        val historyEntry = watchHistoryRepository.getEntry(item.content.id)
        val knownDurationMs = historyEntry?.durationMs?.takeIf { it > 0L } ?: 0L
        val candidateResumeMs = explicitResumePositionMs ?: historyEntry?.positionMs

        val startPositionMs: Long
        val resumedFromMs: Long?
        when {
            candidateResumeMs == null || candidateResumeMs <= RESUME_MIN_POSITION_MS -> {
                startPositionMs = 0L
                resumedFromMs = null
                pendingResumeCheckMs = null
            }

            knownDurationMs > 0L -> {
                if (shouldAutoResume(candidateResumeMs, knownDurationMs)) {
                    startPositionMs = candidateResumeMs
                    resumedFromMs = candidateResumeMs
                } else {
                    startPositionMs = 0L
                    resumedFromMs = null
                }
                pendingResumeCheckMs = null
            }

            else -> {
                // Defer the 95% threshold rejection until the engine reports the actual duration.
                startPositionMs = candidateResumeMs
                resumedFromMs = candidateResumeMs
                pendingResumeCheckMs = candidateResumeMs
            }
        }

        val engine = ensureEngine()
        playbackGeneration += 1L
        temporarySpeedOverride = null
        stopTickers()

        _playbackProgress.value = PlaybackProgress(
            positionMs = startPositionMs,
            durationMs = knownDurationMs,
            bufferedPositionMs = 0L,
        )
        _playbackState.value = ActivePlaybackState(
            currentItem = item,
            queue = queue,
            currentIndex = index,
            isPlaying = false,
            isBuffering = true,
            positionMs = startPositionMs,
            durationMs = knownDurationMs,
            bufferedPositionMs = 0L,
            speed = applySpeed,
            autoPlay = autoPlay,
            autoPlayNext = autoPlayNext,
            activeQuality = resolved.quality,
            hasStandardQuality = computeHasStandardQuality(item),
            isLocalPlayback = resolved.isLocal,
            hasNext = hasPlayableNext(queue, index),
            errorMessage = null,
            transientMessage = null,
            resumedFromMs = resumedFromMs,
        )

        withSuppressedPausePersist {
            engine.setMediaSource(
                item = item,
                source = resolved,
                startPositionMs = startPositionMs,
                playWhenReady = playWhenReady,
            )
        }
        engine.setPlaybackSpeed(applySpeed)
    }

    private suspend fun resolveSource(
        item: PlaybackQueueItem,
        preferredQuality: DownloadQuality?,
    ): ResolvedPlaybackSource? = if (item.isOfflineOnly) {
        mediaSourceResolver.resolveOfflineOnly(item.content.id)
    } else {
        mediaSourceResolver.resolvePlaybackSource(
            content = item.content,
            preferredQuality = preferredQuality,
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

    private fun buildHistoryEntry(overridePositionMs: Long? = null): WatchHistoryEntry? {
        val state = _playbackState.value
        val progress = _playbackProgress.value
        val item = state.currentItem ?: return null
        val engine = activeEngine

        val positionMs = (overridePositionMs ?: engine?.currentPositionMs ?: progress.positionMs)
            .coerceAtLeast(0L)
        val durationMs = (engine?.durationMs?.takeIf { it > 0L } ?: progress.durationMs)
            .coerceAtLeast(0L)

        // Avoid persisting bogus 0/0 rows for items that errored before preparing.
        if (positionMs <= 0L && durationMs <= 0L) {
            return null
        }

        return WatchHistoryEntry(
            contentId = item.content.id,
            programmeId = item.programmeId,
            programmeName = item.programmeName,
            dateId = item.dateId,
            broadcastDate = item.broadcastDate,
            title = item.content.title,
            coverUrl = item.content.coverUrl,
            positionMs = positionMs,
            durationMs = durationMs,
            watchedAtEpochMs = clock(),
        )
    }

    private fun startTickers() {
        if (positionTickerJob?.isActive != true) {
            positionTickerJob = scope.launch {
                while (isActive) {
                    delay(POSITION_TICK_INTERVAL_MS)
                    val engine = activeEngine ?: continue
                    // Publish ticks exclusively to `_playbackProgress` so WatchScreen and other
                    // low-frequency observers never recompose every 500ms.
                    _playbackProgress.update { progress ->
                        progress.copy(
                            positionMs = engine.currentPositionMs.coerceAtLeast(0L),
                            durationMs = engine.durationMs.takeIf { it > 0L } ?: progress.durationMs,
                            bufferedPositionMs = engine.bufferedPositionMs.coerceAtLeast(0L),
                        )
                    }
                }
            }
        }

        if (persistTickerJob?.isActive != true) {
            persistTickerJob = scope.launch {
                while (isActive) {
                    delay(PERSIST_INTERVAL_MS)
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

    private inline fun withSuppressedPausePersist(block: () -> Unit) {
        val previous = suppressPausePersist
        suppressPausePersist = true
        try {
            block()
        } finally {
            suppressPausePersist = previous
        }
    }

    private fun shouldAutoResume(positionMs: Long, durationMs: Long): Boolean =
        positionMs > RESUME_MIN_POSITION_MS &&
            durationMs > 0L &&
            positionMs < (durationMs * RESUME_MAX_PROGRESS_RATIO).toLong()

    private fun computeHasStandardQuality(item: PlaybackQueueItem): Boolean =
        !item.isOfflineOnly &&
            item.content.playable &&
            !item.content.standardVideoUrl.isNullOrBlank()

    private fun hasPlayableNext(queue: List<PlaybackQueueItem>, currentIndex: Int): Boolean {
        if (currentIndex < 0) return false
        return ((currentIndex + 1) until queue.size).any { index ->
            val candidate = queue[index]
            candidate.isOfflineOnly || candidate.content.playable
        }
    }

    private fun unresolvableMessage(item: PlaybackQueueItem): String =
        if (item.isOfflineOnly) {
            "本地离线文件不存在或已被移除"
        } else {
            "当前内容暂不可播放"
        }

    private companion object {
        const val RESUME_MIN_POSITION_MS = 5_000L
        const val RESUME_MAX_PROGRESS_RATIO = 0.95
        const val PERSIST_INTERVAL_MS = 5_000L
        const val POSITION_TICK_INTERVAL_MS = 500L
    }
}
