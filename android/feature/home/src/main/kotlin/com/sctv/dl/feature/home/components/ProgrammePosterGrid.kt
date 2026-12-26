package com.sctv.dl.feature.home.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.designsystem.motion.pressScale
import com.sctv.dl.core.model.Programme

/**
 * Adds the adaptive 16:9 programme poster cards directly into a host [LazyGridScope] so the
 * spotlight carousel, history shelf, and programme wall share one smooth scrolling container.
 */
fun LazyGridScope.programmePosterGridItems(
    programmes: List<Programme>,
    pinnedProgrammeIds: Set<String>,
    onOpenProgramme: (Programme) -> Unit,
    onTogglePin: (Programme) -> Unit,
) {
    items(
        items = programmes,
        key = { programme -> programme.id },
        contentType = { "programme_poster_card" },
    ) { programme ->
        ProgrammePosterCard(
            programme = programme,
            isPinned = programme.id in pinnedProgrammeIds,
            onOpenProgramme = onOpenProgramme,
            onTogglePin = onTogglePin,
            modifier = Modifier.animateItem(),
        )
    }
}

/**
 * Standalone adaptive programme poster grid (2 columns on phones, 3–5 columns on tablets).
 */
@Composable
fun ProgrammePosterGrid(
    programmes: List<Programme>,
    pinnedProgrammeIds: Set<String>,
    onOpenProgramme: (Programme) -> Unit,
    onTogglePin: (Programme) -> Unit,
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(horizontal = 12.dp, vertical = 12.dp),
) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 160.dp),
        modifier = modifier,
        contentPadding = contentPadding,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        programmePosterGridItems(
            programmes = programmes,
            pinnedProgrammeIds = pinnedProgrammeIds,
            onOpenProgramme = onOpenProgramme,
            onTogglePin = onTogglePin,
        )
    }
}

/**
 * Single 16:9 programme poster card supporting tap to browse, discreet corner pin toggle,
 * and long-press haptic pin toggle.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ProgrammePosterCard(
    programme: Programme,
    isPinned: Boolean,
    onOpenProgramme: (Programme) -> Unit,
    onTogglePin: (Programme) -> Unit,
    modifier: Modifier = Modifier,
) {
    val haptics = LocalHapticFeedback.current
    val cardInteractionSource = remember { MutableInteractionSource() }
    val pinSurfaceColor by animateColorAsState(
        targetValue = if (isPinned) {
            MaterialTheme.colorScheme.primary.copy(alpha = 0.92f)
        } else {
            Color.Black.copy(alpha = 0.42f)
        },
        animationSpec = SctvMotion.effectsSpring(),
        label = "pin_surface_color",
    )
    val pinIconTint by animateColorAsState(
        targetValue = if (isPinned) MaterialTheme.colorScheme.onPrimary else Color.White,
        animationSpec = SctvMotion.effectsSpring(),
        label = "pin_icon_tint",
    )
    val pinRotation by animateFloatAsState(
        targetValue = if (isPinned) 0f else -24f,
        animationSpec = SctvMotion.bouncySpatialSpring(visibilityThreshold = 0.5f),
        label = "pin_icon_rotation",
    )

    Column(
        modifier = modifier
            .fillMaxWidth()
            .pressScale(cardInteractionSource)
            .clip(MaterialTheme.shapes.medium)
            .combinedClickable(
                interactionSource = cardInteractionSource,
                indication = ripple(),
                onClickLabel = "打开「${programme.name}」",
                onLongClickLabel = if (isPinned) "取消置顶" else "置顶节目",
                onClick = { onOpenProgramme(programme) },
                onLongClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    onTogglePin(programme)
                },
            )
            .padding(bottom = 4.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(modifier = Modifier.fillMaxWidth()) {
            PosterImage(
                url = programme.coverUrl,
                title = programme.name,
                seedKey = programme.id,
                cornerRadius = 12.dp,
                aspectRatio = 16f / 9f,
                modifier = Modifier.fillMaxWidth(),
            )

            androidx.compose.animation.AnimatedVisibility(
                visible = isPinned,
                enter = scaleIn(
                    initialScale = 0.72f,
                    animationSpec = SctvMotion.bouncySpatialSpring(visibilityThreshold = 0.01f),
                ) + fadeIn(animationSpec = SctvMotion.effectsSpring()),
                exit = scaleOut(
                    targetScale = 0.72f,
                    animationSpec = SctvMotion.effectsSpring(),
                ) + fadeOut(animationSpec = SctvMotion.effectsSpring()),
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(8.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    color = MaterialTheme.colorScheme.primary,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        Text(
                            text = "置顶",
                            style = MaterialTheme.typography.labelSmall.copy(
                                fontWeight = FontWeight.SemiBold,
                            ),
                            color = MaterialTheme.colorScheme.onPrimary,
                        )
                    }
                }
            }

            IconButton(
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onTogglePin(programme)
                },
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(2.dp)
                    .size(40.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    color = pinSurfaceColor,
                    modifier = Modifier.size(28.dp),
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = if (isPinned) Icons.Rounded.PushPin else Icons.Outlined.PushPin,
                            contentDescription = if (isPinned) {
                                "取消置顶「${programme.name}」"
                            } else {
                                "置顶「${programme.name}」"
                            },
                            tint = pinIconTint,
                            modifier = Modifier
                                .size(15.dp)
                                .graphicsLayer { rotationZ = pinRotation },
                        )
                    }
                }
            }
        }

        Text(
            text = programme.name,
            style = MaterialTheme.typography.titleSmall.copy(
                fontWeight = FontWeight.SemiBold,
            ),
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 2.dp),
        )
    }
}
