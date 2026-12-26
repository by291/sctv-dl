package com.sctv.dl.feature.home.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.core.model.isWatchCompleted
import com.sctv.dl.core.ui.component.PosterImage
import com.sctv.dl.core.ui.component.SectionHeader
import com.sctv.dl.core.ui.motion.pressScale
import com.sctv.dl.core.ui.theme.SctvTheme
import com.sctv.dl.core.ui.util.formatDurationMs
import com.sctv.dl.core.ui.util.watchProgressFraction

/**
 * Horizontal shelf displaying up to 6 recently watched clips with Material 3 progress bars and
 * unified `>= 95%` completion badges.
 */
@Composable
fun ContinueWatchingRow(
    entries: List<WatchHistoryEntry>,
    onResumeHistory: (WatchHistoryEntry) -> Unit,
    onOpenAllHistory: () -> Unit,
    modifier: Modifier = Modifier
) {
    if (entries.isEmpty()) {
        return
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        SectionHeader(
            title = "继续观看",
            actionLabel = "全部 ›",
            onActionClick = onOpenAllHistory
        )

        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            items(
                items = entries,
                key = { entry -> entry.contentId }
            ) { entry ->
                ContinueWatchingCard(
                    entry = entry,
                    onClick = { onResumeHistory(entry) }
                )
            }
        }
    }
}

@Composable
private fun ContinueWatchingCard(entry: WatchHistoryEntry, onClick: () -> Unit) {
    val displayTitle = entry.title.ifBlank { entry.programmeName }
    val progress = watchProgressFraction(entry.positionMs, entry.durationMs)
    val completed = isWatchCompleted(entry.positionMs, entry.durationMs)
    val badgeText = formatResumeBadge(entry.positionMs, entry.durationMs, completed)
    val subtitle = listOfNotNull(
        entry.programmeName,
        entry.broadcastDate?.takeIf { it.isNotBlank() }
    ).joinToString(" · ")

    val interactionSource = remember { MutableInteractionSource() }

    Column(
        modifier = Modifier
            .width(216.dp)
            .pressScale(interactionSource)
            .clip(MaterialTheme.shapes.medium)
            .clickable(
                interactionSource = interactionSource,
                indication = ripple(),
                onClick = onClick
            )
            .padding(bottom = 4.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(MaterialTheme.shapes.medium)
        ) {
            PosterImage(
                url = entry.coverUrl,
                title = displayTitle,
                seedKey = entry.programmeId,
                cornerRadius = 12.dp,
                aspectRatio = 16f / 9f,
                modifier = Modifier.fillMaxWidth()
            )

            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .height(48.dp)
                    .background(
                        brush = Brush.verticalGradient(
                            colors = listOf(Color.Transparent, Color.Black.copy(alpha = 0.65f))
                        )
                    )
            )

            if (badgeText != null) {
                Surface(
                    shape = RoundedCornerShape(6.dp),
                    color = Color.Black.copy(alpha = 0.68f),
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 8.dp, bottom = 10.dp)
                ) {
                    Text(
                        text = badgeText,
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontFeatureSettings = "tnum"
                        ),
                        color = Color.White,
                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }

            if (progress > 0f) {
                LinearProgressIndicator(
                    progress = { progress },
                    color = if (completed) {
                        SctvTheme.extraColors.statusSuccess
                    } else {
                        MaterialTheme.colorScheme.primary
                    },
                    trackColor = Color.White.copy(alpha = 0.28f),
                    strokeCap = StrokeCap.Butt,
                    gapSize = 0.dp,
                    drawStopIndicator = {},
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(3.dp)
                )
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = displayTitle,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )

            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

private fun formatResumeBadge(positionMs: Long, durationMs: Long, completed: Boolean): String? {
    if (durationMs <= 0L) {
        return null
    }
    if (completed) {
        return "已看完"
    }
    val remainingMs = (durationMs - positionMs.coerceAtLeast(0L)).coerceAtLeast(0L)
    return "剩 ${formatDurationMs(remainingMs)}"
}
