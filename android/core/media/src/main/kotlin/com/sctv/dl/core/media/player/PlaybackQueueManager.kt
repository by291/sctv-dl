package com.sctv.dl.core.media.player

/**
 * Pure helper computing queue eligibility, standard-quality availability, and seamless queue
 * upgrades (for example when online edition metadata arrives after local-first playback began).
 */
internal object PlaybackQueueManager {

    /** Returns `true` when [item] exposes a selectable online standard-definition stream. */
    fun hasStandardQuality(item: PlaybackQueueItem): Boolean =
        !item.isOfflineOnly &&
            item.content.playable &&
            !item.content.standardVideoUrl.isNullOrBlank()

    /** Returns `true` when any item strictly after [currentIndex] is playable. */
    fun hasPlayableNext(queue: List<PlaybackQueueItem>, currentIndex: Int): Boolean {
        if (currentIndex < 0) {
            return false
        }

        return ((currentIndex + 1) until queue.size).any { index ->
            val candidate = queue[index]
            candidate.isOfflineOnly || candidate.content.playable
        }
    }

    /**
     * Upgrades [state] with a full [newQueue] when the currently playing episode is present in
     * [newQueue], updating `queue`, `currentIndex`, `currentItem` (bringing in fresh
     * `standardVideoUrl` / metadata), `hasNext`, and `hasStandardQuality` without interrupting
     * active playback.
     *
     * Returns `null` if the active episode is absent from [newQueue].
     */
    fun upgradeKeepingCurrent(
        state: ActivePlaybackState,
        newQueue: List<PlaybackQueueItem>,
    ): ActivePlaybackState? {
        val currentId = state.currentItem?.content?.id ?: return null
        val upgradedIndex = newQueue.indexOfFirst { it.content.id == currentId }
        if (upgradedIndex == -1) {
            return null
        }

        val upgradedItem = newQueue[upgradedIndex]
        return state.copy(
            queue = newQueue,
            currentIndex = upgradedIndex,
            currentItem = upgradedItem,
            hasNext = hasPlayableNext(newQueue, upgradedIndex),
            hasStandardQuality = hasStandardQuality(upgradedItem),
        )
    }

    /** Returns the localized error message when [item] cannot be resolved to a playable source. */
    fun unresolvableMessage(item: PlaybackQueueItem): String =
        if (item.isOfflineOnly) {
            "本地离线文件不存在或已被移除"
        } else {
            "当前内容暂不可播放"
        }
}
