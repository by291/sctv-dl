package com.sctv.dl.feature.watch.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDropDown
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.model.BroadcastDateIndex
import java.time.LocalDate
import java.time.YearMonth

private val WEEKDAY_LABELS = listOf("一", "二", "三", "四", "五", "六", "日")

/**
 * Archive-spanning calendar `ModalBottomSheet` supporting instant year/month dropdown jumps
 * across 10+ years of broadcasts, strict highlighting of [BroadcastDateIndex.availableDates],
 * disabled empty days, and inline `第 1 档 / 第 2 档` edition pills when a day has multiple editions.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun HistoricalCalendarSheet(
    dateIndex: BroadcastDateIndex?,
    activeDateId: String?,
    activeCalendarDate: String?,
    onSelectEdition: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow,
    ) {
        if (dateIndex == null || dateIndex.uniqueDates.isEmpty()) {
            StateMessageView(
                title = "暂无可选择的播出日期",
                icon = Icons.Rounded.CalendarMonth,
                compact = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(bottom = 24.dp),
            )
            return@ModalBottomSheet
        }

        val earliestDate = remember(dateIndex) { LocalDate.parse(dateIndex.earliestDate!!) }
        val latestDate = remember(dateIndex) { LocalDate.parse(dateIndex.latestDate!!) }
        val earliestYearMonth = remember(earliestDate) { YearMonth.from(earliestDate) }
        val latestYearMonth = remember(latestDate) { YearMonth.from(latestDate) }
        val years = remember(earliestDate, latestDate) {
            (earliestDate.year..latestDate.year).toList().reversed()
        }
        val todayIso = remember { LocalDate.now().toString() }

        val initialIsoDate = remember(activeCalendarDate, latestDate) {
            activeCalendarDate?.takeIf { it in dateIndex.availableDates } ?: latestDate.toString()
        }
        var pendingIsoDate by remember(initialIsoDate) { mutableStateOf(initialIsoDate) }
        var displayedYearMonth by remember(initialIsoDate) {
            mutableStateOf(
                YearMonth.from(LocalDate.parse(initialIsoDate))
                    .coerceIn(earliestYearMonth, latestYearMonth),
            )
        }
        var yearMenuExpanded by remember { mutableStateOf(false) }
        var monthMenuExpanded by remember { mutableStateOf(false) }

        val pendingEditions = dateIndex.editionsFor(pendingIsoDate)

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 20.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column {
                    Text(
                        text = "选择播出日期",
                        style = MaterialTheme.typography.titleMedium.copy(
                            fontWeight = FontWeight.Bold,
                        ),
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = "${dateIndex.earliestDate} 至 ${dateIndex.latestDate} · 共 ${dateIndex.uniqueDates.size} 天",
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontFeatureSettings = "tnum",
                        ),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                TextButton(
                    onClick = {
                        val latestIso = dateIndex.latestDate ?: return@TextButton
                        val editions = dateIndex.editionsFor(latestIso)
                        if (editions.size > 1) {
                            pendingIsoDate = latestIso
                            displayedYearMonth = latestYearMonth
                        } else {
                            editions.firstOrNull()?.let { onSelectEdition(it.id) }
                        }
                    },
                ) {
                    Text(
                        text = "最新一期",
                        style = MaterialTheme.typography.labelLarge,
                    )
                }
            }

            Spacer(modifier = Modifier.height(14.dp))

            // Instant year/month dropdown bar eliminates tedious month-by-month scrolling.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                IconButton(
                    onClick = {
                        displayedYearMonth = displayedYearMonth
                            .minusMonths(1)
                            .coerceIn(earliestYearMonth, latestYearMonth)
                    },
                    enabled = displayedYearMonth.isAfter(earliestYearMonth),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ChevronLeft,
                        contentDescription = "上个月",
                    )
                }

                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box {
                        DropdownPillButton(
                            label = "${displayedYearMonth.year}年",
                            onClick = { yearMenuExpanded = true },
                        )
                        DropdownMenu(
                            expanded = yearMenuExpanded,
                            onDismissRequest = { yearMenuExpanded = false },
                        ) {
                            years.forEach { year ->
                                val selected = year == displayedYearMonth.year
                                DropdownMenuItem(
                                    text = {
                                        Text(
                                            text = "${year}年",
                                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                                            color = if (selected) {
                                                MaterialTheme.colorScheme.primary
                                            } else {
                                                MaterialTheme.colorScheme.onSurface
                                            },
                                        )
                                    },
                                    onClick = {
                                        yearMenuExpanded = false
                                        displayedYearMonth = YearMonth.of(year, displayedYearMonth.monthValue)
                                            .coerceIn(earliestYearMonth, latestYearMonth)
                                    },
                                )
                            }
                        }
                    }

                    Box {
                        DropdownPillButton(
                            label = "${displayedYearMonth.monthValue}月",
                            onClick = { monthMenuExpanded = true },
                        )
                        DropdownMenu(
                            expanded = monthMenuExpanded,
                            onDismissRequest = { monthMenuExpanded = false },
                        ) {
                            (1..12).forEach { month ->
                                val candidate = YearMonth.of(displayedYearMonth.year, month)
                                val enabled = !candidate.isBefore(earliestYearMonth) &&
                                    !candidate.isAfter(latestYearMonth)
                                val selected = month == displayedYearMonth.monthValue
                                DropdownMenuItem(
                                    enabled = enabled,
                                    text = {
                                        Text(
                                            text = "${month}月",
                                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                                            color = when {
                                                !enabled -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.35f)
                                                selected -> MaterialTheme.colorScheme.primary
                                                else -> MaterialTheme.colorScheme.onSurface
                                            },
                                        )
                                    },
                                    onClick = {
                                        monthMenuExpanded = false
                                        displayedYearMonth = candidate
                                    },
                                )
                            }
                        }
                    }
                }

                IconButton(
                    onClick = {
                        displayedYearMonth = displayedYearMonth
                            .plusMonths(1)
                            .coerceIn(earliestYearMonth, latestYearMonth)
                    },
                    enabled = displayedYearMonth.isBefore(latestYearMonth),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ChevronRight,
                        contentDescription = "下个月",
                    )
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // Weekday labels (ISO Monday-first).
            Row(modifier = Modifier.fillMaxWidth()) {
                WEEKDAY_LABELS.forEach { dayLabel ->
                    Text(
                        text = dayLabel,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.weight(1f),
                    )
                }
            }

            Spacer(modifier = Modifier.height(6.dp))

            MonthCalendarGrid(
                yearMonth = displayedYearMonth,
                dateIndex = dateIndex,
                selectedIsoDate = pendingIsoDate,
                todayIsoDate = todayIso,
                onDayClick = { isoDate ->
                    val editions = dateIndex.editionsFor(isoDate)
                    if (editions.isEmpty()) {
                        return@MonthCalendarGrid
                    }
                    // Keep the sheet open for multi-edition days so users pick the exact edition inline.
                    if (editions.size > 1) {
                        pendingIsoDate = isoDate
                    } else {
                        onSelectEdition(editions.first().id)
                    }
                },
            )

            if (pendingEditions.size > 1) {
                Spacer(modifier = Modifier.height(12.dp))
                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                Spacer(modifier = Modifier.height(12.dp))
                Text(
                    text = "$pendingIsoDate 共 ${pendingEditions.size} 档播出",
                    style = MaterialTheme.typography.labelMedium.copy(
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                    ),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(modifier = Modifier.height(8.dp))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    pendingEditions.forEachIndexed { index, edition ->
                        val isActiveEdition = edition.id == activeDateId
                        FilterChip(
                            selected = isActiveEdition,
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

@Composable
private fun DropdownPillButton(
    label: String,
    onClick: () -> Unit,
) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(10.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
    ) {
        Row(
            modifier = Modifier.padding(start = 12.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge.copy(
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                ),
                color = MaterialTheme.colorScheme.onSurface,
            )
            Icon(
                imageVector = Icons.Rounded.ArrowDropDown,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
private fun MonthCalendarGrid(
    yearMonth: YearMonth,
    dateIndex: BroadcastDateIndex,
    selectedIsoDate: String,
    todayIsoDate: String,
    onDayClick: (String) -> Unit,
) {
    val firstDay = yearMonth.atDay(1)
    val leadingEmptyCells = firstDay.dayOfWeek.value - 1
    val totalDays = yearMonth.lengthOfMonth()
    val totalCells = ((leadingEmptyCells + totalDays + 6) / 7) * 7
    val rows = totalCells / 7

    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (row in 0 until rows) {
            Row(modifier = Modifier.fillMaxWidth()) {
                for (column in 0 until 7) {
                    val cellIndex = row * 7 + column
                    val dayOfMonth = cellIndex - leadingEmptyCells + 1
                    if (dayOfMonth !in 1..totalDays) {
                        Spacer(modifier = Modifier.weight(1f).aspectRatio(1f))
                    } else {
                        val isoDate = yearMonth.atDay(dayOfMonth).toString()
                        val editionCount = dateIndex.editionsFor(isoDate).size
                        val isAvailable = editionCount > 0
                        val isSelected = isoDate == selectedIsoDate
                        val isToday = isoDate == todayIsoDate

                        CalendarDayCell(
                            dayNumber = dayOfMonth,
                            isAvailable = isAvailable,
                            isSelected = isSelected,
                            isToday = isToday,
                            hasMultipleEditions = editionCount > 1,
                            onClick = { onDayClick(isoDate) },
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarDayCell(
    dayNumber: Int,
    isAvailable: Boolean,
    isSelected: Boolean,
    isToday: Boolean,
    hasMultipleEditions: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val backgroundColor = when {
        isSelected -> MaterialTheme.colorScheme.primary
        isToday && isAvailable -> MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.6f)
        else -> MaterialTheme.colorScheme.surfaceContainerLow
    }
    val textColor = when {
        isSelected -> MaterialTheme.colorScheme.onPrimary
        isAvailable -> MaterialTheme.colorScheme.onSurface
        else -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.25f)
    }

    Box(
        modifier = modifier
            .aspectRatio(1f)
            .padding(2.dp)
            .clip(CircleShape)
            .background(backgroundColor)
            .then(
                if (isAvailable) {
                    Modifier.clickable(onClick = onClick)
                } else {
                    Modifier
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = dayNumber.toString(),
                style = MaterialTheme.typography.bodyMedium.copy(
                    fontWeight = if (isSelected || isAvailable) FontWeight.SemiBold else FontWeight.Normal,
                    fontFeatureSettings = "tnum",
                ),
                color = textColor,
            )
            if (hasMultipleEditions) {
                Spacer(modifier = Modifier.height(1.dp))
                Box(
                    modifier = Modifier
                        .size(4.dp)
                        .clip(CircleShape)
                        .background(
                            if (isSelected) {
                                MaterialTheme.colorScheme.onPrimary
                            } else {
                                MaterialTheme.colorScheme.primary
                            },
                        ),
                )
            }
        }
    }
}

private fun YearMonth.coerceIn(min: YearMonth, max: YearMonth): YearMonth = when {
    this.isBefore(min) -> min
    this.isAfter(max) -> max
    else -> this
}
