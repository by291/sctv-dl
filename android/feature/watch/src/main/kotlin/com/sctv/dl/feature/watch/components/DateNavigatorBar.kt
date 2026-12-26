package com.sctv.dl.feature.watch.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.motion.SctvMotion
import com.sctv.dl.core.model.BroadcastDate

/**
 * Compact broadcast-date stepper pairing adjacent previous/next day buttons with a central pill
 * that opens the 10-year [HistoricalCalendarSheet]. When the active day carries multiple editions,
 * inline `第 1 档 / 第 2 档` pills appear directly beneath the stepper.
 */
@Composable
fun DateNavigatorBar(
    activeCalendarDate: String?,
    activeDateId: String?,
    editionsForActiveDay: List<BroadcastDate>,
    activeEditionNumber: Int,
    canGoPrevious: Boolean,
    canGoNext: Boolean,
    onPreviousClick: () -> Unit,
    onNextClick: () -> Unit,
    onOpenCalendar: () -> Unit,
    onSelectEdition: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            TextButton(
                onClick = onPreviousClick,
                enabled = canGoPrevious,
                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.ChevronLeft,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    text = "上一期",
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                )
            }

            Surface(
                onClick = onOpenCalendar,
                shape = CircleShape,
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
                modifier = Modifier.weight(1f),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.CalendarMonth,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(16.dp),
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    val pillLabel = buildDatePillLabel(
                        isoDate = activeCalendarDate,
                        editionCount = editionsForActiveDay.size,
                        activeEditionNumber = activeEditionNumber,
                    )
                    AnimatedContent(
                        targetState = pillLabel,
                        transitionSpec = {
                            (slideInVertically(animationSpec = tween(durationMillis = 180)) { it / 2 } +
                                fadeIn(animationSpec = tween(durationMillis = 180))) togetherWith
                                (slideOutVertically(animationSpec = tween(durationMillis = 140)) { -it / 2 } +
                                    fadeOut(animationSpec = tween(durationMillis = 140)))
                        },
                        label = "date_pill_transition",
                    ) { label ->
                        Text(
                            text = label,
                            style = MaterialTheme.typography.labelLarge.copy(
                                fontWeight = FontWeight.SemiBold,
                                fontFeatureSettings = "tnum",
                            ),
                            color = MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            TextButton(
                onClick = onNextClick,
                enabled = canGoNext,
                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
            ) {
                Text(
                    text = "下一期",
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                )
                Icon(
                    imageVector = Icons.Rounded.ChevronRight,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
            }
        }

        AnimatedVisibility(
            visible = editionsForActiveDay.size > 1,
            enter = expandVertically(animationSpec = SctvMotion.spatialSpring()) +
                fadeIn(animationSpec = SctvMotion.effectsSpring()),
            exit = shrinkVertically(animationSpec = SctvMotion.spatialSpring()) +
                fadeOut(animationSpec = SctvMotion.effectsSpring()),
        ) {
            Column {
                Spacer(modifier = Modifier.height(8.dp))
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    contentPadding = PaddingValues(horizontal = 4.dp),
                ) {
                    itemsIndexed(
                        items = editionsForActiveDay,
                        key = { _, edition -> edition.id },
                    ) { index, edition ->
                        val isSelected = edition.id == activeDateId
                        FilterChip(
                            selected = isSelected,
                            onClick = { onSelectEdition(edition.id) },
                            label = {
                                Text(
                                    text = "第 ${index + 1} 档",
                                    style = MaterialTheme.typography.labelMedium,
                                )
                            },
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = MaterialTheme.colorScheme.primaryContainer,
                                selectedLabelColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            ),
                        )
                    }
                }
            }
        }
    }
}

private fun buildDatePillLabel(
    isoDate: String?,
    editionCount: Int,
    activeEditionNumber: Int,
): String {
    if (isoDate.isNullOrBlank()) {
        return "选择日期"
    }
    return if (editionCount > 1) {
        "$isoDate · 第 $activeEditionNumber 档"
    } else {
        isoDate
    }
}
