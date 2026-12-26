import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'sctv_playback_state.dart';

/// Minimal interface decoupling [SctvPlaybackController] from `audio_service`
/// platform plugins during unit and widget tests.
abstract interface class SctvMediaSessionSink {
  /// Connects remote-control transport callbacks owned by the active controller.
  void attachCallbacks({
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function(Duration position) onSeek,
    required Future<void> Function() onSkipToNext,
    required Future<void> Function() onSkipToPrevious,
    required Future<void> Function(double speed) onSetSpeed,
    required Future<void> Function() onStop,
  });

  /// Disconnects transport callbacks when the controller disposes.
  void detachCallbacks();

  /// Publishes current video metadata to Lock Screen / Control Center / notification.
  Future<void> publishNowPlaying({
    required String contentId,
    required String title,
    required String programmeName,
    String? coverUrl,
    Duration? duration,
  });

  /// Publishes transport playback state to the OS media session.
  Future<void> publishPlaybackState({
    required bool playing,
    required SctvPlaybackStatus status,
    required Duration position,
    required Duration bufferedPosition,
    required double speed,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  });

  /// Idles the media session and dismisses the active notification cleanly.
  Future<void> clearSession();
}

/// Bridges Android `MediaSession` (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`) and iOS
/// `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` plus `audio_session` focus
/// and headphone-unplug (`becomingNoisy`) pause events.
class SctvAudioHandler extends BaseAudioHandler
    with SeekHandler
    implements SctvMediaSessionSink {
  AudioSession? _audioSession;
  StreamSubscription<void>? _becomingNoisySubscription;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSubscription;

  Future<void> Function()? _onPlay;
  Future<void> Function()? _onPause;
  Future<void> Function(Duration position)? _onSeek;
  Future<void> Function()? _onSkipToNext;
  Future<void> Function()? _onSkipToPrevious;
  Future<void> Function(double speed)? _onSetSpeed;
  Future<void> Function()? _onStop;

  bool _isCurrentlyPlaying = false;
  bool _pausedByInterruption = false;

  /// Configures the process-wide [AudioSession] for movie/media playback and
  /// attaches focus-loss and becoming-noisy listeners.
  Future<void> configureAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionMode: AVAudioSessionMode.moviePlayback,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.movie,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: false,
        ),
      );
      _audioSession = session;

      await _becomingNoisySubscription?.cancel();
      _becomingNoisySubscription = session.becomingNoisyEventStream.listen((_) {
        _pausedByInterruption = false;
        unawaited(_onPause?.call());
      });

      await _interruptionSubscription?.cancel();
      _interruptionSubscription =
          session.interruptionEventStream.listen(_handleInterruption);
    } catch (error) {
      debugPrint('Failed to configure audio_session: $error');
    }
  }

  void _handleInterruption(AudioInterruptionEvent event) {
    if (event.begin) {
      if (event.type == AudioInterruptionType.duck) {
        return;
      }
      if (_isCurrentlyPlaying) {
        _pausedByInterruption = event.type == AudioInterruptionType.pause;
        unawaited(_onPause?.call());
      }
      return;
    }

    if (event.type == AudioInterruptionType.pause && _pausedByInterruption) {
      _pausedByInterruption = false;
      unawaited(_onPlay?.call());
    } else {
      _pausedByInterruption = false;
    }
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
    _onPlay = onPlay;
    _onPause = onPause;
    _onSeek = onSeek;
    _onSkipToNext = onSkipToNext;
    _onSkipToPrevious = onSkipToPrevious;
    _onSetSpeed = onSetSpeed;
    _onStop = onStop;
  }

  @override
  void detachCallbacks() {
    _onPlay = null;
    _onPause = null;
    _onSeek = null;
    _onSkipToNext = null;
    _onSkipToPrevious = null;
    _onSetSpeed = null;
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
    final safeArtUri =
        (coverUrl != null && isTrustedMediaUrl(coverUrl))
            ? Uri.tryParse(coverUrl)
            : null;
    mediaItem.add(
      MediaItem(
        id: contentId,
        title: title,
        artist: programmeName,
        album: programmeName,
        duration: duration != null && duration > Duration.zero ? duration : null,
        artUri: safeArtUri,
        artHeaders: safeArtUri != null
            ? const <String, String>{'Referer': sctvRefererOrigin}
            : null,
      ),
    );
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
    _isCurrentlyPlaying = playing;

    if (playing && _audioSession != null) {
      try {
        await _audioSession!.setActive(true);
      } catch (_) {}
    }

    final processingState = switch (status) {
      SctvPlaybackStatus.idle => AudioProcessingState.idle,
      SctvPlaybackStatus.loading => AudioProcessingState.loading,
      SctvPlaybackStatus.buffering => AudioProcessingState.buffering,
      SctvPlaybackStatus.ready ||
      SctvPlaybackStatus.playing ||
      SctvPlaybackStatus.paused =>
        AudioProcessingState.ready,
      SctvPlaybackStatus.completed => AudioProcessingState.completed,
      SctvPlaybackStatus.error => AudioProcessingState.error,
    };

    final controls = <MediaControl>[
      if (hasPrevious) MediaControl.skipToPrevious,
      playing ? MediaControl.pause : MediaControl.play,
      if (hasNext) MediaControl.skipToNext,
    ];

    final compactIndices = switch (controls.length) {
      0 => null,
      1 => const <int>[0],
      2 => const <int>[0, 1],
      _ => const <int>[0, 1, 2],
    };

    playbackState.add(
      PlaybackState(
        controls: controls,
        androidCompactActionIndices: compactIndices,
        systemActions: const <MediaAction>{
          MediaAction.seek,
          MediaAction.seekBackward,
          MediaAction.seekForward,
          MediaAction.setSpeed,
        },
        processingState: processingState,
        playing: playing,
        updatePosition: position,
        bufferedPosition: bufferedPosition,
        speed: speed,
        queueIndex: queueIndex,
      ),
    );
  }

  @override
  Future<void> clearSession() async {
    _isCurrentlyPlaying = false;
    _pausedByInterruption = false;
    mediaItem.add(null);
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    try {
      await _audioSession?.setActive(false);
    } catch (_) {}
  }

  @override
  Future<void> play() async {
    await _onPlay?.call();
  }

  @override
  Future<void> pause() async {
    _pausedByInterruption = false;
    await _onPause?.call();
  }

  @override
  Future<void> seek(Duration position) async {
    await _onSeek?.call(position);
  }

  @override
  Future<void> skipToNext() async {
    await _onSkipToNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    await _onSkipToPrevious?.call();
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _onSetSpeed?.call(speed);
  }

  @override
  Future<void> stop() async {
    _pausedByInterruption = false;
    await _onStop?.call();
    await clearSession();
  }

  /// Releases `audio_session` subscriptions when tearing down the handler.
  Future<void> disposeSessionListeners() async {
    await _becomingNoisySubscription?.cancel();
    await _interruptionSubscription?.cancel();
    _becomingNoisySubscription = null;
    _interruptionSubscription = null;
  }
}

/// Initializes the singleton [SctvAudioHandler] through `AudioService.init` and
/// configures the OS audio session for background playback and lock-screen controls.
Future<SctvAudioHandler> initSctvAudioHandler() async {
  final handler = await AudioService.init<SctvAudioHandler>(
    builder: SctvAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.sctv.dl.flutter.playback',
      androidNotificationChannelName: '正在播放',
      androidNotificationChannelDescription: '观察四川视频后台播放与锁屏控制',
      androidNotificationIcon: 'mipmap/ic_launcher',
      notificationColor: SctvColors.lightPrimary,
      androidShowNotificationBadge: false,
      androidNotificationClickStartsActivity: true,
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: true,
    ),
  );
  await handler.configureAudioSession();
  return handler;
}
