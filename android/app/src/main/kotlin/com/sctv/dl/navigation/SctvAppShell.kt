package com.sctv.dl.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.History
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffoldDefaults
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.IntOffset
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.scene.Scene
import androidx.navigation3.ui.NavDisplay
import androidx.navigationevent.NavigationEvent
import com.sctv.dl.core.player.PlaybackQueueItem
import com.sctv.dl.feature.downloads.DownloadsScreen
import com.sctv.dl.feature.history.HistoryScreen
import com.sctv.dl.feature.home.HomeScreen
import com.sctv.dl.feature.search.QuickJumpSearchView
import com.sctv.dl.feature.settings.SettingsScreen
import com.sctv.dl.feature.watch.WatchPipState
import com.sctv.dl.feature.watch.WatchRouteArgs
import com.sctv.dl.feature.watch.WatchScreen
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json

private const val PENDING_OPEN_WATCH_TIMEOUT_MS = 3_000L

/**
 * Navigation 3 `NavEntry.metadata` key marking the three root tab destinations (`HomeKey`,
 * `DownloadsKey`, `HistoryKey`) with their ordered tab index.
 *
 * Navigation 3's default `NavEntry.contentKey` is a stringified representation rather than the
 * typed [SctvNavKey] instance, so transition specs must inspect explicit entry metadata instead
 * of checking `contentKey in SCTV_TOP_LEVEL_KEYS`.
 */
internal const val META_TOP_LEVEL_TAB_INDEX = "sctv_top_level_tab_index"

internal fun topLevelTabMetadata(index: Int): Map<String, Any> =
    mapOf(META_TOP_LEVEL_TAB_INDEX to index)

/**
 * Returns `true` when both [fromEntry] and [toEntry] are top-level tab root entries, ensuring
 * peer tab switches always use a symmetric crossfade rather than directional detail push/pop.
 */
internal fun isTopLevelTabTransition(
    fromEntry: NavEntry<SctvNavKey>?,
    toEntry: NavEntry<SctvNavKey>?,
): Boolean =
    fromEntry?.metadata?.containsKey(META_TOP_LEVEL_TAB_INDEX) == true &&
        toEntry?.metadata?.containsKey(META_TOP_LEVEL_TAB_INDEX) == true

private data class TopLevelDestinationMeta(
    val key: SctvNavKey,
    val label: String,
    val unselectedIcon: ImageVector,
    val selectedIcon: ImageVector,
)

private val TopLevelDestinations: List<TopLevelDestinationMeta> = listOf(
    TopLevelDestinationMeta(
        key = HomeKey,
        label = "首页",
        unselectedIcon = Icons.Outlined.Home,
        selectedIcon = Icons.Rounded.Home,
    ),
    TopLevelDestinationMeta(
        key = DownloadsKey,
        label = "下载",
        unselectedIcon = Icons.Outlined.Download,
        selectedIcon = Icons.Rounded.Download,
    ),
    TopLevelDestinationMeta(
        key = HistoryKey,
        label = "历史",
        unselectedIcon = Icons.Outlined.History,
        selectedIcon = Icons.Rounded.History,
    ),
)

private val BackStackJson = Json {
    ignoreUnknownKeys = true
}

private val BackStackStateSaver: Saver<SctvBackStackState, String> = Saver(
    save = { state -> BackStackJson.encodeToString(SctvBackStackState.serializer(), state) },
    restore = { raw ->
        runCatching {
            BackStackJson.decodeFromString(SctvBackStackState.serializer(), raw)
        }.getOrDefault(SctvBackStackState())
    },
)

/**
 * Adaptive Navigation 3 application shell connecting all six feature modules.
 *
 * Uses [NavigationSuiteScaffold] to swap seamlessly between bottom bar (compact phones) and
 * navigation rail (expanded tablets/foldables) while hiding navigation chrome on `WatchKey`,
 * `SettingsKey`, and Picture-in-Picture mode.
 *
 * Each top-level tab runs its own `rememberDecoratedNavEntries` chain so ViewModels, scroll
 * offsets, search state, and tab selections stay preserved across tab switches while popped
 * `WatchKey` and `SettingsKey` entries are disposed promptly.
 */
@Composable
fun SctvAppShell(
    activeDownloadCount: Int,
    activePlaybackItem: PlaybackQueueItem?,
    pendingOpenActiveWatch: Boolean,
    onOpenActiveWatchConsumed: () -> Unit,
    isInPipMode: Boolean,
    onRequestFullscreen: (Boolean) -> Unit,
    onUpdatePipState: (WatchPipState) -> Unit,
    onEnterPip: () -> Unit,
    onEnsureNotificationPermission: () -> Unit,
    onWatchRouteActiveChanged: (Boolean) -> Unit,
    onExitApp: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var savedState by rememberSaveable(stateSaver = BackStackStateSaver) {
        mutableStateOf(SctvBackStackState())
    }
    val controller = remember { SctvBackStackController(savedState) }

    // Keep controller synchronized if Android recreates state from Saver.
    if (controller.state != savedState) {
        controller.restore(savedState)
    }

    val latestPendingOpenActiveWatch by rememberUpdatedState(pendingOpenActiveWatch)
    val latestOnOpenActiveWatchConsumed by rememberUpdatedState(onOpenActiveWatchConsumed)
    val latestOnWatchRouteActiveChanged by rememberUpdatedState(onWatchRouteActiveChanged)

    val updateState: (SctvBackStackState) -> Unit = { next ->
        savedState = next
    }

    val navigateByUser: (SctvBackStackState) -> Unit = { next ->
        // Cancel any deferred cold-launch notification intent once the user navigates explicitly.
        if (latestPendingOpenActiveWatch) {
            latestOnOpenActiveWatchConsumed()
        }
        updateState(next)
    }

    val handleBack: () -> Unit = {
        val popped = controller.pop()
        if (popped) {
            navigateByUser(controller.state)
        } else {
            onExitApp()
        }
    }

    // Consume media-notification return requests once playback state hydrates or an existing
    // WatchKey can be reactivated; drop stale cold-launch flags after a short grace period.
    LaunchedEffect(pendingOpenActiveWatch, activePlaybackItem) {
        if (!pendingOpenActiveWatch) return@LaunchedEffect

        val hasExistingWatchKey = SCTV_TOP_LEVEL_KEYS.any { tab ->
            controller.state.stackFor(tab).any { it is WatchKey }
        }
        if (activePlaybackItem != null || hasExistingWatchKey) {
            updateState(controller.openActivePlayback(activePlaybackItem))
            latestOnOpenActiveWatchConsumed()
        } else {
            delay(PENDING_OPEN_WATCH_TIMEOUT_MS)
            latestOnOpenActiveWatchConsumed()
        }
    }

    val isWatchRouteActive = savedState.currentTopKey is WatchKey
    LaunchedEffect(isWatchRouteActive) {
        latestOnWatchRouteActiveChanged(isWatchRouteActive)
    }

    // NavDisplay handles system back only when the active stack has > 1 entry; map non-Home tab
    // roots back to Home before letting the Activity finish.
    BackHandler(
        enabled = !isInPipMode &&
            savedState.currentTab != HomeKey &&
            savedState.currentStack.size == 1,
    ) {
        handleBack()
    }

    val sharedEntryProvider = remember(
        isInPipMode,
        onRequestFullscreen,
        onUpdatePipState,
        onEnterPip,
        onEnsureNotificationPermission,
        onExitApp,
    ) {
        entryProvider<SctvNavKey> {
            entry<HomeKey>(metadata = topLevelTabMetadata(0)) {
                HomeScreen(
                    onOpenProgramme = { programme ->
                        navigateByUser(controller.push(WatchKey(programmeId = programme.id)))
                    },
                    onPlayClip = { programmeId, dateId, videoId ->
                        navigateByUser(
                            controller.push(
                                WatchKey(
                                    programmeId = programmeId,
                                    dateId = dateId,
                                    videoId = videoId,
                                ),
                            ),
                        )
                    },
                    onResumeHistory = { entry ->
                        navigateByUser(
                            controller.push(
                                WatchKey(
                                    programmeId = entry.programmeId,
                                    dateId = entry.dateId,
                                    videoId = entry.contentId,
                                ),
                            ),
                        )
                    },
                    onOpenAllHistory = {
                        navigateByUser(controller.selectTab(HistoryKey))
                    },
                    onOpenSettings = {
                        navigateByUser(controller.push(SettingsKey))
                    },
                    searchOverlay = { expanded, onExpandedChange ->
                        QuickJumpSearchView(
                            expanded = expanded,
                            onExpandedChange = onExpandedChange,
                            onSelectAction = { action ->
                                navigateByUser(controller.push(action.toWatchKey()))
                            },
                        )
                    },
                )
            }

            entry<DownloadsKey>(metadata = topLevelTabMetadata(1)) {
                DownloadsScreen(
                    onOpenOfflineVideo = { task ->
                        navigateByUser(
                            controller.push(
                                WatchKey(
                                    programmeId = task.programmeId,
                                    dateId = task.dateId,
                                    offlineContentId = task.contentId,
                                ),
                            ),
                        )
                    },
                    onEnsureNotificationPermission = onEnsureNotificationPermission,
                )
            }

            entry<HistoryKey>(metadata = topLevelTabMetadata(2)) {
                HistoryScreen(
                    onResumeEntry = { entry ->
                        navigateByUser(
                            controller.push(
                                WatchKey(
                                    programmeId = entry.programmeId,
                                    dateId = entry.dateId,
                                    videoId = entry.contentId,
                                ),
                            ),
                        )
                    },
                )
            }

            entry<WatchKey> { watchKey ->
                WatchScreen(
                    args = WatchRouteArgs(
                        programmeId = watchKey.programmeId,
                        dateId = watchKey.dateId,
                        dateFallback = watchKey.dateFallback,
                        videoId = watchKey.videoId,
                        offlineContentId = watchKey.offlineContentId,
                    ),
                    isInPipMode = isInPipMode,
                    onBack = handleBack,
                    onSwitchToOnlineProgramme = { programmeId, dateId, videoId ->
                        navigateByUser(
                            controller.replaceTop(
                                WatchKey(
                                    programmeId = programmeId,
                                    dateId = dateId,
                                    videoId = videoId,
                                    offlineContentId = null,
                                ),
                            ),
                        )
                    },
                    onRequestFullscreen = onRequestFullscreen,
                    onUpdatePipState = onUpdatePipState,
                    onEnterPip = onEnterPip,
                    onEnsureNotificationPermission = onEnsureNotificationPermission,
                )
            }

            entry<SettingsKey> {
                SettingsScreen(onBack = handleBack)
            }
        }
    }

    // Isolate SaveableStateHolder + ViewModelStore decorators per top-level tab so switching
    // tabs preserves each tab's state without cross-tab key collisions.
    val decoratedEntriesByTab = mutableMapOf<SctvNavKey, List<NavEntry<SctvNavKey>>>()
    SCTV_TOP_LEVEL_KEYS.forEach { tab ->
        key(tab) {
            val tabStack = savedState.stackFor(tab)
            val saveableDecorator = rememberSaveableStateHolderNavEntryDecorator<SctvNavKey>()
            val viewModelDecorator = rememberViewModelStoreNavEntryDecorator<SctvNavKey>()
            val decorators = remember(saveableDecorator, viewModelDecorator) {
                listOf(saveableDecorator, viewModelDecorator)
            }
            decoratedEntriesByTab[tab] = rememberDecoratedNavEntries(
                backStack = tabStack,
                entryDecorators = decorators,
                entryProvider = sharedEntryProvider,
            )
        }
    }

    val activeEntries = decoratedEntriesByTab.getValue(savedState.currentTab)
    val adaptiveLayoutType = if (savedState.showTopLevelNav && !isInPipMode) {
        NavigationSuiteScaffoldDefaults.calculateFromAdaptiveInfo(currentWindowAdaptiveInfo())
    } else {
        NavigationSuiteType.None
    }

    NavigationSuiteScaffold(
        modifier = modifier,
        layoutType = adaptiveLayoutType,
        navigationSuiteItems = {
            TopLevelDestinations.forEach { destination ->
                val selected = savedState.currentTab == destination.key
                item(
                    selected = selected,
                    onClick = { navigateByUser(controller.selectTab(destination.key)) },
                    icon = {
                        val iconVector = if (selected) {
                            destination.selectedIcon
                        } else {
                            destination.unselectedIcon
                        }
                        if (destination.key == DownloadsKey && activeDownloadCount > 0) {
                            BadgedBox(
                                badge = {
                                    Badge {
                                        Text(
                                            text = if (activeDownloadCount > 99) {
                                                "99+"
                                            } else {
                                                activeDownloadCount.toString()
                                            },
                                        )
                                    }
                                },
                            ) {
                                Icon(
                                    imageVector = iconVector,
                                    contentDescription = destination.label,
                                )
                            }
                        } else {
                            Icon(
                                imageVector = iconVector,
                                contentDescription = destination.label,
                            )
                        }
                    },
                    label = { Text(text = destination.label) },
                )
            }
        },
    ) {
        NavDisplay(
            entries = activeEntries,
            onBack = handleBack,
            transitionSpec = { sctvForwardTransition() },
            popTransitionSpec = { sctvPopTransition() },
            predictivePopTransitionSpec = { swipeEdge -> sctvPredictivePopTransition(swipeEdge) },
        )
    }
}

/**
 * Symmetric, zero-direction Material 3 crossfade used for all top-level tab switches.
 */
private fun sctvTopLevelCrossfade(): ContentTransform =
    fadeIn(animationSpec = tween(durationMillis = 150)) togetherWith
        fadeOut(animationSpec = tween(durationMillis = 120))

/**
 * Restrained, zero-bounce navigation transitions:
 * - Top-level tab switches use a clean `150ms` crossfade with no lateral slide or scaling.
 * - Detail pushes (`WatchKey`, `SettingsKey`) use a subtle `8%` horizontal glide + fade.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvForwardTransition(): ContentTransform {
    val fromEntry = initialState.entries.lastOrNull()
    val toEntry = targetState.entries.lastOrNull()

    if (isTopLevelTabTransition(fromEntry, toEntry)) {
        return sctvTopLevelCrossfade()
    }

    val slideSpec = tween<IntOffset>(durationMillis = 220, easing = FastOutSlowInEasing)
    return (slideInHorizontally(animationSpec = slideSpec) { fullWidth -> (fullWidth * 0.08f).toInt() } +
        fadeIn(animationSpec = tween(durationMillis = 180))) togetherWith
        fadeOut(animationSpec = tween(durationMillis = 150))
}

/**
 * Crisp reverse pop transition returning smoothly from detail screens back to the originating tab,
 * while keeping top-level root returns (e.g. Back from a secondary tab to Home) as a clean fade.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPopTransition(): ContentTransform {
    val fromEntry = initialState.entries.lastOrNull()
    val toEntry = targetState.entries.lastOrNull()

    if (isTopLevelTabTransition(fromEntry, toEntry)) {
        return sctvTopLevelCrossfade()
    }

    val slideSpec = tween<IntOffset>(durationMillis = 190, easing = FastOutSlowInEasing)
    return fadeIn(animationSpec = tween(durationMillis = 180)) togetherWith
        (slideOutHorizontally(animationSpec = slideSpec) { fullWidth -> (fullWidth * 0.08f).toInt() } +
            fadeOut(animationSpec = tween(durationMillis = 160)))
}

/**
 * Subtle finger-tracking Predictive Back transition matching Android system apps without
 * aggressive zoom or overshoot.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPredictivePopTransition(
    swipeEdge: Int,
): ContentTransform {
    val directionSign = if (swipeEdge == NavigationEvent.EDGE_RIGHT) -1 else 1
    return (scaleIn(
        initialScale = 0.97f,
        animationSpec = tween(durationMillis = 190),
    ) + fadeIn(animationSpec = tween(durationMillis = 160))) togetherWith
        (slideOutHorizontally(animationSpec = tween(durationMillis = 190)) { fullWidth ->
            directionSign * (fullWidth * 0.05f).toInt()
        } + scaleOut(
            targetScale = 0.94f,
            animationSpec = tween(durationMillis = 190),
        ) + fadeOut(animationSpec = tween(durationMillis = 170)))
}
