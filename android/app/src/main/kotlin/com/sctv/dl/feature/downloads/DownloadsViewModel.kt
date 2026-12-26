package com.sctv.dl.feature.downloads

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.shareIn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.transformLatest
import kotlinx.coroutines.launch

/**
 * Completed download record paired with the latest local `MediaStore` readability probe result.
 */
data class CompletedDownloadItem(
    val task: DownloadTask,
    val isFileMissing: Boolean,
)

/**
 * Immutable UI snapshot consumed by [DownloadsScreen].
 */
data class DownloadsUiState(
    val isLoaded: Boolean = false,
    val activeTasks: List<DownloadTask> = emptyList(),
    val completedTasks: List<CompletedDownloadItem> = emptyList(),
) {
    /** Whether at least one queued or active transfer can be paused in bulk. */
    val canPauseAll: Boolean
        get() = activeTasks.any {
            it.status == DownloadStatus.QUEUED || it.status == DownloadStatus.DOWNLOADING
        }

    /** Whether at least one paused transfer can be resumed in bulk. */
    val canResumeAll: Boolean
        get() = activeTasks.any { it.status == DownloadStatus.PAUSED }
}

/**
 * State holder for the Downloads screen.
 *
 * Splits persisted download tasks into active queue rows and completed offline videos, verifies
 * external `MediaStore` file existence without repeating IPC on unchanged URIs during progress
 * ticks, and coordinates pause/resume/cancel/retry/delete/redownload actions through
 * [SctvDownloadManager].
 */
@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class DownloadsViewModel @Inject constructor(
    private val downloadRepository: DownloadRepository,
    private val downloadManager: SctvDownloadManager,
) : ViewModel() {

    // Share the upstream Room stream while DownloadsScreen is subscribed (with a 5s rotation grace
    // window) so hidden tabs stop churning Room queries during active background downloads.
    private val allTasksFlow: SharedFlow<List<DownloadTask>> = downloadRepository.observeAllTasks()
        .shareIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
            replay = 1,
        )

    private val availabilityCache = mutableMapOf<String, Boolean>()
    private val recheckNonceFlow = MutableStateFlow(0L)
    private var lastHandledRecheckNonce = 0L

    // Cold availability flow tied directly to `uiState`'s WhileSubscribed lifecycle so hidden tabs
    // never keep `allTasksFlow` or Room alive in the background.
    private val completedAvailabilityFlow: Flow<Map<String, Boolean>> = combine(
        allTasksFlow
            .map { tasks ->
                tasks
                    .asSequence()
                    .filter { it.status == DownloadStatus.COMPLETED }
                    .mapNotNull { it.mediaStoreUri?.takeIf(String::isNotBlank) }
                    .toSet()
            }
            .distinctUntilChanged(),
        recheckNonceFlow,
    ) { uris, nonce ->
        uris to nonce
    }.transformLatest { (uris, nonce) ->
        val forceRecheck = nonce != lastHandledRecheckNonce
        lastHandledRecheckNonce = nonce

        if (forceRecheck) {
            availabilityCache.clear()
        } else {
            availabilityCache.keys.retainAll(uris)
        }

        val pendingUris = if (forceRecheck) {
            uris
        } else {
            uris.filterNot(availabilityCache::containsKey)
        }

        if (pendingUris.isEmpty()) {
            emit(availabilityCache.toMap())
            return@transformLatest
        }

        // Emit cached availability immediately so the list renders without waiting on IO probes.
        emit(availabilityCache.toMap())

        for (uri in pendingUris) {
            availabilityCache[uri] = downloadRepository.isLocalFileReadable(uri)
        }
        emit(availabilityCache.toMap())
    }

    private val _snackbarMessages = MutableSharedFlow<String>(extraBufferCapacity = 4)

    /** One-shot Chinese feedback messages for re-downloads, shares, and deletions. */
    val snackbarMessages: SharedFlow<String> = _snackbarMessages.asSharedFlow()

    /** Aggregated state feeding the `正在下载` and `已完成` segments. */
    val uiState: StateFlow<DownloadsUiState> = combine(
        allTasksFlow,
        completedAvailabilityFlow,
    ) { allTasks, availabilityMap ->
        val active = allTasks
            .filter { it.status != DownloadStatus.COMPLETED }
            .sortedWith(
                compareBy<DownloadTask> { activeStatusPriority(it.status) }
                    .thenByDescending { it.createdAtEpochMs }
                    .thenBy { it.contentId },
            )

        val completed = allTasks
            .filter { it.status == DownloadStatus.COMPLETED }
            .sortedWith(
                compareByDescending<DownloadTask> { it.updatedAtEpochMs }
                    .thenBy { it.contentId },
            )
            .map { task ->
                val uri = task.mediaStoreUri?.takeIf(String::isNotBlank)
                val isFileMissing = if (uri == null) {
                    true
                } else {
                    // Default to healthy until the first IO probe finishes to prevent warning flicker.
                    availabilityMap[uri] == false
                }
                CompletedDownloadItem(task = task, isFileMissing = isFileMissing)
            }

        DownloadsUiState(
            isLoaded = true,
            activeTasks = active,
            completedTasks = completed,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = DownloadsUiState(),
    )

    /**
     * Re-probes every completed task's local `MediaStore` URI (for example, when returning from
     * Gallery or Files where a user may have deleted the exported MP4).
     */
    fun refreshAvailability() {
        // Avoid redundant cold-start IPC when initial completed URIs have not populated yet.
        if (availabilityCache.isEmpty()) {
            return
        }
        recheckNonceFlow.value += 1L
    }

    /**
     * Pauses a single queued or actively downloading task while keeping its partial `.part` file.
     */
    fun pause(contentId: String) {
        viewModelScope.launch {
            downloadManager.pause(contentId)
        }
    }

    /**
     * Re-queues a paused task so WorkManager resumes from its staging `.part` file.
     */
    fun resume(contentId: String) {
        viewModelScope.launch {
            downloadManager.resume(contentId)
        }
    }

    /**
     * Cancels a non-completed task and discards its staging `.part` file.
     */
    fun cancel(contentId: String) {
        viewModelScope.launch {
            downloadManager.cancel(contentId)
        }
    }

    /**
     * Retries a failed or canceled task.
     */
    fun retry(contentId: String) {
        viewModelScope.launch {
            downloadManager.retry(contentId)
        }
    }

    /**
     * Pauses every queued or actively downloading task in the queue.
     */
    fun pauseAll() {
        viewModelScope.launch {
            downloadManager.pauseAll()
        }
    }

    /**
     * Resumes every paused task and schedules the download queue worker.
     */
    fun resumeAll() {
        viewModelScope.launch {
            downloadManager.resumeAll()
        }
    }

    /**
     * Removes a completed download row and optionally deletes its published `MediaStore` video.
     */
    fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) {
        viewModelScope.launch {
            downloadManager.deleteCompleted(
                contentId = contentId,
                deleteLocalFile = deleteLocalFile,
            )
            _snackbarMessages.emit(
                if (deleteLocalFile) "已删除记录及本地视频" else "已删除下载记录",
            )
        }
    }

    /**
     * Re-downloads a completed item whose external file was removed by clearing the stale
     * completed record first (since `enqueueSingle` intentionally skips `COMPLETED` rows) and
     * re-enqueueing using the task's stored source URL and quality.
     */
    fun redownload(task: DownloadTask) {
        viewModelScope.launch {
            if (task.status != DownloadStatus.COMPLETED) {
                downloadManager.retry(task.contentId)
                return@launch
            }

            downloadManager.deleteCompleted(
                contentId = task.contentId,
                deleteLocalFile = false,
            )

            // Populate videoUrl so fallback always succeeds even if the user switched default
            // quality preferences since the original download.
            val content = ProgrammeContent(
                id = task.contentId,
                title = task.title,
                coverUrl = task.coverUrl,
                videoUrl = task.sourceUrl,
                standardVideoUrl = if (task.quality == DownloadQuality.STANDARD) {
                    task.sourceUrl
                } else {
                    null
                },
                pubTime = task.broadcastDate,
                playable = true,
            )

            val enqueued = downloadManager.enqueueSingle(
                programmeId = task.programmeId,
                programmeName = task.programmeName,
                dateId = task.dateId,
                broadcastDate = task.broadcastDate,
                content = content,
            )
            _snackbarMessages.emit(
                if (enqueued) "已重新加入下载队列" else "无法重新下载该视频",
            )
        }
    }

    /**
     * Emits a non-blocking snackbar notification from UI helpers (such as failed share intents).
     */
    fun notifyMessage(message: String) {
        viewModelScope.launch {
            _snackbarMessages.emit(message)
        }
    }

    private fun activeStatusPriority(status: DownloadStatus): Int = when (status) {
        DownloadStatus.DOWNLOADING -> 0
        DownloadStatus.QUEUED -> 1
        DownloadStatus.PAUSED -> 2
        DownloadStatus.FAILED -> 3
        DownloadStatus.CANCELED -> 4
        DownloadStatus.COMPLETED -> 5
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 5_000L
    }
}
