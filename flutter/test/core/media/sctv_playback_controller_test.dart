import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_audio_handler.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';
import 'package:sctv_mobile/core/model/model.dart';

void main() {
  group('SctvPlaybackController', () {
    late FakeSctvVideoEngine fakeEngine;
    late _FakeWatchHistoryRepository historyRepo;
    late _FakeDownloadRepository downloadRepo;
    late _FakePreferencesRepository prefsRepo;
    late _FakeAudioSessionSink audioSink;
    late DateTime now;
    late ProviderContainer container;

    SctvPlaybackController controller() =>
        container.read(sctvPlaybackControllerProvider.notifier);

    SctvPlaybackState currentState() =>
        container.read(sctvPlaybackControllerProvider);

    setUp(() {
      fakeEngine = FakeSctvVideoEngine();
      historyRepo = _FakeWatchHistoryRepository();
      downloadRepo = _FakeDownloadRepository();
      prefsRepo = _FakePreferencesRepository(UserPreferences.defaults);
      audioSink = _FakeAudioSessionSink();
      now = DateTime.utc(2026, 12, 26, 12, 0, 0);

      container = ProviderContainer(
        overrides: [
          sctvVideoEngineProvider.overrideWithValue(fakeEngine),
          sctvMediaSessionSinkProvider.overrideWithValue(audioSink),
          sctvPlaybackClockProvider.overrideWithValue(() => now),
          watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
          downloadRepositoryProvider.overrideWithValue(downloadRepo),
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      fakeEngine.disposeSync();
    });

    test(
      'Review Focus #3: verified local SD download plays offline, explicit switch to original streams online preserving position and play state',
      () async {
        final item = _sampleItem(
          contentId: '1890123456789000001',
          videoUrl: 'https://fscgc.scgchc.com/original/video1.mp4',
          standardVideoUrl: 'https://fscgc.scgchc.com/standard/video1_sd.mp4',
        );
        downloadRepo.completedById[item.contentId] = _completedDownload(
          contentId: item.contentId,
          qualityLabel: '标清',
          localFilePath: '/Documents/SCTV/2026-12-26_clip1.mp4',
        );
        downloadRepo.fileExistsById[item.contentId] = true;

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        expect(fakeEngine.loadedFiles, hasLength(1));
        expect(
          fakeEngine.loadedFiles.single.path,
          equals('/Documents/SCTV/2026-12-26_clip1.mp4'),
        );
        expect(fakeEngine.loadedNetworks, isEmpty);
        expect(fakeEngine.playCallCount, equals(1));
        expect(currentState().isPlayingOfflineFile, isTrue);
        expect(currentState().activeQuality, equals(DownloadQuality.standard));
        expect(currentState().qualityBadgeLabel, equals('标清 · 已离线'));

        // Advance playback to 00:42 while actively playing.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 42),
            duration: Duration(minutes: 3),
          ),
        );
        await _pumpMicrotasks();

        // Explicit quality switch to original must stream online with Referer,
        // preserve exact position (42s), and keep playing.
        await controller().switchQuality(DownloadQuality.original);

        expect(fakeEngine.loadedNetworks, hasLength(1));
        final loaded = fakeEngine.loadedNetworks.single;
        expect(loaded.url, equals(item.videoUrl));
        expect(
          loaded.headers,
          equals(const <String, String>{'Referer': sctvRefererOrigin}),
        );
        expect(loaded.startAt, equals(const Duration(seconds: 42)));
        expect(fakeEngine.playCallCount, equals(2));
        expect(currentState().isPlayingOfflineFile, isFalse);
        expect(currentState().activeQuality, equals(DownloadQuality.original));
        expect(currentState().qualityBadgeLabel, equals('原画'));

        // Switching while paused preserves paused state and position.
        await controller().pause();
        final playsBeforeSwitch = fakeEngine.playCallCount;
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.paused,
            position: Duration(seconds: 65),
            duration: Duration(minutes: 3),
          ),
        );
        await _pumpMicrotasks();

        await controller().switchQuality(DownloadQuality.standard);

        expect(fakeEngine.loadedFiles, hasLength(2));
        expect(
          fakeEngine.loadedFiles.last.startAt,
          equals(const Duration(seconds: 65)),
        );
        expect(fakeEngine.playCallCount, equals(playsBeforeSwitch));
        expect(currentState().isPlayingOfflineFile, isTrue);
        expect(currentState().qualityBadgeLabel, equals('标清 · 已离线'));
      },
    );

    test(
      'Review Focus #3: missing local file falls back cleanly to online stream',
      () async {
        final item = _sampleItem(
          contentId: '1890123456789000002',
          videoUrl: 'https://fscgc.scgchc.com/original/video2.mp4',
        );
        downloadRepo.completedById[item.contentId] = _completedDownload(
          contentId: item.contentId,
          qualityLabel: '原画',
          localFilePath: '/Documents/SCTV/deleted.mp4',
        );
        downloadRepo.fileExistsById[item.contentId] = false;

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        expect(fakeEngine.loadedFiles, isEmpty);
        expect(fakeEngine.loadedNetworks, hasLength(1));
        expect(currentState().isPlayingOfflineFile, isFalse);
        expect(currentState().qualityBadgeLabel, equals('原画'));
      },
    );

    test(
      'Review Focus #4: autoPlay=false & autoPlayNext=true loads paused, advances and plays on natural completion, and plays on retryCurrent',
      () async {
        prefsRepo.seed(
          UserPreferences.defaults.copyWith(
            autoPlay: false,
            autoPlayNext: true,
          ),
        );
        final items = <SctvPlaybackItem>[
          _sampleItem(
            contentId: 'c1',
            videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
          ),
          _sampleItem(
            contentId: 'c2-unplayable',
            videoUrl: null,
            playable: false,
          ),
          _sampleItem(
            contentId: 'c3',
            videoUrl: 'https://fscgc.scgchc.com/c3.mp4',
          ),
        ];

        await controller().loadQueue(items: items, initialIndex: 0);

        expect(currentState().currentIndex, equals(0));
        expect(fakeEngine.loadedNetworks, hasLength(1));
        expect(fakeEngine.playCallCount, equals(0));
        expect(currentState().status, equals(SctvPlaybackStatus.paused));

        await controller().playIndex(0);
        expect(fakeEngine.playCallCount, equals(0));

        // Natural completion should skip unplayable c2 and play c3.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.completed,
            position: Duration(seconds: 120),
            duration: Duration(seconds: 120),
          ),
        );
        await _pumpMicrotasks();

        expect(currentState().currentIndex, equals(2));
        expect(fakeEngine.loadedNetworks.last.url, equals(items[2].videoUrl));
        expect(fakeEngine.playCallCount, equals(1));

        // Simulate mid-clip error and retryCurrent(); must invoke play() even
        // though autoPlay is false.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.error,
            position: Duration(seconds: 37),
            duration: Duration(seconds: 180),
            errorMessage: '网络错误',
          ),
        );
        await _pumpMicrotasks();
        expect(currentState().hasError, isTrue);

        await controller().retryCurrent();

        expect(fakeEngine.loadedNetworks.last.url, equals(items[2].videoUrl));
        expect(
          fakeEngine.loadedNetworks.last.startAt,
          equals(const Duration(seconds: 37)),
        );
        expect(fakeEngine.playCallCount, equals(2));
      },
    );

    test(
      'auto-resume seeks when position is >5s and <95% of duration and restartFromBeginning resets',
      () async {
        final item = _sampleItem(
          contentId: 'resume-mid',
          videoUrl: 'https://fscgc.scgchc.com/resume.mp4',
        );
        historyRepo.byId[item.contentId] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'resume-mid',
          title: '测试视频',
          coverUrl: null,
          positionMs: 135000, // 02:15
          durationMs: 300000, // 05:00
          updatedAtEpochMs: 1000,
        );

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        expect(
          fakeEngine.loadedNetworks.single.startAt,
          equals(const Duration(milliseconds: 135000)),
        );
        expect(currentState().resumeHint, equals('已从 02:15 继续播放'));

        await controller().restartFromBeginning();

        expect(fakeEngine.seekHistory.last, equals(Duration.zero));
        expect(currentState().resumeHint, isNull);
        expect(currentState().position, equals(Duration.zero));
      },
    );

    test(
      'auto-resume ignores saved positions <=5s or >=95% of duration',
      () async {
        final tooEarly = _sampleItem(
          contentId: 'early',
          videoUrl: 'https://fscgc.scgchc.com/early.mp4',
        );
        final tooLate = _sampleItem(
          contentId: 'late',
          videoUrl: 'https://fscgc.scgchc.com/late.mp4',
        );
        historyRepo.byId[tooEarly.contentId] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'early',
          title: '早',
          coverUrl: null,
          positionMs: 5000,
          durationMs: 100000,
          updatedAtEpochMs: 1000,
        );
        historyRepo.byId[tooLate.contentId] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'late',
          title: '晚',
          coverUrl: null,
          positionMs: 95000,
          durationMs: 100000,
          updatedAtEpochMs: 1000,
        );

        await controller().loadQueue(
          items: <SctvPlaybackItem>[tooEarly, tooLate],
        );
        expect(fakeEngine.loadedNetworks[0].startAt, isNull);
        expect(currentState().resumeHint, isNull);

        await controller().playIndex(1);
        expect(fakeEngine.loadedNetworks[1].startAt, isNull);
        expect(currentState().resumeHint, isNull);
      },
    );

    test(
      'throttles watch history saves to 5s while playing and flushes immediately on pause and stopAndClearSession',
      () async {
        final item = _sampleItem(
          contentId: 'hist-1',
          videoUrl: 'https://fscgc.scgchc.com/hist.mp4',
        );

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 10),
            duration: Duration(seconds: 200),
          ),
        );
        await _pumpMicrotasks();
        expect(historyRepo.upserts, hasLength(1));
        expect(historyRepo.upserts.last.positionMs, equals(10000));

        // Only 3 seconds elapsed -> must throttle.
        now = now.add(const Duration(seconds: 3));
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 13),
            duration: Duration(seconds: 200),
          ),
        );
        await _pumpMicrotasks();
        expect(historyRepo.upserts, hasLength(1));

        // 5 seconds elapsed since last save -> persists again.
        now = now.add(const Duration(seconds: 2));
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 15),
            duration: Duration(seconds: 200),
          ),
        );
        await _pumpMicrotasks();
        expect(historyRepo.upserts, hasLength(2));
        expect(historyRepo.upserts.last.positionMs, equals(15000));

        // Pause flushes immediately even within throttle window.
        now = now.add(const Duration(seconds: 1));
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 16),
            duration: Duration(seconds: 200),
          ),
        );
        await _pumpMicrotasks();
        await controller().pause();
        expect(historyRepo.upserts, hasLength(3));
        expect(historyRepo.upserts.last.positionMs, equals(16000));

        // stopAndClearSession pauses engine, saves immediately, and clears session.
        now = now.add(const Duration(seconds: 1));
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 19),
            duration: Duration(seconds: 200),
          ),
        );
        await _pumpMicrotasks();
        await controller().stopAndClearSession();

        expect(historyRepo.upserts, hasLength(4));
        expect(historyRepo.upserts.last.positionMs, equals(19000));
        expect(fakeEngine.pauseCallCount, greaterThanOrEqualTo(2));
        expect(audioSink.clearSessionCallCount, equals(1));
      },
    );

    test(
      'setTemporarySpeed does not overwrite persisted default speed',
      () async {
        final item = _sampleItem(
          contentId: 'speed-1',
          videoUrl: 'https://fscgc.scgchc.com/speed.mp4',
        );
        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        await controller().setSpeed(1.25);
        expect(prefsRepo.current.defaultPlaybackSpeed, equals(1.25));
        expect(fakeEngine.speedHistory.last, equals(1.25));

        await controller().setTemporarySpeed(2.0);
        expect(fakeEngine.speedHistory.last, equals(2.0));
        expect(prefsRepo.current.defaultPlaybackSpeed, equals(1.25));

        await controller().setTemporarySpeed(null);
        expect(fakeEngine.speedHistory.last, equals(1.25));
      },
    );

    test(
      'Critical #1: late completed and playing snapshots after stopAndClearSession neither advance queue nor republish media state',
      () async {
        prefsRepo.seed(
          UserPreferences.defaults.copyWith(autoPlay: true, autoPlayNext: true),
        );
        final items = <SctvPlaybackItem>[
          _sampleItem(
            contentId: 'stop-1',
            videoUrl: 'https://fscgc.scgchc.com/stop1.mp4',
          ),
          _sampleItem(
            contentId: 'stop-2',
            videoUrl: 'https://fscgc.scgchc.com/stop2.mp4',
          ),
        ];

        await controller().loadQueue(items: items, initialIndex: 0);
        await controller().stopAndClearSession();

        final loadsAfterStop = fakeEngine.loadedNetworks.length;
        final playsAfterStop = fakeEngine.playCallCount;
        final statePublishesAfterStop = audioSink.publishStateCallCount;
        final nowPlayingPublishesAfterStop =
            audioSink.publishNowPlayingCallCount;

        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.completed,
            position: Duration(seconds: 120),
            duration: Duration(seconds: 120),
          ),
        );
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 30),
            duration: Duration(seconds: 120),
          ),
        );
        await _pumpMicrotasks();

        expect(currentState().currentIndex, equals(0));
        expect(fakeEngine.loadedNetworks.length, equals(loadsAfterStop));
        expect(fakeEngine.playCallCount, equals(playsAfterStop));
        expect(
          audioSink.publishStateCallCount,
          equals(statePublishesAfterStop),
        );
        expect(
          audioSink.publishNowPlayingCallCount,
          equals(nowPlayingPublishesAfterStop),
        );
      },
    );

    test(
      'Review Focus #3: OS notification stop pauses and keeps loaded queue resumable, and PiP dismiss pauses while expand keeps playing',
      () async {
        final item = _sampleItem(
          contentId: 'pip-and-stop',
          videoUrl: 'https://fscgc.scgchc.com/pip.mp4',
        );
        await controller().loadQueue(items: <SctvPlaybackItem>[item]);
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 40),
            duration: Duration(seconds: 200),
            isPipSupported: true,
          ),
        );
        await pumpEventQueue();
        expect(currentState().isPlaying, isTrue);

        // OS notification stop pauses & clears notification, but tapping Play
        // resumes the loaded queue instead of staying permanently bricked.
        await audioSink.triggerStop();
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
        expect(audioSink.clearSessionCallCount, equals(1));

        final playCountBeforeResume = fakeEngine.playCallCount;
        await controller().play();
        expect(fakeEngine.playCallCount, equals(playCountBeforeResume + 1));
        expect(currentState().isPlaying, isTrue);

        // Entering and expanding PiP (without dismissal) keeps playback running.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 50),
            duration: Duration(seconds: 200),
            isPipSupported: true,
            isPipActive: true,
          ),
        );
        await pumpEventQueue();
        expect(currentState().isPipActive, isTrue);

        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 52),
            duration: Duration(seconds: 200),
            isPipSupported: true,
            isPipActive: false,
          ),
        );
        await pumpEventQueue();
        expect(currentState().isPipActive, isFalse);
        expect(currentState().isPlaying, isTrue);

        // Explicit PiP dismissal pauses playback and flushes watch progress.
        final pauseBeforeDismiss = fakeEngine.pauseCallCount;
        fakeEngine.emitPipDismissed();
        await pumpEventQueue();
        expect(fakeEngine.pauseCallCount, equals(pauseBeforeDismiss + 1));
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
        expect(historyRepo.byId['pip-and-stop']?.positionMs, equals(52000));
      },
    );

    test(
      'Important #5: load-time engine error is not clobbered to playing and missing offline file clears intendedPlaying',
      () async {
        final item = _sampleItem(
          contentId: 'err-load',
          videoUrl: 'https://fscgc.scgchc.com/err.mp4',
        );
        fakeEngine.errorOnNextLoad = '资源失效 (404)';

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);

        expect(currentState().hasError, isTrue);
        expect(currentState().errorMessage, equals('资源失效 (404)'));
        expect(fakeEngine.playCallCount, equals(0));

        final missingOffline = SctvPlaybackItem.fromDownload(
          _completedDownload(
            contentId: 'missing-off',
            qualityLabel: '原画',
            localFilePath: '/Documents/SCTV/missing.mp4',
          ),
        );
        await controller().loadQueue(items: <SctvPlaybackItem>[missingOffline]);
        expect(currentState().hasError, isTrue);

        // Emitting ready must stay paused because _intendedPlaying was cleared.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.ready,
            duration: Duration(minutes: 2),
          ),
        );
        await _pumpMicrotasks();
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
      },
    );

    test(
      'Important #2: disposing container while loadQueue awaits repository completes cleanly',
      () async {
        final gate = Completer<DownloadTaskRecord?>();
        downloadRepo.pendingCompletedCompleter = gate;

        final item = _sampleItem(
          contentId: 'dispose-mid-load',
          videoUrl: 'https://fscgc.scgchc.com/dispose.mp4',
        );
        final loadFuture = controller().loadQueue(
          items: <SctvPlaybackItem>[item],
        );
        await _pumpMicrotasks();

        container.dispose();
        gate.complete(null);
        await loadFuture;

        // Re-create container so tearDown disposes cleanly.
        container = ProviderContainer(
          overrides: [
            sctvVideoEngineProvider.overrideWithValue(fakeEngine),
            sctvMediaSessionSinkProvider.overrideWithValue(audioSink),
            sctvPlaybackClockProvider.overrideWithValue(() => now),
            watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          ],
        );
        expect(fakeEngine.loadedNetworks, isEmpty);
      },
    );

    test(
      'completed snapshot arriving mid-stopAndClearSession history flush does not auto-play next and preserves flushed snapshot',
      () async {
        prefsRepo.seed(
          UserPreferences.defaults.copyWith(autoPlay: true, autoPlayNext: true),
        );
        final items = <SctvPlaybackItem>[
          _sampleItem(
            contentId: 'stop-race-1',
            videoUrl: 'https://fscgc.scgchc.com/stop_race_1.mp4',
          ),
          _sampleItem(
            contentId: 'stop-race-2',
            videoUrl: 'https://fscgc.scgchc.com/stop_race_2.mp4',
          ),
        ];

        await controller().loadQueue(items: items, initialIndex: 0);
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 45),
            duration: Duration(seconds: 120),
          ),
        );
        await _pumpMicrotasks();

        final flushGate = Completer<void>();
        historyRepo.pendingUpsertCompleter = flushGate;
        final upsertsBeforeStop = historyRepo.upserts.length;
        final loadsBeforeStop = fakeEngine.loadedNetworks.length;
        final playsBeforeStop = fakeEngine.playCallCount;

        final stopFuture = controller().stopAndClearSession();
        // Completed snapshot arrives before history flush resolves.
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.completed,
            position: Duration(seconds: 120),
            duration: Duration(seconds: 120),
          ),
        );
        await _pumpMicrotasks();

        flushGate.complete();
        await stopFuture;
        await _pumpMicrotasks();

        expect(currentState().currentIndex, equals(0));
        expect(fakeEngine.loadedNetworks.length, equals(loadsBeforeStop));
        expect(fakeEngine.playCallCount, equals(playsBeforeStop));
        expect(historyRepo.upserts.length, equals(upsertsBeforeStop + 1));
        expect(historyRepo.upserts.last.contentId, equals('stop-race-1'));
        expect(historyRepo.upserts.last.positionMs, equals(45000));
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
      },
    );

    test(
      'pause and stopAndClearSession during awaiting engine.play do not revert status to playing',
      () async {
        final item = _sampleItem(
          contentId: 'play-race-1',
          videoUrl: 'https://fscgc.scgchc.com/play_race_1.mp4',
          standardVideoUrl: 'https://fscgc.scgchc.com/play_race_1_sd.mp4',
        );
        await controller().loadQueue(items: <SctvPlaybackItem>[item]);
        await controller().pause();

        final playGate = Completer<void>();
        fakeEngine.pendingPlayCompleter = playGate;
        final playFuture = controller().play();
        await controller().pause();
        playGate.complete();
        await playFuture;
        expect(currentState().status, equals(SctvPlaybackStatus.paused));

        final stopPlayGate = Completer<void>();
        fakeEngine.pendingPlayCompleter = stopPlayGate;
        final secondPlayFuture = controller().play();
        await controller().stopAndClearSession();
        stopPlayGate.complete();
        await secondPlayFuture;
        expect(currentState().status, equals(SctvPlaybackStatus.paused));

        // Verify switchQuality honors pause arriving mid-play await too.
        await controller().loadQueue(items: <SctvPlaybackItem>[item]);
        final switchPlayGate = Completer<void>();
        fakeEngine.pendingPlayCompleter = switchPlayGate;
        final switchFuture = controller().switchQuality(
          DownloadQuality.standard,
        );
        await _pumpMicrotasks();
        await controller().pause();
        switchPlayGate.complete();
        await switchFuture;
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
      },
    );

    test(
      'stopAndClearSession and prepareForLoading clear stale position, duration, and resume hint before next Watch session',
      () async {
        final item = _sampleItem(
          contentId: 'stale-clear-1',
          videoUrl: 'https://fscgc.scgchc.com/stale_clear_1.mp4',
        );
        historyRepo.byId[item.contentId] = const WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-26',
          contentId: 'stale-clear-1',
          title: '测试视频',
          coverUrl: null,
          positionMs: 25000,
          durationMs: 120000,
          updatedAtEpochMs: 1000,
        );

        await controller().loadQueue(items: <SctvPlaybackItem>[item]);
        fakeEngine.emit(
          const SctvEngineSnapshot(
            phase: SctvEnginePhase.playing,
            position: Duration(seconds: 37),
            duration: Duration(seconds: 38),
          ),
        );
        await _pumpMicrotasks();
        expect(currentState().resumeHint, isNotNull);

        await controller().stopAndClearSession();
        expect(currentState().status, equals(SctvPlaybackStatus.paused));
        expect(currentState().position, equals(Duration.zero));
        expect(currentState().duration, equals(Duration.zero));
        expect(currentState().resumeHint, isNull);
        expect(currentState().errorMessage, isNull);

        controller().prepareForLoading();
        expect(currentState().status, equals(SctvPlaybackStatus.loading));
        expect(currentState().position, equals(Duration.zero));
        expect(currentState().duration, equals(Duration.zero));
        expect(currentState().resumeHint, isNull);
        expect(currentState().errorMessage, isNull);

        controller().clearLoadingToIdle();
        expect(currentState().status, equals(SctvPlaybackStatus.idle));
      },
    );
  });
}

SctvPlaybackItem _sampleItem({
  required String contentId,
  String? videoUrl,
  String? standardVideoUrl,
  bool playable = true,
}) {
  return SctvPlaybackItem.fromContent(
    programmeId: 'p1',
    programmeName: '四川新闻联播',
    dateId: 'd1',
    broadcastDate: '2026-12-26',
    content: ProgrammeContent(
      id: contentId,
      title: '标题-$contentId',
      coverUrl: 'https://kscgc.scgchc.com/cover.jpg',
      videoUrl: videoUrl,
      standardVideoUrl: standardVideoUrl,
      pubTime: '2026-12-26 19:00:00',
      playable: playable,
    ),
  );
}

DownloadTaskRecord _completedDownload({
  required String contentId,
  required String qualityLabel,
  required String localFilePath,
}) {
  return DownloadTaskRecord(
    contentId: contentId,
    programmeId: 'p1',
    programmeName: '四川新闻联播',
    dateId: 'd1',
    broadcastDate: '2026-12-26',
    title: '标题-$contentId',
    coverUrl: 'https://kscgc.scgchc.com/cover.jpg',
    sourceUrl: 'https://fscgc.scgchc.com/source.mp4',
    qualityLabel: qualityLabel,
    sanitizedFilename: '2026-12-26_clip.mp4',
    status: DownloadStatus.completed,
    localFilePath: localFilePath,
    sharedStoragePath: localFilePath,
  );
}

Future<void> _pumpMicrotasks() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

class LoadedNetworkCall {
  const LoadedNetworkCall({
    required this.url,
    required this.headers,
    this.startAt,
  });

  final String url;
  final Map<String, String> headers;
  final Duration? startAt;
}

class LoadedFileCall {
  const LoadedFileCall({required this.path, this.startAt});

  final String path;
  final Duration? startAt;
}

class FakeSctvVideoEngine implements SctvVideoEngine {
  FakeSctvVideoEngine({this.pipSupported = false});

  final bool pipSupported;
  final StreamController<SctvEngineSnapshot> _stateController =
      StreamController<SctvEngineSnapshot>.broadcast();
  final StreamController<void> _pipDismissedController =
      StreamController<void>.broadcast();

  final List<LoadedNetworkCall> loadedNetworks = <LoadedNetworkCall>[];
  final List<LoadedFileCall> loadedFiles = <LoadedFileCall>[];
  final List<Duration> seekHistory = <Duration>[];
  final List<double> speedHistory = <double>[];

  int playCallCount = 0;
  int pauseCallCount = 0;
  int pipEnableCallCount = 0;
  int releasePlaybackCallCount = 0;
  bool? lastPipAutoEnterEnabled;
  String? errorOnNextLoad;
  Completer<void>? pendingPlayCompleter;
  bool disposed = false;

  void emit(SctvEngineSnapshot snapshot) {
    if (!_stateController.isClosed) {
      _stateController.add(snapshot);
    }
  }

  void emitPipDismissed() {
    if (!_pipDismissedController.isClosed) {
      _pipDismissedController.add(null);
    }
  }

  void disposeSync() {
    if (!disposed) {
      disposed = true;
      unawaited(_stateController.close());
      unawaited(_pipDismissedController.close());
    }
  }

  @override
  Future<void> loadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  }) async {
    loadedNetworks.add(
      LoadedNetworkCall(url: url, headers: headers, startAt: startAt),
    );
    final pendingError = errorOnNextLoad;
    if (pendingError != null) {
      errorOnNextLoad = null;
      emit(
        SctvEngineSnapshot(
          phase: SctvEnginePhase.error,
          errorMessage: pendingError,
        ),
      );
    }
  }

  @override
  Future<void> loadFile({required String path, Duration? startAt}) async {
    loadedFiles.add(LoadedFileCall(path: path, startAt: startAt));
  }

  @override
  Future<void> play() async {
    playCallCount++;
    final pending = pendingPlayCompleter;
    if (pending != null) {
      pendingPlayCompleter = null;
      await pending.future;
    }
  }

  @override
  Future<void> pause() async {
    pauseCallCount++;
  }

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
  Future<bool> enablePictureInPicture() async {
    pipEnableCallCount++;
    return pipSupported;
  }

  @override
  Future<bool> setPipAutoEnterEnabled(bool enabled) async {
    lastPipAutoEnterEnabled = enabled;
    return pipSupported;
  }

  @override
  Future<void> releasePlayback() async {
    releasePlaybackCallCount++;
  }

  @override
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain}) {
    return const SizedBox.expand();
  }

  @override
  Stream<SctvEngineSnapshot> get stateStream => _stateController.stream;

  @override
  Stream<void> get pipDismissedStream => _pipDismissedController.stream;

  @override
  Future<void> dispose() async {
    disposeSync();
  }
}

class _FakeWatchHistoryRepository implements WatchHistoryRepository {
  final Map<String, WatchHistoryEntry> byId = <String, WatchHistoryEntry>{};
  final List<WatchHistoryEntry> upserts = <WatchHistoryEntry>[];
  Completer<void>? pendingUpsertCompleter;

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
    upserts.add(entry);
    final pending = pendingUpsertCompleter;
    if (pending != null) {
      pendingUpsertCompleter = null;
      await pending.future;
    }
  }

  @override
  Stream<List<WatchHistoryEntry>> watchAll() =>
      Stream<List<WatchHistoryEntry>>.value(byId.values.toList());
}

class _FakeDownloadRepository implements DownloadRepository {
  final Map<String, DownloadTaskRecord> completedById =
      <String, DownloadTaskRecord>{};
  final Map<String, bool> fileExistsById = <String, bool>{};
  Completer<DownloadTaskRecord?>? pendingCompletedCompleter;

  @override
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async {
    final pending = pendingCompletedCompleter;
    if (pending != null) {
      pendingCompletedCompleter = null;
      return pending.future;
    }
    return completedById[contentId];
  }

  @override
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) async =>
      fileExistsById[task.contentId] ?? false;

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

  void seed(UserPreferences prefs) {
    _current = prefs;
    _controller.add(prefs);
  }

  @override
  UserPreferences get current => _current;

  @override
  void dispose() {
    unawaited(_controller.close());
  }

  @override
  Future<void> setAutoPlay(bool enabled) async =>
      seed(_current.copyWith(autoPlay: enabled));

  @override
  Future<void> setAutoPlayNext(bool enabled) async =>
      seed(_current.copyWith(autoPlayNext: enabled));

  @override
  Future<void> setDefaultDownloadQuality(DownloadQuality quality) async =>
      seed(_current.copyWith(defaultDownloadQuality: quality));

  @override
  Future<void> setDefaultPlaybackSpeed(double speed) async =>
      seed(_current.copyWith(defaultPlaybackSpeed: speed));

  @override
  Future<void> setThemeMode(ThemePreference mode) async =>
      seed(_current.copyWith(themeMode: mode));

  @override
  Future<void> setUseDynamicColor(bool enabled) async =>
      seed(_current.copyWith(useDynamicColor: enabled));

  @override
  Future<void> setWifiOnlyDownloads(bool enabled) async =>
      seed(_current.copyWith(wifiOnlyDownloads: enabled));

  @override
  Future<void> togglePin(String programmeId) async {}

  @override
  Stream<UserPreferences> watch() => _controller.stream;
}

class _FakeAudioSessionSink implements SctvMediaSessionSink {
  int clearSessionCallCount = 0;
  int publishNowPlayingCallCount = 0;
  int publishStateCallCount = 0;
  Future<void> Function()? _onStop;

  Future<void> triggerStop() async {
    await _onStop?.call();
  }

  @override
  void attachCallbacks({
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function(Duration position) onSeek,
    required Future<void> Function() onSkipToNext,
    required Future<void> Function() onSkipToPrevious,
    required Future<void> Function(double speed) onSetSpeed,
    required Future<void> Function() onStop,
  }) {
    _onStop = onStop;
  }

  @override
  void detachCallbacks() {
    _onStop = null;
  }

  @override
  Future<void> publishNowPlaying({
    required String contentId,
    required String title,
    required String programmeName,
    String? coverUrl,
    Duration? duration,
  }) async {
    publishNowPlayingCallCount++;
  }

  @override
  Future<void> publishPlaybackState({
    required bool playing,
    required SctvPlaybackStatus status,
    required Duration position,
    required Duration bufferedPosition,
    required double speed,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  }) async {
    publishStateCallCount++;
  }

  @override
  Future<void> clearSession() async {
    clearSessionCallCount++;
  }
}
