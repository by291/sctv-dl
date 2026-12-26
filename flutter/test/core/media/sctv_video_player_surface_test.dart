import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';
import 'package:sctv_mobile/core/media/ui/sctv_video_player_surface.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

void main() {
  group('SctvVideoPlayerSurface', () {
    late _FakeSurfaceVideoEngine fakeEngine;
    late _FakeBrightnessAdapter brightness;
    late _FakeVolumeAdapter volume;
    late _FakePreferencesRepository prefsRepo;
    late _FakeWatchHistoryRepository historyRepo;
    late _FakeDownloadRepository downloadRepo;
    late ProviderContainer container;

    setUp(() {
      fakeEngine = _FakeSurfaceVideoEngine(pipSupported: true);
      brightness = _FakeBrightnessAdapter(0.5);
      volume = _FakeVolumeAdapter(0.5);
      prefsRepo = _FakePreferencesRepository(UserPreferences.defaults);
      historyRepo = _FakeWatchHistoryRepository();
      downloadRepo = _FakeDownloadRepository();

      container = ProviderContainer(
        overrides: [
          sctvVideoEngineProvider.overrideWithValue(fakeEngine),
          sctvMediaSessionSinkProvider.overrideWithValue(null),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          downloadRepositoryProvider.overrideWithValue(downloadRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          sctvBrightnessAdapterProvider.overrideWithValue(brightness),
          sctvVolumeAdapterProvider.overrideWithValue(volume),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      fakeEngine.disposeSync();
    });

    Future<void> pumpSurface(
      WidgetTester tester, {
      required bool isFullscreen,
      bool pipSupported = true,
      TargetPlatform platform = TargetPlatform.android,
      Size size = const Size(390, 220),
    }) async {
      await container
          .read(sctvPlaybackControllerProvider.notifier)
          .loadQueue(
            items: <SctvPlaybackItem>[
              SctvPlaybackItem.fromContent(
                programmeId: 'p1',
                programmeName: '四川新闻联播',
                dateId: 'd1',
                broadcastDate: '2026-12-26',
                content: const ProgrammeContent(
                  id: 'v1',
                  title: '第一条新闻',
                  coverUrl: null,
                  videoUrl: 'https://fscgc.scgchc.com/v1.mp4',
                  standardVideoUrl: 'https://fscgc.scgchc.com/v1_sd.mp4',
                  pubTime: '2026-12-26 19:00:00',
                  playable: true,
                ),
              ),
              SctvPlaybackItem.fromContent(
                programmeId: 'p1',
                programmeName: '四川新闻联播',
                dateId: 'd1',
                broadcastDate: '2026-12-26',
                content: const ProgrammeContent(
                  id: 'v2',
                  title: '第二条新闻',
                  coverUrl: null,
                  videoUrl: 'https://fscgc.scgchc.com/v2.mp4',
                  standardVideoUrl: null,
                  pubTime: '2026-12-26 19:05:00',
                  playable: true,
                ),
              ),
            ],
          );
      fakeEngine.emit(
        SctvEngineSnapshot(
          phase: SctvEnginePhase.playing,
          position: const Duration(seconds: 30),
          duration: const Duration(minutes: 2),
          isPipSupported: pipSupported,
        ),
      );

      final theme = SctvTheme.dark().copyWith(platform: platform);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: SctvVideoPlayerSurface(
                    isFullscreen: isFullscreen,
                    onBack: () {},
                    onToggleFullscreen: () {},
                    onDownloadCurrent: () {},
                    onOpenEpisodesDrawer: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets(
      'portrait overlay shows PiP when supported and opens settings sheet with 自动播放/自动连播/画质/倍速',
      (tester) async {
        await pumpSurface(tester, isFullscreen: false);

        expect(
          find.byKey(const ValueKey<String>('player-pip-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('player-settings-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('player-scrubber')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('player-fullscreen-button')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('player-settings-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('自动播放'), findsOneWidget);
        expect(find.text('自动连播'), findsOneWidget);
        expect(find.text('画质'), findsOneWidget);
        expect(find.text('倍速'), findsOneWidget);
      },
    );

    testWidgets(
      'portrait overlay hides PiP button when unsupported and uses Cupertino back chevron on iOS',
      (tester) async {
        fakeEngine = _FakeSurfaceVideoEngine(pipSupported: false);
        container.dispose();
        container = ProviderContainer(
          overrides: [
            sctvVideoEngineProvider.overrideWithValue(fakeEngine),
            sctvMediaSessionSinkProvider.overrideWithValue(null),
            watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
            sctvBrightnessAdapterProvider.overrideWithValue(brightness),
            sctvVolumeAdapterProvider.overrideWithValue(volume),
          ],
        );

        await pumpSurface(
          tester,
          isFullscreen: false,
          pipSupported: false,
          platform: TargetPlatform.iOS,
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey<String>('player-pip-button')),
          findsNothing,
        );
        expect(find.byIcon(CupertinoIcons.back), findsOneWidget);
      },
    );

    testWidgets(
      'landscape screen lock disables brightness, volume, and horizontal seek gestures',
      (tester) async {
        await pumpSurface(
          tester,
          isFullscreen: true,
          size: const Size(844, 390),
        );

        final gestureFinder = find.byKey(
          const ValueKey<String>('player-gesture-layer'),
        );
        expect(gestureFinder, findsOneWidget);
        final rect = tester.getRect(gestureFinder);

        // Unlocked: left vertical drag adjusts brightness, right adjusts volume,
        // horizontal drag commits seek.
        await tester.dragFrom(
          Offset(rect.left + rect.width * 0.2, rect.center.dy),
          const Offset(0, -100),
        );
        await tester.pump();
        expect(brightness.lastSet, greaterThan(0.5));

        await tester.dragFrom(
          Offset(rect.left + rect.width * 0.8, rect.center.dy),
          const Offset(0, -100),
        );
        await tester.pump();
        expect(volume.lastSet, greaterThan(0.5));

        final seeksBeforeLock = fakeEngine.seekHistory.length;
        await tester.dragFrom(rect.center, const Offset(120, 0));
        await tester.pump();
        expect(fakeEngine.seekHistory.length, greaterThan(seeksBeforeLock));

        // Lock screen.
        await tester.tap(
          find.byKey(const ValueKey<String>('player-lock-button')),
        );
        await tester.pump();

        final brightnessBefore = brightness.setCallCount;
        final volumeBefore = volume.setCallCount;
        final seeksBefore = fakeEngine.seekHistory.length;

        await tester.dragFrom(
          Offset(rect.left + rect.width * 0.2, rect.center.dy),
          const Offset(0, -100),
        );
        await tester.dragFrom(
          Offset(rect.left + rect.width * 0.8, rect.center.dy),
          const Offset(0, -100),
        );
        await tester.dragFrom(rect.center, const Offset(120, 0));
        await tester.pump();

        expect(brightness.setCallCount, equals(brightnessBefore));
        expect(volume.setCallCount, equals(volumeBefore));
        expect(fakeEngine.seekHistory.length, equals(seeksBefore));

        // Drain DoubleTapGestureRecognizer's 40ms countdown timer.
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets('landscape double-tap left/right seeks -10s/+10s', (
      tester,
    ) async {
      await pumpSurface(tester, isFullscreen: true, size: const Size(844, 390));
      final rect = tester.getRect(
        find.byKey(const ValueKey<String>('player-gesture-layer')),
      );

      // Double-tap left third -> -10s (30s -> 20s).
      final leftPoint = Offset(rect.left + rect.width * 0.15, rect.center.dy);
      await tester.tapAt(leftPoint);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(leftPoint);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakeEngine.seekHistory.last, equals(const Duration(seconds: 20)));

      // Double-tap right third -> +10s (20s -> 30s).
      final rightPoint = Offset(rect.left + rect.width * 0.85, rect.center.dy);
      await tester.tapAt(rightPoint);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(rightPoint);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakeEngine.seekHistory.last, equals(const Duration(seconds: 30)));

      // Drain transient HUD timer cleanly.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      'resume hint banner displays saved timestamp and restarts from 00:00',
      (tester) async {
        historyRepo.byId['v1'] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'v1',
          title: '第一条新闻',
          coverUrl: null,
          positionMs: 135000,
          durationMs: 300000,
          updatedAtEpochMs: 1000,
        );
        await pumpSurface(tester, isFullscreen: false);

        expect(find.text('已从 02:15 继续播放'), findsOneWidget);
        expect(find.text('从头看'), findsOneWidget);

        await tester.tap(find.text('从头看'));
        await tester.pump();

        expect(fakeEngine.seekHistory.last, equals(Duration.zero));
        expect(find.text('已从 02:15 继续播放'), findsNothing);
      },
    );

    testWidgets(
      'landscape long press engages temporary 2.0x speed pill and restores on release',
      (tester) async {
        await pumpSurface(
          tester,
          isFullscreen: true,
          size: const Size(844, 390),
        );

        final center = tester.getCenter(
          find.byKey(const ValueKey<String>('player-gesture-layer')),
        );
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 650));

        expect(fakeEngine.speedHistory.last, equals(2.0));
        expect(find.textContaining('2.0x'), findsWidgets);

        await gesture.up();
        await tester.pump();

        expect(fakeEngine.speedHistory.last, equals(1.0));
      },
    );

    testWidgets(
      'Important #3: horizontal drag seek stays anchored to drag start position while playback advances',
      (tester) async {
        await pumpSurface(
          tester,
          isFullscreen: true,
          size: const Size(844, 390),
        );
        final rect = tester.getRect(
          find.byKey(const ValueKey<String>('player-gesture-layer')),
        );

        // Start horizontal drag at 00:30, advance live playback to 01:00 mid-drag.
        final gesture = await tester.startGesture(rect.center);
        await gesture.moveBy(const Offset(40, 0));
        await tester.pump();

        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 60),
            duration: Duration(minutes: 2),
            isPipSupported: true,
          ),
        );
        await tester.pump();

        await gesture.moveBy(const Offset(60, 0));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        // After the initial 40px move crosses touch slop to start the drag,
        // the subsequent 60px move adds ~8.5s to startPosition (30s -> ~39s)
        // rather than drifting from the advancing 60s playback position (~69s).
        expect(fakeEngine.seekHistory.last.inSeconds, inInclusiveRange(35, 45));
      },
    );

    testWidgets(
      'Important #4: portrait top overlay respects top safe-area inset',
      (tester) async {
        await pumpSurface(tester, isFullscreen: false);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SctvTheme.dark(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(390, 220),
                  padding: EdgeInsets.only(top: 44),
                ),
                child: Scaffold(
                  body: SizedBox(
                    width: 390,
                    height: 220,
                    child: SctvVideoPlayerSurface(
                      isFullscreen: false,
                      onBack: () {},
                      onToggleFullscreen: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final backRect = tester.getRect(
          find.byKey(const ValueKey<String>('player-back-button')),
        );
        expect(backRect.top, greaterThanOrEqualTo(48.0));
      },
    );

    testWidgets(
      'scrubber stays at 0 instead of jumping to 100% when position is non-zero before duration is known',
      (tester) async {
        await pumpSurface(tester, isFullscreen: false);

        // Simulate loading a resumed clip before native metadata resolves duration.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.loading,
            position: Duration(seconds: 96),
            duration: Duration.zero,
          ),
        );
        // Reset state duration to zero explicitly via prepareForLoading + snapshot.
        container
            .read(sctvPlaybackControllerProvider.notifier)
            .prepareForLoading();
        await tester.pump();

        // Now load a clip with saved history (position 96s, duration 200s):
        // scrubber should reflect 96/200 rather than jumping to 100%.
        historyRepo.byId['v1'] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'v1',
          title: '第一条新闻',
          coverUrl: null,
          positionMs: 96000,
          durationMs: 200000,
          updatedAtEpochMs: 1000,
        );
        await container
            .read(sctvPlaybackControllerProvider.notifier)
            .loadQueue(
              items: <SctvPlaybackItem>[
                SctvPlaybackItem.fromContent(
                  programmeId: 'p1',
                  programmeName: '四川新闻联播',
                  dateId: 'd1',
                  broadcastDate: '2026-12-26',
                  content: const ProgrammeContent(
                    id: 'v1',
                    title: '第一条新闻',
                    coverUrl: null,
                    videoUrl: 'https://fscgc.scgchc.com/v1.mp4',
                    standardVideoUrl: null,
                    pubTime: '2026-12-26 19:00:00',
                    playable: true,
                  ),
                ),
              ],
            );
        await tester.pump();

        final seededSlider = tester.widget<Slider>(
          find.byKey(const ValueKey<String>('player-scrubber')),
        );
        expect(seededSlider.max, equals(200000.0));
        expect(seededSlider.value, equals(96000.0));

        // Even when duration is truly 0 while position > 0, slider stays at 0.0.
        await container
            .read(sctvPlaybackControllerProvider.notifier)
            .seekTo(const Duration(seconds: 45));
        container
            .read(sctvPlaybackControllerProvider.notifier)
            .prepareForLoading();
        await tester.pump();
        final zeroDurationSlider = tester.widget<Slider>(
          find.byKey(const ValueKey<String>('player-scrubber')),
        );
        expect(zeroDurationSlider.value, equals(0.0));
      },
    );

    testWidgets(
      'landscape speed and quality buttons open dark right-side drawers instead of full settings sheet',
      (tester) async {
        await pumpSurface(
          tester,
          isFullscreen: true,
          size: const Size(844, 390),
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('player-landscape-speed-button')),
        );
        await tester.pumpAndSettle();

        // Focused speed drawer only — no portrait settings sheet toggles.
        expect(find.text('倍速'), findsOneWidget);
        expect(find.text('播放设置'), findsNothing);
        expect(find.text('自动播放'), findsNothing);
        expect(find.text('1.5x'), findsOneWidget);

        await tester.tap(find.text('1.5x'));
        await tester.pumpAndSettle();
        expect(fakeEngine.speedHistory.last, equals(1.5));
        expect(find.text('倍速'), findsNothing);

        // Quality drawer switches cleanly to 标清 and dismisses.
        await tester.tap(
          find.byKey(const ValueKey<String>('player-landscape-quality-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('画质'), findsOneWidget);
        expect(find.text('播放设置'), findsNothing);
        expect(find.text('标清'), findsOneWidget);

        await tester.tap(find.text('标清'));
        await tester.pumpAndSettle();
        expect(
          container.read(sctvPlaybackControllerProvider).activeQuality,
          equals(DownloadQuality.standard),
        );
        expect(find.text('画质'), findsNothing);
      },
    );

    testWidgets(
      'hides all overlay controls and gestures when PiP mode is active',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sctvVideoEngineProvider.overrideWithValue(fakeEngine),
              watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
              downloadRepositoryProvider.overrideWithValue(downloadRepo),
              preferencesRepositoryProvider.overrideWithValue(prefsRepo),
            ],
            child: MaterialApp(
              theme: SctvTheme.light(),
              home: Scaffold(
                body: SctvVideoPlayerSurface(
                  isFullscreen: false,
                  isPipMode: true,
                  onBack: () {},
                  onToggleFullscreen: () {},
                ),
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey<String>('player-pip-surface')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('player-play-pause-button')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('player-scrubber')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('player-back-button')),
          findsNothing,
        );
      },
    );
  });
}

class _FakeSurfaceVideoEngine implements SctvVideoEngine {
  _FakeSurfaceVideoEngine({required this.pipSupported});

  final bool pipSupported;
  final StreamController<SctvEngineSnapshot> _stateController =
      StreamController<SctvEngineSnapshot>.broadcast();
  final List<Duration> seekHistory = <Duration>[];
  final List<double> speedHistory = <double>[];

  void emit(SctvEngineSnapshot snapshot) {
    if (!_stateController.isClosed) {
      _stateController.add(snapshot);
    }
  }

  void disposeSync() {
    unawaited(_stateController.close());
  }

  @override
  Future<void> loadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  }) async {}

  @override
  Future<void> loadFile({required String path, Duration? startAt}) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration position) async {
    seekHistory.add(position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    speedHistory.add(speed);
  }

  @override
  Future<bool> isPictureInPictureSupported() async => pipSupported;

  @override
  Future<bool> enablePictureInPicture() async => pipSupported;

  @override
  Future<bool> setPipAutoEnterEnabled(bool enabled) async => pipSupported;

  @override
  Future<void> releasePlayback() async {}

  @override
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain}) {
    return const SizedBox.expand();
  }

  @override
  Stream<SctvEngineSnapshot> get stateStream => _stateController.stream;

  @override
  Stream<void> get pipDismissedStream => const Stream<void>.empty();

  @override
  Future<void> dispose() async {
    disposeSync();
  }
}

class _FakeBrightnessAdapter implements SctvBrightnessAdapter {
  _FakeBrightnessAdapter(this._value);

  double _value;
  double? lastSet;
  int setCallCount = 0;

  @override
  Future<double> getBrightness() async => _value;

  @override
  Future<void> setBrightness(double brightness) async {
    _value = brightness;
    lastSet = brightness;
    setCallCount++;
  }
}

class _FakeVolumeAdapter implements SctvVolumeAdapter {
  _FakeVolumeAdapter(this._value);

  double _value;
  double? lastSet;
  int setCallCount = 0;

  @override
  Future<double> getVolume() async => _value;

  @override
  Future<void> setVolume(double volume) async {
    _value = volume;
    lastSet = volume;
    setCallCount++;
  }
}

class _FakeWatchHistoryRepository implements WatchHistoryRepository {
  final Map<String, WatchHistoryEntry> byId = <String, WatchHistoryEntry>{};

  @override
  Future<void> clearAll() async {
    byId.clear();
  }

  @override
  Future<WatchHistoryEntry?> getByContentId(String contentId) async =>
      byId[contentId];

  @override
  Future<void> remove(String contentId) async {
    byId.remove(contentId);
  }

  @override
  Future<void> upsert(WatchHistoryEntry entry) async {
    byId[entry.contentId] = entry;
  }

  @override
  Stream<List<WatchHistoryEntry>> watchAll() =>
      Stream<List<WatchHistoryEntry>>.value(byId.values.toList());
}

class _FakeDownloadRepository implements DownloadRepository {
  @override
  Future<void> cancel(String contentId) async {}

  @override
  Future<void> delete(
    String contentId, {
    required bool deleteLocalFile,
  }) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<void> enqueue(DownloadRequest request) async {}

  @override
  Future<void> enqueueBatch(List<DownloadRequest> requests) async {}

  @override
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async =>
      null;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> pause(String contentId) async {}

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> resume(String contentId) async {}

  @override
  Future<void> resumeAll() async {}

  @override
  Future<void> retry(String contentId) async {}

  @override
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) async => false;

  @override
  Stream<int> watchActiveCount() => Stream<int>.value(0);

  @override
  Stream<List<DownloadTaskRecord>> watchAll() =>
      Stream<List<DownloadTaskRecord>>.value(const <DownloadTaskRecord>[]);
}

class _FakePreferencesRepository implements PreferencesRepository {
  _FakePreferencesRepository(this._current);

  UserPreferences _current;
  final StreamController<UserPreferences> _controller =
      StreamController<UserPreferences>.broadcast();

  @override
  UserPreferences get current => _current;

  @override
  void dispose() {
    unawaited(_controller.close());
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
  Future<void> setDefaultPlaybackSpeed(double speed) async {
    _current = _current.copyWith(defaultPlaybackSpeed: speed);
    _controller.add(_current);
  }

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
  Future<void> setWifiOnlyDownloads(bool enabled) async {
    _current = _current.copyWith(wifiOnlyDownloads: enabled);
    _controller.add(_current);
  }

  @override
  Future<void> togglePin(String programmeId) async {}

  @override
  Stream<UserPreferences> watch() => _controller.stream;
}
