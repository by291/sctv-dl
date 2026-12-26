package com.sctv.dl.feature.watch.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.KeyboardArrowDown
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.designsystem.component.StateMessageView
import com.sctv.dl.core.model.BroadcastDateIndex
import java.time.LocalDate
import java.time.YearMonth

private val WEEKDAY_LABELS = listOf("一", "二", "三", "四", "五", "六", "日")
private const val CALENDAR_FIXED_ROWS = 6
private const val YEAR_PAGE_SIZE = 12
private val CALENDAR_BODY_HEIGHT = 314.dp
private val CALENDAR_WEEKDAY_ROW_HEIGHT = 22.dp
private val CALENDAR_DAY_ROW_HEIGHT = 44.dp
private val CALENDAR_DAY_ROW_SPACING = 4.dp

private enum class CalendarViewMode {
    DAY,
    MONTH,
    YEAR,
}

/**
 * Archive-spanning calendar `ModalBottomSheet` mirroring Web's multi-view drill-down
 * (`DAY` -> `MONTH` -> `YEAR`) inside a fixed-height body so switching months or view
 * dimensions never shifts sheet height.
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
        val earliestYear = earliestDate.year
        val latestYear = latestDate.year
        val availableYearMonths = remember(dateIndex) {
            dateIndex.uniqueDates.mapTo(HashSet()) { iso ->
                YearMonth.of(iso.substring(0, 4).toInt(), iso.substring(5, 7).toInt())
            }
        }
        val availableYears = remember(availableYearMonths) {
            availableYearMonths.mapTo(HashSet()) { it.year }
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
        var viewMode by remember { mutableStateOf(CalendarViewMode.DAY) }
        var browsedYear by remember(initialIsoDate) { mutableIntStateOf(displayedYearMonth.year) }
        var yearPageStart by remember(earliestYear, latestYear, initialIsoDate) {
            mutableIntStateOf(
                computeYearPageStart(
                    targetYear = displayedYearMonth.year,
                    earliestYear = earliestYear,
                    latestYear = latestYear,
                ),
            )
        }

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
                Text(
                    text = "选择播出日期",
                    style = MaterialTheme.typography.titleMedium.copy(
                        fontWeight = FontWeight.Bold,
                    ),
                    color = MaterialTheme.colorScheme.onSurface,
                )

                TextButton(
                    onClick = {
                        viewMode = CalendarViewMode.DAY
                        val latestIso = dateIndex.latestDate ?: return@TextButton
                        val editions = dateIndex.editionsFor(latestIso)
                        if (editions.size > 1) {
                            pendingIsoDate = latestIso
                            displayedYearMonth = latestYearMonth
                            browsedYear = latestYear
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

            Spacer(modifier = Modifier.height(6.dp))

            val yearPageEnd = minOf(yearPageStart + YEAR_PAGE_SIZE - 1, latestYear)
            val canGoPrev = when (viewMode) {
                CalendarViewMode.DAY -> displayedYearMonth.isAfter(earliestYearMonth)
                CalendarViewMode.MONTH -> browsedYear > earliestYear
                CalendarViewMode.YEAR -> yearPageStart > earliestYear
            }
            val canGoNext = when (viewMode) {
                CalendarViewMode.DAY -> displayedYearMonth.isBefore(latestYearMonth)
                CalendarViewMode.MONTH -> browsedYear < latestYear
                CalendarViewMode.YEAR -> yearPageEnd < latestYear
            }
            val headerTitle = when (viewMode) {
                CalendarViewMode.DAY -> "${displayedYearMonth.year}年${displayedYearMonth.monthValue}月"
                CalendarViewMode.MONTH -> "${browsedYear}年"
                CalendarViewMode.YEAR -> if (yearPageStart == yearPageEnd) {
                    "${yearPageStart}年"
                } else {
                    "${yearPageStart}年 - ${yearPageEnd}年"
                }
            }

            // Dimension-aware navigation header matching Web's `< [title ▾] >` bar.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                IconButton(
                    onClick = {
                        when (viewMode) {
                            CalendarViewMode.DAY -> {
                                displayedYearMonth = displayedYearMonth
                                    .minusMonths(1)
                                    .coerceIn(earliestYearMonth, latestYearMonth)
                                browsedYear = displayedYearMonth.year
                            }

                            CalendarViewMode.MONTH -> {
                                browsedYear = (browsedYear - 1).coerceAtLeast(earliestYear)
                            }

                            CalendarViewMode.YEAR -> {
                                yearPageStart = (yearPageStart - YEAR_PAGE_SIZE)
                                    .coerceAtLeast(earliestYear)
                            }
                        }
                    },
                    enabled = canGoPrev,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ChevronLeft,
                        contentDescription = when (viewMode) {
                            CalendarViewMode.DAY -> "上个月"
                            CalendarViewMode.MONTH -> "上一年"
                            CalendarViewMode.YEAR -> "上一页年份"
                        },
                    )
                }

                if (viewMode == CalendarViewMode.YEAR) {
                    Text(
                        text = headerTitle,
                        style = MaterialTheme.typography.titleSmall.copy(
                            fontWeight = FontWeight.SemiBold,
                            fontFeatureSettings = "tnum",
                        ),
                        color = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                } else {
                    Surface(
                        onClick = {
                            when (viewMode) {
                                CalendarViewMode.DAY -> {
                                    browsedYear = displayedYearMonth.year
                                    viewMode = CalendarViewMode.MONTH
                                }

                                CalendarViewMode.MONTH -> {
                                    yearPageStart = computeYearPageStart(
                                        targetYear = browsedYear,
                                        earliestYear = earliestYear,
                                        latestYear = latestYear,
                                    )
                                    viewMode = CalendarViewMode.YEAR
                                }

                                CalendarViewMode.YEAR -> Unit
                            }
                        },
                        shape = RoundedCornerShape(8.dp),
                        color = Color.Transparent,
                    ) {
                        Row(
                            modifier = Modifier.padding(
                                start = 12.dp,
                                end = 8.dp,
                                top = 7.dp,
                                bottom = 7.dp,
                            ),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            Text(
                                text = headerTitle,
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold,
                                    fontFeatureSettings = "tnum",
                                ),
                                color = MaterialTheme.colorScheme.onSurface,
                            )
                            Icon(
                                imageVector = Icons.Rounded.KeyboardArrowDown,
                                contentDescription = if (viewMode == CalendarViewMode.DAY) {
                                    "切换月份视图"
                                } else {
                                    "切换年份视图"
                                },
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    }
                }

                IconButton(
                    onClick = {
                        when (viewMode) {
                            CalendarViewMode.DAY -> {
                                displayedYearMonth = displayedYearMonth
                                    .plusMonths(1)
                                    .coerceIn(earliestYearMonth, latestYearMonth)
                                browsedYear = displayedYearMonth.year
                            }

                            CalendarViewMode.MONTH -> {
                                browsedYear = (browsedYear + 1).coerceAtMost(latestYear)
                            }

                            CalendarViewMode.YEAR -> {
                                yearPageStart = computeYearPageStart(
                                    targetYear = (yearPageStart + YEAR_PAGE_SIZE)
                                        .coerceAtMost(latestYear),
                                    earliestYear = earliestYear,
                                    latestYear = latestYear,
                                )
                            }
                        }
                    },
                    enabled = canGoNext,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ChevronRight,
                        contentDescription = when (viewMode) {
                            CalendarViewMode.DAY -> "下个月"
                            CalendarViewMode.MONTH -> "下一年"
                            CalendarViewMode.YEAR -> "下一页年份"
                        },
                    )
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f))

            Spacer(modifier = Modifier.height(10.dp))

            // Fixed-height body guarantees identical sheet height across 4/5/6-week months
            // and smooth zero-jump transitions between Day, Month, and Year views.
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(CALENDAR_BODY_HEIGHT),
            ) {
                AnimatedContent(
                    targetState = viewMode,
                    transitionSpec = {
                        (
                            fadeIn(
                                animationSpec = tween(
                                    durationMillis = 150,
                                    easing = LinearOutSlowInEasing,
                                ),
                            ) + scaleIn(
                                initialScale = 0.97f,
                                animationSpec = tween(
                                    durationMillis = 150,
                                    easing = LinearOutSlowInEasing,
                                ),
                            )
                            ) togetherWith fadeOut(
                            animationSpec = tween(
                                durationMillis = 100,
                                easing = FastOutLinearInEasing,
                            ),
                        )
                    },
                    label = "calendar_dimension_transition",
                ) { mode ->
                    when (mode) {
                        CalendarViewMode.DAY -> {
                            DayViewContent(
                                yearMonth = displayedYearMonth,
                                dateIndex = dateIndex,
                                selectedIsoDate = pendingIsoDate,
                                todayIsoDate = todayIso,
                                onDayClick = { isoDate ->
                                    val editions = dateIndex.editionsFor(isoDate)
                                    if (editions.isEmpty()) {
                                        return@DayViewContent
                                    }
                                    // Keep the sheet open for multi-edition days so users pick the exact edition inline.
                                    if (editions.size > 1) {
                                        pendingIsoDate = isoDate
                                    } else {
                                        onSelectEdition(editions.first().id)
                                    }
                                },
                            )
                        }

                        CalendarViewMode.MONTH -> {
                            MonthGridView(
                                year = browsedYear,
                                selectedYearMonth = displayedYearMonth,
                                availableYearMonths = availableYearMonths,
                                onSelectMonth = { month ->
                                    displayedYearMonth = YearMonth.of(browsedYear, month)
                                    viewMode = CalendarViewMode.DAY
                                },
                            )
                        }

                        CalendarViewMode.YEAR -> {
                            YearGridView(
                                pageStartYear = yearPageStart,
                                pageEndYear = yearPageEnd,
                                selectedYear = browsedYear,
                                availableYears = availableYears,
                                onSelectYear = { year ->
                                    browsedYear = year
                                    viewMode = CalendarViewMode.MONTH
                                },
                            )
                        }
                    }
                }
            }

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
private fun DayViewContent(
    yearMonth: YearMonth,
    dateIndex: BroadcastDateIndex,
    selectedIsoDate: String,
    todayIsoDate: String,
    onDayClick: (String) -> Unit,
) {
    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(CALENDAR_WEEKDAY_ROW_HEIGHT),
            verticalAlignment = Alignment.CenterVertically,
        ) {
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

        Spacer(modifier = Modifier.height(8.dp))

        MonthCalendarGrid(
            yearMonth = yearMonth,
            dateIndex = dateIndex,
            selectedIsoDate = selectedIsoDate,
            todayIsoDate = todayIsoDate,
            onDayClick = onDayClick,
        )
    }
}

@Composable
private fun MonthGridView(
    year: Int,
    selectedYearMonth: YearMonth,
    availableYearMonths: Set<YearMonth>,
    onSelectMonth: (Int) -> Unit,
) {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            for (row in 0 until 4) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    for (column in 0 until 3) {
                        val month = row * 3 + column + 1
                        val candidate = YearMonth.of(year, month)
                        val isAvailable = candidate in availableYearMonths
                        val isSelected = year == selectedYearMonth.year &&
                            month == selectedYearMonth.monthValue

                        DrillDownGridCell(
                            label = "${month}月",
                            isSelected = isSelected,
                            isAvailable = isAvailable,
                            onClick = { onSelectMonth(month) },
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun YearGridView(
    pageStartYear: Int,
    pageEndYear: Int,
    selectedYear: Int,
    availableYears: Set<Int>,
    onSelectYear: (Int) -> Unit,
) {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            for (row in 0 until 4) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    for (column in 0 until 3) {
                        val year = pageStartYear + row * 3 + column
                        if (year > pageEndYear) {
                            Spacer(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(48.dp),
                            )
                        } else {
                            DrillDownGridCell(
                                label = "${year}年",
                                isSelected = year == selectedYear,
                                isAvailable = year in availableYears,
                                onClick = { onSelectYear(year) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DrillDownGridCell(
    label: String,
    isSelected: Boolean,
    isAvailable: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Surface(
        onClick = onClick,
        enabled = isAvailable,
        shape = RoundedCornerShape(10.dp),
        color = if (isSelected) MaterialTheme.colorScheme.primary else Color.Transparent,
        modifier = modifier.height(48.dp),
    ) {
        Box(contentAlignment = Alignment.Center) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium.copy(
                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                    fontFeatureSettings = "tnum",
                ),
                color = when {
                    isSelected -> MaterialTheme.colorScheme.onPrimary
                    isAvailable -> MaterialTheme.colorScheme.onSurface
                    else -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.25f)
                },
                maxLines = 1,
                softWrap = false,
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

    Column(verticalArrangement = Arrangement.spacedBy(CALENDAR_DAY_ROW_SPACING)) {
        for (row in 0 until CALENDAR_FIXED_ROWS) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(CALENDAR_DAY_ROW_HEIGHT),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                for (column in 0 until 7) {
                    val cellIndex = row * 7 + column
                    val dayOfMonth = cellIndex - leadingEmptyCells + 1
                    if (dayOfMonth !in 1..totalDays) {
                        Spacer(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                        )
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
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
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
        else -> Color.Transparent
    }
    val textColor = when {
        isSelected -> MaterialTheme.colorScheme.onPrimary
        isAvailable -> MaterialTheme.colorScheme.onSurface
        else -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.25f)
    }

    Box(
        modifier = modifier,
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(40.dp)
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
}

private fun computeYearPageStart(
    targetYear: Int,
    earliestYear: Int,
    latestYear: Int,
): Int {
    if (latestYear - earliestYear + 1 <= YEAR_PAGE_SIZE) {
        return earliestYear
    }
    val offsetFromLatest = (latestYear - targetYear).coerceAtLeast(0)
    val pageIndexFromLatest = offsetFromLatest / YEAR_PAGE_SIZE
    val pageEnd = latestYear - pageIndexFromLatest * YEAR_PAGE_SIZE
    return (pageEnd - YEAR_PAGE_SIZE + 1).coerceAtLeast(earliestYear)
}

private fun YearMonth.coerceIn(min: YearMonth, max: YearMonth): YearMonth = when {
    this.isBefore(min) -> min
    this.isAfter(max) -> max
    else -> this
}
