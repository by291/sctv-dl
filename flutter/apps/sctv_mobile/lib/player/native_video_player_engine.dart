import 'dart:async';

import 'package:better_native_video_player/better_native_video_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sctv_domain/sctv_domain.dart';

import 'sctv_video_engine.dart';

/// Normalizes a local video path or URI for native playback.
///
/// Preserves Android `content://` URIs and already-encoded `file://` URIs
/// verbatim while encoding raw filesystem paths via [Uri.file] so Chinese
/// characters, spaces, `#`, `?`, and `%` remain valid URI components.
@visibleForTesting
String resolveLocalMediaUri(String path) {
  if (path.startsWith('content://') || path.startsWith('file://')) {
    return path;
  }
  return Uri.file(path).toString();
}

/// Production [SctvVideoEngine] wrapping `better_native_video_player`.
///
/// All imports and calls into `package:better_native_video_player` are isolated
/// here so `SctvPlaybackController` and `SctvVideoPlayerSurface` remain 100%
/// testable with fake engines and swappable if upstream plugin behavior shifts.
class NativeVideoPlayerEngine implements SctvVideoEngine {
  static int _nextControllerId = 1;

  late final NativeVideoPlayerController _controller;
  final StreamController<SctvEngineSnapshot> _stateController =
      StreamController<SctvEngineSnapshot>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  SctvEngineSnapshot _snapshot = const SctvEngineSnapshot(
    phase: SctvEnginePhase.idle,
  );
  _PendingLoad? _pendingLoad;
  Duration? _pendingSeek;
  double? _pendingSpeed;
  bool _pendingPlay = false;
  bool _isInitializing = false;
  bool _isViewMounted = false;
  bool _isDisposed = false;

  /// Creates a [NativeVideoPlayerEngine] backed by a dedicated native controller.
  ///
  /// - `autoPlay` is always `false` at the native layer so
  ///   `SctvPlaybackController` remains the single owner of `autoPlay` vs
  ///   `autoPlayNext` semantics even when preferences change mid-session.
  /// - On Android, `mixWithOthers: true` disables the plugin's bundled
  ///   `VideoPlayerMediaSessionService` notification and audio-focus handler
  ///   so `SctvAudioHandler` + `audio_session` remain the sole media session
  ///   owner without duplicate notifications.
  /// - On iOS, `mixWithOthers` stays `false` to preserve a non-mixable
  ///   `AVAudioSession` playback category required for background audio,
  ///   Lock Screen controls, and automatic PiP; `mediaInfo` stays `null` so
  ///   `SctvAudioHandler` publishes metadata.
  NativeVideoPlayerEngine() {
    _controller = NativeVideoPlayerController(
      id: _nextControllerId++,
      autoPlay: false,
      showNativeControls: false,
      allowsPictureInPicture: true,
      canStartPictureInPictureAutomatically: true,
      mixWithOthers:
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    );

    _controller.addActivityListener(_onActivityEvent);
    _subscriptions.addAll(<StreamSubscription<dynamic>>[
      _controller.playerStateStream.listen(_onActivityStateChanged),
      _controller.positionStream.listen(
        (position) => _emit(_snapshot.copyWith(position: position)),
      ),
      _controller.durationStream.listen(
        (duration) => _emit(_snapshot.copyWith(duration: duration)),
      ),
      _controller.bufferedPositionStream.listen(
        (buffered) => _emit(_snapshot.copyWith(bufferedPosition: buffered)),
      ),
      _controller.speedStream.listen(
        (speed) => _emit(_snapshot.copyWith(speed: speed)),
      ),
      _controller.isPipEnabledStream.listen(
        (isPipActive) => _emit(_snapshot.copyWith(isPipActive: isPipActive)),
      ),
      _controller.isPipAvailableStream.listen(
        (isPipSupported) =>
            _emit(_snapshot.copyWith(isPipSupported: isPipSupported)),
      ),
    ]);
  }

  @override
  Stream<SctvEngineSnapshot> get stateStream => _stateController.stream;

  @override
  Future<void> loadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  }) async {
    if (_isDisposed) {
      return;
    }

    if (!isTrustedMediaUrl(url)) {
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: '视频地址不受信任或格式无效',
        ),
      );
      return;
    }

    _pendingPlay = false;
    _pendingSeek = null;
    _emit(
      _snapshot.copyWith(
        phase: SctvEnginePhase.loading,
        position: startAt ?? Duration.zero,
        clearError: true,
      ),
    );

    if (!_controller.isInitialized) {
      _pendingLoad = _PendingLoad.network(
        source: url,
        headers: Map<String, String>.unmodifiable(headers),
        startAt: startAt,
      );
      if (_isViewMounted) {
        unawaited(_initializeAndFlush());
      }
      return;
    }

    await _executeLoadNetwork(url: url, headers: headers, startAt: startAt);
  }

  @override
  Future<void> loadFile({
    required String path,
    Duration? startAt,
  }) async {
    if (_isDisposed) {
      return;
    }

    _pendingPlay = false;
    _pendingSeek = null;
    _emit(
      _snapshot.copyWith(
        phase: SctvEnginePhase.loading,
        position: startAt ?? Duration.zero,
        clearError: true,
      ),
    );

    if (!_controller.isInitialized) {
      _pendingLoad = _PendingLoad.file(source: path, startAt: startAt);
      if (_isViewMounted) {
        unawaited(_initializeAndFlush());
      }
      return;
    }

    await _executeLoadFile(path: path, startAt: startAt);
  }

  @override
  Future<void> play() async {
    if (_isDisposed) {
      return;
    }
    if (!_controller.isInitialized) {
      _pendingPlay = true;
      return;
    }
    await _controller.play();
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) {
      return;
    }
    if (!_controller.isInitialized) {
      _pendingPlay = false;
      return;
    }
    await _controller.pause();
  }

  @override
  Future<void> seekTo(Duration position) async {
    if (_isDisposed) {
      return;
    }
    final clamped = position.isNegative ? Duration.zero : position;
    if (!_controller.isInitialized) {
      _pendingSeek = clamped;
      return;
    }
    await _controller.seekTo(clamped);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_isDisposed) {
      return;
    }
    if (!_controller.isInitialized) {
      _pendingSpeed = speed;
      return;
    }
    await _controller.setSpeed(speed);
  }

  @override
  Future<bool> isPictureInPictureSupported() async {
    if (_isDisposed) {
      return false;
    }
    try {
      final supported = await _controller.isPictureInPictureAvailable();
      _emit(_snapshot.copyWith(isPipSupported: supported));
      return supported;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> enablePictureInPicture() async {
    if (_isDisposed || !_controller.isInitialized) {
      return false;
    }
    try {
      return await _controller.enterPictureInPicture();
    } catch (_) {
      return false;
    }
  }

  @override
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain}) {
    return _NativeEngineViewHost(
      controller: _controller,
      onMounted: _onViewMounted,
    );
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _controller.removeActivityListener(_onActivityEvent);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _controller.dispose();
    await _stateController.close();
  }

  void _onViewMounted() {
    _isViewMounted = true;
    if (!_controller.isInitialized && !_isInitializing) {
      unawaited(_initializeAndFlush());
    }
  }

  Future<void> _initializeAndFlush() async {
    if (_isDisposed || _isInitializing || _controller.isInitialized) {
      return;
    }
    _isInitializing = true;
    try {
      await _controller.initialize();
      if (_isDisposed) {
        return;
      }

      // Refresh PiP capability once the platform view has attached.
      unawaited(isPictureInPictureSupported());

      final pendingLoad = _pendingLoad;
      _pendingLoad = null;
      if (pendingLoad != null) {
        if (pendingLoad.isFile) {
          await _executeLoadFile(
            path: pendingLoad.source,
            startAt: pendingLoad.startAt,
          );
        } else {
          await _executeLoadNetwork(
            url: pendingLoad.source,
            headers: pendingLoad.headers,
            startAt: pendingLoad.startAt,
          );
        }
      }

      final pendingSpeed = _pendingSpeed;
      _pendingSpeed = null;
      if (pendingSpeed != null) {
        await _controller.setSpeed(pendingSpeed);
      }

      final pendingSeek = _pendingSeek;
      _pendingSeek = null;
      if (pendingSeek != null) {
        await _controller.seekTo(pendingSeek);
      }

      if (_pendingPlay) {
        _pendingPlay = false;
        await _controller.play();
      }
    } catch (error) {
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    } finally {
      _isInitializing = false;
    }
  }

  Future<void> _executeLoadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  }) async {
    try {
      await _controller.loadUrl(
        url: url,
        headers: headers,
        startAt: startAt,
        force: true,
      );
    } catch (error) {
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    }
  }

  Future<void> _executeLoadFile({
    required String path,
    Duration? startAt,
  }) async {
    try {
      final resolvedUri = resolveLocalMediaUri(path);
      await _controller.load(
        url: resolvedUri,
        startAt: startAt,
        force: true,
      );
    } catch (error) {
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    }
  }

  void _onActivityEvent(PlayerActivityEvent event) {
    if (event.state == PlayerActivityState.error) {
      final rawMessage = event.data?['message'] as String?;
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: (rawMessage != null && rawMessage.trim().isNotEmpty)
              ? rawMessage.trim()
              : '视频加载失败，请重试或播放下一集',
        ),
      );
    }
  }

  void _onActivityStateChanged(PlayerActivityState state) {
    final mappedPhase = switch (state) {
      PlayerActivityState.idle => SctvEnginePhase.idle,
      PlayerActivityState.initializing ||
      PlayerActivityState.initialized ||
      PlayerActivityState.loading =>
        SctvEnginePhase.loading,
      PlayerActivityState.loaded => SctvEnginePhase.ready,
      PlayerActivityState.playing => SctvEnginePhase.playing,
      PlayerActivityState.paused ||
      PlayerActivityState.stopped =>
        SctvEnginePhase.paused,
      PlayerActivityState.buffering => SctvEnginePhase.buffering,
      PlayerActivityState.completed => SctvEnginePhase.completed,
      PlayerActivityState.error => SctvEnginePhase.error,
    };

    _emit(
      _snapshot.copyWith(
        phase: mappedPhase,
        clearError: mappedPhase != SctvEnginePhase.error,
      ),
    );
  }

  void _emit(SctvEngineSnapshot next) {
    if (_isDisposed || _snapshot == next) {
      return;
    }
    _snapshot = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  String _friendlyErrorMessage(Object error) {
    final text = error.toString();
    if (text.contains('404')) {
      return '该视频资源已失效 (404)';
    }
    if (text.contains('403')) {
      return '视频访问被拒绝 (403)';
    }
    return '视频加载失败，请检查网络后重试';
  }
}

final class _PendingLoad {
  const _PendingLoad.network({
    required this.source,
    required this.headers,
    this.startAt,
  }) : isFile = false;

  const _PendingLoad.file({
    required this.source,
    this.startAt,
  })  : isFile = true,
        headers = const <String, String>{};

  final String source;
  final Map<String, String> headers;
  final Duration? startAt;
  final bool isFile;
}

class _NativeEngineViewHost extends StatefulWidget {
  const _NativeEngineViewHost({
    required this.controller,
    required this.onMounted,
  });

  final NativeVideoPlayerController controller;
  final VoidCallback onMounted;

  @override
  State<_NativeEngineViewHost> createState() => _NativeEngineViewHostState();
}

class _NativeEngineViewHostState extends State<_NativeEngineViewHost> {
  @override
  void initState() {
    super.initState();
    widget.onMounted();
  }

  @override
  Widget build(BuildContext context) {
    return NativeVideoPlayer(controller: widget.controller);
  }
}
