package com.sctv.dl.feature.watch

import com.sctv.dl.core.data.media.LocalDownloadAvailabilityStore
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.media.player.PlaybackController
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext

/**
 * Coordinates online and offline playback queue preparation, broadcast date indexing,
 * on-device readability verification, and non-blocking local-first resume for [WatchViewModel].
 */
internal class WatchPlaybackLoader(
    private val programmeRepository: ProgrammeRepository,
    private val downloadRepository: DownloadRepository,
    private val availabilityStore: LocalDownloadAvailabilityStore,
    private val mediaSourceResolver: MediaSourceResolver,
    private val playback: PlaybackController,
    private val computationDispatcher: CoroutineDispatcher
) {
    /** Result of loading an offline playback session for a target content ID. */
    data class OfflineLoadResult(val targetTask: DownloadTask? = null, val errorMessage: String? = null)

    /** Result of fetching and indexing a programme's broadcast calendar. */
    sealed interface OnlineDatesResult {
        data class Loaded(val index: BroadcastDateIndex, val targetDate: BroadcastDate, val fallbackNotice: String?) :
            OnlineDatesResult

        data class Empty(val index: BroadcastDateIndex) : OnlineDatesResult

        data class Failed(val errorMessage: String) : OnlineDatesResult
    }

    /** Result of fetching an edition's episodes and updating the playback queue. */
    sealed interface ContentsLoadResult {
        data class Loaded(val items: List<ProgrammeContent>) : ContentsLoadResult

        data class Failed(val errorMessage: String) : ContentsLoadResult

        data object Stale : ContentsLoadResult
    }

    /**
     * Resolves and loads all readable offline downloads into [playback], positioning the queue at
     * [offlineContentId]. Returns an error message when the requested video is missing or unreadable.
     */
    suspend fun loadOfflineSession(offlineContentId: String): OfflineLoadResult {
        val completedTasks = downloadRepository.observeCompletedTasks().first()
        val candidateTarget = completedTasks.firstOrNull { it.contentId == offlineContentId }
            ?: downloadRepository.getTask(offlineContentId)?.takeIf {
                it.status == DownloadStatus.COMPLETED
            }

        val candidateTasks = when {
            candidateTarget == null -> completedTasks
            completedTasks.any { it.contentId == candidateTarget.contentId } -> completedTasks
            else -> listOf(candidateTarget) + completedTasks
        }

        val readableTasks = availabilityStore.filterReadable(
            completedTasks = candidateTasks,
            forceRecheck = true
        )
        val targetTask = readableTasks.firstOrNull { it.contentId == offlineContentId }
        if (readableTasks.isEmpty() || targetTask == null) {
            return OfflineLoadResult(errorMessage = OFFLINE_VIDEO_MISSING_MESSAGE)
        }

        val queue = readableTasks.map(::toOfflineQueueItem)
        val startIndex = queue.indexOfFirst { it.content.id == offlineContentId }.coerceAtLeast(0)
        playback.loadQueue(items = queue, startIndex = startIndex)
        return OfflineLoadResult(targetTask = targetTask)
    }

    /**
     * Switches offline playback to [contentId], verifying file readability before touching
     * [playback]. Returns an optional user-facing error message if the file was deleted externally.
     */
    suspend fun playOfflineContent(contentId: String, currentOfflineTasks: List<DownloadTask>): String? {
        val candidateTasks = currentOfflineTasks.ifEmpty {
            downloadRepository.observeCompletedTasks().first()
        }
        val targetTask = candidateTasks.firstOrNull { it.contentId == contentId }
        val targetUri = targetTask?.mediaStoreUri?.takeIf(String::isNotBlank)
        if (targetTask == null || targetUri == null || !downloadRepository.isLocalFileReadable(targetUri)) {
            availabilityStore.markUnavailable(targetUri)
            return OFFLINE_VIDEO_MISSING_MESSAGE
        }

        val activeQueue = playback.playbackState.value.queue
        val existingIndex = activeQueue.indexOfFirst {
            it.isOfflineOnly && it.content.id == contentId
        }
        if (existingIndex >= 0) {
            playback.playIndex(existingIndex)
            return null
        }

        val readableTasks = availabilityStore.filterReadable(
            completedTasks = candidateTasks,
            forceRecheck = true
        )
        val targetIndex = readableTasks.indexOfFirst { it.contentId == contentId }
        if (targetIndex < 0) {
            return OFFLINE_VIDEO_MISSING_MESSAGE
        }

        playback.loadQueue(
            items = readableTasks.map(::toOfflineQueueItem),
            startIndex = targetIndex
        )
        return null
    }

    /**
     * Starts instant local playback for [args.videoId] before remote broadcast metadata finishes
     * loading when a readable completed download already exists on device.
     */
    suspend fun startLocalFirstResumeIfAvailable(args: WatchRouteArgs): DownloadTask? {
        val videoId = args.videoId ?: return null
        val localTask = downloadRepository.getTask(videoId) ?: return null
        mediaSourceResolver.resolveOfflineOnly(videoId) ?: return null

        val activeItem = playback.playbackState.value.currentItem
        val alreadyPlayingSame = activeItem?.content?.id == videoId &&
            activeItem.programmeId == args.programmeId &&
            !activeItem.isOfflineOnly

        if (!alreadyPlayingSame) {
            val resumeItem = PlaybackQueueItem(
                programmeId = args.programmeId,
                programmeName = localTask.programmeName,
                dateId = args.dateId ?: localTask.dateId,
                broadcastDate = localTask.broadcastDate,
                content = ProgrammeContent(
                    id = localTask.contentId,
                    title = localTask.title,
                    coverUrl = localTask.coverUrl,
                    videoUrl = localTask.sourceUrl,
                    standardVideoUrl = null,
                    pubTime = null,
                    playable = true
                ),
                isOfflineOnly = false
            )
            playback.loadQueue(items = listOf(resumeItem), startIndex = 0)
        }

        return localTask
    }

    /** Fetches cached or remote programme metadata, returning `null` on non-cancellation errors. */
    suspend fun fetchProgrammeMetadata(programmeId: String): Programme? = try {
        programmeRepository.getProgrammes(forceRefresh = false)
            .firstOrNull { it.id == programmeId }
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Throwable) {
        null
    }

    /** Loads and indexes all broadcast dates for [args.programmeId] off the main thread. */
    suspend fun loadOnlineDates(args: WatchRouteArgs, forceRefresh: Boolean): OnlineDatesResult {
        val rawDates = try {
            programmeRepository.getDates(
                programmeId = args.programmeId,
                forceRefresh = forceRefresh
            )
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Throwable) {
            val message = error.message?.takeIf { it.isNotBlank() } ?: "期次列表加载失败，请检查网络后重试"
            return OnlineDatesResult.Failed(message)
        }

        val index = withContext(computationDispatcher) { BroadcastDateIndex.from(rawDates) }
        if (index.entries.isEmpty()) {
            return OnlineDatesResult.Empty(index)
        }

        val (targetDate, fallbackNotice) = resolveInitialBroadcastDate(index = index, args = args)
        return OnlineDatesResult.Loaded(
            index = index,
            targetDate = targetDate,
            fallbackNotice = fallbackNotice
        )
    }

    /**
     * Fetches the clip list for [dateId] and synchronizes the playback queue, upgrading in place
     * without interruption when local-first playback already matches [preferredVideoId].
     */
    suspend fun loadContentsAndSyncQueue(
        programmeId: String,
        programmeName: String,
        dateId: String,
        broadcastDate: String?,
        preferredVideoId: String?,
        keepExistingPlaybackIfSameVideo: Boolean,
        forceRefresh: Boolean,
        completedIds: Set<String>,
        isStale: () -> Boolean
    ): ContentsLoadResult {
        val items = try {
            programmeRepository.getContents(
                programmeId = programmeId,
                dateId = dateId,
                forceRefresh = forceRefresh
            )
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Throwable) {
            if (isStale()) return ContentsLoadResult.Stale
            val message = error.message?.takeIf { it.isNotBlank() } ?: "本期节目加载失败，请稍后重试"
            return ContentsLoadResult.Failed(message)
        }

        if (isStale()) return ContentsLoadResult.Stale
        if (items.isEmpty()) return ContentsLoadResult.Loaded(items)

        val queue = buildOnlineQueueItems(
            programmeId = programmeId,
            programmeName = programmeName.ifBlank { programmeId },
            dateId = dateId,
            broadcastDate = broadcastDate,
            contents = items,
            preferredVideoId = preferredVideoId,
            completedIds = completedIds
        )
        if (queue.isEmpty()) return ContentsLoadResult.Loaded(items)

        val activeItem = playback.playbackState.value.currentItem
        val shouldUpgradeInPlace = keepExistingPlaybackIfSameVideo &&
            preferredVideoId != null &&
            activeItem != null &&
            !activeItem.isOfflineOnly &&
            activeItem.programmeId == programmeId &&
            activeItem.content.id == preferredVideoId

        if (shouldUpgradeInPlace && playback.upgradeQueueKeepingCurrent(queue)) {
            return ContentsLoadResult.Loaded(items)
        }

        val startIndex = preferredVideoId
            ?.let { id -> queue.indexOfFirst { it.content.id == id }.takeIf { it >= 0 } }
            ?: 0

        playback.loadQueue(items = queue, startIndex = startIndex)
        return ContentsLoadResult.Loaded(items)
    }

    /**
     * Plays a single episode from the active online edition, reusing the existing queue via
     * [PlaybackController.playIndex] when the episode list already matches.
     */
    suspend fun playOnlineEpisode(
        snapshot: WatchUiState,
        content: ProgrammeContent,
        downloadTasks: Map<String, DownloadTask>,
        completedIds: Set<String>
    ) {
        if (snapshot.isOfflineMode) return
        val isDownloaded = downloadTasks[content.id]?.status == DownloadStatus.COMPLETED
        if (!content.playable && !isDownloaded) return

        val queueItems = buildOnlineQueueItems(
            programmeId = snapshot.programmeId,
            programmeName = snapshot.programmeName.ifBlank { snapshot.programmeId },
            dateId = snapshot.activeDateId.orEmpty(),
            broadcastDate = snapshot.activeCalendarDate,
            contents = snapshot.contents,
            preferredVideoId = content.id,
            completedIds = completedIds
        )
        val targetIndex = queueItems.indexOfFirst { it.content.id == content.id }
        if (targetIndex < 0) return

        val existingQueueIds = playback.playbackState.value.queue.map { it.content.id }
        val newQueueIds = queueItems.map { it.content.id }
        if (existingQueueIds == newQueueIds) {
            playback.playIndex(targetIndex)
        } else {
            playback.loadQueue(items = queueItems, startIndex = targetIndex)
        }
    }

    private companion object {
        const val OFFLINE_VIDEO_MISSING_MESSAGE = "该离线视频不存在或已被移除"
    }
}

internal fun resolveInitialBroadcastDate(
    index: BroadcastDateIndex,
    args: WatchRouteArgs
): Pair<BroadcastDate, String?> {
    if (args.dateId != null) {
        index.byId[args.dateId]?.let { return it to null }
    }

    if (args.dateFallback != null) {
        val resolved = index.findClosestBroadcastDate(args.dateFallback)
        if (resolved != null) {
            val notice = if (resolved.date != args.dateFallback) {
                "${args.dateFallback} 无播出，已定位至 ${resolved.date}"
            } else {
                null
            }
            return resolved to notice
        }
    }

    val latest = index.latestDate?.let { date -> index.editionsFor(date).firstOrNull() }
        ?: index.entries.first()
    return latest to null
}

internal fun buildOnlineQueueItems(
    programmeId: String,
    programmeName: String,
    dateId: String,
    broadcastDate: String?,
    contents: List<ProgrammeContent>,
    preferredVideoId: String?,
    completedIds: Set<String>
): List<PlaybackQueueItem> = contents
    .filter { item ->
        item.playable || item.id == preferredVideoId || item.id in completedIds
    }
    .map { item ->
        PlaybackQueueItem(
            programmeId = programmeId,
            programmeName = programmeName,
            dateId = dateId,
            broadcastDate = broadcastDate,
            content = item,
            isOfflineOnly = false
        )
    }

internal fun toOfflineQueueItem(task: DownloadTask): PlaybackQueueItem = PlaybackQueueItem(
    programmeId = task.programmeId,
    programmeName = task.programmeName,
    dateId = task.dateId,
    broadcastDate = task.broadcastDate,
    content = ProgrammeContent(
        id = task.contentId,
        title = task.title,
        coverUrl = task.coverUrl,
        videoUrl = null,
        standardVideoUrl = null,
        pubTime = null,
        playable = true
    ),
    isOfflineOnly = true
)

internal fun isCompletedTaskAvailable(task: DownloadTask, availabilityMap: Map<String, Boolean>): Boolean {
    if (task.status != DownloadStatus.COMPLETED) {
        return true
    }
    val uri = task.mediaStoreUri?.takeIf(String::isNotBlank) ?: return false
    return availabilityMap[uri] != false
}
