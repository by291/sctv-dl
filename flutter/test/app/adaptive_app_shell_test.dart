import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/app/adaptive_app_shell.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';

void main() {
  group('SctvRoutes', () {
    test('builds /watch URI with only non-empty query parameters', () {
      final onlineUri = SctvRoutes.watch(
        programmeId: '1890123456789012345',
        dateId: '1890123456789099999',
        dateFallback: '2026-12-20',
        videoId: '1890123456789055555',
      );
      final parsedOnline = Uri.parse(onlineUri);

      expect(parsedOnline.path, equals('/watch'));
      expect(
        parsedOnline.queryParameters,
        equals(<String, String>{
          'programmeId': '1890123456789012345',
          'dateId': '1890123456789099999',
          'dateFallback': '2026-12-20',
          'videoId': '1890123456789055555',
        }),
      );

      final offlineUri = SctvRoutes.watch(
        offlineContentId: '1890123456789077777',
      );
      final parsedOffline = Uri.parse(offlineUri);
      final args =
          WatchRouteArgs.fromQueryParameters(parsedOffline.queryParameters);

      expect(parsedOffline.path, equals('/watch'));
      expect(parsedOffline.queryParameters.keys, equals(<String>['offlineContentId']));
      expect(args.offlineContentId, equals('1890123456789077777'));
      expect(args.programmeId, isNull);
    });
  });

  group('AdaptiveAppShell & SctvRouter', () {
    testWidgets(
      'iOS phone renders CupertinoTabBar, preserves branch state, and hides bar on /history',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        Page<dynamic>? capturedHistoryPage;
        final router = createSctvRouter(
          homeBuilder: (context, state) => const _CounterTabView(label: '首页'),
          bookmarksBuilder: (context, state) =>
              const _CounterTabView(label: '收藏'),
          downloadsBuilder: (context, state) =>
              const _CounterTabView(label: '下载'),
          historyBuilder: (context, state) => const Scaffold(
            body: Center(child: Text('观看历史页面')),
          ),
          onRootPageBuilt: (path, page) {
            if (path == SctvRoutes.history) {
              capturedHistoryPage = page;
            }
          },
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userPreferencesProvider.overrideWith(
                (ref) => Stream<UserPreferences>.value(UserPreferences.defaults),
              ),
              activeDownloadCountProvider.overrideWith(
                (ref) => Stream<int>.value(2),
              ),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AdaptiveAppShell), findsOneWidget);
        expect(find.byType(CupertinoTabBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);

        final shellScaffold = tester.widget<Scaffold>(
          find
              .descendant(
                of: find.byType(AdaptiveAppShell),
                matching: find.byType(Scaffold),
              )
              .first,
        );
        expect(shellScaffold.extendBody, isTrue);

        expect(find.text('首页'), findsOneWidget);
        expect(find.text('收藏'), findsOneWidget);
        expect(find.text('下载'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);

        // Mutate state in the Home branch before switching tabs.
        await tester.tap(find.byKey(const ValueKey<String>('inc-首页')));
        await tester.pump();
        expect(find.text('count:1'), findsOneWidget);

        await tester.tap(find.text('收藏'));
        await tester.pumpAndSettle();
        expect(find.text('count:0'), findsOneWidget);

        await tester.tap(find.text('下载'));
        await tester.pumpAndSettle();
        expect(find.text('count:0'), findsOneWidget);

        // Return to Home branch and verify state survived tab switches.
        await tester.tap(find.text('首页'));
        await tester.pumpAndSettle();
        expect(find.text('count:1'), findsOneWidget);

        // Push root-navigator route /history and verify tab bar disappears.
        unawaited(router.push(SctvRoutes.history));
        await tester.pumpAndSettle();

        expect(find.text('观看历史页面'), findsOneWidget);
        expect(find.byType(CupertinoTabBar), findsNothing);
        expect(capturedHistoryPage, isA<CupertinoPage<void>>());

        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(CupertinoTabBar), findsOneWidget);
        expect(find.text('count:1'), findsOneWidget);
      },
    );

    testWidgets(
      'Android phone renders M3 NavigationBar with live download badge and MaterialPage root routes',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final activeCountController = StreamController<int>.broadcast();
        addTearDown(activeCountController.close);

        Page<dynamic>? capturedHistoryPage;
        final router = createSctvRouter(
          historyBuilder: (context, state) => const Scaffold(
            body: Center(child: Text('观看历史页面')),
          ),
          searchBuilder: (context, state) => const Scaffold(
            body: Center(child: Text('搜索页面')),
          ),
          settingsBuilder: (context, state) => const Scaffold(
            body: Center(child: Text('设置页面')),
          ),
          watchBuilder: (context, state, args) => Scaffold(
            body: Center(child: Text('播放:${args.programmeId ?? ''}')),
          ),
          onRootPageBuilt: (path, page) {
            if (path == SctvRoutes.history) {
              capturedHistoryPage = page;
            }
          },
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userPreferencesProvider.overrideWith(
                (ref) => Stream<UserPreferences>.value(UserPreferences.defaults),
              ),
              activeDownloadCountProvider.overrideWith(
                (ref) => activeCountController.stream,
              ),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(CupertinoTabBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);

        // Emit live active download counts and verify badge visibility.
        activeCountController.add(3);
        await tester.pumpAndSettle();
        expect(find.text('3'), findsOneWidget);

        activeCountController.add(120);
        await tester.pumpAndSettle();
        expect(find.text('99+'), findsOneWidget);

        activeCountController.add(0);
        await tester.pumpAndSettle();
        expect(find.text('99+'), findsNothing);

        // Verify root full-screen routes hide NavigationBar.
        unawaited(router.push(SctvRoutes.history));
        await tester.pumpAndSettle();
        expect(find.text('观看历史页面'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(capturedHistoryPage, isA<MaterialPage<void>>());
        router.pop();
        await tester.pumpAndSettle();

        unawaited(router.push(SctvRoutes.search));
        await tester.pumpAndSettle();
        expect(find.text('搜索页面'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        router.pop();
        await tester.pumpAndSettle();

        unawaited(router.push(SctvRoutes.settings));
        await tester.pumpAndSettle();
        expect(find.text('设置页面'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        router.pop();
        await tester.pumpAndSettle();

        unawaited(
          router.push(SctvRoutes.watch(programmeId: '1890123456789012345')),
        );
        await tester.pumpAndSettle();
        expect(find.text('播放:1890123456789012345'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      },
    );

    testWidgets(
      'tablet width renders NavigationRail on iOS and Android',
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
      (tester) async {
        _setViewport(tester, const Size(840, 1180));
        addTearDown(() => _resetViewport(tester));

        final router = createSctvRouter(
          homeBuilder: (context, state) => const _CounterTabView(label: '首页'),
          bookmarksBuilder: (context, state) =>
              const _CounterTabView(label: '收藏'),
          downloadsBuilder: (context, state) =>
              const _CounterTabView(label: '下载'),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userPreferencesProvider.overrideWith(
                (ref) =>
                    Stream<UserPreferences>.value(UserPreferences.defaults),
              ),
              activeDownloadCountProvider.overrideWith(
                (ref) => Stream<int>.value(4),
              ),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(CupertinoTabBar), findsNothing);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.text('4'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey<String>('inc-首页')));
        await tester.pump();
        expect(find.text('count:1'), findsOneWidget);

        await tester.tap(find.text('下载'));
        await tester.pumpAndSettle();
        expect(find.text('count:0'), findsOneWidget);

        await tester.tap(find.text('首页'));
        await tester.pumpAndSettle();
        expect(find.text('count:1'), findsOneWidget);
      },
    );

    testWidgets(
      'tablet NavigationRail strips leading safe-area padding from branch content',
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
      (tester) async {
        _setViewport(tester, const Size(840, 600));
        tester.view.padding = const FakeViewPadding(left: 44);
        addTearDown(() {
          tester.view.resetPadding();
          _resetViewport(tester);
        });

        EdgeInsets? branchPadding;
        final router = createSctvRouter(
          homeBuilder: (context, state) => Builder(
            builder: (branchContext) {
              branchPadding = MediaQuery.paddingOf(branchContext);
              return const Scaffold(body: Center(child: Text('内容区域')));
            },
          ),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userPreferencesProvider.overrideWith(
                (ref) =>
                    Stream<UserPreferences>.value(UserPreferences.defaults),
              ),
              activeDownloadCountProvider.overrideWith(
                (ref) => Stream<int>.value(0),
              ),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationRail), findsOneWidget);
        expect(branchPadding, isNotNull);
        expect(branchPadding!.left, equals(0.0));
      },
    );
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
}

void _resetViewport(WidgetTester tester) {
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

class _CounterTabView extends StatefulWidget {
  const _CounterTabView({required this.label});

  final String label;

  @override
  State<_CounterTabView> createState() => _CounterTabViewState();
}

class _CounterTabViewState extends State<_CounterTabView> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('tab:${widget.label}'),
            Text('count:$_count'),
            ElevatedButton(
              key: ValueKey<String>('inc-${widget.label}'),
              onPressed: () => setState(() => _count++),
              child: const Text('增加'),
            ),
          ],
        ),
      ),
    );
  }
}
