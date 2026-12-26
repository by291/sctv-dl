import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

import 'sctv_audio_handler.dart';
import 'sctv_playback_state.dart';
import 'sctv_video_engine.dart';
import 'video_player_engine.dart';

/// Minimum interval between periodic watch-history writes during playback.
const Duration sctvHistorySaveInterval = Duration(seconds: 5);

/// Minimum saved offset eligible for automatic resume (`> 5s`).
const int sctvMinResumePositionMs = 5000;

/// Maximum completion fraction eligible for automatic resume (`< 95%`).
const double sctvMaxResumeFraction = sctvCompletionFraction;

/// Provider supplying the active [SctvVideoEngine] instance.
///
/// Overridden in tests with a `FakeSctvVideoEngine` so controller and surface
/// behavior are verified without native platform channels.
final sctvVideoEngineProvider = Provider<SctvVideoEngine>((ref) {
  final engine = VideoPlayerEngine();
  ref.onDispose(() {
    unawaited(engine.dispose());
  });
  return engine;
});

/// Clock provider enabling deterministic throttling tests for history saves.
final sctvPlaybackClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Central playback state notifier orchestrating queue loading, quality-aware
/// local-first playback, independent `autoPlay` / `autoPlayNext`, auto-resume,
/// throttled watch history persistence, and OS media session publishing.
class SctvPlaybackController extends Notifier<SctvPlaybackState> {
  StreamSubscription<SctvEngineSnapshot>? _engineSubscription;
  StreamSubscription<void>? _pipDismissedSubscription;
  SctvVideoEngine? _engine;
  SctvMediaSessionSink? _mediaSession;
  WatchHistoryRepository? _historyRepo;
  DateTime Function() _clock = DateTime.now;
  SctvPlaybackItem? _activeItem;

  int _loadGeneration = 0;
  int _completedHandledGeneration = -1;
  bool _hasLoadedCurrentItem = false;
  bool _sessionStopped = false;
  bool _intendedPlaying = false;
  double _persistedSpeed = 1.0;
  double? _temporarySpeed;
  DateTime? _lastHistorySaveAt;
  DownloadTaskRecord? _verifiedDownloadForCurrent;
  String? _verifiedLocalPathForCurrent;
  Duration _lastKnownDuration = Duration.zero;
  Duration _lastKnownPosition = Duration.zero;

  @override
  SctvPlaybackState build() {
    final engine = ref.watch(sctvVideoEngineProvider);
    final mediaSession = ref.watch(sctvMediaSessionSinkProvider);
    final historyRepo = ref.watch(watchHistoryRepositoryProvider);
    final clock = ref.watch(sctvPlaybackClockProvider);
    final flushHook = ref.watch(sctvPlaybackFlushHookProvider);
    final preferences = ref.read(preferencesRepositoryProvider).current;

    _engine = engine;
    _mediaSession = mediaSession;
    _historyRepo = historyRepo;
    _clock = clock;
    _persistedSpeed = preferences.defaultPlaybackSpeed;

    flushHook.attach(flushWatchProgress);

    _engineSubscription = engine.stateStream.listen(_onEngineSnapshot);
    _pipDismissedSubscription = engine.pipDismissedStream.listen((_) {
      unawaited(pause());
    });

    mediaSession?.attachCallbacks(
      onPlay: play,
      onPause: pause,
      onSeek: seekTo,
      onSkipToNext: playNext,
      onSkipToPrevious: playPrevious,
      onSetSpeed: setSpeed,
      onStop: pauseFromSystemStop,
    );

    unawaited(_refreshPipSupport(engine));

    ref.onDispose(() {
      flushHook.detach(flushWatchProgress);
      _flushHistoryOnDispose();
      unawaited(_engineSubscription?.cancel());
      _engineSubscription = null;
      unawaited(_pipDismissedSubscription?.cancel());
      _pipDismissedSubscription = null;
      _mediaSession?.detachCallbacks();
    });

    return SctvPlaybackState(
      speed: preferences.defaultPlaybackSpeed,
      autoPlay: preferences.autoPlay,
      autoPlayNext: preferences.autoPlayNext,
    );
  }

  /// Replaces the active queue and loads [initialIndex].
  Future<void> loadQueue({
    required List<SctvPlaybackItem> items,
    int initialIndex = 0,
  }) async {
    await _flushHistoryImmediately();
    if (!ref.mounted) {
      return;
    }

    final prefs = ref.read(preferencesRepositoryProvider).current;
    _persistedSpeed = prefs.defaultPlaybackSpeed;
    _temporarySpeed = null;

    if (items.isEmpty) {
      _loadGeneration++;
      _completedHandledGeneration = _loadGeneration;
      _hasLoadedCurrentItem = false;
      _sessionStopped = true;
      _activeItem = null;
      _intendedPlaying = false;
      state = SctvPlaybackState(
        speed: _persistedSpeed,
        autoPlay: prefs.autoPlay,
        autoPlayNext: prefs.autoPlayNext,
        isPipSupported: state.isPipSupported,
      );
      return;
    }

    final safeIndex = initialIndex.clamp(0, items.length - 1);
    state = state.copyWith(
      queue: items,
      currentIndex: safeIndex,
      speed: _persistedSpeed,
      autoPlay: prefs.autoPlay,
      autoPlayNext: prefs.autoPlayNext,
      resumeHint: null,
      resumeHintPosition: null,
      errorMessage: null,
    );

    await _loadItemAt(safeIndex, forceAutoPlay: null);
  }

  /// Switches playback to the queue item at [index], honoring `autoPlay`.
  Future<void> playIndex(int index) async {
    if (index < 0 || index >= state.queue.length) {
      return;
    }
    await _flushHistoryImmediately();
    if (!ref.mounted) {
      return;
    }
    await _loadItemAt(index, forceAutoPlay: null);
  }

  /// Toggles between playing and paused states.
  Future<void> togglePlayPause() async {
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  /// Starts or resumes playback of the currently loaded item.
  Future<void> play() async {
    final engine = _engine;
    if (engine == null || state.currentItem == null || _sessionStopped) {
      return;
    }
    if (state.hasError) {
      await retryCurrent();
      return;
    }
    final generation = _loadGeneration;
    _intendedPlaying = true;
    await engine.play();
    if (!ref.mounted ||
        _sessionStopped ||
        !_intendedPlaying ||
        generation != _loadGeneration) {
      return;
    }
    if (!state.hasError) {
      state = state.copyWith(
        status: SctvPlaybackStatus.playing,
        errorMessage: null,
      );
    }
    await _publishMediaState();
  }

  /// Pauses playback and flushes current watch progress immediately.
  Future<void> pause() async {
    final engine = _engine;
    if (engine == null) {
      return;
    }
    _intendedPlaying = false;
    await engine.pause();
    if (!ref.mounted) {
      return;
    }
    if (state.currentItem != null && state.status != SctvPlaybackStatus.error) {
      state = state.copyWith(status: SctvPlaybackStatus.paused);
    }
    await _flushHistoryImmediately();
    if (!ref.mounted) {
      return;
    }
    await _publishMediaState();
  }

  /// Seeks directly to [position], clamped within `[0, duration]` when known.
  Future<void> seekTo(Duration position) async {
    final engine = _engine;
    if (engine == null || state.currentItem == null) {
      return;
    }
    var target = position.isNegative ? Duration.zero : position;
    if (state.duration > Duration.zero && target > state.duration) {
      target = state.duration;
    }
    _lastKnownPosition = target;
    state = state.copyWith(position: target);
    await engine.seekTo(target);
    if (!ref.mounted) {
      return;
    }
    await _publishMediaState();
  }

  /// Seeks relative to the current playback position by [delta].
  Future<void> seekRelative(Duration delta) {
    return seekTo(state.position + delta);
  }

  /// Seeks to `00:00`, dismisses the auto-resume hint, and resumes playback.
  Future<void> restartFromBeginning() async {
    state = state.copyWith(resumeHint: null, resumeHintPosition: null);
    await seekTo(Duration.zero);
    if (!ref.mounted) {
      return;
    }
    if (!state.isPlaying) {
      await play();
    }
  }

  /// Dismisses the visible auto-resume hint banner without changing position.
  void dismissResumeHint() {
    if (state.resumeHint == null) {
      return;
    }
    state = state.copyWith(resumeHint: null, resumeHintPosition: null);
  }

  /// Switches the active quality tier while preserving exact seek position and
  /// current play/pause intent.
  ///
  /// When the requested [quality] matches a verified completed local download,
  /// local offline playback is used (`<quality> · 已离线`). Otherwise, the
  /// corresponding online stream URL is pre-validated via [isTrustedMediaUrl]
  /// and loaded with [buildTrustedRefererHeaders].
  Future<void> switchQuality(DownloadQuality quality) async {
    final item = state.currentItem;
    final engine = _engine;
    if (item == null || engine == null) {
      return;
    }

    final preservePosition = state.position;
    final shouldResume =
        _intendedPlaying ||
        state.status == SctvPlaybackStatus.playing ||
        state.status == SctvPlaybackStatus.buffering;

    final verifiedDownload = _verifiedDownloadForCurrent;
    final verifiedLocalPath = _verifiedLocalPathForCurrent;
    final downloadedQuality = verifiedDownload != null
        ? downloadQualityFromLabel(verifiedDownload.qualityLabel)
        : null;

    if (verifiedDownload != null &&
        verifiedLocalPath != null &&
        downloadedQuality == quality) {
      await _applyQualitySwitch(
        engine: engine,
        quality: quality,
        qualityBadgeLabel: '${qualityLabelFor(quality)} · 已离线',
        isPlayingOfflineFile: true,
        preservePosition: preservePosition,
        shouldResume: shouldResume,
        loadSource: () => engine.loadFile(
          path: verifiedLocalPath,
          startAt: preservePosition > Duration.zero ? preservePosition : null,
        ),
      );
      return;
    }

    final targetUrl = switch (quality) {
      DownloadQuality.original => item.videoUrl,
      DownloadQuality.standard => item.standardVideoUrl,
    };
    if (targetUrl == null || !isTrustedMediaUrl(targetUrl)) {
      state = state.copyWith(
        errorMessage: '当前视频暂不支持${qualityLabelFor(quality)}画质',
      );
      return;
    }

    await _applyQualitySwitch(
      engine: engine,
      quality: quality,
      qualityBadgeLabel: qualityLabelFor(quality),
      isPlayingOfflineFile: false,
      preservePosition: preservePosition,
      shouldResume: shouldResume,
      loadSource: () => engine.loadNetwork(
        url: targetUrl,
        headers: buildTrustedRefererHeaders(targetUrl),
        startAt: preservePosition > Duration.zero ? preservePosition : null,
      ),
    );
  }

  Future<void> _applyQualitySwitch({
    required SctvVideoEngine engine,
    required DownloadQuality quality,
    required String qualityBadgeLabel,
    required bool isPlayingOfflineFile,
    required Duration preservePosition,
    required bool shouldResume,
    required Future<void> Function() loadSource,
  }) async {
    final generation = ++_loadGeneration;
    _completedHandledGeneration = -1;
    state = state.copyWith(
      status: SctvPlaybackStatus.loading,
      activeQuality: quality,
      qualityBadgeLabel: qualityBadgeLabel,
      isPlayingOfflineFile: isPlayingOfflineFile,
      position: preservePosition,
      errorMessage: null,
    );

    await loadSource();
    if (!ref.mounted || _sessionStopped || generation != _loadGeneration) {
      return;
    }

    await engine.setSpeed(_effectiveSpeed);
    if (!ref.mounted || _sessionStopped || generation != _loadGeneration) {
      return;
    }
    if (state.hasError) {
      _intendedPlaying = false;
      return;
    }

    // Preserve a user pause that arrived while loading the new stream.
    final resumeNow = shouldResume && _intendedPlaying && !_sessionStopped;
    _intendedPlaying = resumeNow;
    if (resumeNow) {
      await engine.play();
      if (!ref.mounted ||
          _sessionStopped ||
          !_intendedPlaying ||
          generation != _loadGeneration) {
        return;
      }
      if (!state.hasError) {
        state = state.copyWith(status: SctvPlaybackStatus.playing);
      }
    } else {
      state = state.copyWith(status: SctvPlaybackStatus.paused);
    }

    await _publishMediaState();
  }

  /// Sets and persists the user's preferred playback speed.
  Future<void> setSpeed(double speed) async {
    if (!speed.isFinite || speed <= 0) {
      return;
    }
    _persistedSpeed = speed;
    _temporarySpeed = null;
    await ref
        .read(preferencesRepositoryProvider)
        .setDefaultPlaybackSpeed(speed);
    if (!ref.mounted) {
      return;
    }
    await _engine?.setSpeed(speed);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(speed: speed);
    await _publishMediaState();
  }

  /// Applies a transient playback speed override (for example, long-press
  /// `2.0x`) without mutating persisted preferences. Pass `null` to restore.
  Future<void> setTemporarySpeed(double? speed) async {
    _temporarySpeed = speed;
    final effective = _effectiveSpeed;
    await _engine?.setSpeed(effective);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(speed: effective);
    await _publishMediaState();
  }

  /// Toggles and persists independent `自动播放` preference.
  Future<void> setAutoPlay(bool enabled) async {
    await ref.read(preferencesRepositoryProvider).setAutoPlay(enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(autoPlay: enabled);
  }

  /// Toggles and persists independent `自动连播` preference.
  Future<void> setAutoPlayNext(bool enabled) async {
    await ref.read(preferencesRepositoryProvider).setAutoPlayNext(enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(autoPlayNext: enabled);
  }

  /// Retries loading the current item and always resumes playback even when
  /// `autoPlay` is `false`.
  Future<void> retryCurrent() async {
    final index = state.currentIndex;
    if (index < 0 || index >= state.queue.length) {
      return;
    }
    final resumeOverride = _lastKnownPosition > Duration.zero
        ? _lastKnownPosition
        : null;
    await _loadItemAt(
      index,
      forceAutoPlay: true,
      explicitStartAt: resumeOverride,
    );
  }

  /// Advances to the next playable clip in [SctvPlaybackState.queue].
  Future<void> playNext() async {
    final nextIndex = _findNextPlayableIndex(state.currentIndex);
    if (nextIndex == null) {
      return;
    }
    await _flushHistoryImmediately();
    if (!ref.mounted) {
      return;
    }
    await _loadItemAt(nextIndex, forceAutoPlay: true);
  }

  /// Moves back to the previous playable clip in [SctvPlaybackState.queue].
  Future<void> playPrevious() async {
    final previousIndex = _findPreviousPlayableIndex(state.currentIndex);
    if (previousIndex == null) {
      return;
    }
    await _flushHistoryImmediately();
    if (!ref.mounted) {
      return;
    }
    await _loadItemAt(previousIndex, forceAutoPlay: true);
  }

  /// Launches native Picture-in-Picture if supported by the current engine.
  Future<bool> enterPictureInPicture() async {
    final engine = _engine;
    if (engine == null) {
      return false;
    }
    return engine.enablePictureInPicture();
  }

  /// Resets stale position, resume hints, and error state while a new Watch
  /// route is fetching archive metadata before [loadQueue] is called.
  void prepareForLoading() {
    final generation = ++_loadGeneration;
    _completedHandledGeneration = generation;
    _sessionStopped = true;
    _intendedPlaying = false;
    _hasLoadedCurrentItem = false;
    _activeItem = null;
    _lastKnownPosition = Duration.zero;
    _lastKnownDuration = Duration.zero;
    state = state.copyWith(
      status: SctvPlaybackStatus.loading,
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      resumeHint: null,
      resumeHintPosition: null,
      errorMessage: null,
    );
  }

  /// Clears loading state back to idle when a Watch route fails before any
  /// playable queue can be resolved.
  void clearLoadingToIdle() {
    if (state.status != SctvPlaybackStatus.loading) {
      return;
    }
    state = state.copyWith(
      status: SctvPlaybackStatus.idle,
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      resumeHint: null,
      resumeHintPosition: null,
      errorMessage: null,
    );
  }

  /// Flushes the current playback position to Drift immediately (for example,
  /// when the host app transitions to background/inactive/detached).
  Future<void> flushWatchProgress() => _flushHistoryImmediately();

  /// Updates Android API 31+ automatic Picture-in-Picture entry state.
  Future<void> setPipAutoEnterEnabled(bool enabled) async {
    final engine = _engine;
    if (engine == null) {
      return;
    }
    await engine.setPipAutoEnterEnabled(enabled);
  }

  /// Handles OS media-session `stop()` (notification dismiss) by pausing and
  /// clearing the notification while keeping the active Watch queue resumable.
  Future<void> pauseFromSystemStop() async {
    await pause();
    if (!ref.mounted) {
      return;
    }
    await _mediaSession?.clearSession();
    await _engine?.setPipAutoEnterEnabled(false);
  }

  /// Pauses playback cleanly, persists watch progress immediately, releases
  /// the native decoder, and clears the active OS media session on Watch exit.
  Future<void> stopAndClearSession() async {
    final snapshotItem = _hasLoadedCurrentItem ? _activeItem : null;
    final snapshotPosition = _lastKnownPosition;
    final snapshotDuration = _lastKnownDuration;

    // Invalidate the session synchronously before any await so concurrent
    // completed/playing snapshots cannot trigger autoPlayNext mid-flush.
    final generation = ++_loadGeneration;
    _completedHandledGeneration = generation;
    _sessionStopped = true;
    _intendedPlaying = false;
    _hasLoadedCurrentItem = false;
    _activeItem = null;

    final engine = _engine;
    final mediaSession = _mediaSession;

    final pauseFuture = engine?.pause();
    unawaited(engine?.setPipAutoEnterEnabled(false));
    if (snapshotItem != null) {
      final now = _clock();
      _lastHistorySaveAt = now;
      await _persistHistorySnapshot(
        item: snapshotItem,
        position: snapshotPosition,
        duration: snapshotDuration,
        timestamp: now,
      );
    }
    await pauseFuture;
    if (generation != _loadGeneration) {
      return;
    }
    await engine?.releasePlayback();
    if (generation != _loadGeneration) {
      return;
    }
    await mediaSession?.clearSession();
    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }
    state = state.copyWith(
      status: SctvPlaybackStatus.paused,
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      resumeHint: null,
      resumeHintPosition: null,
      errorMessage: null,
    );
  }

  double get _effectiveSpeed => _temporarySpeed ?? _persistedSpeed;

  Future<void> _loadItemAt(
    int index, {
    required bool? forceAutoPlay,
    Duration? explicitStartAt,
  }) async {
    final engine = _engine;
    if (engine == null || index < 0 || index >= state.queue.length) {
      return;
    }

    final item = state.queue[index];
    final generation = ++_loadGeneration;
    _completedHandledGeneration = -1;
    _sessionStopped = false;
    _hasLoadedCurrentItem = false;
    _activeItem = null;
    _verifiedDownloadForCurrent = null;
    _verifiedLocalPathForCurrent = null;
    _lastHistorySaveAt = null;
    _lastKnownPosition = Duration.zero;
    _lastKnownDuration = Duration.zero;

    if (!item.playable) {
      _intendedPlaying = false;
      state = state.copyWith(
        currentIndex: index,
        status: SctvPlaybackStatus.error,
        position: Duration.zero,
        duration: Duration.zero,
        resumeHint: null,
        resumeHintPosition: null,
        errorMessage: '该视频地址不可用',
      );
      return;
    }

    state = state.copyWith(
      currentIndex: index,
      status: SctvPlaybackStatus.loading,
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      resumeHint: null,
      resumeHintPosition: null,
      errorMessage: null,
    );

    final downloadRepo = ref.read(downloadRepositoryProvider);
    final historyRepo = ref.read(watchHistoryRepositoryProvider);

    DownloadTaskRecord? verifiedDownload;
    String? verifiedLocalPath;
    try {
      final completed = await downloadRepo.getCompletedByContentId(
        item.contentId,
      );
      if (completed != null) {
        final exists = await downloadRepo.verifyLocalFileExists(completed);
        if (exists) {
          verifiedDownload = completed;
          verifiedLocalPath =
              (completed.localFilePath?.trim().isNotEmpty ?? false)
              ? completed.localFilePath
              : completed.sharedStoragePath;
        }
      }
    } catch (_) {
      verifiedDownload = null;
      verifiedLocalPath = null;
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    // Resolve automatic resume position unless retryCurrent provided an explicit offset.
    Duration? startAt = explicitStartAt;
    Duration? resumeDuration;
    String? resumeHint;
    Duration? resumeHintPosition;
    if (startAt == null) {
      try {
        final history = await historyRepo.getByContentId(item.contentId);
        if (history != null && _isEligibleForResume(history)) {
          final resumePos = Duration(milliseconds: history.positionMs);
          startAt = resumePos;
          if (history.durationMs > 0) {
            resumeDuration = Duration(milliseconds: history.durationMs);
          }
          resumeHintPosition = resumePos;
          resumeHint = '已从 ${formatPlaybackDuration(resumePos)} 继续播放';
        }
      } catch (_) {}
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    _verifiedDownloadForCurrent = verifiedDownload;
    _verifiedLocalPathForCurrent = verifiedLocalPath;

    final shouldAutoPlay = forceAutoPlay ?? state.autoPlay;
    _intendedPlaying = shouldAutoPlay;

    if (verifiedDownload != null &&
        verifiedLocalPath != null &&
        verifiedLocalPath.isNotEmpty) {
      final localQuality = downloadQualityFromLabel(
        verifiedDownload.qualityLabel,
      );
      state = state.copyWith(
        activeQuality: localQuality,
        qualityBadgeLabel: '${qualityLabelFor(localQuality)} · 已离线',
        isPlayingOfflineFile: true,
        position: startAt ?? Duration.zero,
        duration: resumeDuration ?? Duration.zero,
        resumeHint: resumeHint,
        resumeHintPosition: resumeHintPosition,
      );
      await engine.loadFile(path: verifiedLocalPath, startAt: startAt);
    } else if (item.isOfflineMode &&
        item.offlineLocalPath != null &&
        item.offlineLocalPath!.isNotEmpty) {
      _intendedPlaying = false;
      state = state.copyWith(
        status: SctvPlaybackStatus.error,
        isPlayingOfflineFile: false,
        errorMessage: '本地文件已被移除，请重新下载',
      );
      return;
    } else {
      final selectedOnline = _selectOnlineStream(item);
      if (selectedOnline == null) {
        _intendedPlaying = false;
        state = state.copyWith(
          status: SctvPlaybackStatus.error,
          isPlayingOfflineFile: false,
          errorMessage: '该视频地址无效或不受信任',
        );
        return;
      }

      state = state.copyWith(
        activeQuality: selectedOnline.quality,
        qualityBadgeLabel: qualityLabelFor(selectedOnline.quality),
        isPlayingOfflineFile: false,
        position: startAt ?? Duration.zero,
        duration: resumeDuration ?? Duration.zero,
        resumeHint: resumeHint,
        resumeHintPosition: resumeHintPosition,
      );
      await engine.loadNetwork(
        url: selectedOnline.url,
        headers: buildTrustedRefererHeaders(selectedOnline.url),
        startAt: startAt,
      );
    }

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    _hasLoadedCurrentItem = true;
    _activeItem = item;
    _lastKnownPosition = startAt ?? Duration.zero;
    await engine.setSpeed(_effectiveSpeed);
    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    if (shouldAutoPlay) {
      if (!state.hasError && _intendedPlaying && !_sessionStopped) {
        await engine.play();
        if (!ref.mounted ||
            _sessionStopped ||
            !_intendedPlaying ||
            generation != _loadGeneration) {
          return;
        }
        if (!state.hasError) {
          state = state.copyWith(status: SctvPlaybackStatus.playing);
        }
      } else {
        _intendedPlaying = false;
      }
    } else if (!state.hasError) {
      state = state.copyWith(status: SctvPlaybackStatus.paused);
    }

    await _mediaSession?.publishNowPlaying(
      contentId: item.contentId,
      title: item.title,
      programmeName: item.programmeName,
      coverUrl: item.coverUrl,
      duration: state.duration > Duration.zero ? state.duration : null,
    );
    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }
    await _publishMediaState();
  }

  void _onEngineSnapshot(SctvEngineSnapshot snapshot) {
    if (!ref.mounted) {
      return;
    }

    // Always propagate PiP capability/active state even while the session is
    // idle or preparing to load so isPipSupported is never dropped.
    if (_sessionStopped) {
      if (state.isPipSupported != snapshot.isPipSupported ||
          state.isPipActive != snapshot.isPipActive) {
        state = state.copyWith(
          isPipSupported: snapshot.isPipSupported,
          isPipActive: snapshot.isPipActive,
        );
      }
      return;
    }
    final previousStatus = state.status;
    final previousDuration = state.duration;

    if (snapshot.duration > Duration.zero) {
      _lastKnownDuration = snapshot.duration;
    }
    _lastKnownPosition = snapshot.position;

    final nextStatus = switch (snapshot.phase) {
      SctvEnginePhase.idle =>
        state.status == SctvPlaybackStatus.loading
            ? SctvPlaybackStatus.loading
            : SctvPlaybackStatus.idle,
      SctvEnginePhase.loading => SctvPlaybackStatus.loading,
      SctvEnginePhase.ready =>
        _intendedPlaying ? SctvPlaybackStatus.ready : SctvPlaybackStatus.paused,
      SctvEnginePhase.playing => SctvPlaybackStatus.playing,
      SctvEnginePhase.paused => SctvPlaybackStatus.paused,
      SctvEnginePhase.buffering => SctvPlaybackStatus.buffering,
      SctvEnginePhase.completed => SctvPlaybackStatus.completed,
      SctvEnginePhase.error => SctvPlaybackStatus.error,
    };

    if (snapshot.phase == SctvEnginePhase.playing) {
      _intendedPlaying = true;
    }

    final nextSpeed =
        (_temporarySpeed == null &&
            snapshot.speed.isFinite &&
            snapshot.speed > 0)
        ? snapshot.speed
        : state.speed;

    state = state.copyWith(
      status: nextStatus,
      position: snapshot.position,
      duration: snapshot.duration > Duration.zero
          ? snapshot.duration
          : state.duration,
      bufferedPosition: snapshot.bufferedPosition,
      speed: nextSpeed,
      isPipSupported: snapshot.isPipSupported,
      isPipActive: snapshot.isPipActive,
      errorMessage: snapshot.phase == SctvEnginePhase.error
          ? (snapshot.errorMessage ?? '视频播放失败，请重试')
          : null,
    );

    if (previousStatus != nextStatus) {
      unawaited(
        _engine?.setPipAutoEnterEnabled(
          nextStatus == SctvPlaybackStatus.playing,
        ),
      );
    }

    if (!_hasLoadedCurrentItem || _activeItem == null) {
      return;
    }

    if (snapshot.phase == SctvEnginePhase.playing) {
      _maybeSaveHistoryThrottled();
    }

    if (snapshot.phase == SctvEnginePhase.completed) {
      unawaited(_handleClipCompleted());
    }

    final item = _activeItem;
    if (item != null &&
        previousDuration != state.duration &&
        state.duration > Duration.zero) {
      unawaited(
        _mediaSession?.publishNowPlaying(
          contentId: item.contentId,
          title: item.title,
          programmeName: item.programmeName,
          coverUrl: item.coverUrl,
          duration: state.duration,
        ),
      );
    }
    if (previousStatus != state.status) {
      unawaited(_publishMediaState());
    }
  }

  Future<void> _handleClipCompleted() async {
    if (_sessionStopped ||
        !_hasLoadedCurrentItem ||
        _activeItem == null ||
        _completedHandledGeneration == _loadGeneration) {
      return;
    }
    final generation = _loadGeneration;
    _completedHandledGeneration = generation;
    await _flushHistoryImmediately();
    if (!ref.mounted ||
        _sessionStopped ||
        !_hasLoadedCurrentItem ||
        generation != _loadGeneration) {
      return;
    }

    if (!state.autoPlayNext) {
      _intendedPlaying = false;
      return;
    }

    final nextIndex = _findNextPlayableIndex(state.currentIndex);
    if (nextIndex == null) {
      _intendedPlaying = false;
      return;
    }

    // Independent autoPlayNext contract: natural clip completion advances and
    // plays automatically even when `autoPlay` is disabled.
    await _loadItemAt(nextIndex, forceAutoPlay: true);
  }

  void _maybeSaveHistoryThrottled() {
    final now = _clock();
    final lastSave = _lastHistorySaveAt;
    if (lastSave != null &&
        now.difference(lastSave) < sctvHistorySaveInterval) {
      return;
    }
    _lastHistorySaveAt = now;
    unawaited(_persistHistoryEntry(now));
  }

  Future<void> _flushHistoryImmediately() async {
    if (!_hasLoadedCurrentItem || _activeItem == null) {
      return;
    }
    final now = _clock();
    _lastHistorySaveAt = now;
    await _persistHistoryEntry(now);
  }

  /// Writes the final watch-history snapshot inside `ref.onDispose` using only
  /// cached references so neither `ref` nor `state` is read during disposal.
  void _flushHistoryOnDispose() {
    if (!_hasLoadedCurrentItem || _activeItem == null) {
      return;
    }
    final now = _clock();
    _lastHistorySaveAt = now;
    unawaited(_persistHistoryEntry(now));
  }

  Future<void> _persistHistoryEntry(DateTime timestamp) {
    final item = _activeItem;
    if (item == null) {
      return Future<void>.value();
    }
    return _persistHistorySnapshot(
      item: item,
      position: _lastKnownPosition,
      duration: _lastKnownDuration,
      timestamp: timestamp,
    );
  }

  Future<void> _persistHistorySnapshot({
    required SctvPlaybackItem item,
    required Duration position,
    required Duration duration,
    required DateTime timestamp,
  }) async {
    final historyRepo = _historyRepo;
    if (historyRepo == null) {
      return;
    }
    final positionMs = position.inMilliseconds < 0
        ? 0
        : position.inMilliseconds;
    final durationMs = duration.inMilliseconds < 0
        ? 0
        : duration.inMilliseconds;
    try {
      await historyRepo.upsert(
        WatchHistoryEntry(
          programmeId: item.programmeId,
          programmeName: item.programmeName,
          dateId: item.dateId,
          broadcastDate: item.broadcastDate,
          contentId: item.contentId,
          title: item.title,
          coverUrl: item.coverUrl,
          positionMs: positionMs,
          durationMs: durationMs,
          updatedAtEpochMs: timestamp.millisecondsSinceEpoch,
        ),
      );
    } catch (_) {}
  }

  Future<void> _publishMediaState() async {
    final sink = _mediaSession;
    if (sink == null) {
      return;
    }
    await sink.publishPlaybackState(
      playing: state.isPlaying,
      status: state.status,
      position: state.position,
      bufferedPosition: state.bufferedPosition,
      speed: state.speed,
      hasNext: state.hasNext,
      hasPrevious: state.hasPrevious,
      queueIndex: state.currentIndex >= 0 ? state.currentIndex : null,
    );
  }

  Future<void> _refreshPipSupport(SctvVideoEngine engine) async {
    final supported = await engine.isPictureInPictureSupported();
    if (ref.mounted && identical(_engine, engine)) {
      state = state.copyWith(isPipSupported: supported);
    }
  }

  bool _isEligibleForResume(WatchHistoryEntry entry) {
    if (entry.durationMs <= 0 || entry.positionMs <= sctvMinResumePositionMs) {
      return false;
    }
    return entry.positionMs < (entry.durationMs * sctvMaxResumeFraction);
  }

  _SelectedOnlineStream? _selectOnlineStream(SctvPlaybackItem item) {
    final original = item.videoUrl;
    if (original != null && isTrustedMediaUrl(original)) {
      return _SelectedOnlineStream(
        quality: DownloadQuality.original,
        url: original,
      );
    }
    final standard = item.standardVideoUrl;
    if (standard != null && isTrustedMediaUrl(standard)) {
      return _SelectedOnlineStream(
        quality: DownloadQuality.standard,
        url: standard,
      );
    }
    return null;
  }

  int? _findNextPlayableIndex(int fromIndex) {
    for (var i = fromIndex + 1; i < state.queue.length; i++) {
      if (state.queue[i].playable) {
        return i;
      }
    }
    return null;
  }

  int? _findPreviousPlayableIndex(int fromIndex) {
    for (var i = fromIndex - 1; i >= 0; i--) {
      if (state.queue[i].playable) {
        return i;
      }
    }
    return null;
  }
}

final class _SelectedOnlineStream {
  const _SelectedOnlineStream({required this.quality, required this.url});

  final DownloadQuality quality;
  final String url;
}

/// Lightweight lifecycle bridge allowing root app observers to flush watch
/// progress on background/detach without eagerly initializing playback.
final class SctvPlaybackFlushHook {
  Future<void> Function()? _onFlush;

  /// Registers [onFlush] as the active playback flush handler.
  void attach(Future<void> Function() onFlush) {
    _onFlush = onFlush;
  }

  /// Clears [onFlush] if it is still the registered handler.
  void detach(Future<void> Function() onFlush) {
    if (identical(_onFlush, onFlush)) {
      _onFlush = null;
    }
  }

  /// Invokes the active flush handler when a playback controller is mounted.
  Future<void> flush() async {
    final handler = _onFlush;
    if (handler != null) {
      await handler();
    }
  }
}

/// Provider exposing [SctvPlaybackFlushHook] for app lifecycle observers.
final sctvPlaybackFlushHookProvider = Provider<SctvPlaybackFlushHook>((ref) {
  return SctvPlaybackFlushHook();
});

/// Global Riverpod provider exposing [SctvPlaybackController] and [SctvPlaybackState].
final sctvPlaybackControllerProvider =
    NotifierProvider<SctvPlaybackController, SctvPlaybackState>(
      SctvPlaybackController.new,
    );
