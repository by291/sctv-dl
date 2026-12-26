package com.sctv.dl.feature.home.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.carousel.HorizontalMultiBrowseCarousel
import androidx.compose.material3.carousel.rememberCarouselState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.component.PosterImage
import com.sctv.dl.core.designsystem.component.SectionHeader
import com.sctv.dl.core.designsystem.component.ShimmerBox
import com.sctv.dl.feature.home.SpotlightItem
import kotlinx.coroutines.delay

/** Number of virtual cycles enabling bidirectional infinite scrolling in M3 Carousel. */
private const val INFINITE_LOOP_CYCLES = 1_000

/** Autoplay interval matching Web's `LatestSpotlightCarousel` (`6.5s`). */
private const val AUTOPLAY_INTERVAL_MS = 6_500L

/**
 * Horizontal Material 3 multi-browse spotlight shelf highlighting up to 4 latest broadcast
 * editions (pinned programmes first, filled with top catalogue programmes to match Web).
 *
 * Supports bidirectional infinite looping and gentle 6.5-second auto-advance (pausing cleanly
 * whenever the user is dragging) while preserving Material 3 Expressive keyline morphing.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LatestSpotlightCarousel(
    items: List<SpotlightItem>,
    isLoading: Boolean,
    onPlayClip: (programmeId: String, dateId: String, videoId: String) -> Unit,
    isAutoPlayEnabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    if (!isLoading && items.isEmpty()) {
        return
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SectionHeader(
            title = "最新播出",
            count = items.size.takeIf { it > 0 },
        )

        if (items.isEmpty() && isLoading) {
            SpotlightShimmerRow()
        } else if (items.size == 1) {
            val single = items.first()
            SpotlightCarouselCard(
                item = single,
                onClick = { onPlayClip(single.programmeId, single.dateId, single.videoId) },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(184.dp)
                    .clip(MaterialTheme.shapes.large),
            )
        } else {
            val realCount = items.size
            val virtualCount = realCount * INFINITE_LOOP_CYCLES
            val middleStartIndex = realCount * (INFINITE_LOOP_CYCLES / 2)
            val leadingId = items.firstOrNull()?.programmeId

            key(realCount) {
                val carouselState = rememberCarouselState(
                    initialItem = middleStartIndex,
                ) { virtualCount }

                // Bring slide 0 back to front whenever a newly pinned programme takes the lead.
                LaunchedEffect(leadingId) {
                    if (carouselState.currentItem % realCount != 0) {
                        carouselState.scrollToItem(middleStartIndex)
                    }
                }

                // Auto-advance every 6.5s when visible and idle; pauses immediately when Home is
                // occluded (Watch, Search, PiP, other tabs) or while the user is dragging/flinging.
                val isScrollInProgress by remember(carouselState) {
                    derivedStateOf { carouselState.isScrollInProgress }
                }
                LaunchedEffect(carouselState, isScrollInProgress, isAutoPlayEnabled, realCount) {
                    if (isScrollInProgress || !isAutoPlayEnabled) {
                        return@LaunchedEffect
                    }

                    while (true) {
                        delay(AUTOPLAY_INTERVAL_MS)
                        val nextItem = carouselState.currentItem + 1
                        if (nextItem >= virtualCount - realCount) {
                            carouselState.scrollToItem(middleStartIndex)
                        } else {
                            carouselState.animateScrollToItem(nextItem)
                        }
                    }
                }

                HorizontalMultiBrowseCarousel(
                    state = carouselState,
                    preferredItemWidth = 312.dp,
                    itemSpacing = 12.dp,
                    contentPadding = PaddingValues(horizontal = 0.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(184.dp),
                ) { virtualIndex ->
                    val item = items[virtualIndex % realCount]
                    SpotlightCarouselCard(
                        item = item,
                        onClick = { onPlayClip(item.programmeId, item.dateId, item.videoId) },
                        modifier = Modifier
                            .fillMaxSize()
                            .maskClip(MaterialTheme.shapes.large),
                    )
                }
            }
        }
    }
}

@Composable
private fun SpotlightCarouselCard(
    item: SpotlightItem,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier.clickable(onClick = onClick),
    ) {
        PosterImage(
            url = item.coverUrl,
            title = item.programmeName,
            seedKey = item.programmeId,
            cornerRadius = 0.dp,
            aspectRatio = null,
            modifier = Modifier.fillMaxSize(),
        )

        // Dark bottom scrim keeps title metadata readable over bright studio frames.
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    brush = Brush.verticalGradient(
                        0.0f to Color.Black.copy(alpha = 0.25f),
                        0.38f to Color.Transparent,
                        0.68f to Color.Black.copy(alpha = 0.56f),
                        1.0f to Color.Black.copy(alpha = 0.84f),
                    ),
                ),
        )

        Row(
            modifier = Modifier
                .align(Alignment.TopStart)
                .padding(12.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                shape = CircleShape,
                color = MaterialTheme.colorScheme.primary,
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    if (item.isPinned) {
                        Icon(
                            imageVector = Icons.Rounded.PushPin,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onPrimary,
                            modifier = Modifier.size(11.dp),
                        )
                    }
                    Text(
                        text = if (item.isPinned) "置顶 · 最新" else "最新",
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontWeight = FontWeight.SemiBold,
                        ),
                        color = MaterialTheme.colorScheme.onPrimary,
                    )
                }
            }

            if (item.broadcastDate.isNotBlank()) {
                Surface(
                    shape = CircleShape,
                    color = Color.Black.copy(alpha = 0.52f),
                ) {
                    Text(
                        text = item.broadcastDate,
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = Color.White,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                    )
                }
            }
        }

        Surface(
            shape = CircleShape,
            color = Color.Black.copy(alpha = 0.48f),
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(12.dp)
                .size(32.dp),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    imageVector = Icons.Rounded.PlayArrow,
                    contentDescription = "播放最新一期",
                    tint = Color.White,
                    modifier = Modifier.size(20.dp),
                )
            }
        }

        Column(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Text(
                text = item.programmeName,
                style = MaterialTheme.typography.labelMedium.copy(
                    fontWeight = FontWeight.SemiBold,
                ),
                color = Color.White.copy(alpha = 0.86f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = item.title,
                style = MaterialTheme.typography.titleMedium.copy(
                    fontWeight = FontWeight.Bold,
                ),
                color = Color.White,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun SpotlightShimmerRow() {
    LazyRow(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        userScrollEnabled = false,
    ) {
        item {
            ShimmerBox(
                modifier = Modifier
                    .width(304.dp)
                    .height(184.dp),
                cornerRadius = 16.dp,
            )
        }
        item {
            ShimmerBox(
                modifier = Modifier
                    .width(120.dp)
                    .height(184.dp),
                cornerRadius = 16.dp,
            )
        }
    }
}
