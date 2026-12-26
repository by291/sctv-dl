import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_ui/sctv_ui.dart';

import 'providers.dart';

/// Adaptive 3-tab application shell wrapping GoRouter's [StatefulNavigationShell].
///
/// Renders:
/// - `NavigationRail` on tablets (`width >= 600`) across both platforms.
/// - Translucent `CupertinoTabBar` with thin top hairline on iOS phones.
/// - Material 3 `NavigationBar` on Android phones.
class AdaptiveAppShell extends ConsumerWidget {
  /// Logical width breakpoint switching bottom navigation to a side rail.
  static const double tabletBreakpointWidth = 600.0;

  /// Creates an [AdaptiveAppShell] for [navigationShell].
  const AdaptiveAppShell({
    super.key,
    required this.navigationShell,
  });

  /// Stateful GoRouter shell preserving independent branch navigation stacks.
  final StatefulNavigationShell navigationShell;

  static const int _downloadsBranchIndex = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeDownloadCount = ref.watch(activeDownloadCountProvider).value ?? 0;
    final width = MediaQuery.sizeOf(context).width;
    final isCupertino = isCupertinoPlatform(context);

    void onSelectTab(int index) {
      navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      );
    }

    if (width >= tabletBreakpointWidth) {
      return _TabletRailScaffold(
        navigationShell: navigationShell,
        activeDownloadCount: activeDownloadCount,
        isCupertino: isCupertino,
        onSelectTab: onSelectTab,
      );
    }

    if (isCupertino) {
      return Scaffold(
        // Let scrolled content flow behind the frosted translucent CupertinoTabBar;
        // Flutter automatically exposes the bar height via MediaQuery.padding.bottom.
        extendBody: true,
        body: navigationShell,
        bottomNavigationBar: _CupertinoBottomTabBar(
          currentIndex: navigationShell.currentIndex,
          activeDownloadCount: activeDownloadCount,
          onTap: onSelectTab,
        ),
      );
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: _MaterialBottomNavBar(
        currentIndex: navigationShell.currentIndex,
        activeDownloadCount: activeDownloadCount,
        onDestinationSelected: onSelectTab,
      ),
    );
  }
}

class _TabletRailScaffold extends StatelessWidget {
  const _TabletRailScaffold({
    required this.navigationShell,
    required this.activeDownloadCount,
    required this.isCupertino,
    required this.onSelectTab,
  });

  final StatefulNavigationShell navigationShell;
  final int activeDownloadCount;
  final bool isCupertino;
  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isLtr = Directionality.of(context) == TextDirection.ltr;

    return Scaffold(
      body: Row(
        children: <Widget>[
          SafeArea(
            left: isLtr,
            right: !isLtr,
            child: NavigationRail(
              backgroundColor: colorScheme.surfaceContainerLow,
              indicatorColor:
                  colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
              selectedIconTheme: IconThemeData(color: colorScheme.primary),
              unselectedIconTheme:
                  IconThemeData(color: colorScheme.onSurfaceVariant),
              selectedLabelTextStyle: TextStyle(
                color: colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelTextStyle: TextStyle(
                color: colorScheme.onSurfaceVariant,
              ),
              labelType: NavigationRailLabelType.all,
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: onSelectTab,
              destinations: _destinations
                  .asMap()
                  .entries
                  .map(
                    (entry) => NavigationRailDestination(
                      icon: _buildMaterialIcon(
                        destination: entry.value,
                        index: entry.key,
                        selected: false,
                        isCupertino: isCupertino,
                        activeDownloadCount: activeDownloadCount,
                      ),
                      selectedIcon: _buildMaterialIcon(
                        destination: entry.value,
                        index: entry.key,
                        selected: true,
                        isCupertino: isCupertino,
                        activeDownloadCount: activeDownloadCount,
                      ),
                      label: Text(entry.value.label),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.75,
            color: extraColors.dividerHairline,
          ),
          Expanded(
            // The NavigationRail already absorbs the leading safe-area cutout, so
            // strip it from the branch subtree to avoid a duplicate blank gutter.
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: isLtr,
              removeRight: !isLtr,
              child: navigationShell,
            ),
          ),
        ],
      ),
    );
  }
}

class _CupertinoBottomTabBar extends StatelessWidget {
  const _CupertinoBottomTabBar({
    required this.currentIndex,
    required this.activeDownloadCount,
    required this.onTap,
  });

  final int currentIndex;
  final int activeDownloadCount;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: CupertinoTabBar(
          currentIndex: currentIndex,
          onTap: onTap,
          activeColor: colorScheme.primary,
          inactiveColor: colorScheme.onSurfaceVariant,
          backgroundColor:
              colorScheme.surfaceContainerLow.withValues(alpha: isDark ? 0.88 : 0.90),
          border: Border(
            top: BorderSide(
              color: extraColors.dividerHairline,
              width: 0.5,
            ),
          ),
          items: _destinations
              .asMap()
              .entries
              .map(
                (entry) => BottomNavigationBarItem(
                  icon: _buildCupertinoIcon(
                    context: context,
                    destination: entry.value,
                    index: entry.key,
                    selected: false,
                    activeDownloadCount: activeDownloadCount,
                  ),
                  activeIcon: _buildCupertinoIcon(
                    context: context,
                    destination: entry.value,
                    index: entry.key,
                    selected: true,
                    activeDownloadCount: activeDownloadCount,
                  ),
                  label: entry.value.label,
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}

class _MaterialBottomNavBar extends StatelessWidget {
  const _MaterialBottomNavBar({
    required this.currentIndex,
    required this.activeDownloadCount,
    required this.onDestinationSelected,
  });

  final int currentIndex;
  final int activeDownloadCount;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: currentIndex,
      onDestinationSelected: onDestinationSelected,
      destinations: _destinations
          .asMap()
          .entries
          .map(
            (entry) => NavigationDestination(
              icon: _buildMaterialIcon(
                destination: entry.value,
                index: entry.key,
                selected: false,
                isCupertino: false,
                activeDownloadCount: activeDownloadCount,
              ),
              selectedIcon: _buildMaterialIcon(
                destination: entry.value,
                index: entry.key,
                selected: true,
                isCupertino: false,
                activeDownloadCount: activeDownloadCount,
              ),
              label: entry.value.label,
            ),
          )
          .toList(growable: false),
    );
  }
}

Widget _buildMaterialIcon({
  required _ShellDestination destination,
  required int index,
  required bool selected,
  required bool isCupertino,
  required int activeDownloadCount,
}) {
  final iconData = isCupertino
      ? (selected ? destination.cupertinoActiveIcon : destination.cupertinoIcon)
      : (selected ? destination.materialActiveIcon : destination.materialIcon);
  final icon = Icon(iconData);

  if (index != AdaptiveAppShell._downloadsBranchIndex) {
    return icon;
  }

  return Badge(
    isLabelVisible: activeDownloadCount > 0,
    label: Text(_formatBadgeCount(activeDownloadCount)),
    child: icon,
  );
}

Widget _buildCupertinoIcon({
  required BuildContext context,
  required _ShellDestination destination,
  required int index,
  required bool selected,
  required int activeDownloadCount,
}) {
  final icon = Icon(
    selected ? destination.cupertinoActiveIcon : destination.cupertinoIcon,
  );

  if (index != AdaptiveAppShell._downloadsBranchIndex ||
      activeDownloadCount <= 0) {
    return icon;
  }

  final badgeText = _formatBadgeCount(activeDownloadCount);
  final colorScheme = Theme.of(context).colorScheme;

  return Stack(
    clipBehavior: Clip.none,
    children: <Widget>[
      icon,
      Positioned(
        top: -4,
        right: -10,
        child: Semantics(
          label: '正在下载 $activeDownloadCount 项',
          child: Container(
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                color: colorScheme.onPrimary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.0,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

String _formatBadgeCount(int count) => count > 99 ? '99+' : '$count';

final class _ShellDestination {
  const _ShellDestination({
    required this.label,
    required this.materialIcon,
    required this.materialActiveIcon,
    required this.cupertinoIcon,
    required this.cupertinoActiveIcon,
  });

  final String label;
  final IconData materialIcon;
  final IconData materialActiveIcon;
  final IconData cupertinoIcon;
  final IconData cupertinoActiveIcon;
}

const List<_ShellDestination> _destinations = <_ShellDestination>[
  _ShellDestination(
    label: '首页',
    materialIcon: Icons.home_outlined,
    materialActiveIcon: Icons.home_rounded,
    cupertinoIcon: CupertinoIcons.house,
    cupertinoActiveIcon: CupertinoIcons.house_fill,
  ),
  _ShellDestination(
    label: '收藏',
    materialIcon: Icons.bookmark_outline_rounded,
    materialActiveIcon: Icons.bookmark_rounded,
    cupertinoIcon: CupertinoIcons.bookmark,
    cupertinoActiveIcon: CupertinoIcons.bookmark_fill,
  ),
  _ShellDestination(
    label: '下载',
    materialIcon: Icons.download_outlined,
    materialActiveIcon: Icons.download_rounded,
    cupertinoIcon: CupertinoIcons.arrow_down_circle,
    cupertinoActiveIcon: CupertinoIcons.arrow_down_circle_fill,
  ),
];
