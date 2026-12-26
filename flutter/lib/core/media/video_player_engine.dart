import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:video_player/video_player.dart';

import 'sctv_video_engine.dart';

/// Thin abstraction over [VideoPlayerController] enabling deterministic unit
/// and widget tests for [VideoPlayerEngine] without platform channels.
@visibleForTesting
abstract interface class VideoPlayerEngineHandle {
  /// Observable playback state snapshot from `package:video_player`.
  ValueListenable<VideoPlayerValue> get valueListenable;

  /// Current [VideoPlayerValue].
  VideoPlayerValue get value;

  /// Registers a change listener on [value].
  void addListener(VoidCallback listener);

  /// Unregisters a previously registered change listener.
  void removeListener(VoidCallback listener);

  /// Initializes the underlying player and loads stream metadata.
  Future<void> initialize();

  /// Starts or resumes playback.
  Future<void> play();

  /// Pauses playback.
  Future<void> pause();

  /// Seeks to [position].
  Future<void> seekTo(Duration position);

  /// Sets playback speed multiplier.
  Future<void> setPlaybackSpeed(double speed);

  /// Builds the Flutter [Texture]-backed video widget.
  Widget buildVideoWidget();

  /// Releases native decoder and texture resources.
  Future<void> dispose();
}

/// Factory creating [VideoPlayerEngineHandle] instances for network and local
/// media sources.
@visibleForTesting
abstract interface class VideoPlayerHandleFactory {
  /// Creates a handle for a validated HTTP(S) media stream.
  VideoPlayerEngineHandle createNetwork({
    required Uri url,
    required Map<String, String> headers,
    required VideoPlayerOptions options,
  });

  /// Creates a handle for an Android `content://` URI.
  VideoPlayerEngineHandle createContentUri({
    required Uri contentUri,
    required VideoPlayerOptions options,
  });

  /// Creates a handle for a local filesystem [File].
  VideoPlayerEngineHandle createFile({
    required File file,
    required VideoPlayerOptions options,
  });
}

/// Platform Picture-in-Picture bridge used by [VideoPlayerEngine].
@visibleForTesting
abstract interface class SctvPipAdapter {
  /// Stream of Picture-in-Picture active state transitions.
  Stream<bool> get isPipActiveStream;

  /// Stream emitting when the user explicitly dismisses the Android PiP window.
  Stream<void> get pipDismissedStream;

  /// Returns whether Picture-in-Picture is supported on the current platform.
  Future<bool> isSupported();

  /// Attempts to enter Picture-in-Picture with the preferred video aspect ratio.
  Future<bool> enterPip({required int width, required int height});

  /// Updates Android API 31+ automatic PiP entry state.
  Future<bool> setAutoEnterEnabled({
    required bool enabled,
    required int width,
    required int height,
  });

  /// Releases channel handlers and stream controllers.
  Future<void> dispose();
}

class _OfficialVideoPlayerHandle implements VideoPlayerEngineHandle {
  _OfficialVideoPlayerHandle(this._controller);

  final VideoPlayerController _controller;

  @override
  ValueListenable<VideoPlayerValue> get valueListenable => _controller;

  @override
  VideoPlayerValue get value => _controller.value;

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> setPlaybackSpeed(double speed) =>
      _controller.setPlaybackSpeed(speed);

  @override
  Widget buildVideoWidget() => VideoPlayer(_controller);

  @override
  Future<void> dispose() => _controller.dispose();
}

class _DefaultVideoPlayerHandleFactory implements VideoPlayerHandleFactory {
  const _DefaultVideoPlayerHandleFactory();

  @override
  VideoPlayerEngineHandle createNetwork({
    required Uri url,
    required Map<String, String> headers,
    required VideoPlayerOptions options,
  }) {
    return _OfficialVideoPlayerHandle(
      VideoPlayerController.networkUrl(
        url,
        httpHeaders: headers,
        videoPlayerOptions: options,
      ),
    );
  }

  @override
  VideoPlayerEngineHandle createContentUri({
    required Uri contentUri,
    required VideoPlayerOptions options,
  }) {
    return _OfficialVideoPlayerHandle(
      VideoPlayerController.contentUri(contentUri, videoPlayerOptions: options),
    );
  }

  @override
  VideoPlayerEngineHandle createFile({
    required File file,
    required VideoPlayerOptions options,
  }) {
    return _OfficialVideoPlayerHandle(
      VideoPlayerController.file(file, videoPlayerOptions: options),
    );
  }
}

/// Shared process-wide MethodChannel dispatcher preventing one disposed
/// [VideoPlayerEngine] instance from clobbering another active instance's handler.
final class _PipChannelDispatcher {
  static const MethodChannel _channel = MethodChannel('com.sctv.dl/pip');
  static final Set<_MethodChannelPipAdapter> _listeners =
      <_MethodChannelPipAdapter>{};
  static bool _handlerRegistered = false;

  static void attach(_MethodChannelPipAdapter adapter) {
    _listeners.add(adapter);
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler(_handleNativeCall);
    }
  }

  static void detach(_MethodChannelPipAdapter adapter) {
    _listeners.remove(adapter);
    if (_listeners.isEmpty && _handlerRegistered) {
      _handlerRegistered = false;
      _channel.setMethodCallHandler(null);
    }
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    for (final listener in List<_MethodChannelPipAdapter>.of(_listeners)) {
      listener.handleNativeCall(call);
    }
  }
}

class _MethodChannelPipAdapter implements SctvPipAdapter {
  _MethodChannelPipAdapter() {
    if (_isAndroid) {
      _PipChannelDispatcher.attach(this);
    }
  }

  final StreamController<bool> _pipActiveController =
      StreamController<bool>.broadcast();
  final StreamController<void> _pipDismissedController =
      StreamController<void>.broadcast();
  bool _isDisposed = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void handleNativeCall(MethodCall call) {
    if (_isDisposed) {
      return;
    }
    switch (call.method) {
      case 'onPipModeChanged':
        final active = call.arguments == true;
        if (!_pipActiveController.isClosed) {
          _pipActiveController.add(active);
        }
      case 'onPipDismissed':
        if (!_pipDismissedController.isClosed) {
          _pipDismissedController.add(null);
        }
    }
  }

  @override
  Stream<bool> get isPipActiveStream => _pipActiveController.stream;

  @override
  Stream<void> get pipDismissedStream => _pipDismissedController.stream;

  @override
  Future<bool> isSupported() async {
    if (_isDisposed || !_isAndroid) {
      return false;
    }
    try {
      final supported = await _PipChannelDispatcher._channel.invokeMethod<bool>(
        'isSupported',
      );
      return supported == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> enterPip({required int width, required int height}) async {
    if (_isDisposed || !_isAndroid) {
      return false;
    }
    try {
      final entered = await _PipChannelDispatcher._channel.invokeMethod<bool>(
        'enterPip',
        <String, Object>{
          'width': width > 0 ? width : 16,
          'height': height > 0 ? height : 9,
        },
      );
      return entered == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> setAutoEnterEnabled({
    required bool enabled,
    required int width,
    required int height,
  }) async {
    if (_isDisposed || !_isAndroid) {
      return false;
    }
    try {
      final updated = await _PipChannelDispatcher._channel
          .invokeMethod<bool>('setAutoEnterEnabled', <String, Object>{
            'enabled': enabled,
            'width': width > 0 ? width : 16,
            'height': height > 0 ? height : 9,
          });
      return updated == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    if (_isAndroid) {
      _PipChannelDispatcher.detach(this);
    }
    await _pipActiveController.close();
    await _pipDismissedController.close();
  }
}

/// Production [SctvVideoEngine] built on Flutter's official `video_player`
/// plugin (Texture-backed Media3/ExoPlayer on Android and AVPlayer on iOS)
/// paired with an Android Activity-level Picture-in-Picture channel.
///
/// Using Flutter's Texture surface eliminates Android PlatformView route-push
/// teardown races and stale view-id errors while keeping decoder lifecycles
/// strictly scoped per media load and Watch session.
class VideoPlayerEngine implements SctvVideoEngine {
  final VideoPlayerHandleFactory _handleFactory;
  final SctvPipAdapter _pipAdapter;

  final StreamController<SctvEngineSnapshot> _stateController =
      StreamController<SctvEngineSnapshot>.broadcast();
  final ValueNotifier<VideoPlayerEngineHandle?> _activeHandleNotifier =
      ValueNotifier<VideoPlayerEngineHandle?>(null);

  // Dedicated layout-only notifier updated strictly when initialization state
  // or natural video dimensions change, shielding _VideoPlayerViewHost from
  // rebuilding its Texture tree on every playback position/buffer tick.
  final ValueNotifier<({bool isInitialized, Size size})> _viewLayoutNotifier =
      ValueNotifier<({bool isInitialized, Size size})>((
        isInitialized: false,
        size: Size.zero,
      ));

  StreamSubscription<bool>? _pipSubscription;
  VideoPlayerEngineHandle? _currentHandle;
  VoidCallback? _currentListener;
  int _loadGeneration = 0;
  int _nextHostToken = 0;
  int? _activeHostToken;
  double _desiredSpeed = 1.0;
  bool _hasPlayedCurrent = false;
  bool _isDisposed = false;

  SctvEngineSnapshot _snapshot = const SctvEngineSnapshot(
    phase: SctvEnginePhase.idle,
  );

  /// Creates a [VideoPlayerEngine].
  ///
  /// - `allowBackgroundPlayback: true` keeps playback alive across background
  ///   transitions and Picture-in-Picture under `SctvAudioHandler`.
  /// - On Android, `mixWithOthers: true` prevents ExoPlayer from fighting
  ///   `audio_session` + `SctvAudioHandler` over audio focus.
  /// - On iOS, `mixWithOthers` remains `false` so `AVAudioSession` keeps a
  ///   non-mixable playback category for Lock Screen and background audio.
  VideoPlayerEngine({
    @visibleForTesting VideoPlayerHandleFactory? handleFactory,
    @visibleForTesting SctvPipAdapter? pipAdapter,
  }) : _handleFactory =
           handleFactory ?? const _DefaultVideoPlayerHandleFactory(),
       _pipAdapter = pipAdapter ?? _MethodChannelPipAdapter() {
    _pipSubscription = _pipAdapter.isPipActiveStream.listen((isPipActive) {
      _emit(_snapshot.copyWith(isPipActive: isPipActive));
    });
  }

  VideoPlayerOptions get _playerOptions => VideoPlayerOptions(
    allowBackgroundPlayback: true,
    mixWithOthers: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );

  @override
  Stream<SctvEngineSnapshot> get stateStream => _stateController.stream;

  @override
  Stream<void> get pipDismissedStream => _pipAdapter.pipDismissedStream;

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
      _loadGeneration++;
      await _releaseCurrentHandle();
      if (_isDisposed) {
        return;
      }
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: '视频地址不受信任或格式无效',
        ),
      );
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) {
      _loadGeneration++;
      await _releaseCurrentHandle();
      if (_isDisposed) {
        return;
      }
      _emit(
        _snapshot.copyWith(
          phase: SctvEnginePhase.error,
          errorMessage: '视频地址不受信任或格式无效',
        ),
      );
      return;
    }

    await _loadWithHandle(
      startAt: startAt,
      buildHandle: () => _handleFactory.createNetwork(
        url: uri,
        headers: Map<String, String>.unmodifiable(headers),
        options: _playerOptions,
      ),
    );
  }

  @override
  Future<void> loadFile({required String path, Duration? startAt}) async {
    if (_isDisposed) {
      return;
    }

    await _loadWithHandle(
      startAt: startAt,
      buildHandle: () {
        if (path.startsWith('content://')) {
          return _handleFactory.createContentUri(
            contentUri: Uri.parse(path),
            options: _playerOptions,
          );
        }
        final file = path.startsWith('file://')
            ? File.fromUri(Uri.parse(path))
            : File(path);
        return _handleFactory.createFile(file: file, options: _playerOptions);
      },
    );
  }

  Future<void> _loadWithHandle({
    required Duration? startAt,
    required VideoPlayerEngineHandle Function() buildHandle,
  }) async {
    final generation = ++_loadGeneration;
    _hasPlayedCurrent = false;

    // Immediately clear any previous video texture so switching clips or
    // re-entering Watch never flashes a stale frame.
    await _releaseCurrentHandle();
    if (_isDisposed || generation != _loadGeneration) {
      return;
    }

    _emit(
      _snapshot.copyWith(
        phase: SctvEnginePhase.loading,
        position: startAt ?? Duration.zero,
        duration: Duration.zero,
        bufferedPosition: Duration.zero,
        clearError: true,
      ),
    );

    late final VideoPlayerEngineHandle handle;
    try {
      handle = buildHandle();
    } catch (error) {
      if (!_isDisposed && generation == _loadGeneration) {
        _emit(
          _snapshot.copyWith(
            phase: SctvEnginePhase.error,
            errorMessage: _friendlyErrorMessage(error),
          ),
        );
      }
      return;
    }

    void listener() => _onHandleChanged(handle, generation);
    handle.addListener(listener);

    try {
      await handle.initialize();
      if (_isDisposed || generation != _loadGeneration) {
        handle.removeListener(listener);
        await _safeDispose(handle);
        return;
      }

      if (startAt != null && startAt > Duration.zero) {
        await handle.seekTo(startAt);
        if (_isDisposed || generation != _loadGeneration) {
          handle.removeListener(listener);
          await _safeDispose(handle);
          return;
        }
      }

      if (_desiredSpeed != 1.0) {
        await handle.setPlaybackSpeed(_desiredSpeed);
        if (_isDisposed || generation != _loadGeneration) {
          handle.removeListener(listener);
          await _safeDispose(handle);
          return;
        }
      }

      _currentHandle = handle;
      _currentListener = listener;
      _syncViewLayout(handle.value);
      _activeHandleNotifier.value = handle;
      _onHandleChanged(handle, generation);
    } catch (error) {
      handle.removeListener(listener);
      await _safeDispose(handle);
      if (!_isDisposed && generation == _loadGeneration) {
        _emit(
          _snapshot.copyWith(
            phase: SctvEnginePhase.error,
            errorMessage: _friendlyErrorMessage(error),
          ),
        );
      }
    }
  }

  @override
  Future<void> play() async {
    if (_isDisposed) {
      return;
    }
    final handle = _currentHandle;
    if (handle == null || !handle.value.isInitialized) {
      return;
    }
    _hasPlayedCurrent = true;
    await handle.play();
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) {
      return;
    }
    final handle = _currentHandle;
    if (handle == null || !handle.value.isInitialized) {
      return;
    }
    await handle.pause();
  }

  @override
  Future<void> seekTo(Duration position) async {
    if (_isDisposed) {
      return;
    }
    final handle = _currentHandle;
    if (handle == null || !handle.value.isInitialized) {
      return;
    }
    final clamped = position.isNegative ? Duration.zero : position;
    await handle.seekTo(clamped);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_isDisposed || !speed.isFinite || speed <= 0) {
      return;
    }
    _desiredSpeed = speed;
    final handle = _currentHandle;
    if (handle == null || !handle.value.isInitialized) {
      return;
    }
    await handle.setPlaybackSpeed(speed);
  }

  @override
  Future<bool> isPictureInPictureSupported() async {
    if (_isDisposed) {
      return false;
    }
    final supported = await _pipAdapter.isSupported();
    if (!_isDisposed) {
      _emit(_snapshot.copyWith(isPipSupported: supported));
    }
    return supported;
  }

  @override
  Future<bool> enablePictureInPicture() async {
    if (_isDisposed) {
      return false;
    }
    final size = _currentHandle?.value.size ?? Size.zero;
    final width = size.width > 0 ? size.width.round() : 16;
    final height = size.height > 0 ? size.height.round() : 9;
    return _pipAdapter.enterPip(width: width, height: height);
  }

  @override
  Future<bool> setPipAutoEnterEnabled(bool enabled) async {
    if (_isDisposed) {
      return false;
    }
    final size = _currentHandle?.value.size ?? Size.zero;
    final width = size.width > 0 ? size.width.round() : 16;
    final height = size.height > 0 ? size.height.round() : 9;
    return _pipAdapter.setAutoEnterEnabled(
      enabled: enabled,
      width: width,
      height: height,
    );
  }

  @override
  Future<void> releasePlayback() async {
    if (_isDisposed) {
      return;
    }
    _loadGeneration++;
    _hasPlayedCurrent = false;
    await _releaseCurrentHandle();
    _emit(
      SctvEngineSnapshot(
        phase: SctvEnginePhase.idle,
        isPipSupported: _snapshot.isPipSupported,
        isPipActive: _snapshot.isPipActive,
      ),
    );
  }

  @override
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain}) {
    return _VideoPlayerViewHost(
      activeHandleNotifier: _activeHandleNotifier,
      viewLayoutNotifier: _viewLayoutNotifier,
      fit: fit,
      onHostMounted: _onHostMounted,
      onHostUnmounted: _onHostUnmounted,
    );
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _loadGeneration++;
    _activeHostToken = null;
    await _pipSubscription?.cancel();
    _pipSubscription = null;
    await _releaseCurrentHandle();
    await _pipAdapter.dispose();
    _activeHandleNotifier.dispose();
    _viewLayoutNotifier.dispose();
    await _stateController.close();
  }

  int _onHostMounted() {
    final token = ++_nextHostToken;
    _activeHostToken = token;
    return token;
  }

  void _onHostUnmounted(int hostToken) {
    if (_isDisposed || hostToken != _activeHostToken) {
      return;
    }
    // Detach only the texture host token; explicit session teardown owns
    // native decoder disposal via [releasePlayback] so layout reparenting can
    // never kill an active stream silently.
    _activeHostToken = null;
  }

  Future<void> _releaseCurrentHandle() async {
    final handle = _currentHandle;
    final listener = _currentListener;
    _currentHandle = null;
    _currentListener = null;
    _viewLayoutNotifier.value = (isInitialized: false, size: Size.zero);
    if (_activeHandleNotifier.value != null) {
      _activeHandleNotifier.value = null;
    }
    if (handle != null) {
      if (listener != null) {
        handle.removeListener(listener);
      }
      await _safeDispose(handle);
    }
  }

  void _syncViewLayout(VideoPlayerValue value) {
    final next = (isInitialized: value.isInitialized, size: value.size);
    if (_viewLayoutNotifier.value != next) {
      _viewLayoutNotifier.value = next;
    }
  }

  Future<void> _safeDispose(VideoPlayerEngineHandle handle) async {
    try {
      await handle.dispose();
    } catch (_) {}
  }

  void _onHandleChanged(VideoPlayerEngineHandle sourceHandle, int generation) {
    if (_isDisposed ||
        generation != _loadGeneration ||
        !identical(sourceHandle, _currentHandle)) {
      return;
    }

    final value = sourceHandle.value;
    _syncViewLayout(value);
    if (value.isPlaying) {
      _hasPlayedCurrent = true;
    }

    final Duration buffered = _maxBufferedPosition(value.buffered);
    final SctvEnginePhase phase;
    String? errorMessage;

    if (value.hasError) {
      phase = SctvEnginePhase.error;
      errorMessage = _friendlyErrorMessage(value.errorDescription ?? '');
    } else if (!value.isInitialized) {
      phase = SctvEnginePhase.loading;
    } else if (value.isCompleted) {
      phase = SctvEnginePhase.completed;
    } else if (value.isBuffering) {
      phase = SctvEnginePhase.buffering;
    } else if (value.isPlaying) {
      phase = SctvEnginePhase.playing;
    } else {
      phase = _hasPlayedCurrent
          ? SctvEnginePhase.paused
          : SctvEnginePhase.ready;
    }

    _emit(
      _snapshot.copyWith(
        phase: phase,
        position: value.position,
        duration: value.duration,
        bufferedPosition: buffered,
        speed: value.playbackSpeed,
        errorMessage: errorMessage,
        clearError: phase != SctvEnginePhase.error,
      ),
    );
  }

  Duration _maxBufferedPosition(List<DurationRange> ranges) {
    var maxEnd = Duration.zero;
    for (final range in ranges) {
      if (range.end > maxEnd) {
        maxEnd = range.end;
      }
    }
    return maxEnd;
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

class _VideoPlayerViewHost extends StatefulWidget {
  const _VideoPlayerViewHost({
    required this.activeHandleNotifier,
    required this.viewLayoutNotifier,
    required this.fit,
    required this.onHostMounted,
    required this.onHostUnmounted,
  });

  final ValueListenable<VideoPlayerEngineHandle?> activeHandleNotifier;
  final ValueListenable<({bool isInitialized, Size size})> viewLayoutNotifier;
  final BoxFit fit;
  final int Function() onHostMounted;
  final void Function(int hostToken) onHostUnmounted;

  @override
  State<_VideoPlayerViewHost> createState() => _VideoPlayerViewHostState();
}

class _VideoPlayerViewHostState extends State<_VideoPlayerViewHost> {
  late final int _hostToken;

  @override
  void initState() {
    super.initState();
    _hostToken = widget.onHostMounted();
  }

  @override
  void dispose() {
    widget.onHostUnmounted(_hostToken);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF000000),
      child: ValueListenableBuilder<VideoPlayerEngineHandle?>(
        valueListenable: widget.activeHandleNotifier,
        builder: (context, handle, _) {
          if (handle == null) {
            return const SizedBox.expand();
          }
          return ValueListenableBuilder<({bool isInitialized, Size size})>(
            valueListenable: widget.viewLayoutNotifier,
            builder: (context, layout, _) {
              if (!layout.isInitialized) {
                return const SizedBox.expand();
              }
              final size = layout.size;
              final width = size.width > 0 ? size.width : 16.0;
              final height = size.height > 0 ? size.height : 9.0;
              return SizedBox.expand(
                child: FittedBox(
                  fit: widget.fit,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: handle.buildVideoWidget(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
