import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/downloads/downloads_screen.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  group('DownloadsScreen', () {
    late _FakeDownloadRepository downloadRepo;
    late List<ShareParams> sharedPayloads;
    late List<String> savedPhotoPaths;

    setUp(() {
      downloadRepo = _FakeDownloadRepository(
        tasks: _sampleTasks(),
        existingFileIds: <String>{'done-ok'},
      );
      sharedPayloads = <ShareParams>[];
      savedPhotoPaths = <String>[];
    });

    tearDown(() {
      unawaited(downloadRepo.dispose());
    });

    Widget buildTestApp({required List<String> pushedRoutes}) {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.downloads,
        downloadsBuilder: (context, state) => const DownloadsScreen(),
        watchBuilder: (context, state, args) {
          pushedRoutes.add(state.uri.toString());
          return Scaffold(
            body: Center(child: Text('WATCH:${state.uri}')),
          );
        },
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          downloadRepositoryProvider.overrideWithValue(downloadRepo),
          downloadShareHandlerProvider.overrideWithValue((params) async {
            sharedPayloads.add(params);
            return ShareResult.unavailable;
          }),
          downloadPhotoSaveHandlerProvider.overrideWithValue((path) async {
            savedPhotoPaths.add(path);
          }),
          userPreferencesProvider.overrideWith(
            (ref) => Stream<UserPreferences>.value(UserPreferences.defaults),
          ),
          activeDownloadCountProvider.overrideWith(
            (ref) => downloadRepo.watchActiveCount(),
          ),
        ],
        child: SctvApp(router: router),
      );
    }

    testWidgets(
      'iOS renders CupertinoSlidingSegmentedControl, completed 文件 · SCTV pill, and 保存到相册',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        expect(
          find.byType(CupertinoSlidingSegmentedControl<DownloadsTab>),
          findsOneWidget,
        );
        expect(find.byType(SegmentedButton<DownloadsTab>), findsNothing);

        // Switch to 已完成 tab.
        await tester.tap(find.text('已完成'));
        await tester.pumpAndSettle();

        expect(find.text('离线视频'), findsOneWidget);
        expect(find.text('文件 · SCTV'), findsOneWidget);
        expect(find.text('原画'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('download-save-photo-done-ok')),
          findsOneWidget,
        );

        // Save to Photos uses injected handler.
        await tester.tap(
          find.byKey(const ValueKey<String>('download-save-photo-done-ok')),
        );
        await tester.pumpAndSettle();
        expect(savedPhotoPaths, equals(<String>['/docs/SCTV/done_ok.mp4']));
        expect(find.text('已保存到系统相册'), findsOneWidget);

        // Review Focus #5: missing file degrades gracefully and retries.
        expect(find.text('文件已移除'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('download-missing-retry-done-missing')),
        );
        await tester.pumpAndSettle();
        expect(downloadRepo.retriedIds, contains('done-missing'));
      },
    );

    testWidgets(
      'Android renders M3 SegmentedButton, active queue controls, Movies/SCTV pill, offline play, share, and delete dialog',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        expect(find.byType(SegmentedButton<DownloadsTab>), findsOneWidget);
        expect(
          find.byType(CupertinoSlidingSegmentedControl<DownloadsTab>),
          findsNothing,
        );

        // Active queue header controls.
        expect(find.text('全部暂停'), findsOneWidget);
        expect(find.text('全部继续'), findsOneWidget);
        await tester.tap(find.text('全部暂停'));
        await tester.pump();
        await tester.tap(find.text('全部继续'));
        await tester.pump();
        expect(downloadRepo.pauseAllCalls, equals(1));
        expect(downloadRepo.resumeAllCalls, equals(1));

        // Per-task active controls: pause, resume, retry, cancel.
        await tester.tap(
          find.byKey(const ValueKey<String>('download-pause-dl-1')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('download-resume-dl-2')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('download-cancel-dl-1')),
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('download-retry-dl-3')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('download-retry-dl-3')),
        );
        await tester.pumpAndSettle();

        expect(downloadRepo.pausedIds, contains('dl-1'));
        expect(downloadRepo.resumedIds, contains('dl-2'));
        expect(downloadRepo.canceledIds, contains('dl-1'));
        expect(downloadRepo.retriedIds, contains('dl-3'));

        // Switch to 已完成 tab.
        await tester.tap(find.text('已完成'));
        await tester.pumpAndSettle();

        expect(find.text('离线视频'), findsOneWidget);
        expect(find.text('Movies/SCTV'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('download-save-photo-done-ok')),
          findsNothing,
        );
        expect(find.text('文件已移除'), findsOneWidget);

        // Share completed file via injected share handler with anchor bounds.
        final shareFinder =
            find.byKey(const ValueKey<String>('download-share-done-ok'));
        final expectedShareOrigin = tester.getRect(shareFinder);
        await tester.tap(shareFinder);
        await tester.pumpAndSettle();
        expect(sharedPayloads, hasLength(1));
        expect(
          sharedPayloads.single.files?.single.path,
          equals('/docs/SCTV/done_ok.mp4'),
        );
        expect(
          sharedPayloads.single.sharePositionOrigin,
          equals(expectedShareOrigin),
        );

        // Delete dialog includes 同时删除本地视频文件 checkbox.
        await tester.tap(
          find.byKey(const ValueKey<String>('download-delete-done-ok')),
        );
        await tester.pumpAndSettle();
        expect(find.text('同时删除本地视频文件'), findsOneWidget);
        // Uncheck to verify flag passes through accurately.
        await tester.tap(find.text('同时删除本地视频文件'));
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('删除'),
          ),
        );
        await tester.pumpAndSettle();
        expect(downloadRepo.deletedCalls, equals(<(String, bool)>[('done-ok', false)]));
      },
    );

    testWidgets(
      'tapping valid completed card opens offline /watch route',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        await tester.tap(find.text('已完成'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('可离线播放的完整节目'));
        await tester.pumpAndSettle();

        expect(
          pushedRoutes.last,
          equals(
            SctvRoutes.watch(
              programmeId: '1001',
              offlineContentId: 'done-ok',
            ),
          ),
        );
      },
    );

    testWidgets(
      'pull-to-refresh re-verifies each completed task exactly once and updates UI',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        await tester.tap(find.text('已完成'));
        await tester.pumpAndSettle();
        expect(find.text('原画'), findsOneWidget);
        expect(find.text('文件已移除'), findsOneWidget);

        // Reset counters after initial verification pass.
        downloadRepo.verifyCallsById.clear();
        downloadRepo.existingFileIds.remove('done-ok');

        await tester.fling(
          find.byType(CustomScrollView),
          const Offset(0, 320),
          1000,
        );
        await tester.pumpAndSettle();

        expect(downloadRepo.verifyCallsById['done-ok'], equals(1));
        expect(downloadRepo.verifyCallsById['done-missing'], equals(1));
        expect(find.text('原画'), findsNothing);
        expect(find.text('文件已移除'), findsNWidgets(2));
      },
    );

    testWidgets(
      'AppLifecycleState.resumed supersedes an in-flight file check cleanly',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        final firstCheck = Completer<bool>();
        final secondCheck = Completer<bool>();
        final queuedCompleters = <Completer<bool>>[firstCheck, secondCheck];

        downloadRepo.onVerify = (task) {
          if (task.contentId == 'done-ok' && queuedCompleters.isNotEmpty) {
            return queuedCompleters.removeAt(0).future;
          }
          return Future<bool>.value(
            downloadRepo.existingFileIds.contains(task.contentId),
          );
        };

        final pushedRoutes = <String>[];
        await tester.pumpWidget(buildTestApp(pushedRoutes: pushedRoutes));
        await tester.pumpAndSettle();

        await tester.tap(find.text('已完成'));
        await tester.pump();
        expect(downloadRepo.verifyCallsById['done-ok'], equals(1));

        // Resume while the first check is still in flight: a fresh check must start.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(downloadRepo.verifyCallsById['done-ok'], equals(2));

        // Resolve fresh check first as missing, then resolve stale check as true.
        secondCheck.complete(false);
        await tester.pumpAndSettle();
        expect(find.text('原画'), findsNothing);
        expect(find.text('文件已移除'), findsNWidgets(2));

        firstCheck.complete(true);
        await tester.pumpAndSettle();
        // Stale in-flight result must not overwrite the newer verification result.
        expect(find.text('原画'), findsNothing);
        expect(find.text('文件已移除'), findsNWidgets(2));
      },
    );
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
}

void _resetViewport(WidgetTester tester) {
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

List<DownloadTaskRecord> _sampleTasks() => const <DownloadTaskRecord>[
      DownloadTaskRecord(
        contentId: 'dl-1',
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: '2001',
        broadcastDate: '2026-12-26',
        title: '正在下载的新闻片段',
        coverUrl: null,
        sourceUrl: 'https://fscgc.scgchc.com/dl1.mp4',
        qualityLabel: '原画',
        sanitizedFilename: '2026-12-26_dl1.mp4',
        status: DownloadStatus.downloading,
        downloadedBytes: 26214400, // 25 MB
        totalBytes: 104857600, // 100 MB
        speedBytesPerSec: 3145728, // 3 MB/s
        updatedAtEpochMs: 5000,
      ),
      DownloadTaskRecord(
        contentId: 'dl-2',
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: '2001',
        broadcastDate: '2026-12-25',
        title: '已暂停的新闻片段',
        coverUrl: null,
        sourceUrl: 'https://fscgc.scgchc.com/dl2.mp4',
        qualityLabel: '标清',
        sanitizedFilename: '2026-12-25_dl2.mp4',
        status: DownloadStatus.paused,
        downloadedBytes: 10485760,
        totalBytes: 52428800,
        speedBytesPerSec: 0,
        updatedAtEpochMs: 4000,
      ),
      DownloadTaskRecord(
        contentId: 'dl-3',
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: '2002',
        broadcastDate: '2026-12-24',
        title: '下载失败的旧片段',
        coverUrl: null,
        sourceUrl: 'https://fscgc.scgchc.com/dl3.mp4',
        qualityLabel: '原画',
        sanitizedFilename: '2026-12-24_dl3.mp4',
        status: DownloadStatus.failed,
        downloadedBytes: 0,
        totalBytes: -1,
        errorMessage: '网络连接中断',
        updatedAtEpochMs: 3000,
      ),
      DownloadTaskRecord(
        contentId: 'done-ok',
        programmeId: '1001',
        programmeName: '四川新闻联播',
        dateId: '2001',
        broadcastDate: '2026-12-23',
        title: '可离线播放的完整节目',
        coverUrl: null,
        sourceUrl: 'https://fscgc.scgchc.com/done_ok.mp4',
        qualityLabel: '原画',
        sanitizedFilename: '2026-12-23_done_ok.mp4',
        status: DownloadStatus.completed,
        downloadedBytes: 83886080, // 80 MB
        totalBytes: 83886080,
        localFilePath: '/docs/SCTV/done_ok.mp4',
        sharedStoragePath: 'Movies/SCTV/2026-12-23_done_ok.mp4',
        updatedAtEpochMs: 2000,
      ),
      DownloadTaskRecord(
        contentId: 'done-missing',
        programmeId: '1002',
        programmeName: '新闻现场',
        dateId: '2002',
        broadcastDate: '2026-12-22',
        title: '文件已被外部删除的视频',
        coverUrl: null,
        sourceUrl: 'https://fscgc.scgchc.com/done_missing.mp4',
        qualityLabel: '标清',
        sanitizedFilename: '2026-12-22_done_missing.mp4',
        status: DownloadStatus.completed,
        downloadedBytes: 41943040, // 40 MB
        totalBytes: 41943040,
        localFilePath: '/docs/SCTV/done_missing.mp4',
        sharedStoragePath: 'Movies/SCTV/2026-12-22_done_missing.mp4',
        updatedAtEpochMs: 1000,
      ),
    ];

class _FakeDownloadRepository implements DownloadRepository {
  _FakeDownloadRepository({
    required List<DownloadTaskRecord> tasks,
    required this.existingFileIds,
  }) : _tasks = List<DownloadTaskRecord>.of(tasks);

  final List<DownloadTaskRecord> _tasks;
  final Set<String> existingFileIds;
  final StreamController<List<DownloadTaskRecord>> _controller =
      StreamController<List<DownloadTaskRecord>>.broadcast();

  int pauseAllCalls = 0;
  int resumeAllCalls = 0;
  final List<String> pausedIds = <String>[];
  final List<String> resumedIds = <String>[];
  final List<String> canceledIds = <String>[];
  final List<String> retriedIds = <String>[];
  final List<(String, bool)> deletedCalls = <(String, bool)>[];
  final Map<String, int> verifyCallsById = <String, int>{};
  Future<bool> Function(DownloadTaskRecord task)? onVerify;

  void _emit() {
    _controller.add(List<DownloadTaskRecord>.unmodifiable(_tasks));
  }

  @override
  Future<void> cancel(String contentId) async {
    canceledIds.add(contentId);
  }

  @override
  Future<void> delete(String contentId, {required bool deleteLocalFile}) async {
    deletedCalls.add((contentId, deleteLocalFile));
    _tasks.removeWhere((task) => task.contentId == contentId);
    _emit();
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }

  @override
  Future<void> enqueue(DownloadRequest request) async {}

  @override
  Future<void> enqueueBatch(List<DownloadRequest> requests) async {}

  @override
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async {
    return null;
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> pause(String contentId) async {
    pausedIds.add(contentId);
  }

  @override
  Future<void> pauseAll() async {
    pauseAllCalls++;
  }

  @override
  Future<void> resume(String contentId) async {
    resumedIds.add(contentId);
  }

  @override
  Future<void> resumeAll() async {
    resumeAllCalls++;
  }

  @override
  Future<void> retry(String contentId) async {
    retriedIds.add(contentId);
  }

  @override
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) {
    verifyCallsById[task.contentId] =
        (verifyCallsById[task.contentId] ?? 0) + 1;
    final handler = onVerify;
    if (handler != null) {
      return handler(task);
    }
    return Future<bool>.value(existingFileIds.contains(task.contentId));
  }

  @override
  Stream<int> watchActiveCount() => watchAll().map(
        (list) => list
            .where(
              (task) =>
                  task.status == DownloadStatus.queued ||
                  task.status == DownloadStatus.downloading,
            )
            .length,
      );

  @override
  Stream<List<DownloadTaskRecord>> watchAll() {
    return Stream<List<DownloadTaskRecord>>.multi(
      (controller) {
        controller.add(List<DownloadTaskRecord>.unmodifiable(_tasks));
        final sub = _controller.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = sub.cancel;
      },
      isBroadcast: true,
    );
  }
}
