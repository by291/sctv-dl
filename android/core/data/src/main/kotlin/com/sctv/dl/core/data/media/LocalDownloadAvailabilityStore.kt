package com.sctv.dl.core.data.media

import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.model.DownloadTask
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Shared thread-safe store caching MediaStore URI readability probes across Watch and Downloads.
 *
 * Replaces duplicate mutable `availabilityCache` maps previously maintained independently by
 * `WatchViewModel` and `DownloadsViewModel`, ensuring both screens always agree when a user
 * deletes a downloaded MP4 externally from the Gallery.
 */
@Singleton
class LocalDownloadAvailabilityStore @Inject constructor(
    private val downloadRepository: DownloadRepository,
) {

    private val probeMutex = Mutex()
    private val _availabilityByUri = MutableStateFlow<Map<String, Boolean>>(emptyMap())

    /** Map from MediaStore `content://` URI to last verified readability (`true` = readable). */
    val availabilityByUri: StateFlow<Map<String, Boolean>> = _availabilityByUri.asStateFlow()

    /**
     * Ensures every completed task in [completedTasks] has a verified readability entry, probing
     * only URIs missing from the cache (or all URIs when [forceRecheck] is `true`).
     *
     * Returns the filtered list of tasks whose local files remain readable.
     */
    suspend fun filterReadable(
        completedTasks: List<DownloadTask>,
        forceRecheck: Boolean = false,
    ): List<DownloadTask> {
        val currentUris = completedTasks.mapNotNull { task ->
            task.mediaStoreUri?.takeIf(String::isNotBlank)
        }.toSet()

        val resolvedMap = probeMutex.withLock {
            val previous = _availabilityByUri.value
            val updated = LinkedHashMap<String, Boolean>(currentUris.size)

            for (uri in currentUris) {
                val cached = previous[uri]
                updated[uri] = if (!forceRecheck && cached != null) {
                    cached
                } else {
                    downloadRepository.isLocalFileReadable(uri)
                }
            }

            _availabilityByUri.value = updated
            updated
        }

        return completedTasks.filter { task ->
            val uri = task.mediaStoreUri?.takeIf(String::isNotBlank) ?: return@filter false
            resolvedMap[uri] == true
        }
    }

    /**
     * Marks [uri] immediately as unreadable (for example after playback or sharing reports a
     * missing MediaStore entry) so all observing screens react without waiting for a full re-scan.
     */
    fun markUnavailable(uri: String?) {
        if (uri.isNullOrBlank()) {
            return
        }

        _availabilityByUri.update { current ->
            if (current[uri] == false) current else current + (uri to false)
        }
    }

    /**
     * Forces re-verification of all currently cached URIs on the next [filterReadable] call.
     */
    fun invalidateAll() {
        _availabilityByUri.value = emptyMap()
    }
}
