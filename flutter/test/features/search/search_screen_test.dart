import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/search_controller.dart';
import 'package:sctv_mobile/features/search/search_screen.dart';

import '../../fakes/fake_repositories.dart';

void main() {
  group('SearchScreen', () {
    late FakeProgrammeRepository programmeRepo;
    late FakeWatchHistoryRepository historyRepo;
    late FakeSavedVideoRepository savedRepo;
    late FakePreferencesRepository prefsRepo;
    late DateTime frozenNow;

    setUp(() {
      frozenNow = DateTime(2026, 12, 26, 20, 0);
      programmeRepo = FakeProgrammeRepository(
        programmes: _sampleProgrammes(),
        cachedClips: _sampleCachedClips(),
      );
      historyRepo = FakeWatchHistoryRepository(_sampleHistory());
      savedRepo = FakeSavedVideoRepository(_sampleSaved());
      prefsRepo = FakePreferencesRepository(
        const UserPreferences(pinnedProgrammeIds: <String>['1003']),
      );
    });

    tearDown(() async {
      programmeRepo.dispose();
      await historyRepo.dispose();
      await savedRepo.dispose();
      prefsRepo.dispose();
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
          return Scaffold(body: Center(child: Text('WATCH:${state.uri}')));
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          programmeRepositoryProvider.overrideWithValue(programmeRepo),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          savedVideoRepositoryProvider.overrideWithValue(savedRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          searchClockProvider.overrideWithValue(() => frozenNow),
          activeDownloadCountProvider.overrideWithValue(0),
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

        expect(find.byIcon(CupertinoIcons.back), findsOneWidget);
        expect(find.text('今天'), findsOneWidget);
        expect(find.text('昨天'), findsOneWidget);
        expect(find.text('前天'), findsOneWidget);

        expect(find.text('节目'), findsOneWidget);
        expect(find.text('我的收藏'), findsOneWidget);
        expect(find.text('最近观看'), findsOneWidget);
        expect(find.text('置顶'), findsOneWidget);

        // Overlapping contentId `shared-1` must appear once (under 我的收藏).
        expect(find.text('共享头条内容'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping quick date chip filters locally with zero network calls and pushes dateFallback route',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        // Cached programmes were read synchronously with zero getProgrammes() calls.
        expect(programmeRepo.getProgrammesCalls, equals(0));

        await tester.tap(find.text('昨天'));
        await tester.pumpAndSettle();

        expect(find.text('日期直达'), findsOneWidget);
        expect(find.text('今日视点 · 2026-12-25'), findsOneWidget);
        expect(find.text('若当日无播出，将自动跳转至最近一期节目'), findsOneWidget);
        expect(programmeRepo.getProgrammesCalls, equals(0));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        await tester.tap(find.text('今日视点 · 2026-12-25'));
        await tester.pumpAndSettle();

        expect(
          pushedRoutes.last,
          equals(
            SctvRoutes.watch(programmeId: '1003', dateFallback: '2026-12-25'),
          ),
        );
      },
    );

    testWidgets(
      'keyword and pinyin search shows grouped results across all sections with zero network calls',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();
        await openSearch(tester);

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

        await tester.enterText(find.byType(TextField), 'xwlb 20251001');
        await tester.pumpAndSettle();

        expect(find.text('日期直达'), findsOneWidget);
        expect(find.text('四川新闻联播 · 2025-10-01'), findsOneWidget);
        expect(programmeRepo.getProgrammesCalls, equals(0));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        await tester.tap(
          find.byKey(const ValueKey<String>('search-clear-button')),
        );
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
    savedAtEpochMs: 1700000003000,
  ),
  SavedVideoEntry(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: 'd-2',
    broadcastDate: '2026-12-25',
    contentId: 'bm-xwlb',
    title: 'xwlb收藏专题',
    coverUrl: null,
    savedAtEpochMs: 1700000002000,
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
    positionMs: 100000,
    durationMs: 300000,
    updatedAtEpochMs: 1700000003000,
  ),
  WatchHistoryEntry(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: 'd-3',
    broadcastDate: '2026-12-24',
    contentId: 'hist-xwlb',
    title: 'xwlb历史回看',
    coverUrl: null,
    positionMs: 60000,
    durationMs: 300000,
    updatedAtEpochMs: 1700000002000,
  ),
];

List<CachedEditionClip> _sampleCachedClips() => const <CachedEditionClip>[
  CachedEditionClip(
    programmeId: '1001',
    programmeName: '四川新闻联播',
    dateId: 'd-1',
    broadcastDate: '2026-12-26',
    content: ProgrammeContent(
      id: 'clip-xwlb',
      title: 'xwlb最新报道',
      coverUrl: null,
      videoUrl: 'https://fscgc.scgchc.com/xwlb.mp4',
      standardVideoUrl: null,
      pubTime: '2026-12-26 19:00:00',
      playable: true,
    ),
  ),
  CachedEditionClip(
    programmeId: '1002',
    programmeName: '新闻现场',
    dateId: 'd-2',
    broadcastDate: '2026-12-25',
    content: ProgrammeContent(
      id: 'clip-unplayable',
      title: '不可播放旧档案',
      coverUrl: null,
      videoUrl: null,
      standardVideoUrl: null,
      pubTime: '2026-12-25 18:00:00',
      playable: false,
    ),
  ),
];
