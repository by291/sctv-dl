package com.sctv.dl.feature.downloads

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Completed download record paired with the latest local `MediaStore` readability probe result.
 */
data class CompletedDownloadItem(val task: DownloadTask, val isFileMissing: Boolean)

/**
 * Immutable UI snapshot consumed by [DownloadsScreen].
 */
data class DownloadsUiState(
    val isLoaded: Boolean = false,
    val activeTasks: List<DownloadTask> = emptyList(),
    val completedTasks: List<CompletedDownloadItem> = emptyList()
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
 * State holder for the Downloads (`下载管理`) screen.
 *
 * Delegates MediaStore URI readability verification to the shared [LocalDownloadAvailabilityStore]
 * (keeping Downloads and Watch consistent) and uses [SctvDownloadManager.redownload] so missing
 * offline files refresh upstream stream URLs before re-enqueueing.
 */
@HiltViewModel
class DownloadsViewModel @Inject constructor(
    private val downloadRepository: DownloadRepository,
    private val availabilityStore: LocalDownloadAvailabilityStore,
    private val downloadManager: SctvDownloadManager
) : ViewModel() {

    private val _snackbarMessages = Channel<String>(Channel.BUFFERED)

    /** One-shot Chinese feedback messages for re-downloads, shares, and deletions. */
    val snackbarMessages: Flow<String> = _snackbarMessages.receiveAsFlow()

    init {
        // Probe newly discovered completed URIs once through the shared store without blocking UI.
        viewModelScope.launch {
            downloadRepository.observeCompletedTasks().collectLatest { completedTasks ->
                availabilityStore.filterReadable(completedTasks = completedTasks, forceRecheck = false)
            }
        }
    }

    /** Aggregated state feeding the `正在下载` and `已完成` segments. */
    val uiState: StateFlow<DownloadsUiState> = combine(
        downloadRepository.observeAllTasks(),
        availabilityStore.availabilityByUri
    ) { allTasks, availabilityMap ->
        val active = allTasks
            .filter { it.status != DownloadStatus.COMPLETED }
            .sortedWith(
                compareBy<DownloadTask> { activeStatusPriority(it.status) }
                    .thenByDescending { it.createdAtEpochMs }
                    .thenBy { it.contentId }
            )

        val completed = allTasks
            .filter { it.status == DownloadStatus.COMPLETED }
            .sortedWith(
                compareByDescending<DownloadTask> { it.updatedAtEpochMs }
                    .thenBy { it.contentId }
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
            completedTasks = completed
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS),
        initialValue = DownloadsUiState()
    )

    /** Re-probes every completed task's local `MediaStore` URI via [LocalDownloadAvailabilityStore]. */
    fun refreshAvailability() {
        viewModelScope.launch {
            val completedTasks = downloadRepository.observeCompletedTasks().first()
            availabilityStore.filterReadable(completedTasks = completedTasks, forceRecheck = true)
        }
    }

    /** Pauses a single queued or actively downloading task while keeping its partial `.part` file. */
    fun pause(contentId: String) {
        viewModelScope.launch { downloadManager.pause(contentId) }
    }

    /** Re-queues a paused task so WorkManager resumes from its staging `.part` file. */
    fun resume(contentId: String) {
        viewModelScope.launch { downloadManager.resume(contentId) }
    }

    /** Cancels a non-completed task and discards its staging `.part` file. */
    fun cancel(contentId: String) {
        viewModelScope.launch { downloadManager.cancel(contentId) }
    }

    /** Retries a failed or canceled task. */
    fun retry(contentId: String) {
        viewModelScope.launch { downloadManager.retry(contentId) }
    }

    /** Pauses every queued or actively downloading task in the queue. */
    fun pauseAll() {
        viewModelScope.launch { downloadManager.pauseAll() }
    }

    /** Resumes every paused task and schedules the download queue worker. */
    fun resumeAll() {
        viewModelScope.launch { downloadManager.resumeAll() }
    }

    /** Removes a completed download row and optionally deletes its published `MediaStore` video. */
    fun deleteCompleted(contentId: String, deleteLocalFile: Boolean) {
        viewModelScope.launch {
            downloadManager.deleteCompleted(
                contentId = contentId,
                deleteLocalFile = deleteLocalFile
            )
            _snackbarMessages.trySend(
                if (deleteLocalFile) "已删除记录及本地视频" else "已删除下载记录"
            )
        }
    }

    /**
     * Re-downloads a completed item whose external file was removed by delegating to
     * [SctvDownloadManager.redownload], which refreshes upstream stream URLs first.
     */
    fun redownload(task: DownloadTask) {
        viewModelScope.launch {
            if (task.status != DownloadStatus.COMPLETED) {
                downloadManager.retry(task.contentId)
                return@launch
            }

            val enqueued = downloadManager.redownload(task.contentId)
            _snackbarMessages.trySend(
                if (enqueued) "已重新加入下载队列" else "无法重新下载该视频"
            )
        }
    }

    /** Emits a non-blocking snackbar notification from UI helpers (such as failed share intents). */
    fun notifyMessage(message: String) {
        _snackbarMessages.trySend(message)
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
