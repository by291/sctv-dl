import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Animated bottom action bar shown while contextual batch download selection
/// is active in Watch mode.
///
/// Placed in `Scaffold.bottomNavigationBar` so Material 3 SnackBars float cleanly
/// above it while gliding in and out smoothly.
class BatchDownloadBar extends StatelessWidget {
  /// Creates a [BatchDownloadBar].
  const BatchDownloadBar({
    super.key,
    required this.visible,
    required this.selectedCount,
    required this.onEnqueue,
  });

  /// Whether the bottom bar should be shown.
  final bool visible;

  /// Number of currently selected playable episodes.
  final int selectedCount;

  /// Invoked when the primary enqueue button is tapped.
  final VoidCallback onEnqueue;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: SctvMotion.medium,
      switchInCurve: SctvMotion.standardCurve,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return SizeTransition(
          sizeFactor: animation,
          alignment: Alignment.topCenter,
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: visible
          ? _BatchDownloadBarContent(
              key: const ValueKey<String>('watch-batch-bottom-bar'),
              selectedCount: selectedCount,
              onEnqueue: onEnqueue,
            )
          : const SizedBox.shrink(
              key: ValueKey<String>('watch-batch-bottom-bar-hidden'),
            ),
    );
  }
}

class _BatchDownloadBarContent extends StatelessWidget {
  const _BatchDownloadBarContent({
    super.key,
    required this.selectedCount,
    required this.onEnqueue,
  });

  final int selectedCount;
  final VoidCallback onEnqueue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);
    final enabled = selectedCount > 0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.cardColor,
        border: Border(top: BorderSide(color: extraColors.dividerHairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: isCupertino
                ? CupertinoButton.filled(
                    padding: EdgeInsets.zero,
                    onPressed: enabled ? onEnqueue : null,
                    child: Text('加入下载队列 ($selectedCount)'),
                  )
                : FilledButton(
                    onPressed: enabled ? onEnqueue : null,
                    child: Text('加入下载队列 ($selectedCount)'),
                  ),
          ),
        ),
      ),
    );
  }
}
