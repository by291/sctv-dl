import 'package:flutter/material.dart';

/// Single-line Watch clip title that truncates with an ellipsis by default so
/// switching between short and long titles never shifts the action bar or
/// episode list vertically. When the title overflows 1 line, a trailing chevron
/// appears and tapping toggles smooth expansion.
class ExpandableWatchTitle extends StatelessWidget {
  /// Creates an [ExpandableWatchTitle].
  const ExpandableWatchTitle({
    super.key,
    required this.title,
    required this.isExpanded,
    required this.onToggleExpanded,
  });

  /// Clip title text.
  final String title;

  /// Whether the full multi-line title is currently expanded.
  final bool isExpanded;

  /// Invoked when the user taps an overflowing or expanded title.
  final VoidCallback onToggleExpanded;

  static const double _chevronWidth = 20.0;
  static const double _chevronSpacing = 4.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.32,
      color: colorScheme.onSurface,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final overflows = _exceedsSingleLine(
          context: context,
          text: title,
          style: style,
          maxWidth: constraints.maxWidth,
        );
        final canToggle = isExpanded || overflows;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canToggle ? onToggleExpanded : null,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    maxLines: isExpanded ? null : 1,
                    overflow: isExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                if (canToggle) ...<Widget>[
                  const SizedBox(width: _chevronSpacing),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        key: const ValueKey<String>('watch-title-expand-icon'),
                        size: _chevronWidth,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  bool _exceedsSingleLine({
    required BuildContext context,
    required String text,
    required TextStyle? style,
    required double maxWidth,
  }) {
    if (!maxWidth.isFinite || maxWidth <= 0 || text.isEmpty) {
      return false;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    return painter.didExceedMaxLines;
  }
}
