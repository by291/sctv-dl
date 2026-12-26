import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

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

enum _CalendarViewMode {
  day,
  month,
  year,
}

/// Presents the 10-year historical broadcast calendar inside an adaptive modal
/// sheet with Web/Android-aligned three-level drill-down (`day` -> `month` ->
/// `year`) inside a fixed-height body so switching months or dimensions never
/// resizes the sheet.
Future<HistoricalCalendarSelection?> showHistoricalCalendarSheet(
  BuildContext context, {
  required BroadcastDateIndex dateIndex,
  required String? selectedDate,
  required String? selectedEditionId,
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
    ),
  );
}

class _HistoricalCalendarContent extends StatefulWidget {
  const _HistoricalCalendarContent({
    required this.dateIndex,
    required this.initialSelectedDate,
    required this.initialSelectedEditionId,
  });

  final BroadcastDateIndex dateIndex;
  final String? initialSelectedDate;
  final String? initialSelectedEditionId;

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
  static const double _calendarBodyHeight = 314.0;
  static const double _weekdayRowHeight = 22.0;
  static const double _dayRowHeight = 44.0;
  static const double _dayRowSpacing = 4.0;

  late final int _earliestYear;
  late final int _earliestMonth;
  late final int _latestYear;
  late final int _latestMonth;
  late final Set<int> _availableYears;
  late final Set<int> _availableYearMonths;
  late final String _todayIso;

  late int _displayYear;
  late int _displayMonth;
  late int _browsedYear;
  late int _yearPageStart;
  _CalendarViewMode _viewMode = _CalendarViewMode.day;
  String? _pendingDate;

  @override
  void initState() {
    super.initState();
    final earliestIso = widget.dateIndex.orderedUniqueDates.last;
    final latestIso = widget.dateIndex.orderedUniqueDates.first;
    _earliestYear = int.parse(earliestIso.substring(0, 4));
    _earliestMonth = int.parse(earliestIso.substring(5, 7));
    _latestYear = int.parse(latestIso.substring(0, 4));
    _latestMonth = int.parse(latestIso.substring(5, 7));

    final years = <int>{};
    final yearMonths = <int>{};
    for (final iso in widget.dateIndex.orderedUniqueDates) {
      final y = int.parse(iso.substring(0, 4));
      final m = int.parse(iso.substring(5, 7));
      years.add(y);
      yearMonths.add(_encodeYearMonth(y, m));
    }
    _availableYears = years;
    _availableYearMonths = yearMonths;

    final now = DateTime.now();
    _todayIso = _formatIsoDate(now.year, now.month, now.day);

    final anchor = widget.initialSelectedDate != null &&
            widget.dateIndex.availableDates.contains(widget.initialSelectedDate!)
        ? widget.initialSelectedDate!
        : latestIso;
    _displayYear = int.parse(anchor.substring(0, 4));
    _displayMonth = int.parse(anchor.substring(5, 7));
    _browsedYear = _displayYear;
    _yearPageStart = _computeYearPageStart(_browsedYear);

    if (widget.initialSelectedDate != null &&
        widget.dateIndex.editionsForDate(widget.initialSelectedDate!).length >
            1) {
      _pendingDate = widget.initialSelectedDate;
    }
  }

  int _encodeYearMonth(int year, int month) => year * 12 + (month - 1);

  int _computeYearPageStart(int targetYear) {
    if (_latestYear - _earliestYear + 1 <= _yearPageSize) {
      return _earliestYear;
    }
    final offsetFromLatest = math.max(0, _latestYear - targetYear);
    final pageIndexFromLatest = offsetFromLatest ~/ _yearPageSize;
    final pageEnd = _latestYear - pageIndexFromLatest * _yearPageSize;
    return math.max(_earliestYear, pageEnd - _yearPageSize + 1);
  }

  void _stepDisplayMonth(int delta) {
    final current = _encodeYearMonth(_displayYear, _displayMonth);
    final minCode = _encodeYearMonth(_earliestYear, _earliestMonth);
    final maxCode = _encodeYearMonth(_latestYear, _latestMonth);
    final next = (current + delta).clamp(minCode, maxCode);
    setState(() {
      _displayYear = next ~/ 12;
      _displayMonth = (next % 12) + 1;
      _browsedYear = _displayYear;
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
    setState(() {
      _viewMode = _CalendarViewMode.day;
      _displayYear = _latestYear;
      _displayMonth = _latestMonth;
      _browsedYear = _latestYear;
      _pendingDate = latestIso;
    });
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

    final yearPageEnd = math.min(_yearPageStart + _yearPageSize - 1, _latestYear);
    final currentYmCode = _encodeYearMonth(_displayYear, _displayMonth);
    final earliestYmCode = _encodeYearMonth(_earliestYear, _earliestMonth);
    final latestYmCode = _encodeYearMonth(_latestYear, _latestMonth);

    final canGoPrev = switch (_viewMode) {
      _CalendarViewMode.day => currentYmCode > earliestYmCode,
      _CalendarViewMode.month => _browsedYear > _earliestYear,
      _CalendarViewMode.year => _yearPageStart > _earliestYear,
    };
    final canGoNext = switch (_viewMode) {
      _CalendarViewMode.day => currentYmCode < latestYmCode,
      _CalendarViewMode.month => _browsedYear < _latestYear,
      _CalendarViewMode.year => yearPageEnd < _latestYear,
    };
    final headerTitle = switch (_viewMode) {
      _CalendarViewMode.day => '$_displayYear年$_displayMonth月',
      _CalendarViewMode.month => '$_browsedYear年',
      _CalendarViewMode.year => _yearPageStart == yearPageEnd
          ? '$_yearPageStart年'
          : '$_yearPageStart年 - $yearPageEnd年',
    };

    final pendingEditions = _pendingDate != null
        ? widget.dateIndex.editionsForDate(_pendingDate!)
        : const <BroadcastDate>[];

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
                isCupertino
                    ? CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(36, 36),
                        onPressed: _handleSelectLatest,
                        child: Text(
                          '最新一期',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(36, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _handleSelectLatest,
                        child: Text(
                          '最新一期',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ],
            ),
            const SizedBox(height: 6),
            // Dimension-aware navigation bar matching Web & native Android (`< [title ▾] >`).
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                IconButton(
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
                                _browsedYear =
                                    math.max(_earliestYear, _browsedYear - 1);
                              });
                            case _CalendarViewMode.year:
                              setState(() {
                                _yearPageStart = math.max(
                                  _earliestYear,
                                  _yearPageStart - _yearPageSize,
                                );
                              });
                          }
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                if (_viewMode == _CalendarViewMode.year)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                IconButton(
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
                                _browsedYear =
                                    math.min(_latestYear, _browsedYear + 1);
                              });
                            case _CalendarViewMode.year:
                              setState(() {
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
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Divider(height: 1, color: extraColors.dividerHairline),
            const SizedBox(height: 10),
            // Fixed-height body guarantees zero height jumps across 4/5/6-week months
            // and across Day / Month / Year dimension switches.
            SizedBox(
              height: _calendarBodyHeight,
              width: double.infinity,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.97, end: 1.0)
                          .animate(animation),
                      child: child,
                    ),
                  );
                },
                child: switch (_viewMode) {
                  _CalendarViewMode.day => _buildDayView(context),
                  _CalendarViewMode.month => _buildMonthGridView(context),
                  _CalendarViewMode.year =>
                    _buildYearGridView(context, yearPageEnd),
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
                      selected: pendingEditions[i].id ==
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

  Widget _buildDayView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final firstOfMonth = DateTime(_displayYear, _displayMonth, 1);
    final daysInMonth = DateUtils.getDaysInMonth(_displayYear, _displayMonth);
    // ISO Monday-first offset: Mon=1 -> 0 ... Sun=7 -> 6.
    final leadingBlanks = firstOfMonth.weekday - 1;

    return Column(
      key: const ValueKey<String>('calendar-mode-day'),
      children: <Widget>[
        SizedBox(
          height: _weekdayRowHeight,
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
        for (var row = 0; row < _fixedWeekRows; row++)
          Padding(
            padding: EdgeInsets.only(
              bottom: row < _fixedWeekRows - 1 ? _dayRowSpacing : 0,
            ),
            child: SizedBox(
              height: _dayRowHeight,
              child: Row(
                children: <Widget>[
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _buildDayCell(
                        context,
                        cellIndex: row * 7 + col,
                        leadingBlanks: leadingBlanks,
                        daysInMonth: daysInMonth,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDayCell(
    BuildContext context, {
    required int cellIndex,
    required int leadingBlanks,
    required int daysInMonth,
  }) {
    final day = cellIndex - leadingBlanks + 1;
    if (day < 1 || day > daysInMonth) {
      return const SizedBox.expand();
    }

    final isoDate = _formatIsoDate(_displayYear, _displayMonth, day);
    final editions = widget.dateIndex.editionsForDate(isoDate);
    final isAvailable = editions.isNotEmpty;
    final isSelected = isoDate == (_pendingDate ?? widget.initialSelectedDate);
    final isToday = isoDate == _todayIso;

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
      key: ValueKey<String>('calendar-day-$isoDate'),
      child: Semantics(
        button: isAvailable,
        enabled: isAvailable,
        label: isAvailable ? '$isoDate，有播出' : '$isoDate，无播出',
        child: Material(
          color: fillColor,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: isAvailable ? () => _handleDayTap(isoDate) : null,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    '$day',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight:
                          isSelected || isAvailable ? FontWeight.w600 : FontWeight.w400,
                      color: textColor,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  if (editions.length > 1) ...<Widget>[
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
        ),
      ),
    );
  }

  Widget _buildMonthGridView(BuildContext context) {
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
                    child: _buildMonthCell(context, row * 3 + col + 1),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMonthCell(BuildContext context, int month) {
    final isAvailable =
        _availableYearMonths.contains(_encodeYearMonth(_browsedYear, month));
    final isSelected =
        _browsedYear == _displayYear && month == _displayMonth;

    return _DrillDownGridCell(
      label: '$month月',
      isSelected: isSelected,
      isAvailable: isAvailable,
      onTap: () {
        setState(() {
          _displayYear = _browsedYear;
          _displayMonth = month;
          _viewMode = _CalendarViewMode.day;
        });
      },
    );
  }

  Widget _buildYearGridView(BuildContext context, int pageEndYear) {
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
  }) {
    if (year > pageEndYear) {
      return const SizedBox(height: 48);
    }

    return _DrillDownGridCell(
      label: '$year年',
      isSelected: year == _browsedYear,
      isAvailable: _availableYears.contains(year),
      onTap: () {
        setState(() {
          _browsedYear = year;
          _viewMode = _CalendarViewMode.month;
        });
      },
    );
  }

  static String _formatIsoDate(int year, int month, int day) {
    return '${year.toString().padLeft(4, '0')}-'
        '${month.toString().padLeft(2, '0')}-'
        '${day.toString().padLeft(2, '0')}';
  }
}

class _DrillDownGridCell extends StatelessWidget {
  const _DrillDownGridCell({
    required this.label,
    required this.isSelected,
    required this.isAvailable,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final bool isAvailable;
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
        height: 48,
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
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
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
