package com.sctv.dl.feature.library

import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.ui.component.SctvConfirmDialog
import com.sctv.dl.core.ui.component.SctvTopAppBar
import com.sctv.dl.core.ui.component.StateMessageView
import com.sctv.dl.core.ui.motion.SctvMotion

/**
 * Shared scaffold unifying the Bookmarks (`我的收藏`) and Watch History (`观看历史`) screens.
 *
 * Provides the standard [SctvTopAppBar], confirmed destructive `清空` dialog via
 * [SctvConfirmDialog], centered empty state, and max-840dp animated `LazyColumn`.
 */
@Composable
internal fun <T : Any> LibraryListScaffold(
    title: String,
    isLoaded: Boolean,
    items: List<T>,
    itemKey: (T) -> Any,
    emptyTitle: String,
    emptyDescription: String,
    emptyIcon: ImageVector,
    clearDialogTitle: String,
    clearDialogMessage: String,
    snackbarHostState: SnackbarHostState,
    onClearAll: () -> Unit,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    itemContent: @Composable (item: T, modifier: Modifier) -> Unit
) {
    var showClearDialog by remember { mutableStateOf(false) }

    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        topBar = {
            SctvTopAppBar(
                title = title,
                onBack = onBack,
                actions = {
                    if (items.isNotEmpty()) {
                        TextButton(onClick = { showClearDialog = true }) {
                            Text(text = "清空")
                        }
                    }
                }
            )
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter
        ) {
            when {
                !isLoaded -> Unit

                items.isEmpty() -> {
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center
                    ) {
                        StateMessageView(
                            title = emptyTitle,
                            description = emptyDescription,
                            icon = emptyIcon
                        )
                    }
                }

                else -> {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxSize()
                            .widthIn(max = 840.dp),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        items(
                            items = items,
                            key = itemKey
                        ) { item ->
                            itemContent(
                                item,
                                Modifier.animateItem(
                                    fadeInSpec = tween(
                                        durationMillis = 180,
                                        easing = LinearOutSlowInEasing
                                    ),
                                    fadeOutSpec = tween(
                                        durationMillis = 120,
                                        easing = FastOutLinearInEasing
                                    ),
                                    placementSpec = SctvMotion.spatialSpring()
                                )
                            )
                        }
                    }
                }
            }
        }
    }

    if (showClearDialog) {
        SctvConfirmDialog(
            title = clearDialogTitle,
            message = clearDialogMessage,
            confirmLabel = "清空",
            onConfirm = {
                showClearDialog = false
                onClearAll()
            },
            onDismiss = { showClearDialog = false }
        )
    }
}
