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
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.BroadcastDateIndex
import com.sctv.dl.core.ui.component.EditionChipsRow
import com.sctv.dl.core.ui.component.StateMessageView
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.launch

private val WEEKDAY_LABELS = listOf("一", "二", "三", "四", "五", "六", "日")
private const val CALENDAR_FIXED_ROWS = 6
private const val CALENDAR_COLUMNS = 7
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

@Immutable
private data class CalendarDayCellModel(
    val dayNumber: Int,
    val isoDate: String,
    val editionCount: Int,
)

/**
 * Archive-spanning historical calendar `ModalBottomSheet` supporting 3-level drill-down
 * (`DAY` -> `MONTH` -> `YEAR`) inside a fixed `314dp` body height so switching months or views
 * never shifts sheet height.
 *
 * The Day view uses Compose Foundation [HorizontalPager] across the full `earliestYearMonth..latestYearMonth`
 * archive range so users can swipe smoothly left/right between months with real finger tracking,
 * while keeping the exact Monday-first visual grid, multi-edition 4dp dot indicator, and inline
 * `第 N 档` chip bar.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HistoricalCalendarSheet(
    dateIndex: BroadcastDateIndex?,
    activeDateId: String?,
    activeCalendarDate: String?,
    onSelectEdition: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberBottomSheetState(
        initialValue = SheetValue.Hidden,
        enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded),
    )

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

        HistoricalCalendarContent(
            dateIndex = dateIndex,
            activeDateId = activeDateId,
            activeCalendarDate = activeCalendarDate,
            onSelectEdition = onSelectEdition,
        )
    }
}

@Composable
private fun HistoricalCalendarContent(
    dateIndex: BroadcastDateIndex,
    activeDateId: String?,
    activeCalendarDate: String?,
    onSelectEdition: (String) -> Unit,
) {
    val coroutineScope = rememberCoroutineScope()
    val earliestDate = remember(dateIndex) { LocalDate.parse(dateIndex.earliestDate!!) }
    val latestDate = remember(dateIndex) { LocalDate.parse(dateIndex.latestDate!!) }
    val earliestYearMonth = remember(earliestDate) { YearMonth.from(earliestDate) }
    val latestYearMonth = remember(latestDate) { YearMonth.from(latestDate) }
    val earliestYear = earliestDate.year
    val latestYear = latestDate.year

    val totalMonthPages = remember(earliestYearMonth, latestYearMonth) {
        (ChronoUnit.MONTHS.between(earliestYearMonth, latestYearMonth).toInt() + 1)
            .coerceAtLeast(1)
    }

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
    val initialYearMonth = remember(initialIsoDate, earliestYearMonth, latestYearMonth) {
        YearMonth.from(LocalDate.parse(initialIsoDate))
            .coerceIn(earliestYearMonth, latestYearMonth)
    }

    val monthIndexOf: (YearMonth) -> Int = { target ->
        ChronoUnit.MONTHS.between(earliestYearMonth, target)
            .toInt()
            .coerceIn(0, totalMonthPages - 1)
    }
    val yearMonthAt: (Int) -> YearMonth = { page ->
        earliestYearMonth.plusMonths(page.toLong())
    }

    val pagerState = rememberPagerState(
        initialPage = monthIndexOf(initialYearMonth),
        pageCount = { totalMonthPages },
    )
    val displayedYearMonth = yearMonthAt(pagerState.currentPage)

    var pendingIsoDate by remember(initialIsoDate) { mutableStateOf(initialIsoDate) }
    var viewMode by remember { mutableStateOf(CalendarViewMode.DAY) }
    var browsedYear by remember(initialYearMonth) { mutableIntStateOf(initialYearMonth.year) }
    var yearPageStart by remember(earliestYear, latestYear, initialYearMonth) {
        mutableIntStateOf(
            computeYearPageStart(
                targetYear = initialYearMonth.year,
                earliestYear = earliestYear,
                latestYear = latestYear,
            ),
        )
    }

    // Keep drill-down year synced as the user swipes months in Day view.
    LaunchedEffect(displayedYearMonth, viewMode) {
        if (viewMode == CalendarViewMode.DAY) {
            browsedYear = displayedYearMonth.year
        }
    }

    val pendingEditions = dateIndex.editionsFor(pendingIsoDate)
    val yearPageEnd = minOf(yearPageStart + YEAR_PAGE_SIZE - 1, latestYear)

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
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                color = MaterialTheme.colorScheme.onSurface,
            )

            TextButton(
                onClick = {
                    viewMode = CalendarViewMode.DAY
                    val latestIso = dateIndex.latestDate ?: return@TextButton
                    val editions = dateIndex.editionsFor(latestIso)
                    if (editions.size > 1) {
                        pendingIsoDate = latestIso
                        browsedYear = latestYear
                        coroutineScope.launch {
                            pagerState.animateScrollToPage(totalMonthPages - 1)
                        }
                    } else {
                        editions.firstOrNull()?.let { onSelectEdition(it.id) }
                    }
                },
            ) {
                Text(text = "最新一期", style = MaterialTheme.typography.labelLarge)
            }
        }

        Spacer(modifier = Modifier.height(6.dp))

        CalendarNavigationHeader(
            viewMode = viewMode,
            displayedYearMonth = displayedYearMonth,
            browsedYear = browsedYear,
            yearPageStart = yearPageStart,
            yearPageEnd = yearPageEnd,
            canGoPrev = when (viewMode) {
                CalendarViewMode.DAY -> pagerState.currentPage > 0
                CalendarViewMode.MONTH -> browsedYear > earliestYear
                CalendarViewMode.YEAR -> yearPageStart > earliestYear
            },
            canGoNext = when (viewMode) {
                CalendarViewMode.DAY -> pagerState.currentPage < totalMonthPages - 1
                CalendarViewMode.MONTH -> browsedYear < latestYear
                CalendarViewMode.YEAR -> yearPageEnd < latestYear
            },
            onPrevClick = {
                when (viewMode) {
                    CalendarViewMode.DAY -> {
                        val target = (pagerState.currentPage - 1).coerceAtLeast(0)
                        coroutineScope.launch { pagerState.animateScrollToPage(target) }
                    }

                    CalendarViewMode.MONTH -> {
                        browsedYear = (browsedYear - 1).coerceAtLeast(earliestYear)
                    }

                    CalendarViewMode.YEAR -> {
                        yearPageStart = (yearPageStart - YEAR_PAGE_SIZE).coerceAtLeast(earliestYear)
                    }
                }
            },
            onNextClick = {
                when (viewMode) {
                    CalendarViewMode.DAY -> {
                        val target = (pagerState.currentPage + 1).coerceAtMost(totalMonthPages - 1)
                        coroutineScope.launch { pagerState.animateScrollToPage(target) }
                    }

                    CalendarViewMode.MONTH -> {
                        browsedYear = (browsedYear + 1).coerceAtMost(latestYear)
                    }

                    CalendarViewMode.YEAR -> {
                        yearPageStart = computeYearPageStart(
                            targetYear = (yearPageStart + YEAR_PAGE_SIZE).coerceAtMost(latestYear),
                            earliestYear = earliestYear,
                            latestYear = latestYear,
                        )
                    }
                }
            },
            onDrillUpClick = {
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
        )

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
                        fadeIn(tween(durationMillis = 150, easing = LinearOutSlowInEasing)) +
                            scaleIn(
                                initialScale = 0.97f,
                                animationSpec = tween(durationMillis = 150, easing = LinearOutSlowInEasing),
                            )
                        ) togetherWith fadeOut(
                        animationSpec = tween(durationMillis = 100, easing = FastOutLinearInEasing),
                    )
                },
                label = "calendar_dimension_transition",
            ) { mode ->
                when (mode) {
                    CalendarViewMode.DAY -> {
                        SwipeableDayViewContent(
                            pagerState = pagerState,
                            yearMonthAt = yearMonthAt,
                            dateIndex = dateIndex,
                            selectedIsoDate = pendingIsoDate,
                            todayIsoDate = todayIso,
                            onDayClick = { isoDate ->
                                val editions = dateIndex.editionsFor(isoDate)
                                if (editions.size > 1) {
                                    // Keep the sheet open so users pick the exact edition inline.
                                    pendingIsoDate = isoDate
                                } else {
                                    editions.firstOrNull()?.let { onSelectEdition(it.id) }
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
                                val targetPage = monthIndexOf(YearMonth.of(browsedYear, month))
                                coroutineScope.launch { pagerState.scrollToPage(targetPage) }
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
            EditionChipsRow(
                editions = pendingEditions,
                activeDateId = activeDateId,
                onSelectEdition = onSelectEdition,
            )
        }
    }
}

@Composable
private fun CalendarNavigationHeader(
    viewMode: CalendarViewMode,
    displayedYearMonth: YearMonth,
    browsedYear: Int,
    yearPageStart: Int,
    yearPageEnd: Int,
    canGoPrev: Boolean,
    canGoNext: Boolean,
    onPrevClick: () -> Unit,
    onNextClick: () -> Unit,
    onDrillUpClick: () -> Unit,
) {
    val headerTitle = when (viewMode) {
        CalendarViewMode.DAY -> "${displayedYearMonth.year}年${displayedYearMonth.monthValue}月"
        CalendarViewMode.MONTH -> "${browsedYear}年"
        CalendarViewMode.YEAR -> if (yearPageStart == yearPageEnd) {
            "${yearPageStart}年"
        } else {
            "${yearPageStart}年 - ${yearPageEnd}年"
        }
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        IconButton(onClick = onPrevClick, enabled = canGoPrev) {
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
                onClick = onDrillUpClick,
                shape = RoundedCornerShape(8.dp),
                color = Color.Transparent,
            ) {
                Row(
                    modifier = Modifier.padding(start = 12.dp, end = 8.dp, top = 7.dp, bottom = 7.dp),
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

        IconButton(onClick = onNextClick, enabled = canGoNext) {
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
}

@Composable
private fun SwipeableDayViewContent(
    pagerState: PagerState,
    yearMonthAt: (Int) -> YearMonth,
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

        HorizontalPager(
            state = pagerState,
            beyondViewportPageCount = 1,
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
        ) { page ->
            val pageMonth = yearMonthAt(page)
            MonthCalendarGrid(
                yearMonth = pageMonth,
                dateIndex = dateIndex,
                selectedIsoDate = selectedIsoDate,
                todayIsoDate = todayIsoDate,
                onDayClick = onDayClick,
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
    // Cache the 42 day cells per (yearMonth, dateIndex) so horizontal swipe frames do zero
    // LocalDate/ISO-string allocations during drag.
    val cells = remember(yearMonth, dateIndex) {
        val leadingEmptyCells = yearMonth.atDay(1).dayOfWeek.value - 1
        val totalDays = yearMonth.lengthOfMonth()
        List(CALENDAR_FIXED_ROWS * CALENDAR_COLUMNS) { cellIndex ->
            val dayOfMonth = cellIndex - leadingEmptyCells + 1
            if (dayOfMonth !in 1..totalDays) {
                null
            } else {
                val isoDate = yearMonth.atDay(dayOfMonth).toString()
                CalendarDayCellModel(
                    dayNumber = dayOfMonth,
                    isoDate = isoDate,
                    editionCount = dateIndex.editionsFor(isoDate).size,
                )
            }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(CALENDAR_DAY_ROW_SPACING)) {
        for (row in 0 until CALENDAR_FIXED_ROWS) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(CALENDAR_DAY_ROW_HEIGHT),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                for (column in 0 until CALENDAR_COLUMNS) {
                    val cell = cells[row * CALENDAR_COLUMNS + column]
                    if (cell == null) {
                        Spacer(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                        )
                    } else {
                        CalendarDayCell(
                            dayNumber = cell.dayNumber,
                            isAvailable = cell.editionCount > 0,
                            isSelected = cell.isoDate == selectedIsoDate,
                            isToday = cell.isoDate == todayIsoDate,
                            hasMultipleEditions = cell.editionCount > 1,
                            onClick = { onDayClick(cell.isoDate) },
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

    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        Box(
            modifier = Modifier
                .size(40.dp)
                .clip(CircleShape)
                .background(backgroundColor)
                .then(if (isAvailable) Modifier.clickable(onClick = onClick) else Modifier),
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

@Composable
private fun MonthGridView(
    year: Int,
    selectedYearMonth: YearMonth,
    availableYearMonths: Set<YearMonth>,
    onSelectMonth: (Int) -> Unit,
) {
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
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
                        DrillDownGridCell(
                            label = "${month}月",
                            isSelected = year == selectedYearMonth.year &&
                                month == selectedYearMonth.monthValue,
                            isAvailable = candidate in availableYearMonths,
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
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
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
                            Spacer(modifier = Modifier.weight(1f).height(48.dp))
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
