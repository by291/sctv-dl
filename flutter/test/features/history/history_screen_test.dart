import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/history/history_screen.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

void main() {
  group('HistoryScreen', () {
    late _FakeWatchHistoryRepository historyRepo;

    setUp(() {
      historyRepo = _FakeWatchHistoryRepository(_sampleHistory());
    });

    tearDown(() {
      historyRepo.dispose();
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
          return Scaffold(
            body: Center(child: Text('WATCH:${state.uri}')),
          );
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          userPreferencesProvider.overrideWith(
            (ref) => Stream<UserPreferences>.value(UserPreferences.defaults),
          ),
          activeDownloadCountProvider.overrideWith(
            (ref) => Stream<int>.value(0),
          ),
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

        // Swipe removes entry and Undo restores it.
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
        expect(historyRepo.upsertedEntries.single, equals(first));
        expect(find.text('川渝铁路最新进展'), findsOneWidget);

        // Tap opens /watch.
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

        expect(historyRepo.clearAllCalls, equals(1));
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
        updatedAtEpochMs: 1700000010000,
      ),
      WatchHistoryEntry(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: '2002',
        broadcastDate: '2026-12-25',
        contentId: 'hist-2',
        title: '成都公园城市生态观察',
        coverUrl: null,
        positionMs: 900000,
        durationMs: 900000,
        updatedAtEpochMs: 1700000005000,
      ),
    ];

class _FakeWatchHistoryRepository implements WatchHistoryRepository {
  _FakeWatchHistoryRepository(List<WatchHistoryEntry> initial)
      : _entries = List<WatchHistoryEntry>.of(initial);

  final List<WatchHistoryEntry> _entries;
  final StreamController<List<WatchHistoryEntry>> _controller =
      StreamController<List<WatchHistoryEntry>>.broadcast();
  final List<String> removedIds = <String>[];
  final List<WatchHistoryEntry> upsertedEntries = <WatchHistoryEntry>[];
  int clearAllCalls = 0;

  void _emit() {
    _entries.sort((a, b) => b.updatedAtEpochMs.compareTo(a.updatedAtEpochMs));
    _controller.add(List<WatchHistoryEntry>.unmodifiable(_entries));
  }

  void dispose() {
    unawaited(_controller.close());
  }

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    _entries.clear();
    _emit();
  }

  @override
  Future<WatchHistoryEntry?> getByContentId(String contentId) async => null;

  @override
  Future<void> remove(String contentId) async {
    removedIds.add(contentId);
    _entries.removeWhere((item) => item.contentId == contentId);
    _emit();
  }

  @override
  Future<void> upsert(WatchHistoryEntry entry) async {
    upsertedEntries.add(entry);
    _entries.removeWhere((item) => item.contentId == entry.contentId);
    _entries.add(entry);
    _emit();
  }

  @override
  Stream<List<WatchHistoryEntry>> watchAll() {
    return Stream<List<WatchHistoryEntry>>.multi(
      (controller) {
        controller.add(List<WatchHistoryEntry>.unmodifiable(_entries));
        final sub = _controller.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = sub.cancel;
      },
      isBroadcast: true,
    );
  }
}
