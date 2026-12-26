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

/// Presents the 10-year historical broadcast calendar inside an adaptive modal sheet.
///
/// Highlights only dates present in [BroadcastDateIndex.availableDates], disables
/// unavailable days, and reveals inline `第 1 档 / 第 2 档` chips whenever a
/// multi-edition day is active or tapped.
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
    title: '历史日历',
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
    '日',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
  ];

  late final List<int> _years;
  late int _displayYear;
  late int _displayMonth;
  String? _pendingDate;

  @override
  void initState() {
    super.initState();
    final minYear = widget.dateIndex.minYear!;
    final maxYear = widget.dateIndex.maxYear!;
    _years = <int>[
      for (var y = maxYear; y >= minYear; y--) y,
    ];

    final anchor = widget.initialSelectedDate ??
        widget.dateIndex.orderedUniqueDates.first;
    _displayYear = int.parse(anchor.substring(0, 4)).clamp(minYear, maxYear);
    _displayMonth = int.parse(anchor.substring(5, 7)).clamp(1, 12);

    if (widget.initialSelectedDate != null &&
        widget.dateIndex.editionsForDate(widget.initialSelectedDate!).length >
            1) {
      _pendingDate = widget.initialSelectedDate;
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

    final firstOfMonth = DateTime(_displayYear, _displayMonth, 1);
    final daysInMonth = DateUtils.getDaysInMonth(_displayYear, _displayMonth);
    // Dart weekday: Mon=1..Sun=7 -> Sunday-first offset is weekday % 7.
    final leadingBlanks = firstOfMonth.weekday % 7;
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    final pendingEditions = _pendingDate != null
        ? widget.dateIndex.editionsForDate(_pendingDate!)
        : const <BroadcastDate>[];

    return SingleChildScrollView(
      physics: adaptiveScrollPhysics(context),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Wrap exposes all archive years (e.g. 2017–2026) and all 12 months
          // for instant single-tap jumps without horizontal scrolling.
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final year in _years)
                _SelectorPill(
                  label: '$year',
                  selected: year == _displayYear,
                  compact: true,
                  onTap: () => setState(() => _displayYear = year),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (var month = 1; month <= 12; month++)
                _SelectorPill(
                  label: '$month月',
                  selected: month == _displayMonth,
                  compact: true,
                  onTap: () => setState(() => _displayMonth = month),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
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
          const SizedBox(height: 8),
          for (var row = 0; row < rowCount; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: <Widget>[
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _buildCalendarCell(
                        context,
                        cellIndex: row * 7 + col,
                        leadingBlanks: leadingBlanks,
                        daysInMonth: daysInMonth,
                      ),
                    ),
                ],
              ),
            ),
          if (pendingEditions.length > 1 && _pendingDate != null) ...<Widget>[
            const SizedBox(height: 12),
            Divider(height: 1, color: extraColors.dividerHairline),
            const SizedBox(height: 12),
            Text(
              '$_pendingDate 共 ${pendingEditions.length} 档节目',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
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
                        pendingEditions[i].id == widget.initialSelectedEditionId,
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
    );
  }

  Widget _buildCalendarCell(
    BuildContext context, {
    required int cellIndex,
    required int leadingBlanks,
    required int daysInMonth,
  }) {
    final day = cellIndex - leadingBlanks + 1;
    if (day < 1 || day > daysInMonth) {
      return const SizedBox(height: 40);
    }

    final isoDate =
        '${_displayYear.toString().padLeft(4, '0')}-${_displayMonth.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    final editions = widget.dateIndex.editionsForDate(isoDate);
    final isAvailable = editions.isNotEmpty;
    final isSelected =
        isoDate == (_pendingDate ?? widget.initialSelectedDate);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    final fillColor = isSelected
        ? colorScheme.primary
        : isAvailable
            ? extraColors.subtleSurface
            : Colors.transparent;
    final textColor = isSelected
        ? colorScheme.onPrimary
        : isAvailable
            ? colorScheme.onSurface
            : colorScheme.onSurfaceVariant.withValues(alpha: 0.32);

    return SizedBox(
      key: ValueKey<String>('calendar-day-$isoDate'),
      height: 40,
      child: Center(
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
                width: 36,
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Text(
                      '$day',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        fontWeight: isSelected || isAvailable
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: textColor,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    if (editions.length > 1)
                      Positioned(
                        bottom: 4,
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colorScheme.onPrimary
                                : colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectorPill extends StatelessWidget {
  const _SelectorPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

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
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: 6,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? colorScheme.onPrimary : colorScheme.onSurface,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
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
      color: selected
          ? colorScheme.primary
          : extraColors.subtleSurface,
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
