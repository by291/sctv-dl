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
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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

/**
 * Horizontal spotlight carousel highlighting up to 4 latest broadcast editions
 * (pinned programmes first, filled with top catalogue programmes to match Web behavior).
 *
 * Uses a snapping [HorizontalPager] with a right-edge next-card peek when multiple slides
 * exist and full-width presentation for a single slide, preventing squished typography or
 * badge collisions while keeping slide 0 anchored to the highest-priority programme.
 */
@Composable
fun LatestSpotlightCarousel(
    items: List<SpotlightItem>,
    isLoading: Boolean,
    onPlayClip: (programmeId: String, dateId: String, videoId: String) -> Unit,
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
                    .height(196.dp)
                    .clip(MaterialTheme.shapes.large),
            )
        } else {
            val pagerState = rememberPagerState(initialPage = 0) { items.size }
            val leadingId = items.firstOrNull()?.programmeId

            // Snap back to slide 0 whenever the highest-priority (e.g. newly pinned) slide changes.
            LaunchedEffect(leadingId) {
                if (pagerState.currentPage != 0) {
                    pagerState.scrollToPage(0)
                }
            }

            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                HorizontalPager(
                    state = pagerState,
                    contentPadding = PaddingValues(end = 28.dp),
                    pageSpacing = 12.dp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(196.dp),
                ) { index ->
                    val item = items[index]
                    SpotlightCarouselCard(
                        item = item,
                        onClick = { onPlayClip(item.programmeId, item.dateId, item.videoId) },
                        modifier = Modifier
                            .fillMaxSize()
                            .clip(MaterialTheme.shapes.large),
                    )
                }

                // Compact page indicator dots showing active spotlight position.
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    repeat(items.size) { index ->
                        val isSelected = index == pagerState.currentPage
                        Box(
                            modifier = Modifier
                                .height(6.dp)
                                .width(if (isSelected) 18.dp else 6.dp)
                                .clip(CircleShape)
                                .background(
                                    color = if (isSelected) {
                                        MaterialTheme.colorScheme.primary
                                    } else {
                                        MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.28f)
                                    },
                                ),
                        )
                    }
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
