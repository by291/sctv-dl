package com.sctv.dl.core.media.player

import com.sctv.dl.core.model.WATCH_COMPLETION_RATIO
import com.sctv.dl.core.model.WatchHistoryEntry

/**
 * Resolution decision for where a newly loaded episode should start playing.
 */
internal data class ResumeResolution(
    val startPositionMs: Long,
    val resumedFromMs: Long?,
    /** Non-null when duration was unknown at load time and must be checked once ExoPlayer prepares. */
    val pendingDurationCheckMs: Long?,
)

/**
 * Pure helper encapsulating auto-resume thresholding (`5s..95%`) and watch-history entry
 * assembly, aligned with [WATCH_COMPLETION_RATIO].
 */
internal object WatchProgressTracker {

    const val RESUME_MIN_POSITION_MS = 5_000L
    const val PERSIST_INTERVAL_MS = 5_000L
    const val POSITION_TICK_INTERVAL_MS = 500L

    /** Returns `true` when [positionMs] sits strictly inside the auto-resume window (`5s..95%`). */
    fun shouldAutoResume(positionMs: Long, durationMs: Long): Boolean =
        positionMs > RESUME_MIN_POSITION_MS &&
            durationMs > 0L &&
            positionMs < (durationMs * WATCH_COMPLETION_RATIO).toLong()

    /** Resolves initial playback start position and optional deferred duration verification. */
    fun resolveInitialResume(
        explicitResumePositionMs: Long?,
        historyEntry: WatchHistoryEntry?,
    ): ResumeResolution {
        val knownDurationMs = historyEntry?.durationMs?.takeIf { it > 0L } ?: 0L
        val candidateResumeMs = explicitResumePositionMs ?: historyEntry?.positionMs

        return when {
            candidateResumeMs == null || candidateResumeMs <= RESUME_MIN_POSITION_MS -> {
                ResumeResolution(
                    startPositionMs = 0L,
                    resumedFromMs = null,
                    pendingDurationCheckMs = null,
                )
            }

            knownDurationMs > 0L -> {
                if (shouldAutoResume(candidateResumeMs, knownDurationMs)) {
                    ResumeResolution(
                        startPositionMs = candidateResumeMs,
                        resumedFromMs = candidateResumeMs,
                        pendingDurationCheckMs = null,
                    )
                } else {
                    ResumeResolution(
                        startPositionMs = 0L,
                        resumedFromMs = null,
                        pendingDurationCheckMs = null,
                    )
                }
            }

            else -> {
                ResumeResolution(
                    startPositionMs = candidateResumeMs,
                    resumedFromMs = candidateResumeMs,
                    pendingDurationCheckMs = candidateResumeMs,
                )
            }
        }
    }

    /** Builds a persistable [WatchHistoryEntry], or returns `null` when both position and duration are 0. */
    fun buildHistoryEntry(
        item: PlaybackQueueItem?,
        positionMs: Long,
        durationMs: Long,
        watchedAtEpochMs: Long,
    ): WatchHistoryEntry? {
        val safeItem = item ?: return null
        val clampedPos = positionMs.coerceAtLeast(0L)
        val clampedDur = durationMs.coerceAtLeast(0L)

        // Avoid persisting bogus 0/0 rows for items that errored before preparing.
        if (clampedPos <= 0L && clampedDur <= 0L) {
            return null
        }

        return WatchHistoryEntry(
            contentId = safeItem.content.id,
            programmeId = safeItem.programmeId,
            programmeName = safeItem.programmeName,
            dateId = safeItem.dateId,
            broadcastDate = safeItem.broadcastDate,
            title = safeItem.content.title,
            coverUrl = safeItem.content.coverUrl,
            positionMs = clampedPos,
            durationMs = clampedDur,
            watchedAtEpochMs = watchedAtEpochMs,
        )
    }
}
