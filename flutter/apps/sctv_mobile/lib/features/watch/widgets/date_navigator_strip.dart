import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../watch_controller.dart';

/// Horizontal recent broadcast date pill strip with a pinned `历史日历` button
/// and inline multi-edition (`第 1 档 / 第 2 档`) selector chips when applicable.
class DateNavigatorStrip extends StatelessWidget {
  /// Maximum number of recent date pills rendered inline before using the calendar.
  static const int maxRecentPills = 20;

  /// Creates a [DateNavigatorStrip].
  const DateNavigatorStrip({
    super.key,
    required this.dateIndex,
    required this.selectedDate,
    required this.selectedEditionId,
    required this.onSelectDate,
    required this.onSelectEdition,
    required this.onOpenCalendar,
  });

  /// Full broadcast archive index for the active programme.
  final BroadcastDateIndex dateIndex;

  /// Currently active calendar date (`YYYY-MM-DD`).
  final String? selectedDate;

  /// Currently active broadcast edition ID.
  final String? selectedEditionId;

  /// Called when the user taps a date pill.
  final ValueChanged<String> onSelectDate;

  /// Called when the user taps an edition chip on a multi-edition day.
  final ValueChanged<String> onSelectEdition;

  /// Called when the user taps `历史日历`.
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    final ordered = dateIndex.orderedUniqueDates;
    if (ordered.isEmpty) {
      return const SizedBox.shrink();
    }

    final newestDate = ordered.first;
    final visibleDates = ordered.take(maxRecentPills).toList();
    // Surface an older selected historical date at the front so the user always
    // sees which archive day is active without opening the calendar again.
    if (selectedDate != null &&
        dateIndex.availableDates.contains(selectedDate) &&
        !visibleDates.contains(selectedDate)) {
      visibleDates.insert(0, selectedDate!);
    }

    final editions = selectedDate != null
        ? dateIndex.editionsForDate(selectedDate!)
        : const <BroadcastDate>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: adaptiveScrollPhysics(context),
                  padding: const EdgeInsets.only(right: 8),
                  itemCount: visibleDates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final isoDate = visibleDates[index];
                    final isSelected = isoDate == selectedDate;
                    return _DatePill(
                      label: formatDatePillLabel(
                        isoDate,
                        referenceDate: newestDate,
                      ),
                      selected: isSelected,
                      onTap: () => onSelectDate(isoDate),
                    );
                  },
                ),
              ),
            ),
            Container(
              width: 1,
              height: 18,
              color: extraColors.dividerHairline,
            ),
            const SizedBox(width: 8),
            AdaptivePressCard(
              borderRadius: BorderRadius.circular(17),
              color: extraColors.subtleSurface,
              onTap: onOpenCalendar,
              semanticLabel: '历史日历',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      isCupertino
                          ? CupertinoIcons.calendar
                          : Icons.calendar_month_rounded,
                      size: 15,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '历史日历',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (editions.length > 1) ...<Widget>[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: adaptiveScrollPhysics(context),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < editions.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  _EditionChip(
                    label: '第 ${i + 1} 档',
                    selected: editions[i].id == selectedEditionId,
                    onTap: () => onSelectEdition(editions[i].id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill({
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
      borderRadius: BorderRadius.circular(17),
      color: selected ? colorScheme.primary : extraColors.subtleSurface,
      onTap: onTap,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? colorScheme.onPrimary : colorScheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditionChip extends StatelessWidget {
  const _EditionChip({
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
      borderRadius: BorderRadius.circular(14),
      color: selected
          ? colorScheme.primaryContainer
          : extraColors.subtleSurface,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 12,
            color: selected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
