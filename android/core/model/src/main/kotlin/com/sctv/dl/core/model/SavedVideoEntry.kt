package com.sctv.dl.core.model

/**
 * Persisted local bookmark representing a single video clip or full episode saved by the user
 * for later re-watching.
 *
 * Intentionally omits signed/ephemeral stream URLs so opening a bookmark always routes through
 * `(programmeId, dateId, contentId)` and resolves fresh playback media from the edition list.
 */
data class SavedVideoEntry(
    val contentId: String,
    val programmeId: String,
    val programmeName: String,
    val dateId: String,
    val broadcastDate: String?,
    val title: String,
    val coverUrl: String?,
    val savedAtMs: Long,
)
