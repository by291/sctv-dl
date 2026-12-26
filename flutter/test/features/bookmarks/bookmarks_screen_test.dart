import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/bookmarks/bookmarks_screen.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

void main() {
  group('BookmarksScreen', () {
    late _FakeSavedVideoRepository savedRepo;
    late _FakeWatchHistoryRepository historyRepo;

    setUp(() {
      savedRepo = _FakeSavedVideoRepository(_sampleBookmarks());
      historyRepo = _FakeWatchHistoryRepository(_sampleHistory());
    });

    tearDown(() {
      savedRepo.dispose();
      historyRepo.dispose();
    });

    Widget buildTestApp({required List<String> pushedRoutes}) {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.bookmarks,
        bookmarksBuilder: (context, state) => const BookmarksScreen(),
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
          savedVideoRepositoryProvider.overrideWithValue(savedRepo),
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
        expect(completedLabel.style?.color, equals(SctvExtraColors.light.statusSuccess));

        // Tapping a card navigates to /watch with preserved IDs.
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
          find.byKey(ValueKey<String>('bookmark-dismiss-${originalEntry.contentId}')),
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

        expect(savedRepo.clearAllCalls, equals(1));
        expect(find.text('暂无收藏视频'), findsOneWidget);
        expect(
          find.text('在播放页点击收藏按钮，即可保存视频方便随时回看。'),
          findsOneWidget,
        );
        // Hide 清空 button once empty.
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
        broadcastDate: '2026-12-25',
        contentId: 'bm-1',
        title: '成都高新区科技创新专题',
        coverUrl: null,
        savedAtEpochMs: 1700000005000,
      ),
      SavedVideoEntry(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: '2002',
        broadcastDate: '2026-12-24',
        contentId: 'bm-2',
        title: '冬日川西公路通行提示',
        coverUrl: null,
        savedAtEpochMs: 1700000002000,
      ),
    ];

List<WatchHistoryEntry> _sampleHistory() => const <WatchHistoryEntry>[
      WatchHistoryEntry(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: '2001',
        broadcastDate: '2026-12-25',
        contentId: 'bm-1',
        title: '成都高新区科技创新专题',
        coverUrl: null,
        positionMs: 750000, // 12:30
        durationMs: 1800000, // 30:00
        updatedAtEpochMs: 1700000009000,
      ),
      WatchHistoryEntry(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: '2002',
        broadcastDate: '2026-12-24',
        contentId: 'bm-2',
        title: '冬日川西公路通行提示',
        coverUrl: null,
        positionMs: 600000,
        durationMs: 600000,
        updatedAtEpochMs: 1700000008000,
      ),
    ];

class _FakeSavedVideoRepository implements SavedVideoRepository {
  _FakeSavedVideoRepository(List<SavedVideoEntry> initial)
      : _entries = List<SavedVideoEntry>.of(initial);

  final List<SavedVideoEntry> _entries;
  final StreamController<List<SavedVideoEntry>> _controller =
      StreamController<List<SavedVideoEntry>>.broadcast();
  final List<String> removedIds = <String>[];
  final List<SavedVideoEntry> savedEntries = <SavedVideoEntry>[];
  int clearAllCalls = 0;

  void _emit() {
    _entries.sort((a, b) => b.savedAtEpochMs.compareTo(a.savedAtEpochMs));
    _controller.add(List<SavedVideoEntry>.unmodifiable(_entries));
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
  Future<void> remove(String contentId) async {
    removedIds.add(contentId);
    _entries.removeWhere((entry) => entry.contentId == contentId);
    _emit();
  }

  @override
  Future<void> save(SavedVideoEntry entry) async {
    savedEntries.add(entry);
    _entries.removeWhere((item) => item.contentId == entry.contentId);
    _entries.add(entry);
    _emit();
  }

  @override
  Future<bool> toggle(SavedVideoEntry entry) async => true;

  @override
  Stream<List<SavedVideoEntry>> watchAll() {
    return Stream<List<SavedVideoEntry>>.multi(
      (controller) {
        controller.add(List<SavedVideoEntry>.unmodifiable(_entries));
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

  @override
  Stream<bool> watchIsSaved(String contentId) => Stream<bool>.value(false);
}

class _FakeWatchHistoryRepository implements WatchHistoryRepository {
  _FakeWatchHistoryRepository(this._entries);

  final List<WatchHistoryEntry> _entries;

  void dispose() {}

  @override
  Future<void> clearAll() async {}

  @override
  Future<WatchHistoryEntry?> getByContentId(String contentId) async => null;

  @override
  Future<void> remove(String contentId) async {}

  @override
  Future<void> upsert(WatchHistoryEntry entry) async {}

  @override
  Stream<List<WatchHistoryEntry>> watchAll() =>
      Stream<List<WatchHistoryEntry>>.value(_entries);
}
