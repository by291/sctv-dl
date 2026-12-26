import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../features/bookmarks/bookmarks_screen.dart';
import '../features/downloads/downloads_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/watch/watch_screen.dart';
import 'adaptive_app_shell.dart';

/// Builder signature for top-level tab and root-navigator screens.
typedef SctvRouteWidgetBuilder =
    Widget Function(BuildContext context, GoRouterState state);

/// Builder signature for the `/watch` destination receiving typed [WatchRouteArgs].
typedef SctvWatchWidgetBuilder =
    Widget Function(
      BuildContext context,
      GoRouterState state,
      WatchRouteArgs args,
    );

/// Typed route constants and URI builders for the entire mobile navigation graph.
abstract final class SctvRoutes {
  /// Home discovery branch path.
  static const String home = '/home';

  /// Single-video bookmarks branch path.
  static const String bookmarks = '/bookmarks';

  /// Offline downloads manager branch path.
  static const String downloads = '/downloads';

  /// Level-2 watch history route pushed solely from Home's `继续观看 → 全部 ›`.
  static const String history = '/history';

  /// Full-screen Quick Jump search route.
  static const String search = '/search';

  /// Application settings route.
  static const String settings = '/settings';

  /// Base path for online and offline video playback.
  static const String watchPath = '/watch';

  /// Builds a typed `/watch` route URI preserving Snowflake IDs as strings.
  ///
  /// Null and blank parameters are omitted so generated URIs stay clean and
  /// canonical.
  static String watch({
    String? programmeId,
    String? dateId,
    String? dateFallback,
    String? videoId,
    String? offlineContentId,
  }) {
    final queryParameters = <String, String>{};
    _putIfPresent(queryParameters, 'programmeId', programmeId);
    _putIfPresent(queryParameters, 'dateId', dateId);
    _putIfPresent(queryParameters, 'dateFallback', dateFallback);
    _putIfPresent(queryParameters, 'videoId', videoId);
    _putIfPresent(queryParameters, 'offlineContentId', offlineContentId);

    return Uri(
      path: watchPath,
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    ).toString();
  }

  static void _putIfPresent(
    Map<String, String> target,
    String key,
    String? value,
  ) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      target[key] = trimmed;
    }
  }
}

/// Canonical immutable route arguments for [SctvRoutes.watchPath] and
/// `watchControllerProvider` family keys.
@immutable
final class WatchRouteArgs {
  /// Creates immutable [WatchRouteArgs].
  const WatchRouteArgs({
    this.programmeId,
    this.dateId,
    this.dateFallback,
    this.videoId,
    this.offlineContentId,
  });

  /// Parses [WatchRouteArgs] from URI query parameters, normalizing blanks to `null`.
  factory WatchRouteArgs.fromQueryParameters(
    Map<String, String> queryParameters,
  ) {
    return WatchRouteArgs(
      programmeId: _clean(queryParameters['programmeId']),
      dateId: _clean(queryParameters['dateId']),
      dateFallback: _clean(queryParameters['dateFallback']),
      videoId: _clean(queryParameters['videoId']),
      offlineContentId: _clean(queryParameters['offlineContentId']),
    );
  }

  /// Target programme ID (preserved as String for 19-digit Snowflake IDs).
  final String? programmeId;

  /// Specific broadcast edition ID to open.
  final String? dateId;

  /// Fallback calendar date (`YYYY-MM-DD`) for closest-date archive resolution.
  final String? dateFallback;

  /// Specific clip or episode ID to start playing.
  final String? videoId;

  /// Content ID for zero-network offline playback mode.
  final String? offlineContentId;

  /// Whether this route opens in zero-network offline playback mode.
  bool get isOfflineMode => offlineContentId != null;

  /// Whether at least one valid target (`programmeId` or `offlineContentId`) is present.
  bool get hasValidTarget =>
      (programmeId != null && programmeId!.isNotEmpty) || isOfflineMode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WatchRouteArgs &&
          other.programmeId == programmeId &&
          other.dateId == dateId &&
          other.dateFallback == dateFallback &&
          other.videoId == videoId &&
          other.offlineContentId == offlineContentId;

  @override
  int get hashCode =>
      Object.hash(programmeId, dateId, dateFallback, videoId, offlineContentId);

  static String? _clean(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

/// Creates the application [GoRouter] with a stateful 3-tab shell, root-level
/// full-screen routes, `/watch` parameter validation, and a calm error fallback.
GoRouter createSctvRouter({
  GlobalKey<NavigatorState>? rootNavigatorKey,
  String initialLocation = SctvRoutes.home,
  SctvRouteWidgetBuilder? homeBuilder,
  SctvRouteWidgetBuilder? bookmarksBuilder,
  SctvRouteWidgetBuilder? downloadsBuilder,
  SctvWatchWidgetBuilder? watchBuilder,
  SctvRouteWidgetBuilder? historyBuilder,
  SctvRouteWidgetBuilder? searchBuilder,
  SctvRouteWidgetBuilder? settingsBuilder,
  void Function(String path, Page<void> page)? onRootPageBuilt,
}) {
  final resolvedRootKey =
      rootNavigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'sctvRootNav');

  Page<void> buildRootPage({
    required BuildContext context,
    required GoRouterState state,
    required String path,
    required Widget child,
  }) {
    final page = buildAdaptivePage<void>(
      context: context,
      key: state.pageKey,
      name: path,
      child: child,
    );
    onRootPageBuilt?.call(path, page);
    return page;
  }

  return GoRouter(
    navigatorKey: resolvedRootKey,
    initialLocation: initialLocation,
    errorBuilder: (context, state) => Scaffold(
      body: StateMessageView(
        icon: Icons.explore_off_outlined,
        title: '页面不存在',
        message: '未找到对应页面，请返回首页继续浏览。',
        actionLabel: '返回首页',
        onAction: () => context.go(SctvRoutes.home),
      ),
    ),
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdaptiveAppShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: SctvRoutes.home,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  name: SctvRoutes.home,
                  child:
                      homeBuilder?.call(context, state) ?? const HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: SctvRoutes.bookmarks,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  name: SctvRoutes.bookmarks,
                  child:
                      bookmarksBuilder?.call(context, state) ??
                      const BookmarksScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: SctvRoutes.downloads,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  name: SctvRoutes.downloads,
                  child:
                      downloadsBuilder?.call(context, state) ??
                      const DownloadsScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: resolvedRootKey,
        path: SctvRoutes.watchPath,
        redirect: (context, state) {
          final args = WatchRouteArgs.fromQueryParameters(
            state.uri.queryParameters,
          );
          return args.hasValidTarget ? null : SctvRoutes.home;
        },
        pageBuilder: (context, state) {
          final args = WatchRouteArgs.fromQueryParameters(
            state.uri.queryParameters,
          );
          return buildRootPage(
            context: context,
            state: state,
            path: SctvRoutes.watchPath,
            child:
                watchBuilder?.call(context, state, args) ??
                WatchScreen(
                  programmeId: args.programmeId ?? '',
                  dateId: args.dateId,
                  dateFallback: args.dateFallback,
                  videoId: args.videoId,
                  offlineContentId: args.offlineContentId,
                ),
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: resolvedRootKey,
        path: SctvRoutes.history,
        pageBuilder: (context, state) => buildRootPage(
          context: context,
          state: state,
          path: SctvRoutes.history,
          child: historyBuilder?.call(context, state) ?? const HistoryScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: resolvedRootKey,
        path: SctvRoutes.search,
        pageBuilder: (context, state) => buildRootPage(
          context: context,
          state: state,
          path: SctvRoutes.search,
          child: searchBuilder?.call(context, state) ?? const SearchScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: resolvedRootKey,
        path: SctvRoutes.settings,
        pageBuilder: (context, state) => buildRootPage(
          context: context,
          state: state,
          path: SctvRoutes.settings,
          child:
              settingsBuilder?.call(context, state) ?? const SettingsScreen(),
        ),
      ),
    ],
  );
}

/// Shared Riverpod provider exposing the application [GoRouter] instance.
final sctvRouterProvider = Provider<GoRouter>((ref) {
  final router = createSctvRouter();
  ref.onDispose(router.dispose);
  return router;
});
