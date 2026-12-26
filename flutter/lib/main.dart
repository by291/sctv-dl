import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_audio_handler.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';

import 'app/providers.dart';
import 'app/sctv_app.dart';

/// Application entry point bootstrapping synchronous-read preferences and
/// launching [SctvApp] immediately while initializing OS audio-session and
/// background download recovery off the first-frame critical path.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferencesRepository = await PreferencesRepository.create();
  final mediaSessionBridge = _DeferredMediaSessionSink();

  final container = ProviderContainer(
    overrides: [
      preferencesRepositoryProvider.overrideWithValue(preferencesRepository),
      sctvMediaSessionSinkProvider.overrideWithValue(mediaSessionBridge),
    ],
  );

  // Start OS media session and background download recovery off the critical
  // path so first-frame rendering is never blocked by native plugin startup.
  unawaited(_attachAudioHandlerQuietly(mediaSessionBridge));
  unawaited(_initializeDownloadsQuietly(container));

  runApp(
    UncontrolledProviderScope(container: container, child: const SctvApp()),
  );
}

Future<void> _attachAudioHandlerQuietly(
  _DeferredMediaSessionSink bridge,
) async {
  try {
    final handler = await initSctvAudioHandler();
    bridge.attachDelegate(handler);
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'sctv_mobile',
        context: ErrorDescription('while initializing audio_service handler'),
      ),
    );
  }
}

Future<void> _initializeDownloadsQuietly(ProviderContainer container) async {
  try {
    await container.read(downloadRepositoryProvider).initialize();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'sctv_mobile',
        context: ErrorDescription('while initializing download repository'),
      ),
    );
  }
}

/// Synchronously injectable [SctvMediaSessionSink] that forwards callbacks and
/// state updates once `AudioService.init` completes asynchronously.
final class _DeferredMediaSessionSink implements SctvMediaSessionSink {
  SctvMediaSessionSink? _delegate;

  Future<void> Function()? _onPlay;
  Future<void> Function()? _onPause;
  Future<void> Function(Duration position)? _onSeek;
  Future<void> Function()? _onSkipToNext;
  Future<void> Function()? _onSkipToPrevious;
  Future<void> Function(double speed)? _onSetSpeed;
  Future<void> Function()? _onStop;
  bool _hasCallbacks = false;

  void attachDelegate(SctvMediaSessionSink delegate) {
    _delegate = delegate;
    if (_hasCallbacks) {
      delegate.attachCallbacks(
        onPlay: _onPlay!,
        onPause: _onPause!,
        onSeek: _onSeek!,
        onSkipToNext: _onSkipToNext!,
        onSkipToPrevious: _onSkipToPrevious!,
        onSetSpeed: _onSetSpeed!,
        onStop: _onStop!,
      );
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
    _hasCallbacks = true;
    _delegate?.attachCallbacks(
      onPlay: onPlay,
      onPause: onPause,
      onSeek: onSeek,
      onSkipToNext: onSkipToNext,
      onSkipToPrevious: onSkipToPrevious,
      onSetSpeed: onSetSpeed,
      onStop: onStop,
    );
  }

  @override
  void detachCallbacks() {
    _hasCallbacks = false;
    _onPlay = null;
    _onPause = null;
    _onSeek = null;
    _onSkipToNext = null;
    _onSkipToPrevious = null;
    _onSetSpeed = null;
    _onStop = null;
    _delegate?.detachCallbacks();
  }

  @override
  Future<void> publishNowPlaying({
    required String contentId,
    required String title,
    required String programmeName,
    String? coverUrl,
    Duration? duration,
  }) async {
    await _delegate?.publishNowPlaying(
      contentId: contentId,
      title: title,
      programmeName: programmeName,
      coverUrl: coverUrl,
      duration: duration,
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
    await _delegate?.publishPlaybackState(
      playing: playing,
      status: status,
      position: position,
      bufferedPosition: bufferedPosition,
      speed: speed,
      hasNext: hasNext,
      hasPrevious: hasPrevious,
      queueIndex: queueIndex,
    );
  }

  @override
  Future<void> clearSession() async {
    await _delegate?.clearSession();
  }
}
