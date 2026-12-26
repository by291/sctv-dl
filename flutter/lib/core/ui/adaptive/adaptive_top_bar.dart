import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/sctv_extra_colors.dart';
import 'platform_adaptive.dart';

/// Platform-adaptive top bar unifying back button, title, optional subtitle,
/// and trailing actions across Home, Library, Downloads, Search, and Settings.
class AdaptiveTopBar extends StatelessWidget {
  /// Creates an [AdaptiveTopBar].
  const AdaptiveTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.showBackButton = false,
    this.onBack,
    this.trailing,
    this.bottom,
    this.showBottomDivider = false,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 10),
  });

  /// Primary screen heading.
  final String title;

  /// Optional secondary caption rendered beneath [title].
  final String? subtitle;

  /// Optional custom leading widget; overrides [showBackButton] when provided.
  final Widget? leading;

  /// Whether to render a platform-adaptive back button.
  final bool showBackButton;

  /// Back button callback; defaults to `Navigator.of(context).maybePop()`.
  final VoidCallback? onBack;

  /// Optional trailing action widget(s) rendered on the right edge.
  final Widget? trailing;

  /// Optional sub-header widget (for example, a segmented control).
  final Widget? bottom;

  /// Whether to draw a subtle 1px hairline beneath the top bar.
  final bool showBottomDivider;

  /// Outer padding applied inside the safe area around the header row.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    final Widget? resolvedLeading =
        leading ??
        (showBackButton
            ? AdaptiveBackButton(
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              )
            : null);

    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (resolvedLeading != null) ...<Widget>[
                      resolvedLeading,
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          if (subtitle != null &&
                              subtitle!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...<Widget>[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
                if (bottom != null) ...<Widget>[
                  const SizedBox(height: 12),
                  bottom!,
                ],
              ],
            ),
          ),
          if (showBottomDivider)
            Divider(height: 1, color: extraColors.dividerHairline),
        ],
      ),
    );
  }
}

/// Platform-native back button (`CupertinoIcons.back` on iOS,
/// `Icons.arrow_back_rounded` on Android).
class AdaptiveBackButton extends StatelessWidget {
  /// Creates an [AdaptiveBackButton].
  const AdaptiveBackButton({
    super.key,
    required this.onPressed,
    this.tooltip = '返回',
    this.color,
  });

  /// Tap callback.
  final VoidCallback onPressed;

  /// Semantic tooltip label.
  final String tooltip;

  /// Optional foreground icon tint.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? Theme.of(context).colorScheme.onSurface;
    if (isCupertinoPlatform(context)) {
      return Semantics(
        button: true,
        label: tooltip,
        child: CupertinoButton(
          padding: const EdgeInsets.all(6),
          minimumSize: const Size.square(36),
          onPressed: onPressed,
          child: Icon(CupertinoIcons.back, size: 22, color: resolvedColor),
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
      icon: Icon(Icons.arrow_back_rounded, color: resolvedColor),
    );
  }
}

/// Compact platform-adaptive text action button used in top bars, section
/// headers, and queue controls.
class AdaptiveTextActionButton extends StatelessWidget {
  /// Creates an [AdaptiveTextActionButton].
  const AdaptiveTextActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.destructive = false,
    this.icon,
  });

  /// Visible button caption.
  final String label;

  /// Tap handler; disables the button when `null`.
  final VoidCallback? onPressed;

  /// Whether to render the label in destructive error color.
  final bool destructive;

  /// Optional leading icon.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = onPressed == null
        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.45)
        : (destructive ? colorScheme.error : colorScheme.primary);

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ],
    );

    if (isCupertinoPlatform(context)) {
      return CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: const Size(36, 36),
        onPressed: onPressed,
        child: content,
      );
    }

    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: foreground,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(36, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      child: content,
    );
  }
}
