package com.sctv.dl.feature.watch

import com.sctv.dl.core.media.player.ActivePlaybackState
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.model.DownloadTask
import com.sctv.dl.core.model.ProgrammeContent

/**
 * Navigation arguments accepted by [WatchScreen].
 *
 * When [offlineContentId] is non-null, Watch opens in dedicated offline mode and makes zero
 * metadata calls to [com.sctv.dl.core.data.repository.ProgrammeRepository].
 */
data class WatchRouteArgs(
    val programmeId: String,
    val dateId: String? = null,
    val dateFallback: String? = null,
    val videoId: String? = null,
    val offlineContentId: String? = null
)

/**
 * Immutable core UI snapshot consumed by [WatchScreen].
 *
 * High-frequency download progress ticks are intentionally excluded and exposed on
 * [WatchViewModel.downloadTasksByContentId] so active transfers only recompose the specific
 * download button and episode status badges rather than the entire Watch screen.
 */
data class WatchUiState(
    val args: WatchRouteArgs? = null,
    val isOfflineMode: Boolean = false,
    val programmeId: String = "",
    val programmeName: String = "",
    val programmeCoverUrl: String? = null,
    val isDatesLoading: Boolean = false,
    val datesError: String? = null,
    val isContentsLoading: Boolean = false,
    val contentsError: String? = null,
    val offlineNotice: String? = null,
    val dateIndex: BroadcastDateIndex? = null,
    val activeDateId: String? = null,
    val activeCalendarDate: String? = null,
    val editionsForActiveDay: List<BroadcastDate> = emptyList(),
    val activeEditionNumber: Int = 1,
    val contents: List<ProgrammeContent> = emptyList(),
    val offlineTasks: List<DownloadTask> = emptyList(),
    val activeOfflineTask: DownloadTask? = null,
    val savedContentIds: Set<String> = emptySet(),
    val isBatchMode: Boolean = false,
    val selectedContentIds: Set<String> = emptySet(),
    val playbackState: ActivePlaybackState = ActivePlaybackState()
) {
    /**
     * Active playback item scoped to this Watch route so a lingering stream from another
     * programme in the singleton coordinator is never attributed to the current screen.
     */
    val scopedCurrentItem: PlaybackQueueItem?
        get() {
            val item = playbackState.currentItem ?: return null
            return if (isOfflineMode) {
                item.takeIf { current ->
                    current.isOfflineOnly && offlineTasks.any { it.contentId == current.content.id }
                }
            } else {
                item.takeIf { current ->
                    !current.isOfflineOnly && current.programmeId == programmeId && (
                        current.dateId == activeDateId ||
                            contents.any { it.id == current.content.id } ||
                            current.content.id == args?.videoId
                        )
                }
            }
        }

    /** Active online episode targeted by Download and Bookmark actions below the player. */
    val activeOnlineContent: ProgrammeContent?
        get() = if (isOfflineMode) {
            null
        } else {
            scopedCurrentItem?.content ?: contents.firstOrNull { it.playable }
        }

    /** True when the active online clip is playable and its edition dateId has resolved. */
    val canBookmarkCurrent: Boolean
        get() = !isOfflineMode &&
            !activeDateId.isNullOrBlank() &&
            activeOnlineContent?.playable == true

    /** True when [activeOnlineContent] is currently saved in the user's local bookmarks. */
    val isCurrentSaved: Boolean
        get() = activeOnlineContent?.id?.let { it in savedContentIds } == true

    /** Adjacent older broadcast date ID, or `null` when unavailable or at the archive start. */
    val previousDateId: String?
        get() {
            val index = dateIndex ?: return null
            val dateId = activeDateId ?: return null
            return index.previousDateId(dateId)
        }

    /** Adjacent newer broadcast date ID, or `null` when unavailable or at the latest edition. */
    val nextDateId: String?
        get() {
            val index = dateIndex ?: return null
            val dateId = activeDateId ?: return null
            return index.nextDateId(dateId)
        }

    /** Headline title shown beneath the player. */
    val activeTitle: String
        get() = scopedCurrentItem?.content?.title
            ?: activeOfflineTask?.title
            ?: programmeName

    /** Whether at least one episode in the active online edition is playable/downloadable. */
    val hasPlayableEpisodes: Boolean
        get() = contents.any { it.playable }

    /** True when at least one playable episode exists and every playable episode is selected. */
    val isAllPlayableSelected: Boolean
        get() {
            var hasPlayable = false
            for (content in contents) {
                if (content.playable) {
                    hasPlayable = true
                    if (content.id !in selectedContentIds) {
                        return false
                    }
                }
            }
            return hasPlayable
        }

    /** Count of selected playable clips in batch download mode. */
    val batchSelectedCount: Int
        get() = selectedContentIds.size
}
