import 'package:flutter/material.dart';

import '../theme/sctv_extra_colors.dart';
import '../theme/sctv_motion.dart';

/// Shared inline informational / offline notice banner used in Watch and Search.
class NoticeBanner extends StatelessWidget {
  /// Creates a [NoticeBanner].
  const NoticeBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.actionLabel,
    this.onAction,
  });

  /// Concise notice text.
  final String message;

  /// Leading status icon.
  final IconData icon;

  /// Optional trailing action caption.
  final String? actionLabel;

  /// Optional callback invoked when [actionLabel] is tapped.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: extraColors.subtleSurface,
        borderRadius: BorderRadius.circular(SctvMotion.radiusMd),
        border: Border.all(color: extraColors.borderSubtle, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  height: 1.35,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
