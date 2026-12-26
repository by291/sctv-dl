import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';

/// Shared in-memory [SctvVideoEngine] test double for player and Watch tests.
class FakeVideoEngine implements SctvVideoEngine {
  FakeVideoEngine({
    this.pipSupported = false,
    this.autoEmitReadyOnLoad = false,
  });

  final bool pipSupported;
  final bool autoEmitReadyOnLoad;
  final StreamController<SctvEngineSnapshot> _stateController =
      StreamController<SctvEngineSnapshot>.broadcast();
  final StreamController<void> _pipDismissedController =
      StreamController<void>.broadcast();

  final List<({String url, Map<String, String> headers, Duration? startAt})>
  loadedNetworks =
      <({String url, Map<String, String> headers, Duration? startAt})>[];
  final List<({String path, Duration? startAt})> loadedFiles =
      <({String path, Duration? startAt})>[];
  final List<Duration> seekHistory = <Duration>[];
  final List<double> speedHistory = <double>[];

  int playCallCount = 0;
  int pauseCallCount = 0;
  int pipEnableCallCount = 0;
  int releasePlaybackCallCount = 0;
  int viewMountCount = 0;
  int viewDisposeCount = 0;
  bool? lastPipAutoEnterEnabled;
  String? errorOnNextLoad;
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
    loadedNetworks.add((url: url, headers: headers, startAt: startAt));
    final pendingError = errorOnNextLoad;
    if (pendingError != null) {
      errorOnNextLoad = null;
      emit(
        SctvEngineSnapshot(
          phase: SctvEnginePhase.error,
          errorMessage: pendingError,
        ),
      );
      return;
    }
    if (autoEmitReadyOnLoad) {
      emit(
        const SctvEngineSnapshot(
          phase: SctvEnginePhase.ready,
          duration: Duration(minutes: 5),
        ),
      );
    }
  }

  @override
  Future<void> loadFile({required String path, Duration? startAt}) async {
    loadedFiles.add((path: path, startAt: startAt));
    if (autoEmitReadyOnLoad) {
      emit(
        const SctvEngineSnapshot(
          phase: SctvEnginePhase.ready,
          duration: Duration(minutes: 5),
        ),
      );
    }
  }

  @override
  Future<void> play() async {
    playCallCount++;
    if (autoEmitReadyOnLoad) {
      emit(
        const SctvEngineSnapshot(
          phase: SctvEnginePhase.playing,
          duration: Duration(minutes: 5),
        ),
      );
    }
  }

  @override
  Future<void> pause() async {
    pauseCallCount++;
    if (autoEmitReadyOnLoad) {
      emit(
        const SctvEngineSnapshot(
          phase: SctvEnginePhase.paused,
          duration: Duration(minutes: 5),
        ),
      );
    }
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
    return _FakeVideoViewHost(
      onMount: () => viewMountCount++,
      onDispose: () => viewDisposeCount++,
    );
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

final class _FakeVideoViewHost extends StatefulWidget {
  const _FakeVideoViewHost({required this.onMount, required this.onDispose});

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_FakeVideoViewHost> createState() => _FakeVideoViewHostState();
}

final class _FakeVideoViewHostState extends State<_FakeVideoViewHost> {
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
    return const SizedBox.expand();
  }
}
