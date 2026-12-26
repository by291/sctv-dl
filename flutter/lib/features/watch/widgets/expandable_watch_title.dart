import 'package:flutter/material.dart';

/// Single-line Watch clip title that truncates with an ellipsis by default so
/// switching between short and long titles never shifts the action bar or
/// episode list vertically. When the title overflows 1 line, a trailing chevron
/// appears and tapping toggles smooth expansion.
///
/// Caches the single-line `TextPainter` overflow measurement by
/// `(title, maxWidth, textScaler, style, textDirection)` so parent rebuilds
/// never re-allocate and re-layout a fresh `TextPainter`.
class ExpandableWatchTitle extends StatefulWidget {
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

  @override
  State<ExpandableWatchTitle> createState() => _ExpandableWatchTitleState();
}

class _ExpandableWatchTitleState extends State<ExpandableWatchTitle> {
  static const double _chevronWidth = 20.0;
  static const double _chevronSpacing = 4.0;

  String? _cachedTitle;
  double? _cachedMaxWidth;
  TextScaler? _cachedTextScaler;
  TextStyle? _cachedStyle;
  TextDirection? _cachedTextDirection;
  bool _cachedOverflows = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.32,
      color: colorScheme.onSurface,
    );
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final overflows = _resolveOverflows(
          text: widget.title,
          style: style,
          maxWidth: constraints.maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
        );
        final canToggle = widget.isExpanded || overflows;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canToggle ? widget.onToggleExpanded : null,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: widget.isExpanded ? null : 1,
                    overflow: widget.isExpanded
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
                      turns: widget.isExpanded ? 0.5 : 0.0,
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

  bool _resolveOverflows({
    required String text,
    required TextStyle? style,
    required double maxWidth,
    required TextDirection textDirection,
    required TextScaler textScaler,
  }) {
    if (_cachedTitle == text &&
        _cachedMaxWidth == maxWidth &&
        _cachedTextScaler == textScaler &&
        _cachedStyle == style &&
        _cachedTextDirection == textDirection) {
      return _cachedOverflows;
    }

    bool overflows = false;
    if (maxWidth.isFinite && maxWidth > 0 && text.isNotEmpty) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout(maxWidth: maxWidth);
      overflows = painter.didExceedMaxLines;
      painter.dispose();
    }

    _cachedTitle = text;
    _cachedMaxWidth = maxWidth;
    _cachedTextScaler = textScaler;
    _cachedStyle = style;
    _cachedTextDirection = textDirection;
    _cachedOverflows = overflows;
    return overflows;
  }
}
