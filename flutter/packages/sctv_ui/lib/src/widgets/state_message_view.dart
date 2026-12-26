import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../adaptive/platform_adaptive.dart';

/// Calm centered placeholder view for empty, error, or offline states.
class StateMessageView extends StatelessWidget {
  /// Creates a [StateMessageView].
  const StateMessageView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  /// Leading status icon rendered inside a soft circular halo.
  final IconData icon;

  /// Primary concise status heading.
  final String title;

  /// Optional supporting explanation.
  final String? message;

  /// Optional action button label.
  final String? actionLabel;

  /// Callback invoked when the action button is tapped.
  final VoidCallback? onAction;

  /// Whether to use compact spacing and a smaller icon halo.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAction = actionLabel != null && onAction != null;
    final haloSize = compact ? 48.0 : 64.0;
    final iconSize = compact ? 24.0 : 30.0;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 24,
          vertical: compact ? 20 : 40,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: haloSize,
                height: haloSize,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: iconSize,
                  color: colorScheme.primary,
                ),
              ),
              SizedBox(height: compact ? 12 : 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: (compact
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.titleMedium)
                    ?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              if (message != null && message!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              if (hasAction) ...<Widget>[
                SizedBox(height: compact ? 14 : 20),
                if (isCupertinoPlatform(context))
                  CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  )
                else
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 10,
                      ),
                    ),
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
