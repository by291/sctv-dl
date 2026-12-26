package com.sctv.dl.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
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
 * Builds the full-screen detail overlay `NavDisplay` stack by anchoring [EmptyDetailKey] beneath
 * any pushed detail routes (`WatchKey`, `SettingsKey`) from the active tab.
 */
internal fun SctvBackStackState.toDetailOverlayStack(): List<SctvNavKey> =
    listOf(EmptyDetailKey) + currentStack.drop(1)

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
 * Uses a two-layer structure so full-screen detail routes (`WatchKey`, `SettingsKey`) slide
 * smoothly over the persistent [NavigationSuiteScaffold] (bottom bar / navigation rail) without
 * snapping or resizing the navigation chrome during push, pop, or Predictive Back transitions.
 *
 * Each top-level tab keeps its own `rememberDecoratedNavEntries` chain at shell scope so
 * ViewModels, scroll offsets, and search state stay preserved across tab switches and detail
 * push/pop cycles, while popped detail entries dispose their `ViewModelStore` promptly.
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
    onPausePlayback: () -> Unit,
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

    val latestIsInPipMode by rememberUpdatedState(isInPipMode)
    val latestPendingOpenActiveWatch by rememberUpdatedState(pendingOpenActiveWatch)
    val latestOnOpenActiveWatchConsumed by rememberUpdatedState(onOpenActiveWatchConsumed)
    val latestOnWatchRouteActiveChanged by rememberUpdatedState(onWatchRouteActiveChanged)
    val latestOnPausePlayback by rememberUpdatedState(onPausePlayback)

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
        val wasWatchTop = controller.state.currentTopKey is WatchKey
        val popped = controller.pop()
        if (wasWatchTop && popped) {
            latestOnPausePlayback()
        }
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

    // NavDisplay handles system back only when the outer stack has > 1 entry; map non-Home tab
    // roots back to Home before letting the Activity finish.
    BackHandler(
        enabled = !isInPipMode &&
            savedState.currentTab != HomeKey &&
            savedState.currentStack.size == 1,
    ) {
        handleBack()
    }

    val tabEntryProvider = remember(
        onEnsureNotificationPermission,
    ) {
        entryProvider<SctvNavKey> {
            entry<HomeKey> {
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

            entry<DownloadsKey> {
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

            entry<HistoryKey> {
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
        }
    }

    // Keep each top-level tab's SaveableStateHolder + ViewModelStore anchored at shell scope so
    // switching tabs or pushing/popping detail screens preserves scroll positions and ViewModels.
    val decoratedTabEntryByKey = mutableMapOf<SctvNavKey, NavEntry<SctvNavKey>>()
    SCTV_TOP_LEVEL_KEYS.forEach { tab ->
        key(tab) {
            val tabBackStack = remember(tab) { listOf(tab) }
            val saveableDecorator = rememberSaveableStateHolderNavEntryDecorator<SctvNavKey>()
            val viewModelDecorator = rememberViewModelStoreNavEntryDecorator<SctvNavKey>()
            val decorators = remember(saveableDecorator, viewModelDecorator) {
                listOf(saveableDecorator, viewModelDecorator)
            }
            decoratedTabEntryByKey[tab] = rememberDecoratedNavEntries(
                backStack = tabBackStack,
                entryDecorators = decorators,
                entryProvider = tabEntryProvider,
            ).single()
        }
    }
    val latestDecoratedTabEntries by rememberUpdatedState(decoratedTabEntryByKey.toMap())

    val detailEntryProvider = remember(
        onRequestFullscreen,
        onUpdatePipState,
        onEnterPip,
        onEnsureNotificationPermission,
        onExitApp,
    ) {
        entryProvider<SctvNavKey> {
            entry<EmptyDetailKey> {
                // Transparent sentinel; lets all input and rendering flow to the persistent tab shell.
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
                    isInPipMode = latestIsInPipMode,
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

    val detailBackStack = savedState.toDetailOverlayStack()
    val hasDetailOverlay = detailBackStack.size > 1

    val detailSaveableDecorator = rememberSaveableStateHolderNavEntryDecorator<SctvNavKey>()
    val detailViewModelDecorator = rememberViewModelStoreNavEntryDecorator<SctvNavKey>()
    val detailDecorators = remember(detailSaveableDecorator, detailViewModelDecorator) {
        listOf(detailSaveableDecorator, detailViewModelDecorator)
    }
    val detailEntries = rememberDecoratedNavEntries(
        backStack = detailBackStack,
        entryDecorators = detailDecorators,
        entryProvider = detailEntryProvider,
    )

    val adaptiveLayoutType = NavigationSuiteScaffoldDefaults.calculateFromAdaptiveInfo(
        currentWindowAdaptiveInfo(),
    )

    Box(modifier = modifier.fillMaxSize()) {
        // Layer 0: Persistent top-level tab shell stays composed and visible beneath detail
        // overlays so Pop and edge-swipe Predictive Back immediately reveal Home at locked 60fps.
        val baseLayerModifier = Modifier
            .fillMaxSize()
            .graphicsLayer {
                alpha = if (isInPipMode) 0f else 1f
            }
            .then(
                if (hasDetailOverlay || isInPipMode) {
                    Modifier.semantics { hideFromAccessibility() }
                } else {
                    Modifier
                },
            )

        NavigationSuiteScaffold(
            modifier = baseLayerModifier,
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
            // Peer top-level tabs switch with a clean Material 3 crossfade while keeping
            // the bottom bar / navigation rail completely stationary.
            AnimatedContent(
                targetState = savedState.currentTab,
                transitionSpec = { sctvTopLevelCrossfade() },
                label = "sctv_top_level_tab_crossfade",
            ) { tab ->
                latestDecoratedTabEntries.getValue(tab).Content()
            }
        }

        // Layer 1: Full-screen detail overlay NavDisplay (WatchKey, SettingsKey) sliding cleanly
        // over the persistent tab shell with native pop and Predictive Back support.
        NavDisplay(
            entries = detailEntries,
            onBack = handleBack,
            transitionSpec = { sctvForwardTransition() },
            popTransitionSpec = { sctvPopTransition() },
            predictivePopTransitionSpec = { swipeEdge -> sctvPredictivePopTransition(swipeEdge) },
            modifier = Modifier.fillMaxSize(),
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
 * Crisp native detail push transition: the incoming detail screen (`WatchKey`, `SettingsKey`)
 * glides in cleanly on top (`zIndex = stackDepth`) over the persistent top-level shell.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvForwardTransition(): ContentTransform {
    val slideSpec = tween<IntOffset>(durationMillis = 260, easing = FastOutSlowInEasing)
    return ContentTransform(
        targetContentEnter = slideInHorizontally(animationSpec = slideSpec) { fullWidth ->
            (fullWidth * 0.24f).toInt()
        } + fadeIn(animationSpec = tween(durationMillis = 160, easing = LinearOutSlowInEasing)),
        initialContentExit = fadeOut(
            animationSpec = tween(durationMillis = 200, easing = FastOutSlowInEasing),
        ),
        targetContentZIndex = targetState.entries.size.toFloat(),
    )
}

/**
 * Crisp reverse detail pop transition: keeps the exiting detail screen drawn ON TOP
 * (`initial zIndex > target zIndex`) as it glides cleanly to the right, revealing the already-laid
 * out top-level shell and bottom bar instantaneously with zero double-exposure ghosting.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPopTransition(): ContentTransform {
    val slideSpec = tween<IntOffset>(durationMillis = 240, easing = FastOutSlowInEasing)
    return ContentTransform(
        targetContentEnter = fadeIn(
            animationSpec = tween(durationMillis = 180, easing = FastOutSlowInEasing),
        ),
        initialContentExit = slideOutHorizontally(animationSpec = slideSpec) { fullWidth ->
            (fullWidth * 0.28f).toInt()
        } + fadeOut(animationSpec = tween(durationMillis = 200, easing = FastOutLinearInEasing)),
        targetContentZIndex = targetState.entries.size.toFloat(),
    )
}

/**
 * Finger-tracking Predictive Back transition keeping the exiting detail screen on top
 * (`initial zIndex > target zIndex`) as it scales and slides away to reveal the underlying tab.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPredictivePopTransition(
    swipeEdge: Int,
): ContentTransform {
    val directionSign = if (swipeEdge == NavigationEvent.EDGE_RIGHT) -1 else 1
    return ContentTransform(
        targetContentEnter = fadeIn(
            animationSpec = tween(durationMillis = 180, easing = FastOutSlowInEasing),
        ),
        initialContentExit = slideOutHorizontally(
            animationSpec = tween(durationMillis = 220, easing = FastOutSlowInEasing),
        ) { fullWidth ->
            directionSign * (fullWidth * 0.14f).toInt()
        } + scaleOut(
            targetScale = 0.92f,
            animationSpec = tween(durationMillis = 220, easing = FastOutSlowInEasing),
        ) + fadeOut(animationSpec = tween(durationMillis = 200, easing = FastOutLinearInEasing)),
        targetContentZIndex = targetState.entries.size.toFloat(),
    )
}
