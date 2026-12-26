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
  });

  /// Leading status icon.
  final IconData icon;

  /// Primary concise status heading.
  final String title;

  /// Optional supporting explanation.
  final String? message;

  /// Optional action button label.
  final String? actionLabel;

  /// Callback invoked when the action button is tapped.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAction = actionLabel != null && onAction != null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 44,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (message != null && message!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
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
                const SizedBox(height: 20),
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
