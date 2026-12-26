package com.sctv.dl.feature.search

import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.CalendarToday
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.SearchOff
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.SearchBarValue
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberSearchBarState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.model.search.QuickJumpAction
import com.sctv.dl.core.model.search.QuickJumpGroupKind
import com.sctv.dl.core.model.search.QuickJumpItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged

private const val KEYBOARD_FOCUS_DELAY_MS = 180L

/**
 * Full-screen Material 3 Quick Jump search destination hosted inside Navigation 3.
 *
 * Renders in-window (avoiding un-anchored `Dialog` flicker) with its top input bar aligned cleanly
 * to Home's docked search pill, so the Navigation 3 enter/pop/Predictive Back transitions feel
 * like a single seamless surface bloom. Shows relative date shortcut chips (`今天`, `昨天`, `前天`),
 * pinned/featured programmes, and recent watch history when blank; switches synchronously to
 * grouped `日期直达`, `节目`, `观看历史`, and `最新播出` results while typing.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuickJumpSearchView(
    onBack: () -> Unit,
    onSelectAction: (QuickJumpAction) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: SearchViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val searchBarState = rememberSearchBarState(initialValue = SearchBarValue.Expanded)
    val textFieldState = rememberTextFieldState(initialText = uiState.query)
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current

    // Defer IME focus slightly past the opening frames so the search bloom stays at locked 60fps.
    LaunchedEffect(Unit) {
        delay(KEYBOARD_FOCUS_DELAY_MS)
        try {
            focusRequester.requestFocus()
        } catch (_: IllegalStateException) {
            // Ignore focus races if the user leaves immediately.
        }
    }

    LaunchedEffect(textFieldState) {
        snapshotFlow { textFieldState.text.toString() }
            .distinctUntilChanged()
            .collect { query ->
                viewModel.onQueryChange(query)
            }
    }

    val dismissSearch: () -> Unit = {
        keyboardController?.hide()
        focusManager.clearFocus(force = true)
        onBack()
    }

    val selectAction: (QuickJumpAction) -> Unit = { action ->
        keyboardController?.hide()
        focusManager.clearFocus(force = true)
        onSelectAction(action)
    }

    Surface(
        color = SearchBarDefaults.colors().containerColor,
        modifier = modifier.fillMaxSize(),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding(),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 4.dp, vertical = 10.dp),
            ) {
                SearchBarDefaults.InputField(
                    textFieldState = textFieldState,
                    searchBarState = searchBarState,
                    onSearch = {
                        val firstPlayable = uiState.groups
                            .asSequence()
                            .flatMap { group -> group.items.asSequence() }
                            .firstOrNull { item -> item.playable }

                        if (firstPlayable != null) {
                            selectAction(firstPlayable.action)
                        }
                    },
                    placeholder = {
                        Text(
                            text = "搜索节目、拼音或日期 (xwlb 20251001)…",
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    leadingIcon = {
                        IconButton(onClick = dismissSearch) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                                contentDescription = "返回",
                            )
                        }
                    },
                    trailingIcon = {
                        if (textFieldState.text.isNotEmpty()) {
                            IconButton(
                                onClick = {
                                    textFieldState.clearText()
                                    viewModel.onQueryChange("")
                                },
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Close,
                                    contentDescription = "清除搜索内容",
                                )
                            }
                        }
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(focusRequester),
                )
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            QuickJumpResultsBody(
                uiState = uiState,
                onSelectQuickDate = { chip ->
                    textFieldState.setTextAndPlaceCursorAtEnd(chip.queryValue)
                    viewModel.onQueryChange(chip.queryValue)
                },
                onSelectItem = { item ->
                    selectAction(item.action)
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
            )
        }
    }
}

@Composable
private fun QuickJumpResultsBody(
    uiState: SearchUiState,
    onSelectQuickDate: (QuickDateChip) -> Unit,
    onSelectItem: (QuickJumpItem) -> Unit,
    modifier: Modifier = Modifier,
) {
    LazyColumn(
        contentPadding = PaddingValues(top = 12.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier
            .fillMaxSize()
            .imePadding(),
    ) {
        if (uiState.query.isBlank()) {
            item(key = "quick_date_chips") {
                QuickDateChipRow(
                    chips = uiState.quickDateChips,
                    onSelectQuickDate = onSelectQuickDate,
                )
            }
        }

        if (uiState.query.isNotBlank() && uiState.groups.isEmpty()) {
            item(key = "empty_search_state") {
                StateMessageView(
                    title = "未找到相关内容",
                    description = "试试节目简称、拼音首字母 (如 xwlb) 或日期 (如 20251001、昨天)。",
                    icon = Icons.Rounded.SearchOff,
                )
            }
        } else {
            uiState.groups.forEach { group ->
                item(
                    key = "group_header:${group.kind.name}",
                    contentType = "group_header",
                ) {
                    SectionHeader(
                        title = group.title,
                        count = group.items.size,
                        modifier = Modifier
                            .padding(
                                start = 16.dp,
                                end = 16.dp,
                                top = 10.dp,
                                bottom = 4.dp,
                            )
                            .animateItem(
                                fadeInSpec = tween(durationMillis = 180, easing = LinearOutSlowInEasing),
                                fadeOutSpec = tween(durationMillis = 120, easing = FastOutLinearInEasing),
                                placementSpec = SctvMotion.spatialSpring(),
                            ),
                    )
                }

                items(
                    items = group.items,
                    key = { item -> item.id },
                    contentType = { "quick_jump_row" },
                ) { item ->
                    QuickJumpResultRow(
                        item = item,
                        onClick = { onSelectItem(item) },
                        modifier = Modifier.animateItem(
                            fadeInSpec = tween(durationMillis = 180, easing = LinearOutSlowInEasing),
                            fadeOutSpec = tween(durationMillis = 120, easing = FastOutLinearInEasing),
                            placementSpec = SctvMotion.spatialSpring(),
                        ),
                    )
                }
            }
        }
    }
}

@Composable
private fun QuickDateChipRow(
    chips: List<QuickDateChip>,
    onSelectQuickDate: (QuickDateChip) -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        SectionHeader(
            title = "日期直达",
            modifier = Modifier.padding(horizontal = 16.dp),
        )

        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(
                items = chips,
                key = { chip -> chip.isoDate },
            ) { chip ->
                AssistChip(
                    onClick = { onSelectQuickDate(chip) },
                    label = {
                        Text(
                            text = "${chip.label} · ${chip.isoDate.substring(5)}",
                            style = MaterialTheme.typography.labelLarge.copy(
                                fontFeatureSettings = "tnum",
                            ),
                        )
                    },
                    leadingIcon = {
                        Icon(
                            imageVector = Icons.Rounded.CalendarToday,
                            contentDescription = null,
                            modifier = Modifier.size(AssistChipDefaults.IconSize),
                        )
                    },
                    shape = CircleShape,
                )
            }
        }
    }
}

@Composable
private fun QuickJumpResultRow(
    item: QuickJumpItem,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val rowModifier = modifier
        .fillMaxWidth()
        .padding(horizontal = 12.dp)
        .clip(MaterialTheme.shapes.medium)
        .then(
            if (item.playable) {
                Modifier.clickable(onClick = onClick)
            } else {
                Modifier
                    .alpha(0.55f)
                    .semantics { disabled() }
            },
        )
        .padding(horizontal = 8.dp, vertical = 8.dp)

    Row(
        modifier = rowModifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (item.kind == QuickJumpGroupKind.DATE_JUMP) {
            Box(
                modifier = Modifier
                    .size(width = 72.dp, height = 41.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(MaterialTheme.colorScheme.primaryContainer),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.CalendarToday,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onPrimaryContainer,
                    modifier = Modifier.size(20.dp),
                )
            }
        } else {
            PosterImage(
                url = item.coverUrl,
                title = item.title,
                seedKey = extractSeedKey(item),
                cornerRadius = 8.dp,
                aspectRatio = 16f / 9f,
                compact = true,
                modifier = Modifier.width(72.dp),
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = item.title,
                style = MaterialTheme.typography.bodyLarge.copy(
                    fontWeight = FontWeight.Medium,
                ),
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )

            val subtitle = item.subtitle
            if (!subtitle.isNullOrBlank()) {
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        val badge = item.badge
        if (!badge.isNullOrBlank()) {
            val isUnavailable = !item.playable
            Surface(
                shape = CircleShape,
                color = when {
                    isUnavailable -> MaterialTheme.colorScheme.surfaceContainerHighest
                    item.kind == QuickJumpGroupKind.PROGRAMME ||
                        item.kind == QuickJumpGroupKind.SAVED -> MaterialTheme.colorScheme.primaryContainer
                    else -> MaterialTheme.colorScheme.surfaceContainerHigh
                },
            ) {
                Text(
                    text = badge,
                    style = MaterialTheme.typography.labelSmall.copy(
                        fontFeatureSettings = "tnum",
                        fontWeight = FontWeight.SemiBold,
                    ),
                    color = when {
                        isUnavailable -> MaterialTheme.colorScheme.onSurfaceVariant
                        item.kind == QuickJumpGroupKind.PROGRAMME ||
                            item.kind == QuickJumpGroupKind.SAVED -> MaterialTheme.colorScheme.onPrimaryContainer
                        else -> MaterialTheme.colorScheme.onSurfaceVariant
                    },
                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                )
            }
        } else if (item.playable) {
            Icon(
                imageVector = Icons.Rounded.ChevronRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f),
            )
        }
    }
}

private fun extractSeedKey(item: QuickJumpItem): String = when (val action = item.action) {
    is QuickJumpAction.OpenProgramme -> action.programme.id
    is QuickJumpAction.OpenDate -> action.programmeId
    is QuickJumpAction.PlayClip -> action.programmeId
    is QuickJumpAction.ResumeHistory -> action.entry.programmeId
}
