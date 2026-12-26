import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:sctv_mobile/features/library/history_screen.dart';

import '../../fakes/fake_repositories.dart';

void main() {
  group('HistoryScreen', () {
    late FakeWatchHistoryRepository historyRepo;
    late FakePreferencesRepository prefsRepo;

    setUp(() {
      historyRepo = FakeWatchHistoryRepository(_sampleHistory());
      prefsRepo = FakePreferencesRepository();
    });

    tearDown(() async {
      await historyRepo.dispose();
      prefsRepo.dispose();
    });

    Widget buildTestApp({required List<String> pushedRoutes}) {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.home,
        homeBuilder: (context, state) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => context.push(SctvRoutes.history),
              child: const Text('OPEN_HISTORY'),
            ),
          ),
        ),
        historyBuilder: (context, state) => const HistoryScreen(),
        watchBuilder: (context, state, args) {
          pushedRoutes.add(state.uri.toString());
          return Scaffold(body: Center(child: Text('WATCH:${state.uri}')));
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          activeDownloadCountProvider.overrideWithValue(0),
        ],
        child: SctvApp(router: router),
      );
    }

    Future<void> openHistory(WidgetTester tester) async {
      await tester.tap(find.text('OPEN_HISTORY'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Level-2 screen displays platform back button, progress bars, swipe-to-delete + Undo, and navigates on tap',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openHistory(tester);

        expect(find.text('观看历史'), findsOneWidget);
        expect(find.byIcon(CupertinoIcons.back), findsOneWidget);
        expect(find.byType(CupertinoTabBar), findsNothing);
        expect(find.byType(ProgressOverlayBar), findsNWidgets(2));
        expect(find.text('05:00 / 20:00'), findsOneWidget);
        expect(find.text('已看完'), findsOneWidget);

        final first = _sampleHistory().first;
        await tester.drag(
          find.byKey(ValueKey<String>('history-dismiss-${first.contentId}')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        expect(historyRepo.removedIds, contains(first.contentId));
        expect(find.text('川渝铁路最新进展'), findsNothing);
        expect(find.text('撤销'), findsOneWidget);

        await tester.tap(find.text('撤销'));
        await tester.pumpAndSettle();
        expect(historyRepo.upserted.single, equals(first));
        expect(find.text('川渝铁路最新进展'), findsOneWidget);

        await tester.tap(find.text('川渝铁路最新进展'));
        await tester.pumpAndSettle();
        expect(
          pushedRoutes.last,
          equals(
            SctvRoutes.watch(
              programmeId: '1001',
              dateId: '2001',
              videoId: 'hist-1',
            ),
          ),
        );
      },
    );

    testWidgets(
      'Android back arrow pops and confirmed 清空 shows calm empty state',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openHistory(tester);

        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        await tester.tap(find.text('清空'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('清空'),
          ),
        );
        await tester.pumpAndSettle();

        expect(historyRepo.clearAllCount, equals(1));
        expect(find.text('暂无观看历史'), findsOneWidget);
        expect(find.text('清空'), findsNothing);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.text('OPEN_HISTORY'), findsOneWidget);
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

List<WatchHistoryEntry> _sampleHistory() => const <WatchHistoryEntry>[
  WatchHistoryEntry(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: '2001',
    broadcastDate: '2026-12-26',
    contentId: 'hist-1',
    title: '川渝铁路最新进展',
    coverUrl: null,
    positionMs: 300000, // 05:00
    durationMs: 1200000, // 20:00
    updatedAtEpochMs: 1700000002000,
  ),
  WatchHistoryEntry(
    programmeId: '1002',
    programmeName: '新闻现场',
    dateId: '2002',
    broadcastDate: '2026-12-25',
    contentId: 'hist-2',
    title: '熊猫基地新馆开园',
    coverUrl: null,
    positionMs: 960000, // 96% -> 已看完
    durationMs: 1000000,
    updatedAtEpochMs: 1700000001000,
  ),
];
