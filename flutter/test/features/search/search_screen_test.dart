import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/pinyin_matcher.dart';
import 'package:sctv_mobile/features/search/quick_jump_engine.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/search/search_controller.dart';
import 'package:sctv_mobile/features/search/search_screen.dart';

void main() {
  group('SearchScreen', () {
    late _FakeProgrammeRepository programmeRepo;
    late _FakeWatchHistoryRepository historyRepo;
    late _FakeSavedVideoRepository savedRepo;
    late DateTime frozenNow;

    setUp(() {
      frozenNow = DateTime(2026, 12, 26, 20, 0);
      programmeRepo = _FakeProgrammeRepository(
        programmes: _sampleProgrammes(),
        cachedClips: _sampleCachedClips(),
      );
      historyRepo = _FakeWatchHistoryRepository(_sampleHistory());
      savedRepo = _FakeSavedVideoRepository(_sampleSaved());
    });

    tearDown(() {
      programmeRepo.dispose();
      historyRepo.dispose();
      savedRepo.dispose();
    });

    Widget buildTestApp({required List<String> pushedRoutes}) {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.home,
        homeBuilder: (context, state) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => context.push(SctvRoutes.search),
              child: const Text('OPEN_SEARCH'),
            ),
          ),
        ),
        searchBuilder: (context, state) => const SearchScreen(),
        watchBuilder: (context, state, args) {
          pushedRoutes.add(state.uri.toString());
          return Scaffold(
            body: Center(
              child: Text('WATCH:${state.uri}'),
            ),
          );
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          programmeRepositoryProvider.overrideWithValue(programmeRepo),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          savedVideoRepositoryProvider.overrideWithValue(savedRepo),
          searchClockProvider.overrideWithValue(() => frozenNow),
          userPreferencesProvider.overrideWith(
            (ref) => Stream<UserPreferences>.value(
              const UserPreferences(pinnedProgrammeIds: <String>['1003']),
            ),
          ),
          activeDownloadCountProvider.overrideWith(
            (ref) => Stream<int>.value(0),
          ),
        ],
        child: SctvApp(router: router),
      );
    }

    Future<void> openSearch(WidgetTester tester) async {
      await tester.tap(find.text('OPEN_SEARCH'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'zero-query view shows date chips, pinned programmes first, and deduplicated recent bookmarks & history',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

        // Adaptive Cupertino back icon on iOS.
        expect(find.byIcon(CupertinoIcons.back), findsOneWidget);

        // Quick date chips.
        expect(find.text('今天'), findsOneWidget);
        expect(find.text('昨天'), findsOneWidget);
        expect(find.text('前天'), findsOneWidget);

        // Default zero-query groups: 节目 -> 我的收藏 -> 最近观看.
        expect(find.text('节目'), findsOneWidget);
        expect(find.text('我的收藏'), findsOneWidget);
        expect(find.text('最近观看'), findsOneWidget);
        expect(find.text('置顶'), findsOneWidget);

        // Overlapping contentId `shared-1` must appear once (under 我的收藏).
        expect(find.text('共享头条内容'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping quick date chip filters locally with zero extra network calls and pushes dateFallback route',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

        // Adaptive Material back arrow on Android.
        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        final initialProgrammesCalls = programmeRepo.getProgrammesCalls;

        await tester.tap(find.text('昨天'));
        await tester.pumpAndSettle();

        expect(find.text('日期直达'), findsOneWidget);
        expect(find.text('今日视点 · 2026-12-25'), findsOneWidget);
        expect(
          find.text('若当日无播出，将自动跳转至最近一期节目'),
          findsOneWidget,
        );
        expect(programmeRepo.getProgrammesCalls, equals(initialProgrammesCalls));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        await tester.tap(find.text('今日视点 · 2026-12-25'));
        await tester.pumpAndSettle();

        expect(
          pushedRoutes.last,
          equals(
            SctvRoutes.watch(
              programmeId: '1003',
              dateFallback: '2026-12-25',
            ),
          ),
        );
      },
    );

    testWidgets(
      'keyword and pinyin search shows grouped results across all sections with zero extra network calls',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

        final initialProgrammesCalls = programmeRepo.getProgrammesCalls;

        // `xwlb` matches programme, bookmark, history, and cached latest clip.
        await tester.enterText(find.byType(TextField), 'xwlb');
        await tester.pumpAndSettle();

        expect(find.text('节目'), findsOneWidget);
        expect(find.text('我的收藏'), findsOneWidget);
        expect(find.text('观看历史'), findsOneWidget);
        expect(find.text('最新播出'), findsOneWidget);
        expect(find.text('四川新闻联播'), findsOneWidget);
        expect(find.text('xwlb收藏专题'), findsOneWidget);
        expect(find.text('xwlb历史回看'), findsOneWidget);
        expect(find.text('xwlb最新报道'), findsOneWidget);

        // Combine pinyin + date intent -> 日期直达 + 节目.
        await tester.enterText(find.byType(TextField), 'xwlb 20251001');
        await tester.pumpAndSettle();

        expect(find.text('日期直达'), findsOneWidget);
        expect(find.text('四川新闻联播 · 2025-10-01'), findsOneWidget);
        expect(programmeRepo.getProgrammesCalls, equals(initialProgrammesCalls));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        // Clear query returns to zero-query chips.
        await tester.tap(find.byKey(const ValueKey<String>('search-clear-button')));
        await tester.pumpAndSettle();
        expect(find.text('今天'), findsOneWidget);
      },
    );

    testWidgets(
      'unplayable cached clip shows feedback instead of navigating',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

        await tester.enterText(find.byType(TextField), '不可播放');
        await tester.pumpAndSettle();

        expect(find.text('暂无视频'), findsOneWidget);
        await tester.tap(find.text('不可播放旧档案'));
        await tester.pumpAndSettle();

        expect(pushedRoutes, isEmpty);
        expect(find.text('该条内容暂无可用视频'), findsOneWidget);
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

List<Programme> _sampleProgrammes() => const <Programme>[
      Programme(id: '1001', name: '四川新闻联播', coverUrl: null),
      Programme(id: '1002', name: '新闻现场', coverUrl: null),
      Programme(id: '1003', name: '今日视点', coverUrl: null),
      Programme(id: '1004', name: '阳光政务', coverUrl: null),
    ];

List<SavedVideoEntry> _sampleSaved() => const <SavedVideoEntry>[
      SavedVideoEntry(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: 'd-1',
        broadcastDate: '2026-12-26',
        contentId: 'shared-1',
        title: '共享头条内容',
        coverUrl: null,
        savedAtEpochMs: 5000,
      ),
      SavedVideoEntry(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: 'd-2',
        broadcastDate: '2026-12-25',
        contentId: 'saved-xwlb',
        title: 'xwlb收藏专题',
        coverUrl: null,
        savedAtEpochMs: 4000,
      ),
      SavedVideoEntry(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: 'd-3',
        broadcastDate: '2026-12-24',
        contentId: 'saved-3',
        title: '收藏片段3',
        coverUrl: null,
        savedAtEpochMs: 3000,
      ),
      SavedVideoEntry(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: 'd-4',
        broadcastDate: '2026-12-23',
        contentId: 'saved-4',
        title: '收藏片段4',
        coverUrl: null,
        savedAtEpochMs: 2000,
      ),
    ];

List<WatchHistoryEntry> _sampleHistory() => const <WatchHistoryEntry>[
      WatchHistoryEntry(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: 'd-1',
        broadcastDate: '2026-12-26',
        contentId: 'shared-1',
        title: '共享头条内容',
        coverUrl: null,
        positionMs: 60000,
        durationMs: 240000,
        updatedAtEpochMs: 9000,
      ),
      WatchHistoryEntry(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: 'd-5',
        broadcastDate: '2026-12-25',
        contentId: 'hist-xwlb',
        title: 'xwlb历史回看',
        coverUrl: null,
        positionMs: 120000,
        durationMs: 240000,
        updatedAtEpochMs: 8000,
      ),
      WatchHistoryEntry(
        programmeId: '1003',
        programmeName: '今日视点',
        dateId: 'd-6',
        broadcastDate: '2026-12-24',
        contentId: 'hist-2',
        title: '历史片段2',
        coverUrl: null,
        positionMs: 30000,
        durationMs: 120000,
        updatedAtEpochMs: 7000,
      ),
      WatchHistoryEntry(
        programmeId: '1004',
        programmeName: '阳光政务',
        dateId: 'd-7',
        broadcastDate: '2026-12-23',
        contentId: 'hist-3',
        title: '历史片段3',
        coverUrl: null,
        positionMs: 30000,
        durationMs: 120000,
        updatedAtEpochMs: 6000,
      ),
    ];

List<CachedEditionClip> _sampleCachedClips() => const <CachedEditionClip>[
      CachedEditionClip(
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: 'd-10',
        broadcastDate: '2026-12-26',
        content: ProgrammeContent(
          id: 'clip-xwlb',
          title: 'xwlb最新报道',
          coverUrl: null,
          videoUrl: 'https://fscgc.scgchc.com/latest.mp4',
          standardVideoUrl: null,
          pubTime: '2026-12-26 19:00:00',
          playable: true,
        ),
      ),
      CachedEditionClip(
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: 'd-11',
        broadcastDate: '2017-05-01',
        content: ProgrammeContent(
          id: 'clip-unplayable',
          title: '不可播放旧档案',
          coverUrl: null,
          videoUrl: null,
          standardVideoUrl: null,
          pubTime: '2017-05-01 12:00:00',
          playable: false,
        ),
      ),
    ];

class _FakeProgrammeRepository implements ProgrammeRepository {
  _FakeProgrammeRepository({
    required this.programmes,
    required this.cachedClips,
  });

  final List<Programme> programmes;
  final List<CachedEditionClip> cachedClips;
  final StreamController<List<CachedEditionClip>> _clipsController =
      StreamController<List<CachedEditionClip>>.broadcast();

  int getProgrammesCalls = 0;
  int getDatesCalls = 0;
  int getContentsCalls = 0;

  void dispose() {
    unawaited(_clipsController.close());
  }

  @override
  List<CachedEditionClip> get currentCachedClips => cachedClips;

  @override
  void clearCache() {}

  @override
  Future<List<ProgrammeContent>> getContents(
    String programmeId,
    String dateId, {
    bool forceRefresh = false,
  }) async {
    getContentsCalls++;
    return const <ProgrammeContent>[];
  }

  @override
  Future<List<BroadcastDate>> getDates(
    String programmeId, {
    bool forceRefresh = false,
  }) async {
    getDatesCalls++;
    return const <BroadcastDate>[];
  }

  @override
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) async {
    getProgrammesCalls++;
    return programmes;
  }

  @override
  Stream<List<CachedEditionClip>> watchCachedClips() {
    return Stream<List<CachedEditionClip>>.multi(
      (controller) {
        controller.add(cachedClips);
        final sub = _clipsController.stream.listen(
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

class _FakeSavedVideoRepository implements SavedVideoRepository {
  _FakeSavedVideoRepository(this._entries);

  final List<SavedVideoEntry> _entries;

  void dispose() {}

  @override
  Future<void> clearAll() async {}

  @override
  Future<void> remove(String contentId) async {}

  @override
  Future<void> save(SavedVideoEntry entry) async {}

  @override
  Future<bool> toggle(SavedVideoEntry entry) async => true;

  @override
  Stream<List<SavedVideoEntry>> watchAll() =>
      Stream<List<SavedVideoEntry>>.value(_entries);

  @override
  Stream<bool> watchIsSaved(String contentId) => Stream<bool>.value(false);
}
