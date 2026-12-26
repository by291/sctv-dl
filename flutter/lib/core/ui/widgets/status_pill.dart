import 'package:flutter/material.dart';

/// Compact rounded pill badge used for download status, playback quality,
/// search result badges, and selectable option pills.
class StatusPill extends StatelessWidget {
  /// Creates a [StatusPill].
  const StatusPill({
    super.key,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.icon,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    this.fontSize = 11,
  });

  /// Concise pill text.
  final String label;

  /// Foreground text and optional icon color.
  final Color foregroundColor;

  /// Pill fill color.
  final Color backgroundColor;

  /// Optional leading icon.
  final IconData? icon;

  /// Optional subtle outline border.
  final Color? borderColor;

  /// Inner padding around the icon and text.
  final EdgeInsetsGeometry padding;

  /// Text font size.
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            : null,
      ),
      child: Padding(
        padding: padding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: fontSize + 2, color: foregroundColor),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: foregroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
