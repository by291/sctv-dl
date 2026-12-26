package com.sctv.dl.core.data.media

import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/**
 * High-frequency in-memory transfer metrics for an actively downloading episode.
 *
 * Kept separate from Room's `download_tasks` table so 500ms progress ticks update the Downloads
 * and Watch UIs smoothly without triggering 4 SQLite transactions/sec and full-table Room reloads.
 */
data class LiveTransferProgress(
    val downloadedBytes: Long,
    val totalBytes: Long,
    val speedBytesPerSec: Long,
)

/**
 * Shared in-memory overlay holding live transfer byte/speed metrics for in-flight downloads.
 */
@Singleton
class LiveTransferProgressStore @Inject constructor() {

    private val _progressByContentId = MutableStateFlow<Map<String, LiveTransferProgress>>(emptyMap())

    /** Live map from `contentId` to active transfer metrics. */
    val progressByContentId: StateFlow<Map<String, LiveTransferProgress>> =
        _progressByContentId.asStateFlow()

    /** Publishes updated live byte/speed metrics for [contentId]. */
    fun update(
        contentId: String,
        downloadedBytes: Long,
        totalBytes: Long,
        speedBytesPerSec: Long,
    ) {
        val snapshot = LiveTransferProgress(
            downloadedBytes = downloadedBytes,
            totalBytes = totalBytes,
            speedBytesPerSec = speedBytesPerSec,
        )

        _progressByContentId.update { current ->
            if (current[contentId] == snapshot) {
                current
            } else {
                current + (contentId to snapshot)
            }
        }
    }

    /** Removes live metrics for [contentId] once a transfer pauses, completes, cancels, or fails. */
    fun clear(contentId: String) {
        _progressByContentId.update { current ->
            if (contentId in current) current - contentId else current
        }
    }

    /** Removes live metrics for all transfers. */
    fun clearAll() {
        _progressByContentId.value = emptyMap()
    }
}
