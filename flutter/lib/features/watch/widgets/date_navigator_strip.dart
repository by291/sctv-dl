import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Compact broadcast-date stepper pairing `< 上一期` / `下一期 >` buttons around
/// a centered calendar pill (`📅 2026-12-25`) that opens the 10-year archive
/// sheet, plus inline `第 1 档 / 第 2 档` chips on multi-edition days.
class DateNavigatorStrip extends StatelessWidget {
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

  /// Called when the user steps to the previous or next broadcast date.
  final ValueChanged<String> onSelectDate;

  /// Called when the user taps an edition chip on a multi-edition day.
  final ValueChanged<String> onSelectEdition;

  /// Called when the user taps the centered calendar pill.
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    if (dateIndex.orderedUniqueDates.isEmpty) {
      return const SizedBox.shrink();
    }

    final currentDate = selectedDate;
    final prevDate = currentDate != null
        ? dateIndex.previousDateOf(currentDate)
        : null;
    final nextDate = currentDate != null
        ? dateIndex.nextDateOf(currentDate)
        : null;
    final editions = currentDate != null
        ? dateIndex.editionsForDate(currentDate)
        : const <BroadcastDate>[];
    final activeEditionIndex = editions.indexWhere(
      (edition) => edition.id == selectedEditionId,
    );
    final pillLabel = _buildDatePillLabel(
      isoDate: currentDate,
      editionCount: editions.length,
      activeEditionNumber: activeEditionIndex >= 0 ? activeEditionIndex + 1 : 1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            _StepperButton(
              key: const ValueKey<String>('watch-prev-date-button'),
              label: '上一期',
              leadingIcon: isCupertino
                  ? CupertinoIcons.chevron_left
                  : Icons.chevron_left_rounded,
              enabled: prevDate != null,
              onPressed: prevDate != null ? () => onSelectDate(prevDate) : null,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: AdaptivePressCard(
                key: const ValueKey<String>('watch-calendar-button'),
                borderRadius: BorderRadius.circular(999),
                color: colorScheme.surfaceContainerHigh,
                onTap: onOpenCalendar,
                semanticLabel: '历史日历，$pillLabel',
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        isCupertino
                            ? CupertinoIcons.calendar
                            : Icons.calendar_month_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          pillLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _StepperButton(
              key: const ValueKey<String>('watch-next-date-button'),
              label: '下一期',
              trailingIcon: isCupertino
                  ? CupertinoIcons.chevron_right
                  : Icons.chevron_right_rounded,
              enabled: nextDate != null,
              onPressed: nextDate != null ? () => onSelectDate(nextDate) : null,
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

  static String _buildDatePillLabel({
    required String? isoDate,
    required int editionCount,
    required int activeEditionNumber,
  }) {
    if (isoDate == null || isoDate.trim().isEmpty) {
      return '选择日期';
    }
    if (editionCount > 1) {
      return '$isoDate · 第 $activeEditionNumber 档';
    }
    return isoDate;
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
  });

  final String label;
  final bool enabled;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final foreground = enabled
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant.withValues(alpha: 0.42);

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? onPressed : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (leadingIcon != null) ...<Widget>[
            Icon(leadingIcon, size: 17, color: foreground),
            const SizedBox(width: 2),
          ],
          Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (trailingIcon != null) ...<Widget>[
            const SizedBox(width: 2),
            Icon(trailingIcon, size: 17, color: foreground),
          ],
        ],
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

    return AdaptivePressCard(
      borderRadius: BorderRadius.circular(999),
      color: selected
          ? colorScheme.primaryContainer
          : colorScheme.surfaceContainerHigh,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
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
