package com.sctv.dl.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.Download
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
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.scene.Scene
import androidx.navigation3.ui.NavDisplay
import androidx.navigationevent.NavigationEvent
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.player.PlaybackQueueItem
import com.sctv.dl.feature.bookmarks.BookmarksScreen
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
private const val META_IS_SEARCH_ROUTE = "sctv_is_search_route"

private val SEARCH_ROUTE_METADATA: Map<String, Any> = mapOf(META_IS_SEARCH_ROUTE to true)

private fun NavEntry<SctvNavKey>?.isSearchRoute(): Boolean =
    this?.metadata?.get(META_IS_SEARCH_ROUTE) == true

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
        key = BookmarksKey,
        label = "收藏",
        unselectedIcon = Icons.Outlined.BookmarkBorder,
        selectedIcon = Icons.Rounded.Bookmark,
    ),
    TopLevelDestinationMeta(
        key = DownloadsKey,
        label = "下载",
        unselectedIcon = Icons.Outlined.Download,
        selectedIcon = Icons.Rounded.Download,
    ),
)

private val BackStackJson = Json {
    ignoreUnknownKeys = true
}

private val BackStackStateSaver: Saver<SctvBackStackState, String> = Saver(
    save = { state -> BackStackJson.encodeToString(SctvBackStackState.serializer(), state) },
    restore = { raw ->
        runCatching {
            BackStackJson.decodeFromString(SctvBackStackState.serializer(), raw).normalized()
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
            savedState.activeTab != HomeKey &&
            savedState.currentStack.size == 1,
    ) {
        handleBack()
    }

    val detailBackStack = savedState.toDetailOverlayStack()
    val hasDetailOverlay = detailBackStack.size > 1
    val isHomeVisible = !hasDetailOverlay && !isInPipMode && savedState.activeTab == HomeKey
    val isBookmarksVisible = !hasDetailOverlay && !isInPipMode && savedState.activeTab == BookmarksKey
    val latestIsHomeVisible by rememberUpdatedState(isHomeVisible)
    val latestIsBookmarksVisible by rememberUpdatedState(isBookmarksVisible)

    val tabEntryProvider = remember(
        onEnsureNotificationPermission,
    ) {
        entryProvider<SctvNavKey> {
            entry<HomeKey> {
                HomeScreen(
                    isVisible = latestIsHomeVisible,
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
                        navigateByUser(controller.push(HistoryKey))
                    },
                    onOpenSearch = {
                        navigateByUser(controller.push(SearchKey))
                    },
                    onOpenSettings = {
                        navigateByUser(controller.push(SettingsKey))
                    },
                )
            }

            entry<BookmarksKey> {
                BookmarksScreen(
                    isVisible = latestIsBookmarksVisible,
                    onOpenBookmark = { entry ->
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
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .shadow(elevation = 16.dp, shape = RectangleShape, clip = false),
                ) {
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
            }

            entry<SearchKey>(metadata = SEARCH_ROUTE_METADATA) {
                QuickJumpSearchView(
                    onBack = handleBack,
                    onSelectAction = { action ->
                        navigateByUser(controller.replaceTop(action.toWatchKey()))
                    },
                )
            }

            entry<HistoryKey> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .shadow(elevation = 16.dp, shape = RectangleShape, clip = false),
                ) {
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
                        onBack = handleBack,
                    )
                }
            }

            entry<SettingsKey> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .shadow(elevation = 16.dp, shape = RectangleShape, clip = false),
                ) {
                    SettingsScreen(onBack = handleBack)
                }
            }
        }
    }

    val isSlideDetailOverlay = hasDetailOverlay && detailBackStack.lastOrNull() !is SearchKey
    // Animate underlying tab shell parallax (-14%) and subtle dim scrim (12%) purely on the GPU
    // draw phase in lockstep with solid-sheet horizontal push/pop (Search expands in-place from
    // the top pill, so it skips the horizontal parallax shift).
    val detailRevealProgress by animateFloatAsState(
        targetValue = if (isSlideDetailOverlay) 1f else 0f,
        animationSpec = tween(
            durationMillis = if (isSlideDetailOverlay) 360 else 340,
            easing = SctvMotion.EmphasizedDecelerate,
        ),
        label = "sctv_base_shell_parallax",
    )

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
                translationX = -size.width * 0.14f * detailRevealProgress
            }
            .drawWithContent {
                drawContent()
                val scrimAlpha = 0.12f * detailRevealProgress
                if (scrimAlpha > 0.001f && !isInPipMode) {
                    drawRect(color = Color.Black.copy(alpha = scrimAlpha))
                }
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
                    val selected = savedState.activeTab == destination.key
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
            // Peer top-level tabs switch using Material 3 Fade Through (quick exit followed by
            // clean delayed enter) so text never double-exposes while keeping the nav bar still.
            AnimatedContent(
                targetState = savedState.activeTab,
                transitionSpec = { sctvTopLevelFadeThrough() },
                label = "sctv_top_level_tab_fade_through",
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
 * Material 3 Fade Through transition for peer top-level tabs: outgoing content clears swiftly
 * (`80ms`) before incoming content blooms (`210ms`), avoiding muddy overlapping text.
 */
private fun sctvTopLevelFadeThrough(): ContentTransform =
    fadeIn(
        animationSpec = tween(
            durationMillis = 210,
            delayMillis = 70,
            easing = LinearOutSlowInEasing,
        ),
    ) togetherWith fadeOut(
        animationSpec = tween(
            durationMillis = 80,
            easing = FastOutLinearInEasing,
        ),
    )

private val SEARCH_EXPAND_ORIGIN = TransformOrigin(pivotFractionX = 0.5f, pivotFractionY = 0.06f)

/**
 * Native Android detail push transition:
 * - `SearchKey` blooms smoothly in place out of the top search trigger pill (`TransformOrigin` at
 *   top-center) with Emphasized Decelerate and zero dialog flicker.
 * - `WatchKey` / `SettingsKey` enter as 100% opaque solid sheets from the full right edge, paired
 *   with GPU parallax + subtle scrim on the persistent tab shell underneath.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvForwardTransition(): ContentTransform {
    val toEntry = targetState.entries.lastOrNull()
    val targetZIndex = targetState.entries.size.toFloat() +
        if (toEntry?.isSearchRoute() == false && initialState.entries.lastOrNull().isSearchRoute()) {
            0.5f
        } else {
            0f
        }

    if (toEntry.isSearchRoute()) {
        return ContentTransform(
            targetContentEnter = scaleIn(
                initialScale = 0.92f,
                transformOrigin = SEARCH_EXPAND_ORIGIN,
                animationSpec = tween(
                    durationMillis = 320,
                    easing = SctvMotion.EmphasizedDecelerate,
                ),
            ) + fadeIn(
                animationSpec = tween(
                    durationMillis = 200,
                    easing = LinearOutSlowInEasing,
                ),
            ),
            initialContentExit = ExitTransition.KeepUntilTransitionsFinished,
            targetContentZIndex = targetZIndex,
        )
    }

    val slideSpec = tween<IntOffset>(
        durationMillis = 360,
        easing = SctvMotion.EmphasizedDecelerate,
    )
    return ContentTransform(
        targetContentEnter = slideInHorizontally(animationSpec = slideSpec) { fullWidth -> fullWidth },
        initialContentExit = ExitTransition.KeepUntilTransitionsFinished,
        targetContentZIndex = targetZIndex,
    )
}

/**
 * Native Android detail pop transition:
 * - `SearchKey` collapses gently back into the top search trigger pill.
 * - `WatchKey` / `SettingsKey` stay drawn ON TOP (`initial zIndex > target zIndex`) as opaque solid
 *   sheets gliding cleanly off the right edge while the underlying tab shell glides back from
 *   parallax and lifts its scrim.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPopTransition(): ContentTransform {
    if (initialState.entries.lastOrNull().isSearchRoute()) {
        return ContentTransform(
            targetContentEnter = EnterTransition.None,
            initialContentExit = scaleOut(
                targetScale = 0.92f,
                transformOrigin = SEARCH_EXPAND_ORIGIN,
                animationSpec = tween(
                    durationMillis = 260,
                    easing = SctvMotion.EmphasizedDecelerate,
                ),
            ) + fadeOut(
                animationSpec = tween(
                    durationMillis = 180,
                    easing = FastOutLinearInEasing,
                ),
            ),
            targetContentZIndex = targetState.entries.size.toFloat(),
        )
    }

    val slideSpec = tween<IntOffset>(
        durationMillis = 340,
        easing = SctvMotion.EmphasizedDecelerate,
    )
    return ContentTransform(
        targetContentEnter = EnterTransition.None,
        initialContentExit = slideOutHorizontally(animationSpec = slideSpec) { fullWidth -> fullWidth },
        targetContentZIndex = targetState.entries.size.toFloat(),
    )
}

/**
 * Android 14–16 Predictive Back transition: keeps the exiting detail surface crisp and solid
 * during the drag preview (scaling toward `90%` and shifting gently off the gesture edge with the
 * SystemUI curve), fading out only past the commit threshold to reveal the persistent shell below.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvPredictivePopTransition(
    swipeEdge: Int,
): ContentTransform {
    val directionSign = if (swipeEdge == NavigationEvent.EDGE_RIGHT) -1 else 1
    val gestureSpec = tween<IntOffset>(
        durationMillis = 300,
        easing = SctvMotion.SystemTransitionEasing,
    )
    val scaleSpec = tween<Float>(
        durationMillis = 300,
        easing = SctvMotion.SystemTransitionEasing,
    )
    return ContentTransform(
        targetContentEnter = EnterTransition.None,
        initialContentExit = slideOutHorizontally(animationSpec = gestureSpec) { fullWidth ->
            directionSign * (fullWidth * 0.16f).toInt()
        } + scaleOut(
            targetScale = 0.89f,
            animationSpec = scaleSpec,
        ) + fadeOut(
            animationSpec = tween(
                durationMillis = 180,
                delayMillis = 120,
                easing = FastOutLinearInEasing,
            ),
        ),
        targetContentZIndex = targetState.entries.size.toFloat(),
    )
}
