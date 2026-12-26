package com.sctv.dl.navigation

import androidx.navigation3.runtime.NavKey
import com.sctv.dl.core.model.search.QuickJumpAction
import com.sctv.dl.core.media.player.PlaybackQueueItem
import kotlinx.serialization.Serializable

/**
 * Strongly typed Navigation 3 route keys for the SCTV Android application shell.
 *
 * All keys remain serializable so per-tab back stacks survive configuration changes and process
 * recreation cleanly.
 */
@Serializable
sealed interface SctvNavKey : NavKey

/**
 * Transparent base sentinel for the full-screen detail overlay `NavDisplay`.
 *
 * Keeping the persistent top-level `NavigationSuiteScaffold` mounted underneath while pushing
 * `WatchKey` and `SettingsKey` on top of [EmptyDetailKey] avoids tearing down and re-composing
 * `HomeScreen` on every back navigation, eliminating Frame-1 pop jank and bottom-bar snapping.
 */
@Serializable
internal data object EmptyDetailKey : SctvNavKey

/** Primary discovery wall tab containing spotlight, continue watching, and programme grid. */
@Serializable
data object HomeKey : SctvNavKey

/** Top-level saved video bookmarks tab ordered most-recently-saved first. */
@Serializable
data object BookmarksKey : SctvNavKey

/** Offline downloads queue and completed gallery MP4 library tab. */
@Serializable
data object DownloadsKey : SctvNavKey

/**
 * Full-screen watch history detail route reached via Home's Continue Watching "查看全部".
 */
@Serializable
data object HistoryKey : SctvNavKey

/**
 * Full-screen adaptive video playback route supporting both online streaming and zero-network
 * offline playback (when [offlineContentId] is non-null).
 */
@Serializable
data class WatchKey(
    val programmeId: String,
    val dateId: String? = null,
    val dateFallback: String? = null,
    val videoId: String? = null,
    val offlineContentId: String? = null,
) : SctvNavKey

/** Full-screen Quick Jump search route supporting programme, pinyin, and date jumps. */
@Serializable
data object SearchKey : SctvNavKey

/** Application preferences, appearance polarity, download defaults, and cache management route. */
@Serializable
data object SettingsKey : SctvNavKey

/** Ordered top-level tabs rendered by `NavigationSuiteScaffold`. */
val SCTV_TOP_LEVEL_KEYS: List<SctvNavKey> = listOf(
    HomeKey,
    BookmarksKey,
    DownloadsKey,
)

/**
 * Maps an active [PlaybackQueueItem] into a matching [WatchKey] route, preserving offline-only
 * routing when playing a downloaded MP4.
 */
fun PlaybackQueueItem.toWatchKey(): WatchKey = if (isOfflineOnly) {
    WatchKey(
        programmeId = programmeId,
        dateId = dateId.takeIf { it.isNotBlank() },
        offlineContentId = content.id,
    )
} else {
    WatchKey(
        programmeId = programmeId,
        dateId = dateId.takeIf { it.isNotBlank() },
        dateFallback = broadcastDate?.takeIf { it.isNotBlank() },
        videoId = content.id,
    )
}

/**
 * Maps a user-selected [QuickJumpAction] from Quick Jump search into the corresponding [WatchKey].
 */
fun QuickJumpAction.toWatchKey(): WatchKey = when (this) {
    is QuickJumpAction.OpenProgramme -> WatchKey(programmeId = programme.id)
    is QuickJumpAction.OpenDate -> WatchKey(
        programmeId = programmeId,
        dateFallback = isoDate,
    )

    is QuickJumpAction.PlayClip -> WatchKey(
        programmeId = programmeId,
        dateId = dateId,
        videoId = videoId,
    )

    is QuickJumpAction.ResumeHistory -> WatchKey(
        programmeId = entry.programmeId,
        dateId = entry.dateId,
        videoId = entry.contentId,
    )
}

/**
 * Serializable snapshot of the active top-level tab and each tab's preserved Navigation 3 back
 * stack.
 *
 * Stacks are stored as explicit fields instead of a polymorphic `Map<SctvNavKey, ...>` so plain
 * `kotlinx.serialization.json` handles saving/restoring without structured map key flags.
 */
@Serializable
data class SctvBackStackState(
    val currentTab: SctvNavKey = HomeKey,
    val homeStack: List<SctvNavKey> = listOf(HomeKey),
    val bookmarksStack: List<SctvNavKey> = listOf(BookmarksKey),
    val downloadsStack: List<SctvNavKey> = listOf(DownloadsKey),
) {
    /**
     * Active top-level tab guaranteed to belong to [SCTV_TOP_LEVEL_KEYS] even if process
     * recreation restores a legacy snapshot whose `currentTab` pointed at `HistoryKey`.
     */
    val activeTab: SctvNavKey
        get() = if (currentTab in SCTV_TOP_LEVEL_KEYS) currentTab else HomeKey

    /** Active visible back stack corresponding to [activeTab]. */
    val currentStack: List<SctvNavKey>
        get() = stackFor(activeTab)

    /** Topmost route key currently displayed on screen. */
    val currentTopKey: SctvNavKey
        get() = currentStack.lastOrNull() ?: activeTab

    /**
     * Top-level bottom bar / navigation rail chrome is visible strictly when viewing one of the
     * three root tabs and hidden on `WatchKey`, `HistoryKey`, `SearchKey`, and `SettingsKey`.
     */
    val showTopLevelNav: Boolean
        get() = currentTopKey in SCTV_TOP_LEVEL_KEYS

    /** Returns a state normalized so [currentTab] always points to a valid top-level tab. */
    fun normalized(): SctvBackStackState =
        if (currentTab in SCTV_TOP_LEVEL_KEYS) this else copy(currentTab = HomeKey)

    /** Returns the preserved back stack for top-level [tab]. */
    fun stackFor(tab: SctvNavKey): List<SctvNavKey> = when (tab) {
        HomeKey -> homeStack
        BookmarksKey -> bookmarksStack
        DownloadsKey -> downloadsStack
        else -> error("Unsupported top-level tab: $tab")
    }

    internal fun withStack(tab: SctvNavKey, stack: List<SctvNavKey>): SctvBackStackState =
        when (tab) {
            HomeKey -> copy(homeStack = stack)
            BookmarksKey -> copy(bookmarksStack = stack)
            DownloadsKey -> copy(downloadsStack = stack)
            else -> error("Unsupported top-level tab: $tab")
        }
}

/**
 * Pure-Kotlin, JVM-testable state machine managing per-tab Navigation 3 back stacks and
 * single-instance `WatchKey` routing for media-notification `onNewIntent` events.
 */
class SctvBackStackController(
    initialState: SctvBackStackState = SctvBackStackState(),
) {
    var state: SctvBackStackState = initialState.normalized()
        private set

    /** Replaces the internal snapshot (used when restoring saved instance state in Compose). */
    fun restore(newState: SctvBackStackState) {
        state = newState.normalized()
    }

    /** Switches to a top-level [tab], keeping every tab's back stack preserved untouched. */
    fun selectTab(tab: SctvNavKey): SctvBackStackState {
        require(tab in SCTV_TOP_LEVEL_KEYS) { "Tab must be a top-level destination: $tab" }
        if (state.activeTab != tab) {
            state = state.copy(currentTab = tab)
        }
        return state
    }

    /** Pushes [key] onto the active tab's back stack. */
    fun push(key: SctvNavKey): SctvBackStackState {
        val activeTab = state.activeTab
        val updated = state.stackFor(activeTab) + key
        state = state.withStack(activeTab, updated)
        return state
    }

    /**
     * Replaces the topmost entry on the active tab's stack with [key] (for example, switching an
     * offline `WatchKey` cleanly to online playback so Back returns directly to `Downloads`).
     */
    fun replaceTop(key: SctvNavKey): SctvBackStackState {
        val activeTab = state.activeTab
        val stack = state.stackFor(activeTab)
        val updated = if (stack.size <= 1) {
            listOf(stack.firstOrNull() ?: activeTab, key)
        } else {
            stack.dropLast(1) + key
        }
        state = state.withStack(activeTab, updated)
        return state
    }

    /**
     * Pops the topmost non-root entry from the active tab's stack. If already at a non-Home tab
     * root, returns to [HomeKey]. Returns `false` only when at the [HomeKey] root.
     */
    fun pop(): Boolean {
        val activeTab = state.activeTab
        val stack = state.stackFor(activeTab)

        if (stack.size > 1) {
            state = state.withStack(activeTab, stack.dropLast(1))
            return true
        }

        if (activeTab != HomeKey) {
            state = state.copy(currentTab = HomeKey)
            return true
        }

        return false
    }

    /**
     * Routes the user to the active playback session when returning via media notification
     * (`EXTRA_OPEN_ACTIVE_WATCH`).
     *
     * Reuses and unwinds to an existing `WatchKey` on the current tab (or another preserved tab)
     * without ever stacking duplicate `WatchKey` entries.
     */
    fun openActivePlayback(activeItem: PlaybackQueueItem?): SctvBackStackState {
        val targetKey = activeItem?.toWatchKey()

        val targetTab = when {
            state.currentStack.any { it is WatchKey } -> state.activeTab
            else -> SCTV_TOP_LEVEL_KEYS.firstOrNull { tab ->
                state.stackFor(tab).any { it is WatchKey }
            }
        }

        if (targetTab != null) {
            val stack = state.stackFor(targetTab)
            val watchIndex = stack.indexOfLast { it is WatchKey }
            val resolvedKey = targetKey ?: stack[watchIndex]
            val updatedStack = stack.take(watchIndex) + resolvedKey
            val nextState = state.copy(currentTab = targetTab).withStack(targetTab, updatedStack)
            if (nextState != state) {
                state = nextState
            }
            return state
        }

        if (targetKey != null) {
            push(targetKey)
        }
        return state
    }
}
