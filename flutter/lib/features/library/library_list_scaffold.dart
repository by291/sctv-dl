import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Shared watch-progress view data used by Bookmarks and History tiles.
@immutable
final class WatchProgressDisplay {
  /// Creates a [WatchProgressDisplay].
  const WatchProgressDisplay({
    required this.fraction,
    required this.label,
    required this.isCompleted,
  });

  /// Clamped progress fraction in `[0.0, 1.0]`.
  final double fraction;

  /// Concise Chinese progress caption (`已看完` or `MM:SS / MM:SS`).
  final String label;

  /// Whether playback reached the uniform 95% completion threshold.
  final bool isCompleted;
}

/// Computes uniform watch progress display data from [entry] using
/// [isWatchCompleted] (`>= 95%`) and [formatDurationMs].
WatchProgressDisplay? buildWatchProgressDisplay(
  WatchHistoryEntry? entry, {
  bool includeUnknownDurationPosition = false,
}) {
  if (entry == null) {
    return null;
  }

  final safePosition = entry.positionMs < 0 ? 0 : entry.positionMs;
  if (entry.durationMs > 0) {
    if (isWatchCompleted(
      positionMs: safePosition,
      durationMs: entry.durationMs,
    )) {
      return const WatchProgressDisplay(
        fraction: 1.0,
        label: '已看完',
        isCompleted: true,
      );
    }

    if (safePosition <= 0 && includeUnknownDurationPosition) {
      return null;
    }

    final fraction = computeWatchProgressFraction(
      positionMs: safePosition,
      durationMs: entry.durationMs,
    );
    return WatchProgressDisplay(
      fraction: fraction,
      label:
          '${formatDurationMs(safePosition)} / ${formatDurationMs(entry.durationMs)}',
      isCompleted: false,
    );
  }

  if (includeUnknownDurationPosition && safePosition > 0) {
    return WatchProgressDisplay(
      fraction: 0.0,
      label: '已观看 ${formatDurationMs(safePosition)}',
      isCompleted: false,
    );
  }

  return null;
}

/// Shared list scaffold unifying top bar, clear confirmation action, loading,
/// error, empty state, and adaptive scrolling for Bookmarks and History screens.
class LibraryListScaffold<T> extends StatelessWidget {
  /// Creates a [LibraryListScaffold].
  const LibraryListScaffold({
    super.key,
    required this.title,
    required this.entriesAsync,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.errorIcon,
    required this.errorTitle,
    required this.onRetry,
    required this.onClearAll,
    required this.itemBuilder,
    this.showBackButton = false,
    this.onBack,
    this.destructiveClearButton = false,
    this.horizontalPadding = 16.0,
  });

  /// Primary header title (`我的收藏` or `观看历史`).
  final String title;

  /// Reactive stream value supplying library entries.
  final AsyncValue<List<T>> entriesAsync;

  /// Icon displayed when the list is empty.
  final IconData emptyIcon;

  /// Title displayed when the list is empty.
  final String emptyTitle;

  /// Subtitle displayed when the list is empty.
  final String emptyMessage;

  /// Icon displayed on stream error.
  final IconData errorIcon;

  /// Title displayed on stream error.
  final String errorTitle;

  /// Invoked when the user taps retry in the error state.
  final VoidCallback onRetry;

  /// Invoked when the user taps the trailing `清空` action.
  final VoidCallback onClearAll;

  /// Builds a single row widget for each entry.
  final Widget Function(BuildContext context, T entry) itemBuilder;

  /// Whether to render a platform-adaptive leading back button.
  final bool showBackButton;

  /// Optional back callback when [showBackButton] is `true`.
  final VoidCallback? onBack;

  /// Whether the `清空` button uses destructive error tint.
  final bool destructiveClearButton;

  /// Horizontal inset applied to the scrollable list.
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final entries = entriesAsync.value;
    final hasEntries = entries != null && entries.isNotEmpty;

    return Scaffold(
      body: Column(
        children: <Widget>[
          AdaptiveTopBar(
            title: title,
            showBackButton: showBackButton,
            onBack: onBack,
            trailing: hasEntries
                ? AdaptiveTextActionButton(
                    label: '清空',
                    destructive: destructiveClearButton,
                    onPressed: onClearAll,
                  )
                : null,
          ),
          Expanded(
            child: entriesAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator.adaptive()),
              error: (_, _) => StateMessageView(
                icon: errorIcon,
                title: errorTitle,
                message: '请稍后重试。',
                actionLabel: '重试',
                onAction: onRetry,
              ),
              data: (items) {
                if (items.isEmpty) {
                  return StateMessageView(
                    icon: emptyIcon,
                    title: emptyTitle,
                    message: emptyMessage,
                  );
                }

                // Clear iOS's frosted extendBody CupertinoTabBar.
                final bottomClearance =
                    MediaQuery.paddingOf(context).bottom + 24;

                return ListView.separated(
                  physics: adaptiveScrollPhysics(context),
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    12,
                    horizontalPadding,
                    bottomClearance,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) =>
                      itemBuilder(context, items[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
