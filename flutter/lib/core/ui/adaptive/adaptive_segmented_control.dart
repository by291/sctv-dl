import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'platform_adaptive.dart';

/// Platform-adaptive segmented selector rendering
/// [CupertinoSlidingSegmentedControl] on iOS and Material 3 [SegmentedButton]
/// on Android.
class AdaptiveSegmentedControl<T extends Object> extends StatelessWidget {
  /// Creates an [AdaptiveSegmentedControl].
  const AdaptiveSegmentedControl({
    super.key,
    required this.selected,
    required this.segments,
    required this.onChanged,
  });

  /// Currently selected segment value.
  final T selected;

  /// Ordered map of selectable values to display labels.
  final Map<T, String> segments;

  /// Invoked when the user picks a different segment.
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (isCupertinoPlatform(context)) {
      final theme = Theme.of(context);
      return SizedBox(
        width: double.infinity,
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: selected,
          onValueChanged: (value) {
            if (value != null && value != selected) {
              onChanged(value);
            }
          },
          children: <T, Widget>{
            for (final entry in segments.entries)
              entry.key: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  entry.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: entry.key == selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
          },
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: <ButtonSegment<T>>[
          for (final entry in segments.entries)
            ButtonSegment<T>(
              value: entry.key,
              label: Text(
                entry.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        selected: <T>{selected},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty && selection.first != selected) {
            onChanged(selection.first);
          }
        },
      ),
    );
  }
}
