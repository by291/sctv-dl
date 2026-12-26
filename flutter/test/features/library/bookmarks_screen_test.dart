import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:sctv_mobile/features/library/bookmarks_screen.dart';

import '../../fakes/fake_repositories.dart';

void main() {
  group('BookmarksScreen', () {
    late FakeSavedVideoRepository savedRepo;
    late FakeWatchHistoryRepository historyRepo;
    late FakePreferencesRepository prefsRepo;

    setUp(() {
      savedRepo = FakeSavedVideoRepository(_sampleBookmarks());
      historyRepo = FakeWatchHistoryRepository(_sampleHistory());
      prefsRepo = FakePreferencesRepository();
    });

    tearDown(() async {
      await savedRepo.dispose();
      await historyRepo.dispose();
      prefsRepo.dispose();
    });

    Widget buildTestApp({required List<String> pushedRoutes}) {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.bookmarks,
        bookmarksBuilder: (context, state) => const BookmarksScreen(),
        watchBuilder: (context, state, args) {
          pushedRoutes.add(state.uri.toString());
          return Scaffold(body: Center(child: Text('WATCH:${state.uri}')));
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          savedVideoRepositoryProvider.overrideWithValue(savedRepo),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          activeDownloadCountProvider.overrideWithValue(0),
        ],
        child: SctvApp(router: router),
      );
    }

    testWidgets(
      'shows 我的收藏 title, no history icon, linked progress bars, and navigates on tap',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        expect(find.text('我的收藏'), findsOneWidget);
        expect(find.text('清空'), findsOneWidget);

        // Spec invariant: NO history shortcut icon in the Bookmarks top bar.
        expect(find.byIcon(Icons.history), findsNothing);
        expect(find.byIcon(Icons.history_rounded), findsNothing);
        expect(find.byIcon(CupertinoIcons.clock), findsNothing);
        expect(find.byIcon(CupertinoIcons.time), findsNothing);
        expect(find.byTooltip('观看历史'), findsNothing);

        // Linked watch progress bars and formatted labels.
        expect(find.byType(ProgressOverlayBar), findsNWidgets(2));
        expect(find.text('12:30 / 30:00'), findsOneWidget);
        expect(find.text('已看完'), findsOneWidget);
        final completedLabel = tester.widget<Text>(find.text('已看完'));
        expect(
          completedLabel.style?.color,
          equals(SctvExtraColors.light.statusSuccess),
        );

        await tester.tap(find.text('成都高新区科技创新专题'));
        await tester.pumpAndSettle();
        expect(
          pushedRoutes.last,
          equals(
            SctvRoutes.watch(
              programmeId: '1001',
              dateId: '2001',
              videoId: 'bm-1',
            ),
          ),
        );
      },
    );

    testWidgets(
      'swipe endToStart removes bookmark and Undo restores original savedAtEpochMs',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        final originalEntry = _sampleBookmarks().first;
        await tester.drag(
          find.byKey(
            ValueKey<String>('bookmark-dismiss-${originalEntry.contentId}'),
          ),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        expect(savedRepo.removedIds, contains(originalEntry.contentId));
        expect(find.text('成都高新区科技创新专题'), findsNothing);
        expect(find.text('已取消收藏'), findsOneWidget);
        expect(find.text('撤销'), findsOneWidget);

        await tester.tap(find.text('撤销'));
        await tester.pumpAndSettle();

        expect(savedRepo.savedEntries, hasLength(1));
        expect(
          savedRepo.savedEntries.single.savedAtEpochMs,
          equals(originalEntry.savedAtEpochMs),
        );
        expect(savedRepo.savedEntries.single, equals(originalEntry));
        expect(find.text('成都高新区科技创新专题'), findsOneWidget);
      },
    );

    testWidgets(
      '清空 button opens adaptive destructive confirmation and reveals calm empty state',
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        await tester.tap(find.text('清空'));
        await tester.pumpAndSettle();

        expect(find.text('清空我的收藏'), findsOneWidget);
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          expect(find.byType(CupertinoAlertDialog), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(CupertinoAlertDialog),
              matching: find.text('清空'),
            ),
          );
        } else {
          expect(find.byType(AlertDialog), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('清空'),
            ),
          );
        }
        await tester.pumpAndSettle();

        expect(savedRepo.clearAllCount, equals(1));
        expect(find.text('暂无收藏视频'), findsOneWidget);
        expect(find.text('清空'), findsNothing);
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

List<SavedVideoEntry> _sampleBookmarks() => const <SavedVideoEntry>[
  SavedVideoEntry(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: '2001',
    broadcastDate: '2026-12-26',
    contentId: 'bm-1',
    title: '成都高新区科技创新专题',
    coverUrl: null,
    savedAtEpochMs: 1700000002000,
  ),
  SavedVideoEntry(
    programmeId: '1002',
    programmeName: '新闻现场',
    dateId: '2002',
    broadcastDate: '2026-12-25',
    contentId: 'bm-2',
    title: '冬季川西旅游线路推荐',
    coverUrl: null,
    savedAtEpochMs: 1700000001000,
  ),
];

List<WatchHistoryEntry> _sampleHistory() => const <WatchHistoryEntry>[
  WatchHistoryEntry(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: '2001',
    broadcastDate: '2026-12-26',
    contentId: 'bm-1',
    title: '成都高新区科技创新专题',
    coverUrl: null,
    positionMs: 750000, // 12:30
    durationMs: 1800000, // 30:00
    updatedAtEpochMs: 1700000002000,
  ),
  WatchHistoryEntry(
    programmeId: '1002',
    programmeName: '新闻现场',
    dateId: '2002',
    broadcastDate: '2026-12-25',
    contentId: 'bm-2',
    title: '冬季川西旅游线路推荐',
    coverUrl: null,
    positionMs: 960000, // 96% -> 已看完
    durationMs: 1000000,
    updatedAtEpochMs: 1700000001000,
  ),
];
