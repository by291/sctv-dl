import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/watch/watch_controller.dart';
import 'package:sctv_mobile/features/watch/watch_screen.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  group('WatchScreen', () {
    late _FakeWatchVideoEngine fakeEngine;
    late _FakeProgrammeRepository programmeRepo;
    late _FakeSavedVideoRepository savedRepo;
    late _FakeWatchHistoryRepository historyRepo;
    late _FakeDownloadRepository downloadRepo;
    late _FakePreferencesRepository prefsRepo;
    late List<ShareParams> capturedShares;
    Object? shareError;

    setUp(() {
      fakeEngine = _FakeWatchVideoEngine();
      programmeRepo = _FakeProgrammeRepository(
        programmes: const <Programme>[
          Programme(id: '1001', name: '四川新闻联播', coverUrl: null),
        ],
        datesByProgramme: const <String, List<BroadcastDate>>{
          '1001': <BroadcastDate>[
            BroadcastDate(id: 'd-2026-12-26-1', date: '2026-12-26'),
            BroadcastDate(id: 'd-2026-12-26-2', date: '2026-12-26'),
            BroadcastDate(id: 'd-2026-12-24', date: '2026-12-24'),
            BroadcastDate(id: 'd-2017-05-10', date: '2017-05-10'),
          ],
        },
        contentsByEdition: const <String, List<ProgrammeContent>>{
          'd-2026-12-26-1': <ProgrammeContent>[
            ProgrammeContent(
              id: 'v-1',
              title: '第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章',
              coverUrl: null,
              videoUrl: 'https://fscgc.scgchc.com/v1.mp4',
              standardVideoUrl: 'https://fscgc.scgchc.com/v1_sd.mp4',
              pubTime: '2026-12-26 19:00:00',
              playable: true,
            ),
            ProgrammeContent(
              id: 'v-2',
              title: '第二条新闻：冬日蜀道文旅热持续升温',
              coverUrl: null,
              videoUrl: 'https://fscgc.scgchc.com/v2.mp4',
              standardVideoUrl: null,
              pubTime: '2026-12-26 19:08:00',
              playable: true,
            ),
            ProgrammeContent(
              id: 'v-unplayable',
              title: '第三条新闻：历史异常数据条目',
              coverUrl: null,
              videoUrl: null,
              standardVideoUrl: null,
              pubTime: '2026-12-26 19:15:00',
              playable: false,
            ),
          ],
          'd-2026-12-26-2': <ProgrammeContent>[
            ProgrammeContent(
              id: 'v-ed2-1',
              title: '第二档特别报道：晚间观察',
              coverUrl: null,
              videoUrl: 'https://fscgc.scgchc.com/v_ed2_1.mp4',
              standardVideoUrl: null,
              pubTime: '2026-12-26 22:00:00',
              playable: true,
            ),
          ],
          'd-2026-12-24': <ProgrammeContent>[
            ProgrammeContent(
              id: 'v-24-1',
              title: '12月24日重点新闻回顾',
              coverUrl: null,
              videoUrl: 'https://fscgc.scgchc.com/v24.mp4',
              standardVideoUrl: null,
              pubTime: '2026-12-24 19:00:00',
              playable: true,
            ),
          ],
          'd-2017-05-10': <ProgrammeContent>[
            ProgrammeContent(
              id: 'v-17-1',
              title: '2017年经典存档节目',
              coverUrl: null,
              videoUrl: 'http://h264.sctv-tf.com/v17.mp4',
              standardVideoUrl: null,
              pubTime: '2017-05-10 19:00:00',
              playable: true,
            ),
          ],
        },
      );
      savedRepo = _FakeSavedVideoRepository();
      historyRepo = _FakeWatchHistoryRepository();
      downloadRepo = _FakeDownloadRepository();
      prefsRepo = _FakePreferencesRepository(UserPreferences.defaults);
      capturedShares = <ShareParams>[];
      shareError = null;
    });

    tearDown(() {
      savedRepo.dispose();
      historyRepo.dispose();
      downloadRepo.dispose();
      prefsRepo.dispose();
      fakeEngine.disposeSync();
    });

    Widget buildWatchApp({
      required String initialLocation,
      List<String>? pushedLocations,
      TargetPlatform platform = TargetPlatform.android,
    }) {
      final router = GoRouter(
        initialLocation: '/home',
        routes: <RouteBase>[
          GoRoute(
            path: '/home',
            builder: (context, state) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => context.push(initialLocation),
                  child: const Text('OPEN_WATCH'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: SctvRoutes.watchPath,
            builder: (context, state) {
              final uri = state.uri.toString();
              pushedLocations?.add(uri);
              final args =
                  WatchRouteArgs.fromQueryParameters(state.uri.queryParameters);
              return WatchScreen(
                programmeId: args.programmeId ?? '',
                dateId: args.dateId,
                dateFallback: args.dateFallback,
                videoId: args.videoId,
                offlineContentId: args.offlineContentId,
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          sctvVideoEngineProvider.overrideWithValue(fakeEngine),
          sctvMediaSessionSinkProvider.overrideWithValue(null),
          programmeRepositoryProvider.overrideWithValue(programmeRepo),
          savedVideoRepositoryProvider.overrideWithValue(savedRepo),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          downloadRepositoryProvider.overrideWithValue(downloadRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          sctvShareHandlerProvider.overrideWithValue((params) async {
            if (shareError != null) {
              throw shareError!;
            }
            capturedShares.add(params);
            return ShareResult.unavailable;
          }),
          activeDownloadCountProvider.overrideWith(
            (ref) => Stream<int>.value(0),
          ),
        ],
        child: Theme(
          data: SctvTheme.light().copyWith(platform: platform),
          child: SctvApp(router: router),
        ),
      );
    }

    Future<void> openWatch(WidgetTester tester) async {
      await tester.tap(find.text('OPEN_WATCH'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'portrait online mode shows clean 3-button bar with equal widths, zero below-player clutter, and cinema top safe area',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 20);
        addTearDown(() {
          tester.view.resetPadding();
          _resetViewport(tester);
        });

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        // Cinema black safe-area wrapper sits cleanly above the 16:9 player.
        final cinemaBoxFinder =
            find.byKey(const ValueKey<String>('watch-player-safe-box'));
        expect(cinemaBoxFinder, findsOneWidget);
        final cinemaBox = tester.widget<ColoredBox>(cinemaBoxFinder);
        expect(cinemaBox.color, equals(SctvExtraColors.light.cinemaSurface));

        // Equal-width 3-button bar: 下载 / 收藏 / 分享.
        final downloadSlot =
            tester.getSize(find.byKey(const ValueKey<String>('watch-action-download')));
        final bookmarkSlot =
            tester.getSize(find.byKey(const ValueKey<String>('watch-action-bookmark')));
        final shareSlot =
            tester.getSize(find.byKey(const ValueKey<String>('watch-action-share')));
        expect(downloadSlot.width, closeTo(bookmarkSlot.width, 0.5));
        expect(bookmarkSlot.width, closeTo(shareSlot.width, 0.5));

        // Strictly zero clutter below player.
        expect(find.text('搜本期'), findsNothing);
        expect(find.text('已置顶'), findsNothing);
        expect(find.text('原画'), findsNothing);
        expect(find.text('标清'), findsNothing);
        expect(find.text('倍速'), findsNothing);
        expect(find.text('1.0x'), findsNothing);

        // Clean episode rows carry zero bookmark icons.
        final episodesSection =
            find.byKey(const ValueKey<String>('watch-episodes-section'));
        expect(episodesSection, findsOneWidget);
        expect(
          find.descendant(
            of: episodesSection,
            matching: find.byIcon(Icons.bookmark_border_rounded),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: episodesSection,
            matching: find.byIcon(Icons.bookmark_rounded),
          ),
          findsNothing,
        );

        // Episode titles render cleanly including unplayable label.
        expect(find.text('本期节目'), findsOneWidget);
        expect(find.text('暂无视频'), findsOneWidget);

        // Verify tapping Share shares episode title + broadcast info with anchor bounds.
        final shareFinder = find.byKey(const ValueKey<String>('watch-action-share'));
        final expectedOrigin = tester.getRect(shareFinder);
        await tester.tap(shareFinder);
        await tester.pumpAndSettle();
        expect(capturedShares, hasLength(1));
        expect(capturedShares.single.files, isNull);
        expect(capturedShares.single.text, contains('第一条新闻'));
        expect(capturedShares.single.text, contains('四川新闻联播'));
        expect(capturedShares.single.sharePositionOrigin, equals(expectedOrigin));

        // Verify share errors are caught cleanly and surface feedback.
        shareError = Exception('share failed');
        await tester.tap(shareFinder);
        await tester.pumpAndSettle();
        expect(find.text('分享失败，请重试'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping bookmark toggles saved state via SavedVideoRepository with haptic feedback and zero width shift',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final haptics = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments.toString());
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final bookmarkButton =
            find.byKey(const ValueKey<String>('watch-action-bookmark'));
        final beforeWidth = tester.getSize(bookmarkButton).width;

        expect(
          find.descendant(of: bookmarkButton, matching: find.text('收藏')),
          findsOneWidget,
        );
        await tester.tap(bookmarkButton);
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: bookmarkButton, matching: find.text('已收藏')),
          findsOneWidget,
        );
        expect(find.byType(SnackBar), findsOneWidget);
        expect(savedRepo.savedById.containsKey('v-1'), isTrue);
        expect(haptics, isNotEmpty);

        final afterWidth = tester.getSize(bookmarkButton).width;
        expect(afterWidth, closeTo(beforeWidth, 0.5));
      },
    );

    testWidgets(
      'dateFallback snaps to closest broadcast date, shows fallback banner, supports multi-edition switching, and disables empty dates in 10-year calendar',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(
              programmeId: '1001',
              dateFallback: '2026-12-25',
            ),
          ),
        );
        await openWatch(tester);

        // 2026-12-25 has no broadcast -> snaps to 2026-12-24 with notice banner.
        expect(
          find.textContaining('2026-12-25'),
          findsOneWidget,
        );
        expect(find.textContaining('2026-12-24'), findsWidgets);
        expect(find.text('12月24日重点新闻回顾'), findsWidgets);

        // Open 10-year historical calendar sheet and verify 3-level drill-down.
        await tester.tap(
          find.byKey(const ValueKey<String>('watch-calendar-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('选择播出日期'), findsOneWidget);
        expect(find.text('2026年12月'), findsOneWidget);

        // Day 25 in Dec 2026 is unavailable (disabled).
        final day25 = find.byKey(const ValueKey<String>('calendar-day-2026-12-25'));
        expect(day25, findsOneWidget);
        final day25Ink = tester.widget<InkWell>(
          find.descendant(of: day25, matching: find.byType(InkWell)),
        );
        expect(day25Ink.onTap, isNull);

        // Drill up Day -> Month -> Year to confirm both 2026 and 2017 are selectable.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-view-trigger')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026年'), findsOneWidget);
        expect(find.text('12月'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-view-trigger')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026年'), findsOneWidget);
        expect(find.text('2017年'), findsOneWidget);

        // Drill back down 2026年 -> 12月 -> Day view.
        await tester.tap(find.text('2026年'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('12月'));
        await tester.pumpAndSettle();

        // Tapping multi-edition day 2026-12-26 shows inline edition chips.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-day-2026-12-26')),
        );
        await tester.pumpAndSettle();
        expect(find.text('第 1 档'), findsWidgets);
        expect(find.text('第 2 档'), findsWidgets);

        // Pick edition 2 inside the calendar sheet.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-edition-d-2026-12-26-2')),
        );
        await tester.pumpAndSettle();

        expect(find.text('第二档特别报道：晚间观察'), findsWidgets);

        // Multi-edition chips remain visible inline under the date strip.
        await tester.tap(find.text('第 1 档'));
        await tester.pumpAndSettle();
        expect(find.text('第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章'), findsWidgets);
      },
    );

    testWidgets(
      'long-pressing playable episode enters multi-select, skips unplayable rows, and enqueues batch downloads',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        // Scroll slightly if needed so episode rows are visible.
        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        final rowUnplayable =
            find.byKey(const ValueKey<String>('episode-row-v-unplayable'));
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();

        // Long-press playable row enters contextual multi-select with v-1 selected.
        await tester.longPress(row1);
        await tester.pumpAndSettle();

        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        // Tap unplayable row -> must be skipped.
        await tester.ensureVisible(rowUnplayable);
        await tester.tap(rowUnplayable);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        // Tap 全选 -> selects both playable items (v-1, v-2) and skips v-unplayable.
        await tester.tap(find.text('全选'));
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

        // Enqueue batch.
        await tester.tap(find.text('加入下载队列 (2)'));
        await tester.pumpAndSettle();

        expect(downloadRepo.batchRequests, hasLength(1));
        expect(
          downloadRepo.batchRequests.single.map((r) => r.contentId).toList(),
          equals(<String>['v-1', 'v-2']),
        );
      },
    );

    testWidgets(
      'offline watch mode makes zero ProgrammeRepository calls, plays local file, shares local file, and offers online link',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedLocations = <String>[];
        downloadRepo.seedCompleted(
          const DownloadTaskRecord(
            contentId: 'off-1',
            programmeId: '1001',
            programmeName: '四川新闻联播',
            dateId: 'd-2026-12-26-1',
            broadcastDate: '2026-12-26',
            title: '离线新闻一',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/off1.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-26_off1.mp4',
            status: DownloadStatus.completed,
            downloadedBytes: 52 * 1024 * 1024,
            totalBytes: 52 * 1024 * 1024,
            localFilePath: '/tmp/sctv/off1.mp4',
            updatedAtEpochMs: 2000,
          ),
        );
        downloadRepo.seedCompleted(
          const DownloadTaskRecord(
            contentId: 'off-2',
            programmeId: '1001',
            programmeName: '四川新闻联播',
            dateId: 'd-2026-12-24',
            broadcastDate: '2026-12-24',
            title: '离线新闻二',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/off2.mp4',
            qualityLabel: '标清',
            sanitizedFilename: '2026-12-24_off2.mp4',
            status: DownloadStatus.completed,
            downloadedBytes: 18 * 1024 * 1024,
            totalBytes: 18 * 1024 * 1024,
            localFilePath: '/tmp/sctv/off2.mp4',
            updatedAtEpochMs: 1000,
          ),
        );

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(offlineContentId: 'off-1'),
            pushedLocations: pushedLocations,
          ),
        );
        await openWatch(tester);

        // Zero ProgrammeRepository calls in offline mode.
        expect(programmeRepo.getProgrammesCalls, equals(0));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        // Started local file playback immediately.
        expect(fakeEngine.loadedFiles, equals(<String>['/tmp/sctv/off1.mp4']));

        // Displays offline metadata, queue, and online link.
        expect(find.text('已离线 · 52.0 MB'), findsOneWidget);
        expect(find.text('已下载视频'), findsOneWidget);
        expect(find.text('离线新闻二'), findsOneWidget);
        expect(find.text('在线查看该节目 ›'), findsOneWidget);

        // Share button shares the verified local file with anchor bounds.
        final offlineShareFinder =
            find.byKey(const ValueKey<String>('watch-action-share'));
        final offlineShareOrigin = tester.getRect(offlineShareFinder);
        await tester.tap(offlineShareFinder);
        await tester.pumpAndSettle();
        expect(capturedShares, hasLength(1));
        expect(capturedShares.single.files, hasLength(1));
        expect(capturedShares.single.files!.single.path, equals('/tmp/sctv/off1.mp4'));
        expect(
          capturedShares.single.sharePositionOrigin,
          equals(offlineShareOrigin),
        );

        // Tapping online link navigates to online Watch route.
        await tester.tap(find.text('在线查看该节目 ›'));
        await tester.pumpAndSettle();
        expect(
          pushedLocations.last,
          equals(
            SctvRoutes.watch(
              programmeId: '1001',
              dateId: 'd-2026-12-26-1',
              videoId: 'off-1',
            ),
          ),
        );
      },
    );

    testWidgets(
      'online archive failure falls back to verified local download without blocking playback',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        programmeRepo.shouldFailDates = true;
        downloadRepo.seedCompleted(
          const DownloadTaskRecord(
            contentId: 'v-1',
            programmeId: '1001',
            programmeName: '四川新闻联播',
            dateId: 'd-2026-12-26-1',
            broadcastDate: '2026-12-26',
            title: '本地已缓存新闻',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/v1.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-26_v1.mp4',
            status: DownloadStatus.completed,
            downloadedBytes: 30 * 1024 * 1024,
            totalBytes: 30 * 1024 * 1024,
            localFilePath: '/tmp/sctv/v1.mp4',
            updatedAtEpochMs: 3000,
          ),
        );

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(
              programmeId: '1001',
              dateId: 'd-2026-12-26-1',
              videoId: 'v-1',
            ),
          ),
        );
        await openWatch(tester);

        expect(fakeEngine.loadedFiles, equals(<String>['/tmp/sctv/v1.mp4']));
        expect(find.textContaining('离线播放'), findsWidgets);
        expect(find.text('本地已缓存新闻'), findsWidgets);
      },
    );

    testWidgets(
      'tablet width renders 2-pane side-by-side layout and back button calls stopAndClearSession',
      (tester) async {
        _setViewport(tester, const Size(900, 700));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final leftPane = find.byKey(const ValueKey<String>('watch-tablet-left'));
        final rightPane = find.byKey(const ValueKey<String>('watch-tablet-right'));
        expect(leftPane, findsOneWidget);
        expect(rightPane, findsOneWidget);

        final leftRect = tester.getRect(leftPane);
        final rightRect = tester.getRect(rightPane);
        expect(rightRect.left, greaterThanOrEqualTo(leftRect.right - 2));

        // Tapping player back button pauses playback and pops back cleanly.
        await tester.tap(find.byKey(const ValueKey<String>('player-back-button')));
        await tester.pumpAndSettle();

        expect(fakeEngine.pauseCalls, greaterThanOrEqualTo(1));
        expect(find.text('OPEN_WATCH'), findsOneWidget);
      },
    );

    testWidgets(
      'tablet online failure shows error message and retry button instead of empty episode list and recovers on retry',
      (tester) async {
        _setViewport(tester, const Size(900, 700));
        addTearDown(() => _resetViewport(tester));

        programmeRepo.shouldFailDates = true;

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(find.text('本期暂无节目内容'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsNothing,
        );

        programmeRepo.shouldFailDates = false;
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();

        expect(find.text('网络连接失败，请检查网络后重试'), findsNothing);
        expect(
          find.text('第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'tablet missing offlineContentId shows error state instead of empty episode list',
      (tester) async {
        _setViewport(tester, const Size(900, 700));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(offlineContentId: 'deleted-clip'),
          ),
        );
        await openWatch(tester);

        expect(find.text('未找到该离线视频，可能已被删除'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(find.text('本期暂无节目内容'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('watch-action-share')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'switching to an empty edition clears playback queue and hides stale clip metadata and action bar',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final emptyProgrammeRepo = _FakeProgrammeRepository(
          programmes: const <Programme>[
            Programme(id: '1001', name: '四川新闻联播', coverUrl: null),
          ],
          datesByProgramme: const <String, List<BroadcastDate>>{
            '1001': <BroadcastDate>[
              BroadcastDate(id: 'd-full', date: '2026-12-26'),
              BroadcastDate(id: 'd-empty', date: '2026-12-25'),
            ],
          },
          contentsByEdition: const <String, List<ProgrammeContent>>{
            'd-full': <ProgrammeContent>[
              ProgrammeContent(
                id: 'v-full-1',
                title: '有内容期次的标题',
                coverUrl: null,
                videoUrl: 'https://fscgc.scgchc.com/v1.mp4',
                standardVideoUrl: null,
                pubTime: '2026-12-26 19:00:00',
                playable: true,
              ),
            ],
            'd-empty': <ProgrammeContent>[],
          },
        );
        programmeRepo = emptyProgrammeRepo;

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        expect(find.text('有内容期次的标题'), findsWidgets);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsOneWidget,
        );

        final pauseCallsBefore = fakeEngine.pauseCalls;
        await tester.tap(
          find.byKey(const ValueKey<String>('watch-prev-date-button')),
        );
        await tester.pumpAndSettle();

        expect(fakeEngine.pauseCalls, greaterThan(pauseCallsBefore));
        expect(find.text('本期暂无节目内容'), findsOneWidget);
        expect(find.text('有内容期次的标题'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('watch-action-bookmark')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('watch-action-share')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'toggling fullscreen and resizing across tablet breakpoint keeps player surface mounted',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

        // Enter fullscreen and return to portrait.
        await tester.tap(
          find.byKey(const ValueKey<String>('player-fullscreen-button')),
        );
        await tester.pumpAndSettle();
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

        await tester.tap(
          find.byKey(const ValueKey<String>('player-fullscreen-button')),
        );
        await tester.pumpAndSettle();
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

        // Resize across the 600px tablet breakpoint and back to phone width.
        _setViewport(tester, const Size(900, 700));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey<String>('watch-tablet-left')), findsOneWidget);
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

        _setViewport(tester, const Size(390, 844));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey<String>('watch-tablet-left')), findsNothing);
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));
      },
    );

    testWidgets(
      'long-pressing a second row while batch-selecting preserves existing selection and toggles it',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        final row2 = find.byKey(const ValueKey<String>('episode-row-v-2'));
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();

        await tester.longPress(row1);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        // Long-pressing v-2 preserves v-1 and adds v-2.
        await tester.ensureVisible(row2);
        await tester.pumpAndSettle();
        await tester.longPress(row2);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

        // Long-pressing v-2 again removes only v-2 while keeping v-1 selected.
        await tester.longPress(row2);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);
      },
    );

    testWidgets(
      'enqueueSelectedBatch failure shows feedback and preserves batch selection for retry',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        downloadRepo.shouldThrowOnEnqueueBatch = true;

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();
        await tester.longPress(row1);
        await tester.pumpAndSettle();

        await tester.tap(find.text('全选'));
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

        await tester.tap(find.text('加入下载队列 (2)'));
        await tester.pumpAndSettle();

        expect(find.text('加入下载队列失败，请重试'), findsOneWidget);
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

        // Retry succeeds and exits batch mode.
        downloadRepo.shouldThrowOnEnqueueBatch = false;
        await tester.tap(find.text('加入下载队列 (2)'));
        await tester.pumpAndSettle();

        expect(downloadRepo.batchRequests, hasLength(1));
        expect(find.text('加入下载队列 (2)'), findsNothing);
        expect(find.text('已加入 2 个下载任务'), findsOneWidget);
      },
    );

    testWidgets(
      'switching dates keeps metadata header and action bar visible while next edition loads',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pendingNextEdition = Completer<List<ProgrammeContent>>();
        programmeRepo.pendingContentsByEdition['d-2026-12-24'] =
            pendingNextEdition;

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('watch-prev-date-button')),
        );
        await tester.pump();

        // While the next edition is still loading, header & action bar stay mounted.
        expect(
          find.text('第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('watch-action-bookmark')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('watch-action-share')),
          findsOneWidget,
        );

        pendingNextEdition.complete(const <ProgrammeContent>[
          ProgrammeContent(
            id: 'v-25-1',
            title: '前一天的新闻标题',
            coverUrl: null,
            videoUrl: 'https://fscgc.scgchc.com/v25.mp4',
            standardVideoUrl: null,
            pubTime: '2026-12-25 18:30:00',
            playable: true,
          ),
        ]);
        await tester.pumpAndSettle();

        expect(find.text('前一天的新闻标题'), findsWidgets);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'episode row keeps 播放中 chip, download chip, and timestamp on a single line even in batch select',
      (tester) async {
        _setViewport(tester, const Size(360, 844));
        addTearDown(() => _resetViewport(tester));

        downloadRepo.seedCompleted(
          const DownloadTaskRecord(
            contentId: 'v-1',
            programmeId: '1001',
            programmeName: '四川新闻联播',
            dateId: 'd-2026-12-26-1',
            broadcastDate: '2026-12-26',
            title: '第一条新闻',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/v1.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-26_v1.mp4',
            status: DownloadStatus.completed,
            localFilePath: '/tmp/v1.mp4',
            updatedAtEpochMs: 1000,
          ),
        );

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();

        void expectSingleLine() {
          final playingCenterY = tester
              .getCenter(find.descendant(of: row1, matching: find.text('播放中')))
              .dy;
          final downloadedCenterY = tester
              .getCenter(find.descendant(of: row1, matching: find.text('已下载')))
              .dy;
          final timeCenterY = tester
              .getCenter(
                find.descendant(
                  of: row1,
                  matching: find.text('2026-12-26 19:00:00'),
                ),
              )
              .dy;
          expect((playingCenterY - downloadedCenterY).abs(), lessThan(2.0));
          expect((playingCenterY - timeCenterY).abs(), lessThan(2.0));
        }

        expectSingleLine();

        // Enter batch selection mode (narrows text column by 34dp) — still single line.
        await tester.longPress(row1);
        await tester.pumpAndSettle();
        expectSingleLine();
      },
    );

    testWidgets(
      'long title defaults to 1 line with stable action bar height, expands on tap, and collapses when switching episodes',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(
            initialLocation: SctvRoutes.watch(programmeId: '1001'),
          ),
        );
        await openWatch(tester);

        final actionBar =
            find.byKey(const ValueKey<String>('watch-action-download'));
        final expandIcon =
            find.byKey(const ValueKey<String>('watch-title-expand-icon'));

        // v-1 has a long title: collapsed to 1 line with trailing chevron.
        expect(expandIcon, findsOneWidget);
        final longCollapsedActionY = tester.getTopLeft(actionBar).dy;

        // Tapping title expands it and pushes action bar down.
        await tester.tap(expandIcon);
        await tester.pumpAndSettle();
        final expandedActionY = tester.getTopLeft(actionBar).dy;
        expect(expandedActionY, greaterThan(longCollapsedActionY));

        // Switching to v-2 (short 1-line title) collapses back cleanly and
        // matches the exact collapsed action bar Y of v-1 (zero height jump!).
        final row2 = find.byKey(const ValueKey<String>('episode-row-v-2'));
        await tester.ensureVisible(row2);
        await tester.pumpAndSettle();
        await tester.tap(row2);
        await tester.pumpAndSettle();

        expect(expandIcon, findsNothing);
        expect(
          tester.getTopLeft(actionBar).dy,
          closeTo(longCollapsedActionY, 0.5),
        );
      },
    );
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
}

void _resetViewport(WidgetTester tester) {
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

final class _FakeWatchVideoEngine implements SctvVideoEngine {
  final StreamController<SctvEngineSnapshot> _controller =
      StreamController<SctvEngineSnapshot>.broadcast();
  final List<String> loadedFiles = <String>[];
  final List<String> loadedUrls = <String>[];
  int pauseCalls = 0;
  int viewMountCount = 0;
  int viewDisposeCount = 0;

  @override
  Stream<SctvEngineSnapshot> get stateStream => _controller.stream;

  @override
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain}) {
    return _MountedSurfaceProbe(
      onMount: () => viewMountCount++,
      onDispose: () => viewDisposeCount++,
    );
  }

  void _emit(SctvEngineSnapshot snapshot) {
    if (!_controller.isClosed) {
      _controller.add(snapshot);
    }
  }

  @override
  Future<void> loadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  }) async {
    loadedUrls.add(url);
    _emit(
      const SctvEngineSnapshot(
        phase: SctvEnginePhase.ready,
        duration: Duration(minutes: 5),
      ),
    );
  }

  @override
  Future<void> loadFile({required String path, Duration? startAt}) async {
    loadedFiles.add(path);
    _emit(
      const SctvEngineSnapshot(
        phase: SctvEnginePhase.ready,
        duration: Duration(minutes: 5),
      ),
    );
  }

  @override
  Future<void> play() async {
    _emit(
      const SctvEngineSnapshot(
        phase: SctvEnginePhase.playing,
        duration: Duration(minutes: 5),
      ),
    );
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _emit(
      const SctvEngineSnapshot(
        phase: SctvEnginePhase.paused,
        duration: Duration(minutes: 5),
      ),
    );
  }

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<bool> isPictureInPictureSupported() async => false;

  @override
  Future<bool> enablePictureInPicture() async => false;

  void disposeSync() {
    unawaited(_controller.close());
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

final class _FakeProgrammeRepository implements ProgrammeRepository {
  _FakeProgrammeRepository({
    required this.programmes,
    required this.datesByProgramme,
    required this.contentsByEdition,
  });

  final List<Programme> programmes;
  final Map<String, List<BroadcastDate>> datesByProgramme;
  final Map<String, List<ProgrammeContent>> contentsByEdition;
  final Map<String, Completer<List<ProgrammeContent>>> pendingContentsByEdition =
      <String, Completer<List<ProgrammeContent>>>{};
  bool shouldFailDates = false;
  int getProgrammesCalls = 0;
  int getDatesCalls = 0;
  int getContentsCalls = 0;

  @override
  List<CachedEditionClip> get currentCachedClips => const <CachedEditionClip>[];

  @override
  Stream<List<CachedEditionClip>> watchCachedClips() =>
      Stream<List<CachedEditionClip>>.value(const <CachedEditionClip>[]);

  @override
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) async {
    getProgrammesCalls++;
    return programmes;
  }

  @override
  Future<List<BroadcastDate>> getDates(
    String programmeId, {
    bool forceRefresh = false,
  }) async {
    getDatesCalls++;
    if (shouldFailDates) {
      throw const NetworkFailure();
    }
    return datesByProgramme[programmeId] ?? const <BroadcastDate>[];
  }

  @override
  Future<List<ProgrammeContent>> getContents(
    String programmeId,
    String dateId, {
    bool forceRefresh = false,
  }) async {
    getContentsCalls++;
    final pending = pendingContentsByEdition[dateId];
    if (pending != null) {
      return pending.future;
    }
    return contentsByEdition[dateId] ?? const <ProgrammeContent>[];
  }

  @override
  void clearCache() {}
}

final class _FakeSavedVideoRepository implements SavedVideoRepository {
  final Map<String, SavedVideoEntry> savedById = <String, SavedVideoEntry>{};
  final StreamController<List<SavedVideoEntry>> _controller =
      StreamController<List<SavedVideoEntry>>.broadcast();

  void _emit() {
    _controller.add(savedById.values.toList(growable: false));
  }

  @override
  Stream<List<SavedVideoEntry>> watchAll() => Stream<List<SavedVideoEntry>>.multi(
        (c) {
          c.add(savedById.values.toList(growable: false));
          final sub = _controller.stream.listen(c.add);
          c.onCancel = sub.cancel;
        },
        isBroadcast: true,
      );

  @override
  Stream<bool> watchIsSaved(String contentId) =>
      watchAll().map((list) => list.any((e) => e.contentId == contentId)).distinct();

  @override
  Future<bool> toggle(SavedVideoEntry entry) async {
    if (savedById.containsKey(entry.contentId)) {
      savedById.remove(entry.contentId);
      _emit();
      return false;
    }
    savedById[entry.contentId] = entry;
    _emit();
    return true;
  }

  @override
  Future<void> save(SavedVideoEntry entry) async {
    savedById[entry.contentId] = entry;
    _emit();
  }

  @override
  Future<void> remove(String contentId) async {
    savedById.remove(contentId);
    _emit();
  }

  @override
  Future<void> clearAll() async {
    savedById.clear();
    _emit();
  }

  void dispose() {
    unawaited(_controller.close());
  }
}

final class _FakeWatchHistoryRepository implements WatchHistoryRepository {
  final Map<String, WatchHistoryEntry> _entries = <String, WatchHistoryEntry>{};
  final StreamController<List<WatchHistoryEntry>> _controller =
      StreamController<List<WatchHistoryEntry>>.broadcast();

  @override
  Stream<List<WatchHistoryEntry>> watchAll() =>
      Stream<List<WatchHistoryEntry>>.multi(
        (c) {
          c.add(_entries.values.toList(growable: false));
          final sub = _controller.stream.listen(c.add);
          c.onCancel = sub.cancel;
        },
        isBroadcast: true,
      );

  @override
  Future<WatchHistoryEntry?> getByContentId(String contentId) async =>
      _entries[contentId];

  @override
  Future<void> upsert(WatchHistoryEntry entry) async {
    _entries[entry.contentId] = entry;
    _controller.add(_entries.values.toList(growable: false));
  }

  @override
  Future<void> remove(String contentId) async {
    _entries.remove(contentId);
    _controller.add(_entries.values.toList(growable: false));
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
    _controller.add(const <WatchHistoryEntry>[]);
  }

  void dispose() {
    unawaited(_controller.close());
  }
}

final class _FakeDownloadRepository implements DownloadRepository {
  final Map<String, DownloadTaskRecord> _tasks = <String, DownloadTaskRecord>{};
  final List<List<DownloadRequest>> batchRequests = <List<DownloadRequest>>[];
  final List<DownloadRequest> singleRequests = <DownloadRequest>[];
  bool shouldThrowOnEnqueueBatch = false;
  final StreamController<List<DownloadTaskRecord>> _controller =
      StreamController<List<DownloadTaskRecord>>.broadcast();

  void seedCompleted(DownloadTaskRecord record) {
    _tasks[record.contentId] = record;
  }

  List<DownloadTaskRecord> _ordered() {
    final list = _tasks.values.toList()
      ..sort((a, b) => b.updatedAtEpochMs.compareTo(a.updatedAtEpochMs));
    return list;
  }

  @override
  Future<void> initialize() async {}

  @override
  Stream<List<DownloadTaskRecord>> watchAll() =>
      Stream<List<DownloadTaskRecord>>.multi(
        (c) {
          c.add(_ordered());
          final sub = _controller.stream.listen(c.add);
          c.onCancel = sub.cancel;
        },
        isBroadcast: true,
      );

  @override
  Stream<int> watchActiveCount() => watchAll().map(
        (list) => list
            .where(
              (t) =>
                  t.status == DownloadStatus.queued ||
                  t.status == DownloadStatus.downloading,
            )
            .length,
      );

  @override
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async {
    final task = _tasks[contentId];
    return task?.status == DownloadStatus.completed ? task : null;
  }

  @override
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) async {
    return task.status == DownloadStatus.completed &&
        (task.localFilePath?.isNotEmpty ?? false);
  }

  @override
  Future<void> enqueue(DownloadRequest request) async {
    singleRequests.add(request);
    _tasks[request.contentId] = DownloadTaskRecord(
      contentId: request.contentId,
      programmeId: request.programmeId,
      programmeName: request.programmeName,
      dateId: request.dateId,
      broadcastDate: request.broadcastDate,
      title: request.title,
      coverUrl: request.coverUrl,
      sourceUrl: request.videoUrl ?? '',
      qualityLabel: '原画',
      sanitizedFilename: '${request.contentId}.mp4',
      status: DownloadStatus.queued,
      updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    _controller.add(_ordered());
  }

  @override
  Future<void> enqueueBatch(List<DownloadRequest> requests) async {
    if (shouldThrowOnEnqueueBatch) {
      throw const StorageFailure(message: 'disk full');
    }
    batchRequests.add(List<DownloadRequest>.unmodifiable(requests));
    for (final request in requests) {
      await enqueue(request);
    }
  }

  @override
  Future<void> pause(String contentId) async {}

  @override
  Future<void> resume(String contentId) async {}

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> resumeAll() async {}

  @override
  Future<void> retry(String contentId) async {}

  @override
  Future<void> cancel(String contentId) async {}

  @override
  Future<void> delete(String contentId, {required bool deleteLocalFile}) async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

final class _FakePreferencesRepository implements PreferencesRepository {
  _FakePreferencesRepository(this._current);

  UserPreferences _current;
  final StreamController<UserPreferences> _controller =
      StreamController<UserPreferences>.broadcast();

  @override
  UserPreferences get current => _current;

  @override
  Stream<UserPreferences> watch() => Stream<UserPreferences>.multi(
        (c) {
          c.add(_current);
          final sub = _controller.stream.listen(c.add);
          c.onCancel = sub.cancel;
        },
        isBroadcast: true,
      );

  @override
  Future<void> setThemeMode(ThemePreference mode) async {
    _current = _current.copyWith(themeMode: mode);
    _controller.add(_current);
  }

  @override
  Future<void> setUseDynamicColor(bool enabled) async {
    _current = _current.copyWith(useDynamicColor: enabled);
    _controller.add(_current);
  }

  @override
  Future<void> togglePin(String programmeId) async {
    final next = List<String>.from(_current.pinnedProgrammeIds);
    if (!next.remove(programmeId)) {
      next.add(programmeId);
    }
    _current = _current.copyWith(pinnedProgrammeIds: next);
    _controller.add(_current);
  }

  @override
  Future<void> setDefaultPlaybackSpeed(double speed) async {
    _current = _current.copyWith(defaultPlaybackSpeed: speed);
    _controller.add(_current);
  }

  @override
  Future<void> setAutoPlay(bool enabled) async {
    _current = _current.copyWith(autoPlay: enabled);
    _controller.add(_current);
  }

  @override
  Future<void> setAutoPlayNext(bool enabled) async {
    _current = _current.copyWith(autoPlayNext: enabled);
    _controller.add(_current);
  }

  @override
  Future<void> setDefaultDownloadQuality(DownloadQuality quality) async {
    _current = _current.copyWith(defaultDownloadQuality: quality);
    _controller.add(_current);
  }

  @override
  Future<void> setWifiOnlyDownloads(bool enabled) async {
    _current = _current.copyWith(wifiOnlyDownloads: enabled);
    _controller.add(_current);
  }

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}

final class _MountedSurfaceProbe extends StatefulWidget {
  const _MountedSurfaceProbe({
    required this.onMount,
    required this.onDispose,
  });

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_MountedSurfaceProbe> createState() => _MountedSurfaceProbeState();
}

final class _MountedSurfaceProbeState extends State<_MountedSurfaceProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: SctvColors.cinemaBlack);
  }
}
