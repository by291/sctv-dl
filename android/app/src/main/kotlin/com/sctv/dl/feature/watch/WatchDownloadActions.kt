package com.sctv.dl.feature.watch

import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask

/**
 * Encapsulates download enqueueing and local share URI resolution for [WatchViewModel].
 */
internal class WatchDownloadActions(
    private val downloadRepository: DownloadRepository,
    private val availabilityStore: LocalDownloadAvailabilityStore,
    private val downloadManager: SctvDownloadManager
) {
    /**
     * Returns a verified readable local `MediaStore` URI for the active episode, or `null` so
     * sharing transparently falls back to text when the local video was removed externally.
     */
    suspend fun resolveShareableLocalUri(snapshot: WatchUiState, downloadTasks: Map<String, DownloadTask>): String? {
        val activeTask = if (snapshot.isOfflineMode) {
            snapshot.activeOfflineTask
        } else {
            snapshot.activeOnlineContent?.id?.let { downloadTasks[it] }
        }
        val uri = activeTask
            ?.takeIf { it.status == DownloadStatus.COMPLETED }
            ?.mediaStoreUri
            ?.takeIf(String::isNotBlank)
            ?: return null

        val readable = downloadRepository.isLocalFileReadable(uri)
        if (!readable) {
            availabilityStore.markUnavailable(uri)
            return null
        }
        return uri
    }

    /**
     * Enqueues all selected playable episodes via [SctvDownloadManager] and returns a user-facing
     * feedback message, or `null` when nothing eligible was selected.
     */
    suspend fun enqueueSelected(snapshot: WatchUiState): String? {
        val dateId = snapshot.activeDateId ?: return null
        val selectedContents = snapshot.contents.filter {
            it.id in snapshot.selectedContentIds && it.playable
        }
        if (selectedContents.isEmpty()) {
            return null
        }

        val programmeId = snapshot.programmeId
        val programmeName = snapshot.programmeName.ifBlank { programmeId }
        val enqueuedCount = downloadManager.enqueueBatch(
            programmeId = programmeId,
            programmeName = programmeName,
            dateId = dateId,
            broadcastDate = snapshot.activeCalendarDate,
            contents = selectedContents
        )

        return if (enqueuedCount > 0) {
            "已加入下载队列（$enqueuedCount 个视频）"
        } else {
            "所选视频已在队列或已下载"
        }
    }

    /**
     * Enqueues the active online episode or returns a status message when it is already tracked.
     */
    suspend fun enqueueCurrent(snapshot: WatchUiState, downloadTasks: Map<String, DownloadTask>): String? {
        if (snapshot.isOfflineMode) {
            return null
        }

        val scopedItem = snapshot.scopedCurrentItem
        val activeContent = scopedItem?.content
            ?: snapshot.contents.firstOrNull { it.playable }
            ?: return "当前暂无可下载的视频"

        val existingTask = downloadTasks[activeContent.id]
        val nonCompletedNotice = when (existingTask?.status) {
            DownloadStatus.DOWNLOADING -> "该视频正在下载中"
            DownloadStatus.QUEUED -> "该视频已在下载队列中"
            DownloadStatus.PAUSED -> "该视频已暂停下载，请在「下载」中继续"
            else -> null
        }
        if (nonCompletedNotice != null) {
            return nonCompletedNotice
        }

        val dateId = scopedItem?.dateId ?: snapshot.activeDateId ?: return null
        val programmeName = scopedItem?.programmeName?.takeIf(String::isNotBlank)
            ?: snapshot.programmeName.ifBlank { snapshot.programmeId }
        val broadcastDate = scopedItem?.broadcastDate ?: snapshot.activeCalendarDate

        if (existingTask?.status == DownloadStatus.COMPLETED) {
            val uri = existingTask.mediaStoreUri?.takeIf(String::isNotBlank)
            if (uri != null && downloadRepository.isLocalFileReadable(uri)) {
                return "该视频已下载，可在「下载」中查看"
            }
            availabilityStore.markUnavailable(uri)
        }

        val queued = downloadManager.enqueueSingle(
            programmeId = snapshot.programmeId,
            programmeName = programmeName,
            dateId = dateId,
            broadcastDate = broadcastDate,
            content = activeContent
        )
        return if (queued) "已加入下载队列" else "当前视频暂不可下载"
    }
}
