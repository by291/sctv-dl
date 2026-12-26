import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Selected broadcast date and edition returned from [showHistoricalCalendarSheet].
@immutable
final class HistoricalCalendarSelection {
  /// Selected calendar date (`YYYY-MM-DD`).
  final String date;

  /// Selected broadcast edition identifier.
  final String editionId;

  /// Creates an immutable [HistoricalCalendarSelection].
  const HistoricalCalendarSelection({
    required this.date,
    required this.editionId,
  });
}

enum _CalendarViewMode { day, month, year }

/// Presents the 10-year historical broadcast calendar inside an adaptive modal
/// sheet with three-level drill-down (`day` -> `month` -> `year`) and smooth
/// horizontal `PageView` month swiping.
///
/// Pass [now] in tests for deterministic "today" highlighting.
Future<HistoricalCalendarSelection?> showHistoricalCalendarSheet(
  BuildContext context, {
  required BroadcastDateIndex dateIndex,
  required String? selectedDate,
  required String? selectedEditionId,
  DateTime Function()? now,
}) {
  if (dateIndex.orderedUniqueDates.isEmpty) {
    return Future<HistoricalCalendarSelection?>.value(null);
  }
  return showAdaptiveModalSheet<HistoricalCalendarSelection>(
    context,
    builder: (sheetContext) => _HistoricalCalendarContent(
      dateIndex: dateIndex,
      initialSelectedDate: selectedDate,
      initialSelectedEditionId: selectedEditionId,
      clock: now ?? DateTime.now,
    ),
  );
}

@immutable
final class _CalendarDayCellModel {
  const _CalendarDayCellModel({
    required this.day,
    required this.isoDate,
    required this.editionCount,
  });

  final int day;
  final String isoDate;
  final int editionCount;

  bool get isAvailable => editionCount > 0;
  bool get hasMultipleEditions => editionCount > 1;
}

@immutable
final class _CalendarMonthModel {
  const _CalendarMonthModel({
    required this.year,
    required this.month,
    required this.cells,
  });

  final int year;
  final int month;

  /// Fixed 42-slot grid (`6 rows x 7 columns`), with `null` for blank slots.
  final List<_CalendarDayCellModel?> cells;
}

class _HistoricalCalendarContent extends StatefulWidget {
  const _HistoricalCalendarContent({
    required this.dateIndex,
    required this.initialSelectedDate,
    required this.initialSelectedEditionId,
    required this.clock,
  });

  final BroadcastDateIndex dateIndex;
  final String? initialSelectedDate;
  final String? initialSelectedEditionId;
  final DateTime Function() clock;

  @override
  State<_HistoricalCalendarContent> createState() =>
      _HistoricalCalendarContentState();
}

class _HistoricalCalendarContentState
    extends State<_HistoricalCalendarContent> {
  static const List<String> _weekdayLabels = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];
  static const int _fixedWeekRows = 6;
  static const int _yearPageSize = 12;
  static const double _dayRowSpacing = 4.0;

  late final int _earliestYear;
  late final int _latestYear;
  late final int _latestMonth;
  late final int _minYm;
  late final int _maxYm;
  late final int _monthPageCount;
  late final Set<int> _availableYears;
  late final Set<int> _availableYearMonths;
  late final String _todayIso;

  /// Cached 42-cell grid models keyed by encoded `(year, month)` so smooth
  /// horizontal month swiping avoids recomputing ISO strings every frame.
  final Map<int, _CalendarMonthModel> _monthCache =
      <int, _CalendarMonthModel>{};

  late PageController _monthPageController;
  late int _displayYear;
  late int _displayMonth;
  late int _browsedYear;
  late int _yearPageStart;
  _CalendarViewMode _viewMode = _CalendarViewMode.day;
  String? _pendingDate;
  int? _preservingPendingForYm;

  @override
  void initState() {
    super.initState();
    _minYm = widget.dateIndex.minYearMonth!;
    _maxYm = widget.dateIndex.maxYearMonth!;
    _monthPageCount = _maxYm - _minYm + 1;

    final earliest = BroadcastDateIndex.decodeYearMonth(_minYm);
    final latest = BroadcastDateIndex.decodeYearMonth(_maxYm);
    _earliestYear = earliest.year;
    _latestYear = latest.year;
    _latestMonth = latest.month;

    // Precomputed O(1) availability sets avoid scanning 3,400+ archive rows.
    _availableYears = widget.dateIndex.availableYears;
    _availableYearMonths = widget.dateIndex.availableYearMonths;

    final now = widget.clock();
    _todayIso = formatIsoDate(now.year, now.month, now.day);

    final latestIso = widget.dateIndex.orderedUniqueDates.first;
    final anchor =
        widget.initialSelectedDate != null &&
            widget.dateIndex.availableDates.contains(
              widget.initialSelectedDate!,
            )
        ? widget.initialSelectedDate!
        : latestIso;
    final parsedAnchor = parseStrictIsoDate(anchor)!;
    _displayYear = parsedAnchor.year;
    _displayMonth = parsedAnchor.month;
    _browsedYear = _displayYear;
    _yearPageStart = _computeYearPageStart(_browsedYear);

    _monthPageController = PageController(
      initialPage: _pageIndexFor(_displayYear, _displayMonth),
    );

    if (widget.initialSelectedDate != null &&
        widget.dateIndex.editionsForDate(widget.initialSelectedDate!).length >
            1) {
      _pendingDate = widget.initialSelectedDate;
    }
  }

  @override
  void dispose() {
    _monthPageController.dispose();
    super.dispose();
  }

  int _encodeYearMonth(int year, int month) =>
      BroadcastDateIndex.encodeYearMonth(year, month);

  int _pageIndexFor(int year, int month) =>
      (_encodeYearMonth(year, month) - _minYm).clamp(0, _monthPageCount - 1);

  void _recreatePageController(int targetPage) {
    final oldController = _monthPageController;
    _monthPageController = PageController(initialPage: targetPage);
    oldController.dispose();
  }

  int _computeYearPageStart(int targetYear) {
    if (_latestYear - _earliestYear + 1 <= _yearPageSize) {
      return _earliestYear;
    }
    final offsetFromLatest = math.max(0, _latestYear - targetYear);
    final pageIndexFromLatest = offsetFromLatest ~/ _yearPageSize;
    final pageEnd = _latestYear - pageIndexFromLatest * _yearPageSize;
    return math.max(_earliestYear, pageEnd - _yearPageSize + 1);
  }

  _CalendarMonthModel _monthModelFor(int encodedYm) {
    return _monthCache.putIfAbsent(encodedYm, () {
      final decoded = BroadcastDateIndex.decodeYearMonth(encodedYm);
      final firstOfMonth = DateTime(decoded.year, decoded.month, 1);
      final daysInMonth = DateUtils.getDaysInMonth(decoded.year, decoded.month);
      // ISO Monday-first offset: Mon=1 -> 0 ... Sun=7 -> 6.
      final leadingBlanks = firstOfMonth.weekday - 1;

      final cells = List<_CalendarDayCellModel?>.generate(_fixedWeekRows * 7, (
        cellIndex,
      ) {
        final day = cellIndex - leadingBlanks + 1;
        if (day < 1 || day > daysInMonth) {
          return null;
        }
        final isoDate = formatIsoDate(decoded.year, decoded.month, day);
        final editions = widget.dateIndex.editionsForDate(isoDate);
        return _CalendarDayCellModel(
          day: day,
          isoDate: isoDate,
          editionCount: editions.length,
        );
      }, growable: false);

      return _CalendarMonthModel(
        year: decoded.year,
        month: decoded.month,
        cells: cells,
      );
    });
  }

  void _stepDisplayMonth(int delta) {
    final currentPage = _pageIndexFor(_displayYear, _displayMonth);
    final targetPage = (currentPage + delta).clamp(0, _monthPageCount - 1);
    if (targetPage == currentPage) {
      return;
    }

    _preservingPendingForYm = null;
    if (_pendingDate != null) {
      setState(() => _pendingDate = null);
    }

    if (_monthPageController.hasClients) {
      unawaited(
        _monthPageController.animateToPage(
          targetPage,
          duration: SctvMotion.medium,
          curve: SctvMotion.standardCurve,
        ),
      );
      return;
    }

    final decoded = BroadcastDateIndex.decodeYearMonth(_minYm + targetPage);
    setState(() {
      _displayYear = decoded.year;
      _displayMonth = decoded.month;
      _browsedYear = decoded.year;
      _pendingDate = null;
    });
  }

  void _handleMonthPageChanged(int pageIndex) {
    final encodedYm = _minYm + pageIndex;
    final decoded = BroadcastDateIndex.decodeYearMonth(encodedYm);
    final preservePending = _preservingPendingForYm == encodedYm;
    if (preservePending) {
      _preservingPendingForYm = null;
    }

    setState(() {
      _displayYear = decoded.year;
      _displayMonth = decoded.month;
      _browsedYear = decoded.year;
      // Clear any multi-edition tray from another month unless we just jumped
      // directly to the latest multi-edition month.
      if (!preservePending && _preservingPendingForYm == null) {
        _pendingDate = null;
      }
    });
  }

  void _handleSelectLatest() {
    final latestIso = widget.dateIndex.orderedUniqueDates.first;
    final editions = widget.dateIndex.editionsForDate(latestIso);
    if (editions.isEmpty) {
      return;
    }
    if (editions.length == 1) {
      Navigator.of(context).pop(
        HistoricalCalendarSelection(
          date: latestIso,
          editionId: editions.first.id,
        ),
      );
      return;
    }

    final latestPage = _monthPageCount - 1;
    final alreadyInDayMode = _viewMode == _CalendarViewMode.day;
    final currentPage = _pageIndexFor(_displayYear, _displayMonth);

    if (!alreadyInDayMode) {
      _recreatePageController(latestPage);
      setState(() {
        _viewMode = _CalendarViewMode.day;
        _displayYear = _latestYear;
        _displayMonth = _latestMonth;
        _browsedYear = _latestYear;
        _pendingDate = latestIso;
      });
      return;
    }

    setState(() {
      _displayYear = _latestYear;
      _displayMonth = _latestMonth;
      _browsedYear = _latestYear;
      _pendingDate = latestIso;
    });

    if (currentPage != latestPage && _monthPageController.hasClients) {
      _preservingPendingForYm = _maxYm;
      if ((latestPage - currentPage).abs() <= 2) {
        unawaited(
          _monthPageController
              .animateToPage(
                latestPage,
                duration: SctvMotion.medium,
                curve: SctvMotion.standardCurve,
              )
              .whenComplete(() {
                if (mounted) {
                  _preservingPendingForYm = null;
                }
              }),
        );
      } else {
        _monthPageController.jumpToPage(latestPage);
        _preservingPendingForYm = null;
      }
    }
  }

  void _handleDayTap(String isoDate) {
    final editions = widget.dateIndex.editionsForDate(isoDate);
    if (editions.isEmpty) {
      return;
    }
    if (editions.length == 1) {
      Navigator.of(context).pop(
        HistoricalCalendarSelection(
          date: isoDate,
          editionId: editions.first.id,
        ),
      );
      return;
    }
    setState(() => _pendingDate = isoDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    // Scale row and body geometry smoothly with system accessibility text size
    // so large text settings (1.8x–2.0x) never clip day digits or edition chips.
    final textScale = (MediaQuery.textScalerOf(context).scale(14.0) / 14.0)
        .clamp(1.0, 2.0);
    final weekdayRowHeight = (22.0 * textScale).ceilToDouble();
    final dayCircleSize = (40.0 * textScale).clamp(40.0, 56.0);
    final dayRowHeight = math.max(44.0, dayCircleSize + 4.0);
    final dayBodyHeight =
        weekdayRowHeight +
        8.0 +
        (_fixedWeekRows * dayRowHeight) +
        ((_fixedWeekRows - 1) * _dayRowSpacing);
    final drillCellHeight = (48.0 * textScale).ceilToDouble();
    final drillBodyHeight = (4 * drillCellHeight) + (3 * 12.0);
    final calendarBodyHeight = math.max(dayBodyHeight, drillBodyHeight);

    final yearPageEnd = math.min(
      _yearPageStart + _yearPageSize - 1,
      _latestYear,
    );
    final currentYmCode = _encodeYearMonth(_displayYear, _displayMonth);

    final canGoPrev = switch (_viewMode) {
      _CalendarViewMode.day => currentYmCode > _minYm,
      _CalendarViewMode.month => _browsedYear > _earliestYear,
      _CalendarViewMode.year => _yearPageStart > _earliestYear,
    };
    final canGoNext = switch (_viewMode) {
      _CalendarViewMode.day => currentYmCode < _maxYm,
      _CalendarViewMode.month => _browsedYear < _latestYear,
      _CalendarViewMode.year => yearPageEnd < _latestYear,
    };
    final headerTitle = switch (_viewMode) {
      _CalendarViewMode.day => '$_displayYear年$_displayMonth月',
      _CalendarViewMode.month => '$_browsedYear年',
      _CalendarViewMode.year =>
        _yearPageStart == yearPageEnd
            ? '$_yearPageStart年'
            : '$_yearPageStart年 - $yearPageEnd年',
    };

    final pendingEditions = _pendingDate != null
        ? widget.dateIndex.editionsForDate(_pendingDate!)
        : const <BroadcastDate>[];

    final prevIcon = isCupertino
        ? CupertinoIcons.chevron_left
        : Icons.chevron_left_rounded;
    final nextIcon = isCupertino
        ? CupertinoIcons.chevron_right
        : Icons.chevron_right_rounded;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        physics: adaptiveScrollPhysics(context),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '选择播出日期',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                AdaptiveTextActionButton(
                  label: '最新一期',
                  onPressed: _handleSelectLatest,
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Dimension-aware navigation bar (`< [title ▾] >`) synced with swipe.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                IconButton(
                  key: const ValueKey<String>('calendar-prev-button'),
                  tooltip: switch (_viewMode) {
                    _CalendarViewMode.day => '上个月',
                    _CalendarViewMode.month => '上一年',
                    _CalendarViewMode.year => '上一页年份',
                  },
                  onPressed: canGoPrev
                      ? () {
                          switch (_viewMode) {
                            case _CalendarViewMode.day:
                              _stepDisplayMonth(-1);
                            case _CalendarViewMode.month:
                              setState(() {
                                _pendingDate = null;
                                _browsedYear = math.max(
                                  _earliestYear,
                                  _browsedYear - 1,
                                );
                              });
                            case _CalendarViewMode.year:
                              setState(() {
                                _pendingDate = null;
                                _yearPageStart = math.max(
                                  _earliestYear,
                                  _yearPageStart - _yearPageSize,
                                );
                              });
                          }
                        }
                      : null,
                  icon: Icon(prevIcon),
                ),
                if (_viewMode == _CalendarViewMode.year)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      headerTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  )
                else
                  AdaptivePressCard(
                    key: const ValueKey<String>('calendar-view-trigger'),
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.transparent,
                    padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                    onTap: () {
                      setState(() {
                        _pendingDate = null;
                        if (_viewMode == _CalendarViewMode.day) {
                          _browsedYear = _displayYear;
                          _viewMode = _CalendarViewMode.month;
                        } else if (_viewMode == _CalendarViewMode.month) {
                          _yearPageStart = _computeYearPageStart(_browsedYear);
                          _viewMode = _CalendarViewMode.year;
                        }
                      });
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          headerTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          isCupertino
                              ? CupertinoIcons.chevron_down
                              : Icons.keyboard_arrow_down_rounded,
                          size: isCupertino ? 14 : 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                IconButton(
                  key: const ValueKey<String>('calendar-next-button'),
                  tooltip: switch (_viewMode) {
                    _CalendarViewMode.day => '下个月',
                    _CalendarViewMode.month => '下一年',
                    _CalendarViewMode.year => '下一页年份',
                  },
                  onPressed: canGoNext
                      ? () {
                          switch (_viewMode) {
                            case _CalendarViewMode.day:
                              _stepDisplayMonth(1);
                            case _CalendarViewMode.month:
                              setState(() {
                                _pendingDate = null;
                                _browsedYear = math.min(
                                  _latestYear,
                                  _browsedYear + 1,
                                );
                              });
                            case _CalendarViewMode.year:
                              setState(() {
                                _pendingDate = null;
                                _yearPageStart = _computeYearPageStart(
                                  math.min(
                                    _latestYear,
                                    _yearPageStart + _yearPageSize,
                                  ),
                                );
                              });
                          }
                        }
                      : null,
                  icon: Icon(nextIcon),
                ),
              ],
            ),
            Divider(height: 1, color: extraColors.dividerHairline),
            const SizedBox(height: 10),
            // Fixed-height body guarantees zero height jumps across 4/5/6-week
            // months and across Day / Month / Year dimension transitions.
            SizedBox(
              height: calendarBodyHeight,
              width: double.infinity,
              child: AnimatedSwitcher(
                duration: SctvMotion.normal,
                switchInCurve: SctvMotion.standardCurve,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.97,
                        end: 1.0,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: switch (_viewMode) {
                  _CalendarViewMode.day => _buildDayView(
                    context,
                    weekdayRowHeight: weekdayRowHeight,
                    dayRowHeight: dayRowHeight,
                    dayCircleSize: dayCircleSize,
                  ),
                  _CalendarViewMode.month => _buildMonthGridView(
                    context,
                    cellHeight: drillCellHeight,
                  ),
                  _CalendarViewMode.year => _buildYearGridView(
                    context,
                    pageEndYear: yearPageEnd,
                    cellHeight: drillCellHeight,
                  ),
                },
              ),
            ),
            if (pendingEditions.length > 1 && _pendingDate != null) ...<Widget>[
              const SizedBox(height: 12),
              Divider(height: 1, color: extraColors.dividerHairline),
              const SizedBox(height: 12),
              Text(
                '$_pendingDate 共 ${pendingEditions.length} 档播出',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (var i = 0; i < pendingEditions.length; i++)
                    _CalendarEditionChip(
                      key: ValueKey<String>(
                        'calendar-edition-${pendingEditions[i].id}',
                      ),
                      label: '第 ${i + 1} 档',
                      selected:
                          pendingEditions[i].id ==
                          widget.initialSelectedEditionId,
                      onTap: () => Navigator.of(context).pop(
                        HistoricalCalendarSelection(
                          date: _pendingDate!,
                          editionId: pendingEditions[i].id,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDayView(
    BuildContext context, {
    required double weekdayRowHeight,
    required double dayRowHeight,
    required double dayCircleSize,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      key: const ValueKey<String>('calendar-mode-day'),
      children: <Widget>[
        SizedBox(
          height: weekdayRowHeight,
          child: Row(
            children: <Widget>[
              for (final weekday in _weekdayLabels)
                Expanded(
                  child: Center(
                    child: Text(
                      weekday,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: PageView.builder(
            key: const ValueKey<String>('calendar-month-pager'),
            controller: _monthPageController,
            physics: adaptiveScrollPhysics(context),
            itemCount: _monthPageCount,
            onPageChanged: _handleMonthPageChanged,
            itemBuilder: (context, pageIndex) {
              final model = _monthModelFor(_minYm + pageIndex);
              return Column(
                children: <Widget>[
                  for (var row = 0; row < _fixedWeekRows; row++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: row < _fixedWeekRows - 1 ? _dayRowSpacing : 0,
                      ),
                      child: SizedBox(
                        height: dayRowHeight,
                        child: Row(
                          children: <Widget>[
                            for (var col = 0; col < 7; col++)
                              Expanded(
                                child: _buildDayCell(
                                  context,
                                  cell: model.cells[row * 7 + col],
                                  circleSize: dayCircleSize,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDayCell(
    BuildContext context, {
    required _CalendarDayCellModel? cell,
    required double circleSize,
  }) {
    if (cell == null) {
      return const SizedBox.expand();
    }

    final isAvailable = cell.isAvailable;
    final isSelected =
        cell.isoDate == (_pendingDate ?? widget.initialSelectedDate);
    final isToday = cell.isoDate == _todayIso;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final fillColor = isSelected
        ? colorScheme.primary
        : isToday && isAvailable
        ? colorScheme.primaryContainer.withValues(alpha: 0.6)
        : Colors.transparent;
    final textColor = isSelected
        ? colorScheme.onPrimary
        : isAvailable
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.25);

    return Center(
      key: ValueKey<String>('calendar-day-${cell.isoDate}'),
      child: AdaptivePressCard(
        borderRadius: BorderRadius.circular(999),
        color: fillColor,
        semanticLabel: isAvailable
            ? '${cell.isoDate}，有播出'
            : '${cell.isoDate}，无播出',
        onTap: isAvailable ? () => _handleDayTap(cell.isoDate) : null,
        child: SizedBox(
          width: circleSize,
          height: circleSize,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                '${cell.day}',
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isSelected || isAvailable
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: textColor,
                  height: 1.05,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (cell.hasMultipleEditions) ...<Widget>[
                const SizedBox(height: 1),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthGridView(
    BuildContext context, {
    required double cellHeight,
  }) {
    return Center(
      key: const ValueKey<String>('calendar-mode-month'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var row = 0; row < 4; row++) ...<Widget>[
            if (row > 0) const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (var col = 0; col < 3; col++) ...<Widget>[
                  if (col > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _buildMonthCell(
                      context,
                      row * 3 + col + 1,
                      cellHeight: cellHeight,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMonthCell(
    BuildContext context,
    int month, {
    required double cellHeight,
  }) {
    final isAvailable = _availableYearMonths.contains(
      _encodeYearMonth(_browsedYear, month),
    );
    final isSelected = _browsedYear == _displayYear && month == _displayMonth;

    return _DrillDownGridCell(
      label: '$month月',
      isSelected: isSelected,
      isAvailable: isAvailable,
      height: cellHeight,
      onTap: () {
        final targetPage = _pageIndexFor(_browsedYear, month);
        _recreatePageController(targetPage);
        setState(() {
          _displayYear = _browsedYear;
          _displayMonth = month;
          _pendingDate = null;
          _viewMode = _CalendarViewMode.day;
        });
      },
    );
  }

  Widget _buildYearGridView(
    BuildContext context, {
    required int pageEndYear,
    required double cellHeight,
  }) {
    return Center(
      key: const ValueKey<String>('calendar-mode-year'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var row = 0; row < 4; row++) ...<Widget>[
            if (row > 0) const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (var col = 0; col < 3; col++) ...<Widget>[
                  if (col > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _buildYearCell(
                      context,
                      year: _yearPageStart + row * 3 + col,
                      pageEndYear: pageEndYear,
                      cellHeight: cellHeight,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildYearCell(
    BuildContext context, {
    required int year,
    required int pageEndYear,
    required double cellHeight,
  }) {
    if (year > pageEndYear) {
      return SizedBox(height: cellHeight);
    }

    return _DrillDownGridCell(
      label: '$year年',
      isSelected: year == _browsedYear,
      isAvailable: _availableYears.contains(year),
      height: cellHeight,
      onTap: () {
        setState(() {
          _browsedYear = year;
          _pendingDate = null;
          _viewMode = _CalendarViewMode.month;
        });
      },
    );
  }
}

class _DrillDownGridCell extends StatelessWidget {
  const _DrillDownGridCell({
    required this.label,
    required this.isSelected,
    required this.isAvailable,
    required this.height,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final bool isAvailable;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(10),
      color: isSelected ? colorScheme.primary : Colors.transparent,
      onTap: isAvailable ? onTap : null,
      child: SizedBox(
        height: height,
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected
                  ? colorScheme.onPrimary
                  : isAvailable
                  ? colorScheme.onSurface
                  : colorScheme.onSurface.withValues(alpha: 0.25),
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarEditionChip extends StatelessWidget {
  const _CalendarEditionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(16),
      color: selected ? colorScheme.primary : extraColors.subtleSurface,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? colorScheme.onPrimary : colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
