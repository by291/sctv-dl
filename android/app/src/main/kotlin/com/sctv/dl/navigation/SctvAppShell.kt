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
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfoV2
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffoldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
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
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.scene.Scene
import androidx.navigation3.ui.NavDisplay
import androidx.navigationevent.NavigationEvent
import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.ui.motion.SctvMotion
import com.sctv.dl.feature.bookmarks.BookmarksScreen
import com.sctv.dl.feature.downloads.DownloadsScreen
import com.sctv.dl.feature.history.HistoryScreen
import com.sctv.dl.feature.home.HomeScreen
import com.sctv.dl.feature.search.QuickJumpSearchView
import com.sctv.dl.feature.settings.SettingsScreen
import com.sctv.dl.feature.watch.WatchRouteArgs
import com.sctv.dl.feature.watch.WatchScreen
import com.sctv.dl.system.PipState
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json

private const val PENDING_OPEN_WATCH_TIMEOUT_MS = 3_000L
private const val BASE_SHELL_PARALLAX_FACTOR = 0.14f
private const val BASE_SHELL_SCRIM_ALPHA = 0.12f

private val SEARCH_EXPAND_ORIGIN = TransformOrigin(pivotFractionX = 0.5f, pivotFractionY = 0.06f)

/**
 * Builds the full-screen detail overlay `NavDisplay` stack by anchoring [EmptyDetailKey] beneath
 * any pushed detail routes (`WatchKey`, `HistoryKey`, `SearchKey`, `SettingsKey`) from the active tab.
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
            val decoded = BackStackJson.decodeFromString(SctvBackStackState.serializer(), raw)
            if (decoded.currentTab in SCTV_TOP_LEVEL_KEYS) decoded else SctvBackStackState()
        }.getOrDefault(SctvBackStackState())
    },
)

/**
 * Adaptive Navigation 3 application shell connecting all feature destinations inside `:app`.
 *
 * Architecture highlights:
 * - **Two-layer shell**: Persistent [NavigationSuiteScaffold] stays mounted beneath a full-screen
 *   detail overlay `NavDisplay` so Predictive Back and pop animations reveal top-level tabs at
 *   locked 60fps without snapping navigation chrome.
 * - **Lifecycle-aware occlusion**: Top-level tabs receive an [OccludableLifecycleOwner] capped at
 *   [Lifecycle.State.CREATED] whenever occluded by a detail overlay or PiP, pausing upstream
 *   `collectAsStateWithLifecycle()` subscriptions while retaining rendered state for Predictive Back.
 * - **Native Nav3 per-entry transitions**: `SearchKey` declares its own scale-bloom enter/pop
 *   transition via `NavDisplay.transitionSpec` / `NavDisplay.popTransitionSpec` metadata instead
 *   of branching on custom string flags.
 * - **Single back-pause owner**: Popping `WatchKey` (whether via toolbar Back or system/predictive
 *   Back) pauses playback exactly once inside [SctvAppShell].
 */
@Composable
fun SctvAppShell(
    activeDownloadCount: Int,
    activePlaybackItem: PlaybackQueueItem?,
    pendingOpenActiveWatch: Boolean,
    onOpenActiveWatchConsumed: () -> Unit,
    isInPipMode: Boolean,
    onRequestFullscreen: (Boolean) -> Unit,
    onSetImmersiveBars: (Boolean) -> Unit,
    onUpdatePipState: (PipState) -> Unit,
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

    if (controller.state != savedState) {
        controller.restore(savedState)
    }

    val latestIsInPipMode by rememberUpdatedState(isInPipMode)
    val latestPendingOpenActiveWatch by rememberUpdatedState(pendingOpenActiveWatch)
    val latestOnOpenActiveWatchConsumed by rememberUpdatedState(onOpenActiveWatchConsumed)
    val latestOnWatchRouteActiveChanged by rememberUpdatedState(onWatchRouteActiveChanged)
    val latestOnPausePlayback by rememberUpdatedState(onPausePlayback)

    val navigateByUser: (SctvBackStackState) -> Unit = { next ->
        if (latestPendingOpenActiveWatch) {
            latestOnOpenActiveWatchConsumed()
        }
        savedState = next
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

    // Consume media-notification return requests once playback hydrates or an existing WatchKey
    // can be reactivated; drop stale cold-launch flags after a short grace period.
    LaunchedEffect(pendingOpenActiveWatch, activePlaybackItem) {
        if (!pendingOpenActiveWatch) return@LaunchedEffect

        val hasExistingWatchKey = SCTV_TOP_LEVEL_KEYS.any { tab ->
            controller.state.stackFor(tab).any { it is WatchKey }
        }
        if (activePlaybackItem != null || hasExistingWatchKey) {
            savedState = controller.openActivePlayback(activePlaybackItem)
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

    // Map non-Home tab roots back to Home before letting the Activity finish.
    BackHandler(
        enabled = !isInPipMode &&
            savedState.currentTab != HomeKey &&
            savedState.currentStack.size == 1,
    ) {
        handleBack()
    }

    val detailBackStack = savedState.toDetailOverlayStack()
    val hasDetailOverlay = detailBackStack.size > 1
    val isHomeVisible = !hasDetailOverlay && !isInPipMode && savedState.currentTab == HomeKey
    val isBookmarksVisible = !hasDetailOverlay && !isInPipMode && savedState.currentTab == BookmarksKey
    val latestIsHomeVisible by rememberUpdatedState(isHomeVisible)
    val latestIsBookmarksVisible by rememberUpdatedState(isBookmarksVisible)

    val tabEntryProvider = remember(onEnsureNotificationPermission) {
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

    // Keep each top-level tab's SaveableStateHolder + ViewModelStore anchored at shell scope.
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
        onSetImmersiveBars,
        onUpdatePipState,
        onEnterPip,
        onEnsureNotificationPermission,
        onExitApp,
    ) {
        entryProvider<SctvNavKey> {
            entry<EmptyDetailKey> {
                // Transparent sentinel letting input and rendering flow to the persistent tab shell.
            }

            entry<WatchKey> { watchKey ->
                DetailSheetContainer {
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
                        onSetImmersiveBars = onSetImmersiveBars,
                        onUpdatePipState = onUpdatePipState,
                        onEnterPip = onEnterPip,
                        onEnsureNotificationPermission = onEnsureNotificationPermission,
                    )
                }
            }

            entry<SearchKey>(
                metadata = NavDisplay.transitionSpec { sctvSearchForwardTransition() } +
                    NavDisplay.popTransitionSpec { sctvSearchPopTransition() },
            ) {
                QuickJumpSearchView(
                    onBack = handleBack,
                    onSelectAction = { action ->
                        navigateByUser(controller.replaceTop(action.toWatchKey()))
                    },
                )
            }

            entry<HistoryKey> {
                DetailSheetContainer {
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
                DetailSheetContainer {
                    SettingsScreen(onBack = handleBack)
                }
            }
        }
    }

    val isSlideDetailOverlay = hasDetailOverlay && detailBackStack.lastOrNull() !is SearchKey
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
        currentWindowAdaptiveInfoV2(),
    )

    Box(modifier = modifier.fillMaxSize()) {
        // Layer 0: Persistent top-level tab shell capped to CREATED lifecycle whenever occluded.
        val baseLayerModifier = Modifier
            .fillMaxSize()
            .graphicsLayer {
                alpha = if (isInPipMode) 0f else 1f
                translationX = -size.width * BASE_SHELL_PARALLAX_FACTOR * detailRevealProgress
            }
            .drawWithContent {
                drawContent()
                val scrimAlpha = BASE_SHELL_SCRIM_ALPHA * detailRevealProgress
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
                    val selected = savedState.currentTab == destination.key
                    item(
                        selected = selected,
                        onClick = { navigateByUser(controller.selectTab(destination.key)) },
                        icon = {
                            TopLevelTabIcon(
                                destination = destination,
                                selected = selected,
                                activeDownloadCount = activeDownloadCount,
                            )
                        },
                        label = { Text(text = destination.label) },
                    )
                }
            },
        ) {
            AnimatedContent(
                targetState = savedState.currentTab,
                transitionSpec = { sctvTopLevelFadeThrough() },
                label = "sctv_top_level_tab_fade_through",
            ) { tab ->
                val isTabForeground = !hasDetailOverlay && !isInPipMode && savedState.currentTab == tab
                OccludableLifecycleHost(isForeground = isTabForeground) {
                    latestDecoratedTabEntries.getValue(tab).Content()
                }
            }
        }

        // Layer 1: Full-screen detail overlay NavDisplay with native push/pop & Predictive Back.
        NavDisplay(
            entries = detailEntries,
            onBack = handleBack,
            transitionSpec = { sctvSlideForwardTransition() },
            popTransitionSpec = { sctvSlidePopTransition() },
            predictivePopTransitionSpec = { swipeEdge -> sctvPredictivePopTransition(swipeEdge) },
            modifier = Modifier.fillMaxSize(),
        )
    }
}

@Composable
private fun DetailSheetContainer(
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .shadow(elevation = 16.dp, shape = RectangleShape, clip = false),
    ) {
        content()
    }
}

@Composable
private fun TopLevelTabIcon(
    destination: TopLevelDestinationMeta,
    selected: Boolean,
    activeDownloadCount: Int,
) {
    val iconVector = if (selected) destination.selectedIcon else destination.unselectedIcon
    if (destination.key == DownloadsKey && activeDownloadCount > 0) {
        BadgedBox(
            badge = {
                Badge {
                    Text(
                        text = if (activeDownloadCount > 99) "99+" else activeDownloadCount.toString(),
                    )
                }
            },
        ) {
            Icon(imageVector = iconVector, contentDescription = destination.label)
        }
    } else {
        Icon(imageVector = iconVector, contentDescription = destination.label)
    }
}

/**
 * Provides a scoped [LocalLifecycleOwner] that mirrors the host lifecycle up to
 * [Lifecycle.State.RESUMED] while [isForeground] is `true`, and caps at [Lifecycle.State.CREATED]
 * when occluded behind a detail overlay or PiP so `collectAsStateWithLifecycle()` pauses upstream
 * Room/Flow subscriptions without discarding last rendered Compose state.
 */
@Composable
private fun OccludableLifecycleHost(
    isForeground: Boolean,
    content: @Composable () -> Unit,
) {
    val parentOwner = LocalLifecycleOwner.current
    val childOwner = remember(parentOwner) { OccludableLifecycleOwner() }

    DisposableEffect(parentOwner, childOwner) {
        val observer = LifecycleEventObserver { source, _ ->
            childOwner.updateParentState(source.lifecycle.currentState)
        }
        parentOwner.lifecycle.addObserver(observer)
        childOwner.updateParentState(parentOwner.lifecycle.currentState)

        onDispose {
            parentOwner.lifecycle.removeObserver(observer)
            childOwner.destroy()
        }
    }

    LaunchedEffect(childOwner, isForeground) {
        childOwner.updateForeground(isForeground)
    }

    CompositionLocalProvider(LocalLifecycleOwner provides childOwner) {
        content()
    }
}

private class OccludableLifecycleOwner : LifecycleOwner {
    private val registry = LifecycleRegistry(this)
    private var parentState: Lifecycle.State = Lifecycle.State.INITIALIZED
    private var isForeground: Boolean = true

    override val lifecycle: Lifecycle
        get() = registry

    fun updateParentState(state: Lifecycle.State) {
        parentState = state
        syncState()
    }

    fun updateForeground(foreground: Boolean) {
        isForeground = foreground
        syncState()
    }

    fun destroy() {
        if (registry.currentState != Lifecycle.State.DESTROYED &&
            registry.currentState != Lifecycle.State.INITIALIZED
        ) {
            registry.currentState = Lifecycle.State.DESTROYED
        }
    }

    private fun syncState() {
        if (registry.currentState == Lifecycle.State.DESTROYED) {
            return
        }

        val target = when {
            parentState == Lifecycle.State.DESTROYED -> Lifecycle.State.DESTROYED
            parentState == Lifecycle.State.INITIALIZED -> Lifecycle.State.INITIALIZED
            isForeground -> parentState
            parentState.isAtLeast(Lifecycle.State.CREATED) -> Lifecycle.State.CREATED
            else -> parentState
        }

        if (target != Lifecycle.State.INITIALIZED && target != registry.currentState) {
            registry.currentState = target
        }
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

/**
 * Native Nav3 per-entry enter transition for `SearchKey`: blooms in place from the top search pill.
 */
private fun AnimatedContentTransitionScope<Scene<*>>.sctvSearchForwardTransition(): ContentTransform =
    ContentTransform(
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
        targetContentZIndex = targetState.entries.size.toFloat(),
    )

/**
 * Native Nav3 per-entry pop transition for `SearchKey`: collapses gently back into the top pill.
 */
private fun AnimatedContentTransitionScope<Scene<*>>.sctvSearchPopTransition(): ContentTransform =
    ContentTransform(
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

/**
 * Default solid-sheet right-to-left push transition for `WatchKey`, `HistoryKey`, and `SettingsKey`.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvSlideForwardTransition(): ContentTransform {
    val slideSpec = tween<IntOffset>(
        durationMillis = 360,
        easing = SctvMotion.EmphasizedDecelerate,
    )
    // Elevate zIndex slightly when replacing SearchKey with WatchKey so the incoming sheet draws on top.
    val zIndex = targetState.entries.size.toFloat() + 0.5f
    return ContentTransform(
        targetContentEnter = slideInHorizontally(animationSpec = slideSpec) { fullWidth -> fullWidth },
        initialContentExit = ExitTransition.KeepUntilTransitionsFinished,
        targetContentZIndex = zIndex,
    )
}

/**
 * Default solid-sheet left-to-right pop transition keeping the exiting detail screen drawn above
 * the persistent shell as it glides off screen.
 */
private fun AnimatedContentTransitionScope<Scene<SctvNavKey>>.sctvSlidePopTransition(): ContentTransform {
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
 * Android 14–16 Predictive Back transition scaling and shifting the exiting detail sheet cleanly
 * with the SystemUI curve before fading out past commit threshold.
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
