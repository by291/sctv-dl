package com.sctv.dl.feature.home

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Tv
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.component.ShimmerBox
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.feature.home.components.ContinueWatchingRow
import com.sctv.dl.feature.home.components.LatestSpotlightCarousel
import com.sctv.dl.feature.home.components.programmePosterGridItems

/**
 * Consumer discovery wall featuring a docked Material 3 search trigger pill with trailing Settings
 * button, spotlight carousel, Continue Watching shelf, and adaptive 2–5 column programme grid.
 *
 * Feature isolation note: `:feature:home` never depends on `:feature:search`; the host `:app`
 * module supplies `QuickJumpSearchView` via [searchOverlay].
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    onOpenProgramme: (Programme) -> Unit,
    onPlayClip: (programmeId: String, dateId: String, videoId: String) -> Unit,
    onResumeHistory: (WatchHistoryEntry) -> Unit,
    onOpenAllHistory: () -> Unit,
    onOpenSettings: () -> Unit,
    searchOverlay: @Composable (expanded: Boolean, onExpandedChange: (Boolean) -> Unit) -> Unit = { _, _ -> },
    modifier: Modifier = Modifier,
    viewModel: HomeViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    var isSearchExpanded by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(viewModel) {
        viewModel.snackbarMessages.collect { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    Box(modifier = modifier.fillMaxSize()) {
        Scaffold(
            containerColor = MaterialTheme.colorScheme.background,
            snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
            topBar = {
                HomeSearchTriggerBar(
                    onOpenSearch = { isSearchExpanded = true },
                    onOpenSettings = onOpenSettings,
                )
            },
        ) { innerPadding ->
            PullToRefreshBox(
                isRefreshing = uiState.isRefreshing,
                onRefresh = viewModel::refresh,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
            ) {
                when {
                    uiState.isLoading && uiState.programmes.isEmpty() -> {
                        HomeLoadingSkeleton()
                    }

                    uiState.errorMessage != null && uiState.programmes.isEmpty() -> {
                        Box(
                            modifier = Modifier.fillMaxSize(),
                            contentAlignment = Alignment.Center,
                        ) {
                            StateMessageView(
                                title = "无法加载节目列表",
                                description = uiState.errorMessage,
                                icon = Icons.Rounded.CloudOff,
                                actionLabel = "重新加载",
                                onAction = viewModel::refresh,
                            )
                        }
                    }

                    uiState.programmes.isEmpty() -> {
                        Box(
                            modifier = Modifier.fillMaxSize(),
                            contentAlignment = Alignment.Center,
                        ) {
                            StateMessageView(
                                title = "暂无可用节目",
                                description = "下拉刷新或稍后重试获取最新频道目录。",
                                icon = Icons.Rounded.Tv,
                                actionLabel = "刷新",
                                onAction = viewModel::refresh,
                            )
                        }
                    }

                    else -> {
                        LazyVerticalGrid(
                            columns = GridCells.Adaptive(minSize = 160.dp),
                            // 12dp outer padding with 12dp spacing keeps 2 columns even on 360dp phones.
                            contentPadding = PaddingValues(
                                start = 12.dp,
                                end = 12.dp,
                                top = 8.dp,
                                bottom = 28.dp,
                            ),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                            modifier = Modifier.fillMaxSize(),
                        ) {
                            item(
                                key = "spotlight_carousel",
                                span = { GridItemSpan(maxLineSpan) },
                                contentType = "spotlight",
                            ) {
                                LatestSpotlightCarousel(
                                    items = uiState.spotlightItems,
                                    isLoading = uiState.isSpotlightLoading,
                                    onPlayClip = onPlayClip,
                                    modifier = Modifier.padding(top = 4.dp),
                                )
                            }

                            if (uiState.continueWatching.isNotEmpty()) {
                                item(
                                    key = "continue_watching",
                                    span = { GridItemSpan(maxLineSpan) },
                                    contentType = "continue_watching",
                                ) {
                                    ContinueWatchingRow(
                                        entries = uiState.continueWatching,
                                        onResumeHistory = onResumeHistory,
                                        onOpenAllHistory = onOpenAllHistory,
                                        modifier = Modifier.padding(top = 8.dp),
                                    )
                                }
                            }

                            item(
                                key = "programmes_header",
                                span = { GridItemSpan(maxLineSpan) },
                                contentType = "section_header",
                            ) {
                                SectionHeader(
                                    title = "全部节目",
                                    count = uiState.programmes.size,
                                    modifier = Modifier.padding(
                                        start = 0.dp,
                                        end = 0.dp,
                                        top = 8.dp,
                                    ),
                                )
                            }

                            programmePosterGridItems(
                                programmes = uiState.programmes,
                                pinnedProgrammeIds = uiState.pinnedProgrammeIds,
                                onOpenProgramme = onOpenProgramme,
                                onTogglePin = viewModel::togglePin,
                            )
                        }
                    }
                }
            }
        }

        searchOverlay(isSearchExpanded) { expanded ->
            isSearchExpanded = expanded
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HomeSearchTriggerBar(
    onOpenSearch: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // Non-editable docked trigger pill avoids an IME focus flash before QuickJumpSearchView opens.
        Surface(
            shape = CircleShape,
            color = SearchBarDefaults.colors().containerColor,
            tonalElevation = SearchBarDefaults.TonalElevation,
            modifier = Modifier
                .weight(1f)
                .height(SearchBarDefaults.InputFieldHeight)
                .clip(CircleShape)
                .semantics {
                    role = Role.Button
                    contentDescription = "打开快速跳转搜索"
                }
                .clickable(onClick = onOpenSearch),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = "搜索节目、拼音或日期 (xwlb)…",
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        IconButton(onClick = onOpenSettings) {
            Icon(
                imageVector = Icons.Rounded.Settings,
                contentDescription = "设置",
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun HomeLoadingSkeleton() {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 160.dp),
        contentPadding = PaddingValues(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 28.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        userScrollEnabled = false,
        modifier = Modifier.fillMaxSize(),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth(0.32f)
                        .height(20.dp),
                    cornerRadius = 6.dp,
                )
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(184.dp),
                    cornerRadius = 16.dp,
                )
            }
        }

        item(span = { GridItemSpan(maxLineSpan) }) {
            ShimmerBox(
                modifier = Modifier
                    .padding(top = 8.dp)
                    .fillMaxWidth(0.28f)
                    .height(20.dp),
                cornerRadius = 6.dp,
            )
        }

        items(count = 6) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth()
                        .aspectRatio(16f / 9f),
                    cornerRadius = 12.dp,
                )
                Spacer(modifier = Modifier.height(0.dp))
                ShimmerBox(
                    modifier = Modifier
                        .fillMaxWidth(0.68f)
                        .height(14.dp),
                    cornerRadius = 4.dp,
                )
            }
        }
    }
}
