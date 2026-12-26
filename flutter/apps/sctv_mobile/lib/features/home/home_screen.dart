import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../../app/routes.dart';
import 'home_controller.dart';
import 'widgets/continue_watching_shelf.dart';
import 'widgets/programme_grid.dart';
import 'widgets/spotlight_carousel.dart';

/// Primary discovery screen displaying the docked Quick Jump search pill,
/// Settings shortcut, `最新播出` spotlight carousel, `继续观看` shelf, and
/// responsive `节目广场` poster grid.
class HomeScreen extends ConsumerWidget {
  /// Creates a [HomeScreen].
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeControllerProvider);
    final watchHistory =
        ref.watch(homeWatchHistoryProvider).value ?? const <WatchHistoryEntry>[];
    final controller = ref.read(homeControllerProvider.notifier);

    Future<void> handleRefresh() async {
      final errorMessage = await controller.refresh();
      if (errorMessage != null && context.mounted) {
        showAdaptiveFeedback(context, message: errorMessage);
      }
    }

    Future<void> handleTogglePin(Programme programme) async {
      final nowPinned = await controller.togglePin(programme.id);
      if (!context.mounted) {
        return;
      }
      showAdaptiveFeedback(
        context,
        message: nowPinned ? '已置顶「${programme.name}」' : '已取消置顶「${programme.name}」',
      );
    }

    Future<void> handleLongPressProgramme(Programme programme) async {
      final isPinned = state.pinnedProgrammeIds.contains(programme.id);
      final actionLabel = isPinned ? '取消置顶' : '置顶节目';
      final shouldToggle = await _showPinActionMenu(
        context,
        programmeName: programme.name,
        actionLabel: actionLabel,
      );
      if (shouldToggle && context.mounted) {
        await handleTogglePin(programme);
      }
    }

    return Scaffold(
      body: Column(
        children: <Widget>[
          _HomeTopBar(
            onTapSearch: () => context.push(SctvRoutes.search),
            onTapSettings: () => context.push(SctvRoutes.settings),
          ),
          Expanded(
            child: AdaptiveRefreshScrollView(
              onRefresh: handleRefresh,
              slivers: _buildBodySlivers(
                context: context,
                state: state,
                watchHistory: watchHistory,
                onRetry: handleRefresh,
                onTapSpotlight: (entry) => context.push(
                  SctvRoutes.watch(
                    programmeId: entry.programmeId,
                    dateId: entry.dateId,
                    videoId: entry.videoId,
                  ),
                ),
                onTapHistoryEntry: (entry) => context.push(
                  SctvRoutes.watch(
                    programmeId: entry.programmeId,
                    dateId: entry.dateId,
                    videoId: entry.contentId,
                  ),
                ),
                onTapSeeAllHistory: () => context.push(SctvRoutes.history),
                onTapProgramme: (programme) => context.push(
                  SctvRoutes.watch(programmeId: programme.id),
                ),
                onTogglePin: handleTogglePin,
                onLongPressProgramme: handleLongPressProgramme,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBodySlivers({
    required BuildContext context,
    required HomeState state,
    required List<WatchHistoryEntry> watchHistory,
    required VoidCallback onRetry,
    required ValueChanged<SpotlightEntry> onTapSpotlight,
    required ValueChanged<WatchHistoryEntry> onTapHistoryEntry,
    required VoidCallback onTapSeeAllHistory,
    required ValueChanged<Programme> onTapProgramme,
    required ValueChanged<Programme> onTogglePin,
    required ValueChanged<Programme> onLongPressProgramme,
  }) {
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    if (state.isLoading && state.programmes.isEmpty) {
      return <Widget>[
        const _HomeLoadingSkeleton(),
        SliverToBoxAdapter(child: SizedBox(height: bottomClearance)),
      ];
    }

    if (state.errorMessage != null && state.programmes.isEmpty) {
      return <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessageView(
            icon: isCupertinoPlatform(context)
                ? CupertinoIcons.wifi_exclamationmark
                : Icons.wifi_off_rounded,
            title: state.errorMessage!,
            actionLabel: '重试',
            onAction: onRetry,
          ),
        ),
      ];
    }

    if (state.programmes.isEmpty) {
      return <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessageView(
            icon: isCupertinoPlatform(context)
                ? CupertinoIcons.tv
                : Icons.live_tv_rounded,
            title: '暂无节目',
            message: '下拉刷新或稍后重试',
            actionLabel: '刷新',
            onAction: onRetry,
          ),
        ),
      ];
    }

    return <Widget>[
      if (state.spotlightEntries.isNotEmpty)
        SliverToBoxAdapter(
          child: SpotlightCarousel(
            entries: state.spotlightEntries,
            onTapEntry: onTapSpotlight,
          ),
        ),
      if (watchHistory.isNotEmpty)
        SliverToBoxAdapter(
          child: ContinueWatchingShelf(
            entries: watchHistory,
            onTapEntry: onTapHistoryEntry,
            onTapSeeAll: onTapSeeAllHistory,
          ),
        ),
      ProgrammeGrid(
        programmes: state.sortedProgrammes,
        pinnedProgrammeIds: state.pinnedProgrammeIds,
        onTapProgramme: onTapProgramme,
        onTogglePin: onTogglePin,
        onLongPressProgramme: onLongPressProgramme,
      ),
      // Keep the final poster row scrollable clear of iOS's frosted tab bar
      // (AdaptiveAppShell uses extendBody: true on iOS phones).
      SliverToBoxAdapter(child: SizedBox(height: bottomClearance)),
    ];
  }

  Future<bool> _showPinActionMenu(
    BuildContext context, {
    required String programmeName,
    required String actionLabel,
  }) async {
    if (isCupertinoPlatform(context)) {
      final result = await showCupertinoModalPopup<bool>(
        context: context,
        builder: (sheetContext) => CupertinoActionSheet(
          title: Text(programmeName),
          actions: <Widget>[
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop(true),
              child: Text(actionLabel),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(sheetContext).pop(false),
            child: const Text('取消'),
          ),
        ),
      );
      return result ?? false;
    }

    final result = await showAdaptiveModalSheet<bool>(
      context,
      title: programmeName,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.push_pin_outlined),
            title: Text(actionLabel),
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
    return result ?? false;
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.onTapSearch,
    required this.onTapSettings,
  });

  final VoidCallback onTapSearch;
  final VoidCallback onTapSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: AdaptivePressCard(
                key: const ValueKey<String>('home-search-pill'),
                onTap: onTapSearch,
                borderRadius: BorderRadius.circular(28),
                color: colorScheme.surfaceContainerHigh,
                semanticLabel: '搜索节目、拼音或日期 (xwlb)',
                child: SizedBox(
                  height: 52,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          isCupertino
                              ? CupertinoIcons.search
                              : Icons.search_rounded,
                          size: 22,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '搜索节目、拼音或日期 (xwlb)…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (isCupertino)
              Semantics(
                button: true,
                label: '设置',
                child: CupertinoButton(
                  key: const ValueKey<String>('home-settings-button'),
                  padding: const EdgeInsets.all(10),
                  minimumSize: const Size(48, 48),
                  onPressed: onTapSettings,
                  child: Icon(
                    CupertinoIcons.settings,
                    size: 24,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              IconButton(
                key: const ValueKey<String>('home-settings-button'),
                tooltip: '设置',
                iconSize: 24,
                onPressed: onTapSettings,
                icon: Icon(
                  Icons.settings_rounded,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeLoadingSkeleton extends StatelessWidget {
  const _HomeLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = ProgrammeGrid.columnCountForWidth(width);
    const horizontalPadding = 12.0;
    const spacing = 12.0;

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const ShimmerSkeleton(
                  width: 88,
                  height: 20,
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                const SizedBox(height: 12),
                ShimmerSkeleton(
                  height: 184,
                  borderRadius: BorderRadius.circular(16),
                ),
                const SizedBox(height: 24),
                const ShimmerSkeleton(
                  width: 96,
                  height: 20,
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
              childAspectRatio: 16 / 12,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, _) => ShimmerSkeleton(
                borderRadius: BorderRadius.circular(12),
              ),
              childCount: columns * 3,
            ),
          ),
        ),
      ],
    );
  }
}
