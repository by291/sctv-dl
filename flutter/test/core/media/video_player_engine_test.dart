import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/media/sctv_video_engine.dart';
import 'package:sctv_mobile/core/media/video_player_engine.dart';
import 'package:video_player/video_player.dart';

void main() {
  group('VideoPlayerEngine', () {
    testWidgets(
      'loads network streams with headers, startAt, and speed without error flash across Watch re-entry',
      (tester) async {
        final factory = _FakeVideoPlayerHandleFactory();
        final pip = _FakePipAdapter(supported: true);
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: pip,
        );
        final snapshots = <SctvEngineSnapshot>[];
        final sub = engine.stateStream.listen(snapshots.add);

        addTearDown(() async {
          await sub.cancel();
          await engine.dispose();
        });

        final showPlayer = ValueNotifier<bool>(true);
        addTearDown(showPlayer.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: showPlayer,
                builder: (context, visible, _) => visible
                    ? engine.buildView(context)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        );

        await engine.setSpeed(1.25);
        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/clip_1.mp4',
          headers: const <String, String>{'Referer': 'https://kscgc.sctv.com/'},
          startAt: const Duration(seconds: 30),
        );
        await tester.pump();

        expect(factory.createdHandles, hasLength(1));
        final first = factory.createdHandles.single;
        expect(
          first.url,
          equals(Uri.parse('https://fscgc.scgchc.com/clip_1.mp4')),
        );
        expect(
          first.headers,
          equals(const <String, String>{'Referer': 'https://kscgc.sctv.com/'}),
        );
        expect(
          first.seekHistory,
          equals(<Duration>[const Duration(seconds: 30)]),
        );
        expect(first.speedHistory, equals(<double>[1.25]));
        expect(find.byKey(ValueKey<int>(first.id)), findsOneWidget);

        await engine.play();
        expect(first.playCalls, equals(1));
        expect(
          snapshots.where((s) => s.phase == SctvEnginePhase.error),
          isEmpty,
        );

        // Unmounting the view detaches only the host; explicit releasePlayback
        // owns native decoder teardown on Watch exit.
        showPlayer.value = false;
        await tester.pump();
        expect(first.disposed, isFalse);

        await engine.releasePlayback();
        expect(first.disposed, isTrue);

        // Re-enter Watch and load second clip immediately: zero error flash.
        showPlayer.value = true;
        await tester.pump();

        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/clip_2.mp4',
          headers: const <String, String>{},
        );
        await tester.pump();

        expect(factory.createdHandles, hasLength(2));
        final second = factory.createdHandles.last;
        expect(second.disposed, isFalse);
        expect(find.byKey(ValueKey<int>(second.id)), findsOneWidget);
        expect(
          snapshots.where((s) => s.phase == SctvEnginePhase.error),
          isEmpty,
        );
      },
    );

    test(
      'superseding an in-flight initialize disposes the stale handle and keeps only the latest load',
      () async {
        final firstInit = Completer<void>();
        final factory = _FakeVideoPlayerHandleFactory(
          initCompleters: <Completer<void>>[firstInit],
        );
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: _FakePipAdapter(supported: false),
        );
        final snapshots = <SctvEngineSnapshot>[];
        final sub = engine.stateStream.listen(snapshots.add);

        addTearDown(() async {
          await sub.cancel();
          await engine.dispose();
        });

        final load1 = engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/old.mp4',
          headers: const <String, String>{},
        );
        await Future<void>.delayed(Duration.zero);

        final load2 = engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/new.mp4',
          headers: const <String, String>{},
        );
        await load2;

        // Complete the superseded first load afterwards; it must dispose quietly.
        firstInit.complete();
        await load1;

        expect(factory.createdHandles, hasLength(2));
        expect(factory.createdHandles[0].disposed, isTrue);
        expect(factory.createdHandles[1].disposed, isFalse);
        expect(
          snapshots.where((s) => s.phase == SctvEnginePhase.error),
          isEmpty,
        );
      },
    );

    test(
      'routes content:// URIs to contentUri factory and filesystem paths to file factory',
      () async {
        final factory = _FakeVideoPlayerHandleFactory();
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: _FakePipAdapter(supported: false),
        );
        addTearDown(engine.dispose);

        await engine.loadFile(path: 'content://media/external/video/media/99');
        expect(
          factory.createdHandles.last.contentUri,
          equals(Uri.parse('content://media/external/video/media/99')),
        );

        await engine.loadFile(path: '/Documents/SCTV/clip 1.mp4');
        expect(
          factory.createdHandles.last.file?.path,
          equals('/Documents/SCTV/clip 1.mp4'),
        );

        await engine.loadFile(path: 'file:///tmp/test%20video.mp4');
        expect(
          factory.createdHandles.last.file?.path,
          equals('/tmp/test video.mp4'),
        );
      },
    );

    test(
      'surfaces friendly error messages for untrusted URLs and 404/403 load failures',
      () async {
        final factory = _FakeVideoPlayerHandleFactory(
          nextInitError: Exception('HTTP 404 Not Found'),
        );
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: _FakePipAdapter(supported: false),
        );
        final snapshots = <SctvEngineSnapshot>[];
        final sub = engine.stateStream.listen(snapshots.add);
        addTearDown(() async {
          await sub.cancel();
          await engine.dispose();
        });

        await engine.loadNetwork(
          url: 'https://evil.example.com/bad.mp4',
          headers: const <String, String>{},
        );
        await Future<void>.delayed(Duration.zero);
        expect(snapshots.last.phase, equals(SctvEnginePhase.error));
        expect(snapshots.last.errorMessage, equals('视频地址不受信任或格式无效'));

        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/missing.mp4',
          headers: const <String, String>{},
        );
        await Future<void>.delayed(Duration.zero);
        expect(snapshots.last.phase, equals(SctvEnginePhase.error));
        expect(snapshots.last.errorMessage, equals('该视频资源已失效 (404)'));
      },
    );

    test(
      'forwards PiP support, enterPip aspect ratio, and active state updates',
      () async {
        final factory = _FakeVideoPlayerHandleFactory(
          initialSize: const Size(1920, 1080),
        );
        final pip = _FakePipAdapter(supported: true);
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: pip,
        );
        final snapshots = <SctvEngineSnapshot>[];
        final sub = engine.stateStream.listen(snapshots.add);
        addTearDown(() async {
          await sub.cancel();
          await engine.dispose();
        });

        expect(await engine.isPictureInPictureSupported(), isTrue);
        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/pip.mp4',
          headers: const <String, String>{},
        );

        expect(await engine.enablePictureInPicture(), isTrue);
        expect(pip.lastWidth, equals(1920));
        expect(pip.lastHeight, equals(1080));

        pip.emitActive(true);
        await Future<void>.delayed(Duration.zero);
        expect(snapshots.last.isPipActive, isTrue);

        pip.emitActive(false);
        await Future<void>.delayed(Duration.zero);
        expect(snapshots.last.isPipActive, isFalse);
      },
    );

    testWidgets(
      'unmounting an old host during pushReplacement does not dispose the replacement host player',
      (tester) async {
        final factory = _FakeVideoPlayerHandleFactory();
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: _FakePipAdapter(supported: false),
        );
        addTearDown(engine.dispose);

        final activeHosts = ValueNotifier<List<String>>(<String>['host-1']);
        addTearDown(activeHosts.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<List<String>>(
                valueListenable: activeHosts,
                builder: (context, hostKeys, _) => Column(
                  children: <Widget>[
                    for (final key in hostKeys)
                      Expanded(
                        key: ValueKey<String>(key),
                        child: Builder(builder: engine.buildView),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/replace_1.mp4',
          headers: const <String, String>{},
        );
        await tester.pump();
        expect(factory.createdHandles.single.disposed, isFalse);

        // Mount replacement host #2 before unmounting host #1.
        activeHosts.value = <String>['host-1', 'host-2'];
        await tester.pump();

        activeHosts.value = <String>['host-2'];
        await tester.pump();

        expect(factory.createdHandles.single.disposed, isFalse);
      },
    );

    testWidgets(
      'VideoPlayerViewHost skips widget rebuilds on position ticks and rebuilds on video size change',
      (tester) async {
        final factory = _FakeVideoPlayerHandleFactory(
          initialSize: const Size(1280, 720),
        );
        final engine = VideoPlayerEngine(
          handleFactory: factory,
          pipAdapter: _FakePipAdapter(supported: false),
        );
        addTearDown(engine.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: Builder(builder: engine.buildView)),
          ),
        );

        await engine.loadNetwork(
          url: 'https://fscgc.scgchc.com/ticks.mp4',
          headers: const <String, String>{},
        );
        await tester.pump();

        final handle = factory.createdHandles.single;
        final buildsAfterInit = handle.buildVideoWidgetCalls;
        expect(buildsAfterInit, greaterThan(0));

        // Simulate 10 playback position/buffer ticks without size changes.
        for (var sec = 1; sec <= 10; sec++) {
          handle.emitTick(Duration(seconds: sec));
          await tester.pump();
        }
        expect(handle.buildVideoWidgetCalls, equals(buildsAfterInit));

        // Changing video dimensions updates the layout host cleanly.
        handle.emitSizeChange(const Size(1920, 1080));
        await tester.pump();
        expect(handle.buildVideoWidgetCalls, greaterThan(buildsAfterInit));
      },
    );
  });
}

class _FakeVideoPlayerHandleFactory implements VideoPlayerHandleFactory {
  _FakeVideoPlayerHandleFactory({
    List<Completer<void>>? initCompleters,
    this.nextInitError,
    this.initialSize = const Size(1280, 720),
  }) : _initCompleters = List<Completer<void>>.of(
         initCompleters ?? const <Completer<void>>[],
       );

  final List<Completer<void>> _initCompleters;
  Object? nextInitError;
  final Size initialSize;
  int _nextId = 1;
  final List<_FakeVideoPlayerHandle> createdHandles =
      <_FakeVideoPlayerHandle>[];

  _FakeVideoPlayerHandle _track(_FakeVideoPlayerHandle handle) {
    createdHandles.add(handle);
    return handle;
  }

  Completer<void>? _takeInitCompleter() =>
      _initCompleters.isNotEmpty ? _initCompleters.removeAt(0) : null;

  Object? _takeInitError() {
    final err = nextInitError;
    nextInitError = null;
    return err;
  }

  @override
  VideoPlayerEngineHandle createNetwork({
    required Uri url,
    required Map<String, String> headers,
    required VideoPlayerOptions options,
  }) {
    return _track(
      _FakeVideoPlayerHandle(
        id: _nextId++,
        url: url,
        headers: headers,
        initialSize: initialSize,
        initCompleter: _takeInitCompleter(),
        initError: _takeInitError(),
      ),
    );
  }

  @override
  VideoPlayerEngineHandle createContentUri({
    required Uri contentUri,
    required VideoPlayerOptions options,
  }) {
    return _track(
      _FakeVideoPlayerHandle(
        id: _nextId++,
        contentUri: contentUri,
        initialSize: initialSize,
        initCompleter: _takeInitCompleter(),
        initError: _takeInitError(),
      ),
    );
  }

  @override
  VideoPlayerEngineHandle createFile({
    required File file,
    required VideoPlayerOptions options,
  }) {
    return _track(
      _FakeVideoPlayerHandle(
        id: _nextId++,
        file: file,
        initialSize: initialSize,
        initCompleter: _takeInitCompleter(),
        initError: _takeInitError(),
      ),
    );
  }
}

class _FakeVideoPlayerHandle implements VideoPlayerEngineHandle {
  _FakeVideoPlayerHandle({
    required this.id,
    this.url,
    this.headers = const <String, String>{},
    this.contentUri,
    this.file,
    required this.initialSize,
    this.initCompleter,
    this.initError,
  });

  final int id;
  final Uri? url;
  final Map<String, String> headers;
  final Uri? contentUri;
  final File? file;
  final Size initialSize;
  final Completer<void>? initCompleter;
  final Object? initError;

  final ValueNotifier<VideoPlayerValue> _notifier =
      ValueNotifier<VideoPlayerValue>(const VideoPlayerValue.uninitialized());

  bool disposed = false;
  int playCalls = 0;
  int pauseCalls = 0;
  int buildVideoWidgetCalls = 0;
  final List<Duration> seekHistory = <Duration>[];
  final List<double> speedHistory = <double>[];

  void emitTick(Duration position) {
    _notifier.value = _notifier.value.copyWith(
      isPlaying: true,
      position: position,
    );
  }

  void emitSizeChange(Size nextSize) {
    _notifier.value = _notifier.value.copyWith(size: nextSize);
  }

  @override
  ValueListenable<VideoPlayerValue> get valueListenable => _notifier;

  @override
  VideoPlayerValue get value => _notifier.value;

  @override
  void addListener(VoidCallback listener) => _notifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _notifier.removeListener(listener);

  @override
  Future<void> initialize() async {
    if (initCompleter != null) {
      await initCompleter!.future;
    }
    if (initError != null) {
      throw initError!;
    }
    _notifier.value = _notifier.value.copyWith(
      isInitialized: true,
      duration: const Duration(minutes: 2),
      size: initialSize,
    );
  }

  @override
  Future<void> play() async {
    playCalls++;
    _notifier.value = _notifier.value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _notifier.value = _notifier.value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekHistory.add(position);
    _notifier.value = _notifier.value.copyWith(position: position);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    speedHistory.add(speed);
    _notifier.value = _notifier.value.copyWith(playbackSpeed: speed);
  }

  @override
  Widget buildVideoWidget() {
    buildVideoWidgetCalls++;
    return SizedBox.expand(key: ValueKey<int>(id));
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _notifier.dispose();
  }
}

class _FakePipAdapter implements SctvPipAdapter {
  _FakePipAdapter({required this.supported});

  final bool supported;
  final StreamController<bool> _activeController =
      StreamController<bool>.broadcast();
  final StreamController<void> _dismissedController =
      StreamController<void>.broadcast();
  int? lastWidth;
  int? lastHeight;
  bool? lastAutoEnterEnabled;

  void emitActive(bool active) {
    if (!_activeController.isClosed) {
      _activeController.add(active);
    }
  }

  void emitDismissed() {
    if (!_dismissedController.isClosed) {
      _dismissedController.add(null);
    }
  }

  @override
  Stream<bool> get isPipActiveStream => _activeController.stream;

  @override
  Stream<void> get pipDismissedStream => _dismissedController.stream;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> enterPip({required int width, required int height}) async {
    lastWidth = width;
    lastHeight = height;
    return supported;
  }

  @override
  Future<bool> setAutoEnterEnabled({
    required bool enabled,
    required int width,
    required int height,
  }) async {
    lastAutoEnterEnabled = enabled;
    lastWidth = width;
    lastHeight = height;
    return supported;
  }

  @override
  Future<void> dispose() async {
    await _activeController.close();
    await _dismissedController.close();
  }
}
