import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:sctv_mobile/features/watch/watch_screen.dart';
import 'package:share_plus/share_plus.dart';

import '../../fakes/fake_repositories.dart';
import '../../fakes/fake_video_engine.dart';

void main() {
  group('WatchScreen', () {
    late FakeVideoEngine fakeEngine;
    late FakeProgrammeRepository programmeRepo;
    late FakeSavedVideoRepository savedRepo;
    late FakeWatchHistoryRepository historyRepo;
    late FakeDownloadRepository downloadRepo;
    late FakePreferencesRepository prefsRepo;
    late List<ShareParams> capturedShares;
    Object? shareError;

    setUp(() {
      fakeEngine = FakeVideoEngine(autoEmitReadyOnLoad: true);
      programmeRepo = FakeProgrammeRepository(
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
        contentsByKey: const <String, List<ProgrammeContent>>{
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
      savedRepo = FakeSavedVideoRepository();
      historyRepo = FakeWatchHistoryRepository();
      downloadRepo = FakeDownloadRepository();
      prefsRepo = FakePreferencesRepository(UserPreferences.defaults);
      capturedShares = <ShareParams>[];
      shareError = null;
    });

    tearDown(() async {
      await savedRepo.dispose();
      await historyRepo.dispose();
      await downloadRepo.dispose();
      programmeRepo.dispose();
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
              final args = WatchRouteArgs.fromQueryParameters(
                state.uri.queryParameters,
              );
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
          activeDownloadCountProvider.overrideWithValue(0),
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final cinemaBoxFinder = find.byKey(
          const ValueKey<String>('watch-player-safe-box'),
        );
        expect(cinemaBoxFinder, findsOneWidget);
        final cinemaBox = tester.widget<ColoredBox>(cinemaBoxFinder);
        expect(cinemaBox.color, equals(SctvExtraColors.light.cinemaSurface));

        final downloadSlot = tester.getSize(
          find.byKey(const ValueKey<String>('watch-action-download')),
        );
        final bookmarkSlot = tester.getSize(
          find.byKey(const ValueKey<String>('watch-action-bookmark')),
        );
        final shareSlot = tester.getSize(
          find.byKey(const ValueKey<String>('watch-action-share')),
        );
        expect(downloadSlot.width, closeTo(bookmarkSlot.width, 0.5));
        expect(bookmarkSlot.width, closeTo(shareSlot.width, 0.5));

        expect(find.text('搜本期'), findsNothing);
        expect(find.text('已置顶'), findsNothing);
        expect(find.text('原画'), findsNothing);
        expect(find.text('标清'), findsNothing);
        expect(find.text('倍速'), findsNothing);
        expect(find.text('1.0x'), findsNothing);

        final episodesSection = find.byKey(
          const ValueKey<String>('watch-episodes-section'),
        );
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

        expect(find.text('本期节目'), findsOneWidget);
        expect(find.text('暂无视频'), findsOneWidget);

        final shareFinder = find.byKey(
          const ValueKey<String>('watch-action-share'),
        );
        final expectedOrigin = tester.getRect(shareFinder);
        await tester.tap(shareFinder);
        await tester.pumpAndSettle();
        expect(capturedShares, hasLength(1));
        expect(capturedShares.single.files, isNull);
        expect(capturedShares.single.text, contains('第一条新闻'));
        expect(capturedShares.single.text, contains('四川新闻联播'));
        expect(
          capturedShares.single.sharePositionOrigin,
          equals(expectedOrigin),
        );

        shareError = Exception('share failed');
        await tester.tap(shareFinder);
        await tester.pumpAndSettle();
        expect(find.text('分享失败，请重试'), findsOneWidget);
      },
    );

    testWidgets(
      'PiP active state renders full-bleed chrome-less player and hides below-player panes',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        expect(find.text('本期节目'), findsOneWidget);
        expect(fakeEngine.viewMountCount, equals(1));

        // Transition engine into PiP active state.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            duration: Duration(minutes: 5),
            isPipActive: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('watch-pip-container')),
          findsOneWidget,
        );
        expect(find.text('本期节目'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('player-back-button')),
          findsNothing,
        );
        // Video surface remained mounted across PiP reparenting.
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final bookmarkButton = find.byKey(
          const ValueKey<String>('watch-action-bookmark'),
        );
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
        expect(savedRepo.current.any((e) => e.contentId == 'v-1'), isTrue);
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

        expect(find.textContaining('2026-12-25'), findsOneWidget);
        expect(find.textContaining('2026-12-24'), findsWidgets);
        expect(find.text('12月24日重点新闻回顾'), findsWidgets);

        await tester.tap(
          find.byKey(const ValueKey<String>('watch-calendar-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('选择播出日期'), findsOneWidget);
        expect(find.text('2026年12月'), findsOneWidget);

        // Day 25 in Dec 2026 is unavailable (disabled).
        final day25 = find.byKey(
          const ValueKey<String>('calendar-day-2026-12-25'),
        );
        expect(day25, findsOneWidget);
        final day25Card = tester.widget<AdaptivePressCard>(
          find.descendant(of: day25, matching: find.byType(AdaptivePressCard)),
        );
        expect(day25Card.onTap, isNull);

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

        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-edition-d-2026-12-26-2')),
        );
        await tester.pumpAndSettle();

        expect(find.text('第二档特别报道：晚间观察'), findsWidgets);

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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        final rowUnplayable = find.byKey(
          const ValueKey<String>('episode-row-v-unplayable'),
        );
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();

        await tester.longPress(row1);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        await tester.ensureVisible(rowUnplayable);
        await tester.tap(rowUnplayable);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        await tester.tap(find.text('全选'));
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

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

        expect(programmeRepo.getProgrammesCalls, equals(0));
        expect(programmeRepo.getDatesCalls, equals(0));
        expect(programmeRepo.getContentsCalls, equals(0));

        expect(
          fakeEngine.loadedFiles.map((f) => f.path).toList(),
          equals(<String>['/tmp/sctv/off1.mp4']),
        );

        expect(find.text('已离线 · 52.0 MB'), findsOneWidget);
        expect(find.text('已下载视频'), findsOneWidget);
        expect(find.text('离线新闻二'), findsOneWidget);
        expect(find.text('在线查看该节目 ›'), findsOneWidget);

        final offlineShareFinder = find.byKey(
          const ValueKey<String>('watch-action-share'),
        );
        final offlineShareOrigin = tester.getRect(offlineShareFinder);
        await tester.tap(offlineShareFinder);
        await tester.pumpAndSettle();
        expect(capturedShares, hasLength(1));
        expect(capturedShares.single.files, hasLength(1));
        expect(
          capturedShares.single.files!.single.path,
          equals('/tmp/sctv/off1.mp4'),
        );
        expect(
          capturedShares.single.sharePositionOrigin,
          equals(offlineShareOrigin),
        );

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

        programmeRepo.datesError = const NetworkFailure();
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

        expect(
          fakeEngine.loadedFiles.map((f) => f.path).toList(),
          equals(<String>['/tmp/sctv/v1.mp4']),
        );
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final leftPane = find.byKey(
          const ValueKey<String>('watch-tablet-left'),
        );
        final rightPane = find.byKey(
          const ValueKey<String>('watch-tablet-right'),
        );
        expect(leftPane, findsOneWidget);
        expect(rightPane, findsOneWidget);

        final leftRect = tester.getRect(leftPane);
        final rightRect = tester.getRect(rightPane);
        expect(rightRect.left, greaterThanOrEqualTo(leftRect.right - 2));

        await tester.tap(
          find.byKey(const ValueKey<String>('player-back-button')),
        );
        await tester.pumpAndSettle();

        expect(fakeEngine.pauseCallCount, greaterThanOrEqualTo(1));
        expect(find.text('OPEN_WATCH'), findsOneWidget);
      },
    );

    testWidgets(
      'tablet online failure shows error message and retry button instead of empty episode list and recovers on retry',
      (tester) async {
        _setViewport(tester, const Size(900, 700));
        addTearDown(() => _resetViewport(tester));

        programmeRepo.datesError = const NetworkFailure();

        await tester.pumpWidget(
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(find.text('本期暂无节目内容'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsNothing,
        );

        programmeRepo.datesError = null;
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();

        expect(find.text('网络连接失败，请检查网络后重试'), findsNothing);
        expect(find.text('第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章'), findsWidgets);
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

        programmeRepo.dispose();
        programmeRepo = FakeProgrammeRepository(
          programmes: const <Programme>[
            Programme(id: '1001', name: '四川新闻联播', coverUrl: null),
          ],
          datesByProgramme: const <String, List<BroadcastDate>>{
            '1001': <BroadcastDate>[
              BroadcastDate(id: 'd-full', date: '2026-12-26'),
              BroadcastDate(id: 'd-empty', date: '2026-12-25'),
            ],
          },
          contentsByKey: const <String, List<ProgrammeContent>>{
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

        await tester.pumpWidget(
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        expect(find.text('有内容期次的标题'), findsWidgets);
        expect(
          find.byKey(const ValueKey<String>('watch-action-download')),
          findsOneWidget,
        );

        final pauseCallsBefore = fakeEngine.pauseCallCount;
        await tester.tap(
          find.byKey(const ValueKey<String>('watch-prev-date-button')),
        );
        await tester.pumpAndSettle();

        expect(fakeEngine.pauseCallCount, greaterThan(pauseCallsBefore));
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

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

        _setViewport(tester, const Size(900, 700));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('watch-tablet-left')),
          findsOneWidget,
        );
        expect(fakeEngine.viewMountCount, equals(1));
        expect(fakeEngine.viewDisposeCount, equals(0));

        _setViewport(tester, const Size(390, 844));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('watch-tablet-left')),
          findsNothing,
        );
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final row1 = find.byKey(const ValueKey<String>('episode-row-v-1'));
        final row2 = find.byKey(const ValueKey<String>('episode-row-v-2'));
        await tester.ensureVisible(row1);
        await tester.pumpAndSettle();

        await tester.longPress(row1);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (1)'), findsOneWidget);

        await tester.ensureVisible(row2);
        await tester.pumpAndSettle();
        await tester.longPress(row2);
        await tester.pumpAndSettle();
        expect(find.text('加入下载队列 (2)'), findsOneWidget);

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

        downloadRepo.enqueueError = const StorageFailure(message: 'disk full');

        await tester.pumpWidget(
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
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

        downloadRepo.enqueueError = null;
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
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

        expect(find.text('第一条新闻：成都枢纽建设提速迈向新高地与区域协同发展新篇章'), findsOneWidget);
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
      'episode row keeps 播放中 chip, download chip, and formatted timestamp on a single line even in batch select',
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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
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
                find.descendant(of: row1, matching: find.text('12-26 19:00')),
              )
              .dy;
          expect((playingCenterY - downloadedCenterY).abs(), lessThan(2.0));
          expect((playingCenterY - timeCenterY).abs(), lessThan(2.0));
        }

        expectSingleLine();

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
          buildWatchApp(initialLocation: SctvRoutes.watch(programmeId: '1001')),
        );
        await openWatch(tester);

        final actionBar = find.byKey(
          const ValueKey<String>('watch-action-download'),
        );
        final expandIcon = find.byKey(
          const ValueKey<String>('watch-title-expand-icon'),
        );

        expect(expandIcon, findsOneWidget);
        final longCollapsedActionY = tester.getTopLeft(actionBar).dy;

        await tester.tap(expandIcon);
        await tester.pumpAndSettle();
        final expandedActionY = tester.getTopLeft(actionBar).dy;
        expect(expandedActionY, greaterThan(longCollapsedActionY));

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
