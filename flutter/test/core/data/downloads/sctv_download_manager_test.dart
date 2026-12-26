import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/data/database/sctv_database.dart';
import 'package:sctv_mobile/core/data/downloads/download_engine_adapter.dart';
import 'package:sctv_mobile/core/model/model.dart';

/// Extracts logical `contentId` from an engine attempt token (`contentId#seq`).
String _contentIdOf(String engineTaskId) {
  final idx = engineTaskId.lastIndexOf('#');
  return idx == -1 ? engineTaskId : engineTaskId.substring(0, idx);
}

/// Deterministic in-memory [DownloadEngineAdapter] for unit testing queue,
/// header injection, throttling, export, race safety, and deletion resilience.
final class _FakeDownloadEngineAdapter implements DownloadEngineAdapter {
  final StreamController<DownloadEngineStatusEvent> _statusController =
      StreamController<DownloadEngineStatusEvent>.broadcast();
  final StreamController<DownloadEngineProgressEvent> _progressController =
      StreamController<DownloadEngineProgressEvent>.broadcast();

  final List<DownloadEngineTask> enqueuedTasks = <DownloadEngineTask>[];
  final List<String> pausedIds = <String>[];
  final List<String> resumedIds = <String>[];
  final List<String> canceledIds = <String>[];
  final List<String> deletedPaths = <String>[];
  final Map<String, DownloadEngineTask> tasksById =
      <String, DownloadEngineTask>{};
  final Map<String, String> latestTaskIdByContentId = <String, String>{};
  final Map<String, String> pausedEngineTaskIdByContentId = <String, String>{};
  final Set<String> activeEngineTaskIds = <String>{};
  final Set<String> existingPaths = <String>{};

  int notificationPermissionCalls = 0;
  bool initialized = false;
  bool disposed = false;
  bool useIosPaths = false;
  bool throwOnFileExists = false;
  bool throwOnExport = false;
  bool throwOnNotificationPermission = false;
  bool resumeShouldFail = false;
  bool returnNullActiveEngineTaskIds = false;

  Future<void> Function()? onInitialize;
  Completer<ExportedFileResult>? pendingExportCompleter;
  Completer<void>? exportStartedCompleter;

  String latestTaskIdFor(String contentId) =>
      latestTaskIdByContentId[contentId] ?? contentId;

  @override
  Stream<DownloadEngineStatusEvent> get statusEvents =>
      _statusController.stream;

  @override
  Stream<DownloadEngineProgressEvent> get progressEvents =>
      _progressController.stream;

  @override
  Future<void> initialize() async {
    if (onInitialize != null) {
      await onInitialize!();
    }
    initialized = true;
  }

  @override
  Future<void> ensureNotificationPermission() async {
    notificationPermissionCalls++;
    if (throwOnNotificationPermission) {
      throw StateError('notification permission denied');
    }
  }

  @override
  Future<String?> findPausedEngineTaskId(String contentId) async {
    return pausedEngineTaskIdByContentId[contentId];
  }

  @override
  Future<Set<String>?> listActiveEngineTaskIds() async {
    if (returnNullActiveEngineTaskIds) {
      return null;
    }
    return Set<String>.of(activeEngineTaskIds);
  }

  @override
  Future<bool> enqueue(DownloadEngineTask task) async {
    enqueuedTasks.add(task);
    tasksById[task.taskId] = task;
    latestTaskIdByContentId[_contentIdOf(task.taskId)] = task.taskId;
    return true;
  }

  @override
  Future<bool> pause(String taskId) async {
    pausedIds.add(taskId);
    return true;
  }

  @override
  Future<bool> resume(String taskId) async {
    resumedIds.add(taskId);
    return !resumeShouldFail;
  }

  @override
  Future<bool> cancel(String taskId) async {
    canceledIds.add(taskId);
    return true;
  }

  @override
  Future<ExportedFileResult> exportCompletedFile({
    required DownloadEngineTask task,
    String? stagingFilePath,
  }) async {
    if (exportStartedCompleter != null &&
        !exportStartedCompleter!.isCompleted) {
      exportStartedCompleter!.complete();
    }
    if (pendingExportCompleter != null) {
      final result = await pendingExportCompleter!.future;
      existingPaths.add(result.sharedStoragePath);
      return result;
    }
    if (throwOnExport) {
      throw const StorageFailure(message: '导出失败：存储空间不足');
    }

    final exportedPath = useIosPaths
        ? '/var/mobile/Containers/Data/Application/TEST/Documents/SCTV/${task.filename}'
        : '/storage/emulated/0/Movies/SCTV/${task.filename}';
    existingPaths.add(exportedPath);
    return ExportedFileResult(
      localFilePath: exportedPath,
      sharedStoragePath: exportedPath,
    );
  }

  @override
  Future<bool> fileExists({
    String? localFilePath,
    String? sharedStoragePath,
  }) async {
    if (throwOnFileExists) {
      throw const FileSystemException('Permission denied');
    }
    if (localFilePath != null && existingPaths.contains(localFilePath)) {
      return true;
    }
    if (sharedStoragePath != null &&
        existingPaths.contains(sharedStoragePath)) {
      return true;
    }
    return false;
  }

  @override
  Future<void> deleteLocalFile({
    String? localFilePath,
    String? sharedStoragePath,
  }) async {
    if (localFilePath != null) {
      deletedPaths.add(localFilePath);
      existingPaths.remove(localFilePath);
    }
    if (sharedStoragePath != null && sharedStoragePath != localFilePath) {
      deletedPaths.add(sharedStoragePath);
      existingPaths.remove(sharedStoragePath);
    }
  }

  void emitStatus(DownloadEngineStatusEvent event) {
    _statusController.add(event);
  }

  void emitProgress(DownloadEngineProgressEvent event) {
    _progressController.add(event);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _statusController.close();
    await _progressController.close();
  }
}

DownloadRequest _buildRequest({
  required String contentId,
  String title = '晚间新闻',
  String? broadcastDate = '2026-12-25',
  String? videoUrl = 'https://fscgc.scgchc.com/sctv/original.mp4',
  String? standardVideoUrl = 'https://fscgc.scgchc.com/sctv/standard.mp4',
  DownloadQuality? preferredQuality,
}) {
  return DownloadRequest(
    contentId: contentId,
    programmeId: '1916834567890123456',
    programmeName: '四川新闻联播',
    dateId: '1916834567890123999',
    broadcastDate: broadcastDate,
    title: title,
    coverUrl: 'https://kscgc.scgchc.com/sctv/cover.jpg',
    videoUrl: videoUrl,
    standardVideoUrl: standardVideoUrl,
    preferredQuality: preferredQuality,
  );
}

void main() {
  late SctvDatabase database;
  late PreferencesRepository preferencesRepository;
  late _FakeDownloadEngineAdapter fakeEngine;
  late SctvDownloadManager manager;
  late DownloadRepository repository;
  late int clockMs;

  setUp(() async {
    clockMs = 10000;
    final prefsStore = InMemoryPreferencesStore();
    database = SctvDatabase(NativeDatabase.memory());
    preferencesRepository = PreferencesRepository(prefsStore);
    fakeEngine = _FakeDownloadEngineAdapter();
    manager = SctvDownloadManager(
      database: database,
      preferencesRepository: preferencesRepository,
      engine: fakeEngine,
      nowMs: () => clockMs,
    );
    repository = DownloadRepository(manager: manager);
    await repository.initialize();
  });

  tearDown(() async {
    await repository.dispose();
    preferencesRepository.dispose();
    await database.close();
  });

  group('URL validation and request resolution', () {
    test(
      'rejects untrusted URL with MalformedFailure without persisting or enqueueing',
      () async {
        await expectLater(
          repository.enqueue(
            _buildRequest(
              contentId: 'bad-url',
              videoUrl: 'https://evil.example.com/video.mp4',
              standardVideoUrl: null,
            ),
          ),
          throwsA(isA<MalformedFailure>()),
        );

        expect(fakeEngine.enqueuedTasks, isEmpty);
        expect(
          await database.downloadTaskDao.getByContentId('bad-url'),
          isNull,
        );
      },
    );

    test(
      'rejects untrusted standardVideoUrl when standard quality is selected',
      () async {
        await preferencesRepository.setDefaultDownloadQuality(
          DownloadQuality.standard,
        );

        await expectLater(
          repository.enqueue(
            _buildRequest(
              contentId: 'bad-sd',
              videoUrl: 'https://fscgc.scgchc.com/sctv/original.mp4',
              standardVideoUrl: 'https://evil.example.com/sd.mp4',
            ),
          ),
          throwsA(isA<MalformedFailure>()),
        );

        expect(fakeEngine.enqueuedTasks, isEmpty);
      },
    );

    test(
      'attaches trusted Referer header, wifi-only flag, and sanitized filename',
      () async {
        await preferencesRepository.setWifiOnlyDownloads(true);

        await repository.enqueue(
          _buildRequest(
            contentId: '1920000000000000001',
            title: '四川新闻\u3000\u3000联播:晚间版?',
            broadcastDate: '2026-12-25',
            videoUrl: 'https://fscgc.scgchc.com/sctv/news.mp4',
          ),
        );

        expect(fakeEngine.enqueuedTasks, hasLength(1));
        final task = fakeEngine.enqueuedTasks.single;
        expect(task.headers, <String, String>{'Referer': sctvRefererOrigin});
        expect(task.requiresWiFi, isTrue);
        expect(task.allowPause, isTrue);
        expect(task.filename, '2026-12-25_四川新闻 联播晚间版.mp4');
      },
    );

    test(
      'respects defaultDownloadQuality and falls back from standard to original when missing',
      () async {
        await preferencesRepository.setDefaultDownloadQuality(
          DownloadQuality.standard,
        );

        await repository.enqueue(
          _buildRequest(
            contentId: 'sd-item',
            videoUrl: 'https://fscgc.scgchc.com/sctv/hd.mp4',
            standardVideoUrl: 'https://fscgc.scgchc.com/sctv/sd.mp4',
          ),
        );
        await repository.enqueue(
          _buildRequest(
            contentId: 'fallback-item',
            videoUrl: 'https://fscgc.scgchc.com/sctv/hd-only.mp4',
            standardVideoUrl: null,
          ),
        );

        final sdRow = await database.downloadTaskDao.getByContentId('sd-item');
        expect(sdRow?.toDomain().qualityLabel, '标清');
        expect(
          sdRow?.toDomain().sourceUrl,
          'https://fscgc.scgchc.com/sctv/sd.mp4',
        );

        final fallbackRow = await database.downloadTaskDao.getByContentId(
          'fallback-item',
        );
        expect(fallbackRow?.toDomain().qualityLabel, '原画');
        expect(
          fallbackRow?.toDomain().sourceUrl,
          'https://fscgc.scgchc.com/sctv/hd-only.mp4',
        );
      },
    );
  });

  group('Initialization recovery and concurrency safety', () {
    test(
      'processes engine events emitted during initialize() without dropping them',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter();
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
        );
        repository = DownloadRepository(manager: manager);

        const persisted = DownloadTaskRecord(
          contentId: 'bg-done',
          programmeId: '1916834567890123456',
          programmeName: '四川新闻联播',
          dateId: '1916834567890123999',
          broadcastDate: '2026-12-25',
          title: '后台完成视频',
          coverUrl: null,
          sourceUrl: 'https://fscgc.scgchc.com/sctv/bg.mp4',
          qualityLabel: '原画',
          sanitizedFilename: '2026-12-25_后台完成视频.mp4',
          status: DownloadStatus.downloading,
        );
        await database.downloadTaskDao.upsert(persisted.toCompanion());

        // Simulate BackgroundDownloaderAdapter replaying a completion during startup.
        fakeEngine.onInitialize = () async {
          fakeEngine.emitStatus(
            const DownloadEngineStatusEvent(
              taskId: 'bg-done#3',
              status: DownloadEngineTaskStatus.completed,
            ),
          );
        };

        await repository.initialize();
        await pumpEventQueue();

        final row = await database.downloadTaskDao.getByContentId('bg-done');
        expect(row?.status, DownloadStatus.completed);
        expect(
          row?.sharedStoragePath,
          '/storage/emulated/0/Movies/SCTV/2026-12-25_后台完成视频.mp4',
        );
      },
    );

    test(
      'cleans up subscriptions if engine.initialize() throws and succeeds on retry',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter();
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
        );
        repository = DownloadRepository(manager: manager);

        var failOnce = true;
        fakeEngine.onInitialize = () async {
          if (failOnce) {
            failOnce = false;
            throw const StorageFailure(message: 'init failed');
          }
        };

        await expectLater(
          repository.initialize(),
          throwsA(isA<StorageFailure>()),
        );

        await repository.initialize();
        await repository.enqueue(_buildRequest(contentId: 'after-init-retry'));
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('after-init-retry'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId(
            'after-init-retry',
          ))?.status,
          DownloadStatus.completed,
        );
      },
    );

    test(
      'does not collide with replayed prior-session vidA#1 token when retrying in a new session',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter();
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
          nowMs: () => clockMs,
        );
        repository = DownloadRepository(manager: manager);

        const persisted = DownloadTaskRecord(
          contentId: 'vidA',
          programmeId: '1916834567890123456',
          programmeName: '四川新闻联播',
          dateId: '1916834567890123999',
          broadcastDate: '2026-12-25',
          title: '跨重启重试视频',
          coverUrl: null,
          sourceUrl: 'https://fscgc.scgchc.com/sctv/vida.mp4',
          qualityLabel: '原画',
          sanitizedFilename: '2026-12-25_跨重启重试视频.mp4',
          status: DownloadStatus.downloading,
        );
        await database.downloadTaskDao.upsert(persisted.toCompanion());

        // Prior session ran `vidA#1`; replay its failure during Session 2 startup.
        fakeEngine.onInitialize = () async {
          fakeEngine.emitStatus(
            const DownloadEngineStatusEvent(
              taskId: 'vidA#1',
              status: DownloadEngineTaskStatus.failed,
              errorMessage: '网络连接中断，请检查网络后重试',
            ),
          );
        };

        await repository.initialize();
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId('vidA'))?.status,
          DownloadStatus.failed,
        );

        await repository.retry('vidA');
        final newAttemptId = fakeEngine.latestTaskIdFor('vidA');
        expect(newAttemptId, isNot('vidA#1'));
        expect(newAttemptId, startsWith('vidA#'));

        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: newAttemptId,
            progress: 0.6,
            totalBytes: 1000,
            downloadedBytes: 600,
            speedBytesPerSec: 150000,
          ),
        );
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId(
            'vidA',
          ))?.downloadedBytes,
          600,
        );

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: newAttemptId,
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final row = await database.downloadTaskDao.getByContentId('vidA');
        expect(row?.status, DownloadStatus.completed);
        expect(row?.downloadedBytes, 1000);
      },
    );

    test(
      'ignores late canceled and progress events from a superseded attempt after retry',
      () async {
        await repository.enqueue(_buildRequest(contentId: 'retry-race'));
        final firstAttemptId = fakeEngine.latestTaskIdFor('retry-race');

        await repository.retry('retry-race');
        final secondAttemptId = fakeEngine.latestTaskIdFor('retry-race');
        expect(secondAttemptId, isNot(firstAttemptId));

        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: secondAttemptId,
            progress: 0.4,
            totalBytes: 1000,
            downloadedBytes: 400,
            speedBytesPerSec: 100000,
          ),
        );
        await pumpEventQueue();

        // Deliver delayed canceled + stale progress events belonging to attempt #1.
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: firstAttemptId,
            status: DownloadEngineTaskStatus.canceled,
          ),
        );
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: firstAttemptId,
            progress: 0.1,
            totalBytes: 1000,
            downloadedBytes: 100,
            speedBytesPerSec: 5000,
          ),
        );
        await pumpEventQueue();

        final row = await database.downloadTaskDao.getByContentId('retry-race');
        expect(row?.status, DownloadStatus.downloading);
        expect(row?.downloadedBytes, 400);

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: secondAttemptId,
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId('retry-race'))?.status,
          DownloadStatus.completed,
        );
      },
    );

    test(
      'ignores late canceled event from superseded attempt even while retry is still queued',
      () async {
        await repository.enqueueBatch(<DownloadRequest>[
          _buildRequest(contentId: 'q1'),
          _buildRequest(contentId: 'q2'),
          _buildRequest(contentId: 'q3'),
        ]);
        final oldQ1TaskId = fakeEngine.latestTaskIdFor('q1');

        await repository.retry('q1');
        await pumpEventQueue();

        // q3 promoted into q1's slot; q1 sits in queued waiting for a slot.
        expect(
          (await database.downloadTaskDao.getByContentId('q1'))?.status,
          DownloadStatus.queued,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('q3'))?.status,
          DownloadStatus.downloading,
        );

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: oldQ1TaskId,
            status: DownloadEngineTaskStatus.canceled,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId('q1'))?.status,
          DownloadStatus.queued,
        );
      },
    );

    test(
      'allows pause, cancel, and delete to proceed while a slow export runs outside the lock',
      () async {
        fakeEngine.pendingExportCompleter = Completer<ExportedFileResult>();
        fakeEngine.exportStartedCompleter = Completer<void>();

        await repository.enqueueBatch(<DownloadRequest>[
          _buildRequest(contentId: 'export-slow', title: '大文件导出'),
          _buildRequest(contentId: 'other-active', title: '另一任务'),
        ]);

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('export-slow'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await fakeEngine.exportStartedCompleter!.future;

        // Both commands must finish immediately without waiting on pendingExportCompleter.
        await repository
            .pause('other-active')
            .timeout(const Duration(milliseconds: 500));
        await repository
            .cancel('export-slow')
            .timeout(const Duration(milliseconds: 500));

        expect(
          (await database.downloadTaskDao.getByContentId(
            'other-active',
          ))?.status,
          DownloadStatus.paused,
        );
        expect(
          (await database.downloadTaskDao.getByContentId(
            'export-slow',
          ))?.status,
          DownloadStatus.canceled,
        );

        // Completing the in-flight export must clean up the exported file and keep canceled state.
        const leakedPath =
            '/storage/emulated/0/Movies/SCTV/2026-12-25_大文件导出.mp4';
        fakeEngine.pendingExportCompleter!.complete(
          const ExportedFileResult(
            localFilePath: leakedPath,
            sharedStoragePath: leakedPath,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId(
            'export-slow',
          ))?.status,
          DownloadStatus.canceled,
        );
        expect(fakeEngine.deletedPaths, contains(leakedPath));
      },
    );

    test(
      'cleans up exported file and keeps row deleted when delete runs mid-export',
      () async {
        fakeEngine.pendingExportCompleter = Completer<ExportedFileResult>();
        fakeEngine.exportStartedCompleter = Completer<void>();

        await repository.enqueue(
          _buildRequest(contentId: 'export-del', title: '删除中导出'),
        );
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('export-del'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await fakeEngine.exportStartedCompleter!.future;

        await repository
            .delete('export-del', deleteLocalFile: true)
            .timeout(const Duration(milliseconds: 500));
        expect(
          await database.downloadTaskDao.getByContentId('export-del'),
          isNull,
        );

        const leakedPath =
            '/storage/emulated/0/Movies/SCTV/2026-12-25_删除中导出.mp4';
        fakeEngine.pendingExportCompleter!.complete(
          const ExportedFileResult(
            localFilePath: leakedPath,
            sharedStoragePath: leakedPath,
          ),
        );
        await pumpEventQueue();

        expect(
          await database.downloadTaskDao.getByContentId('export-del'),
          isNull,
        );
        expect(fakeEngine.deletedPaths, contains(leakedPath));
      },
    );
  });

  group('Concurrency queue and lifecycle transitions', () {
    test(
      'enforces max 2 concurrent active downloads and promotes queued tasks on completion',
      () async {
        final activeCounts = <int>[];
        final countSub = repository.watchActiveCount().listen(activeCounts.add);
        await pumpEventQueue();

        await repository.enqueueBatch(<DownloadRequest>[
          _buildRequest(contentId: 'clip-1', title: '新闻一'),
          _buildRequest(contentId: 'clip-2', title: '新闻二'),
          _buildRequest(contentId: 'clip-3', title: '新闻三'),
          _buildRequest(contentId: 'clip-4', title: '新闻四'),
        ]);
        await pumpEventQueue();

        expect(
          fakeEngine.enqueuedTasks.map((t) => _contentIdOf(t.taskId)),
          <String>['clip-1', 'clip-2'],
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-1'))?.status,
          DownloadStatus.downloading,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-2'))?.status,
          DownloadStatus.downloading,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-3'))?.status,
          DownloadStatus.queued,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-4'))?.status,
          DownloadStatus.queued,
        );

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('clip-1'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        expect(
          fakeEngine.enqueuedTasks.map((t) => _contentIdOf(t.taskId)),
          <String>['clip-1', 'clip-2', 'clip-3'],
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-1'))?.status,
          DownloadStatus.completed,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-3'))?.status,
          DownloadStatus.downloading,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('clip-4'))?.status,
          DownloadStatus.queued,
        );

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('clip-2'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        expect(
          fakeEngine.enqueuedTasks.map((t) => _contentIdOf(t.taskId)),
          <String>['clip-1', 'clip-2', 'clip-3', 'clip-4'],
        );
        expect(activeCounts, containsAllInOrder(<int>[0, 4, 3, 2]));
        await countSub.cancel();
      },
    );

    test(
      'persists pause, resume, pauseAll, resumeAll, and cancel accurately to Drift',
      () async {
        await repository.enqueueBatch(<DownloadRequest>[
          _buildRequest(contentId: 'c1', title: '片段一'),
          _buildRequest(contentId: 'c2', title: '片段二'),
          _buildRequest(contentId: 'c3', title: '片段三'),
        ]);

        await repository.pause('c1');
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId('c1'))?.status,
          DownloadStatus.paused,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('c3'))?.status,
          DownloadStatus.downloading,
        );

        // Resuming c1 while c2 and c3 occupy both active slots queues c1 instead of exceeding 2.
        await repository.resume('c1');
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId('c1'))?.status,
          DownloadStatus.queued,
        );

        await repository.pauseAll();
        await pumpEventQueue();
        for (final id in <String>['c1', 'c2', 'c3']) {
          expect(
            (await database.downloadTaskDao.getByContentId(id))?.status,
            DownloadStatus.paused,
          );
        }

        await repository.resumeAll();
        await pumpEventQueue();
        final resumedStatuses = await Future.wait(
          <String>['c1', 'c2', 'c3'].map(
            (id) async =>
                (await database.downloadTaskDao.getByContentId(id))?.status,
          ),
        );
        expect(
          resumedStatuses.where((s) => s == DownloadStatus.downloading).length,
          2,
        );
        expect(
          resumedStatuses.where((s) => s == DownloadStatus.queued).length,
          1,
        );

        await repository.cancel('c1');
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId('c1'))?.status,
          DownloadStatus.canceled,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('c2'))?.status,
          DownloadStatus.downloading,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('c3'))?.status,
          DownloadStatus.downloading,
        );
      },
    );

    test(
      'streams live progress updates while throttling Drift writes to ~450 ms',
      () async {
        await repository.enqueue(_buildRequest(contentId: 'prog-1'));
        final taskId = fakeEngine.latestTaskIdFor('prog-1');
        final latestSnapshots = <List<DownloadTaskRecord>>[];
        final sub = repository.watchAll().listen(latestSnapshots.add);
        await pumpEventQueue();

        clockMs = 10000;
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: taskId,
            progress: 0.25,
            totalBytes: 1000,
            downloadedBytes: 250,
            speedBytesPerSec: 120000,
          ),
        );
        await pumpEventQueue();

        // Within throttle window: live stream updates immediately, Drift stays at 250.
        clockMs = 10200;
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: taskId,
            progress: 0.50,
            totalBytes: 1000,
            downloadedBytes: 500,
            speedBytesPerSec: 250000,
          ),
        );
        await pumpEventQueue();

        expect(latestSnapshots.last.single.downloadedBytes, 500);
        expect(latestSnapshots.last.single.speedBytesPerSec, 250000);
        expect(
          (await database.downloadTaskDao.getByContentId(
            'prog-1',
          ))?.downloadedBytes,
          250,
        );

        // Past throttle window: Drift persists the newer snapshot.
        clockMs = 10500;
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: taskId,
            progress: 0.75,
            totalBytes: 1000,
            downloadedBytes: 750,
            speedBytesPerSec: 300000,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId(
            'prog-1',
          ))?.downloadedBytes,
          750,
        );
        await sub.cancel();
      },
    );

    test(
      'coalesces burst progress broadcasts within 200 ms while emitting status transitions immediately',
      () async {
        await repository.enqueue(_buildRequest(contentId: 'burst-1'));
        final taskId = fakeEngine.latestTaskIdFor('burst-1');
        final emittedBytes = <int>[];
        final emittedStatuses = <DownloadStatus>[];
        final sub = repository.watchAll().listen((snapshot) {
          final match = snapshot
              .where((t) => t.contentId == 'burst-1')
              .firstOrNull;
          if (match != null) {
            emittedBytes.add(match.downloadedBytes);
            emittedStatuses.add(match.status);
          }
        });
        await pumpEventQueue();
        emittedBytes.clear();
        emittedStatuses.clear();

        // Burst 5 updates within 40 ms: only the leading tick emits immediately,
        // and the trailing timer flushes the latest value once after ~200 ms.
        for (var i = 1; i <= 5; i++) {
          clockMs = 20000 + i * 10;
          fakeEngine.emitProgress(
            DownloadEngineProgressEvent(
              taskId: taskId,
              progress: i * 0.1,
              totalBytes: 1000,
              downloadedBytes: i * 100,
              speedBytesPerSec: 100000,
            ),
          );
        }
        await pumpEventQueue();
        expect(emittedBytes, equals(<int>[100]));

        // Wait for trailing flush timer.
        await Future<void>.delayed(const Duration(milliseconds: 240));
        expect(emittedBytes, equals(<int>[100, 500]));

        // Next burst followed immediately by pause: status transition bypasses
        // the progress throttle and cancels the pending trailing progress timer.
        clockMs = 20300;
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: taskId,
            progress: 0.6,
            totalBytes: 1000,
            downloadedBytes: 600,
            speedBytesPerSec: 100000,
          ),
        );
        clockMs = 20320;
        fakeEngine.emitProgress(
          DownloadEngineProgressEvent(
            taskId: taskId,
            progress: 0.7,
            totalBytes: 1000,
            downloadedBytes: 700,
            speedBytesPerSec: 100000,
          ),
        );
        await repository.pause('burst-1');
        await pumpEventQueue();

        expect(emittedStatuses.last, equals(DownloadStatus.paused));
        expect(emittedBytes.last, equals(700));
        await sub.cancel();
      },
    );
  });

  group('Platform export and external deletion resilience', () {
    test(
      'exports completed files to Android Movies/SCTV and iOS Documents/SCTV',
      () async {
        fakeEngine.useIosPaths = false;
        await repository.enqueue(
          _buildRequest(
            contentId: 'android-exp',
            title: '安卓新闻',
            broadcastDate: '2026-12-25',
          ),
        );
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('android-exp'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final androidRecord = await repository.getCompletedByContentId(
          'android-exp',
        );
        expect(
          androidRecord?.sharedStoragePath,
          '/storage/emulated/0/Movies/SCTV/2026-12-25_安卓新闻.mp4',
        );
        expect(androidRecord?.localFilePath, androidRecord?.sharedStoragePath);

        fakeEngine.useIosPaths = true;
        await repository.enqueue(
          _buildRequest(
            contentId: 'ios-exp',
            title: '苹果新闻',
            broadcastDate: '2026-12-25',
          ),
        );
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('ios-exp'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final iosRecord = await repository.getCompletedByContentId('ios-exp');
        expect(
          iosRecord?.sharedStoragePath,
          endsWith('/Documents/SCTV/2026-12-25_苹果新闻.mp4'),
        );
        expect(iosRecord?.localFilePath, iosRecord?.sharedStoragePath);
      },
    );

    test(
      'records localized failure when export throws and advances queued tasks',
      () async {
        fakeEngine.throwOnExport = true;
        await repository.enqueueBatch(<DownloadRequest>[
          _buildRequest(contentId: 'exp-fail-1'),
          _buildRequest(contentId: 'exp-fail-2'),
          _buildRequest(contentId: 'exp-fail-3'),
        ]);

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('exp-fail-1'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final failedRow = await database.downloadTaskDao.getByContentId(
          'exp-fail-1',
        );
        expect(failedRow?.status, DownloadStatus.failed);
        expect(failedRow?.errorMessage, '导出失败：存储空间不足');
        expect(
          (await database.downloadTaskDao.getByContentId('exp-fail-3'))?.status,
          DownloadStatus.downloading,
        );
      },
    );

    test(
      'verifyLocalFileExists detects externally deleted files safely and retry re-downloads cleanly',
      () async {
        await repository.enqueue(
          _buildRequest(
            contentId: 'ext-del',
            title: '离线回看',
            broadcastDate: '2026-12-25',
          ),
        );
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('ext-del'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final completed = await repository.getCompletedByContentId('ext-del');
        expect(completed, isNotNull);
        expect(await repository.verifyLocalFileExists(completed!), isTrue);

        // Simulate user deleting the file outside the app (Gallery / Files app).
        fakeEngine.existingPaths.clear();
        expect(await repository.verifyLocalFileExists(completed), isFalse);

        // Storage errors must degrade to false instead of throwing.
        fakeEngine.throwOnFileExists = true;
        expect(await repository.verifyLocalFileExists(completed), isFalse);
        fakeEngine.throwOnFileExists = false;

        await repository.retry('ext-del');
        await pumpEventQueue();
        expect(
          (await database.downloadTaskDao.getByContentId('ext-del'))?.status,
          DownloadStatus.downloading,
        );

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('ext-del'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        final redownloaded = await repository.getCompletedByContentId(
          'ext-del',
        );
        expect(redownloaded, isNotNull);
        expect(await repository.verifyLocalFileExists(redownloaded!), isTrue);
      },
    );

    test(
      'delete removes Drift row and deletes local file only when requested',
      () async {
        await repository.enqueue(_buildRequest(contentId: 'del-keep'));
        await repository.enqueue(_buildRequest(contentId: 'del-wipe'));
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('del-keep'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('del-wipe'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        await repository.delete('del-keep', deleteLocalFile: false);
        expect(
          await database.downloadTaskDao.getByContentId('del-keep'),
          isNull,
        );
        expect(fakeEngine.deletedPaths, isEmpty);

        await repository.delete('del-wipe', deleteLocalFile: true);
        expect(
          await database.downloadTaskDao.getByContentId('del-wipe'),
          isNull,
        );
        expect(fakeEngine.deletedPaths, hasLength(1));
      },
    );
  });

  group('BackgroundDownloaderAdapter filesystem safety', () {
    test(
      'moves iOS staging file into Documents/SCTV and suffixes duplicate filenames',
      () async {
        final tempRoot = await Directory.systemTemp.createTemp(
          'sctv_dl_ios_test_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) {
            await tempRoot.delete(recursive: true);
          }
        });

        final stagingDir = Directory(p.join(tempRoot.path, 'staging'));
        final docsDir = Directory(p.join(tempRoot.path, 'docs'));
        await stagingDir.create(recursive: true);
        await docsDir.create(recursive: true);

        final adapter = BackgroundDownloaderAdapter(
          platform: TargetPlatform.iOS,
          documentsDirectoryProvider: () async => docsDir,
        );

        final firstStaging = File(p.join(stagingDir.path, 'first.mp4'));
        await firstStaging.writeAsString('video-1');
        const task = DownloadEngineTask(
          taskId: 't1',
          url: 'https://fscgc.scgchc.com/sctv/a.mp4',
          filename: '2026-12-25_测试.mp4',
          headers: <String, String>{'Referer': sctvRefererOrigin},
          requiresWiFi: false,
          allowPause: true,
          displayName: '测试',
        );

        final firstResult = await adapter.exportCompletedFile(
          task: task,
          stagingFilePath: firstStaging.path,
        );
        expect(
          firstResult.sharedStoragePath,
          p.join(docsDir.path, 'SCTV', '2026-12-25_测试.mp4'),
        );
        expect(await firstStaging.exists(), isFalse);
        expect(
          await adapter.fileExists(localFilePath: firstResult.localFilePath),
          isTrue,
        );

        final secondStaging = File(p.join(stagingDir.path, 'second.mp4'));
        await secondStaging.writeAsString('video-2');
        final secondResult = await adapter.exportCompletedFile(
          task: task,
          stagingFilePath: secondStaging.path,
        );
        expect(
          secondResult.sharedStoragePath,
          p.join(docsDir.path, 'SCTV', '2026-12-25_测试 (1).mp4'),
        );

        await adapter.deleteLocalFile(localFilePath: firstResult.localFilePath);
        expect(
          await adapter.fileExists(localFilePath: firstResult.localFilePath),
          isFalse,
        );
        await adapter.dispose();
      },
    );

    test(
      'Android deleteLocalFile deletes only the exact target path without touching same-name DCIM file',
      () async {
        final tempRoot = await Directory.systemTemp.createTemp(
          'sctv_dl_android_del_test_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) {
            await tempRoot.delete(recursive: true);
          }
        });

        final sctvFile = File(
          p.join(tempRoot.path, 'Movies', 'SCTV', 'dup.mp4'),
        );
        final dcimFile = File(p.join(tempRoot.path, 'DCIM', 'dup.mp4'));
        await sctvFile.parent.create(recursive: true);
        await dcimFile.parent.create(recursive: true);
        await sctvFile.writeAsString('sctv-copy');
        await dcimFile.writeAsString('camera-copy');

        final adapter = BackgroundDownloaderAdapter(
          platform: TargetPlatform.android,
        );
        await adapter.deleteLocalFile(
          localFilePath: sctvFile.path,
          sharedStoragePath: sctvFile.path,
        );

        expect(await sctvFile.exists(), isFalse);
        expect(await dcimFile.exists(), isTrue);
        await adapter.dispose();
      },
    );

    test(
      'iOS ensureNotificationPermission is a safe no-op without touching FileDownloader',
      () async {
        final adapter = BackgroundDownloaderAdapter(
          platform: TargetPlatform.iOS,
        );
        await adapter.ensureNotificationPermission();
        await adapter.ensureNotificationPermission();
        await adapter.dispose();
      },
    );
  });

  group('Notification permission and cross-restart resume recovery', () {
    test(
      'requests notification permission once on first valid enqueue and ignores failures',
      () async {
        fakeEngine.throwOnNotificationPermission = true;

        // Invalid request must not consume the one-shot permission prompt.
        await expectLater(
          repository.enqueue(
            _buildRequest(
              contentId: 'invalid-before-perm',
              videoUrl: 'https://evil.example.com/blocked.mp4',
              standardVideoUrl: null,
            ),
          ),
          throwsA(isA<MalformedFailure>()),
        );
        expect(fakeEngine.notificationPermissionCalls, 0);

        // First valid enqueue invokes permission request; thrown error must not block enqueue.
        await repository.enqueue(_buildRequest(contentId: 'perm-1'));
        expect(fakeEngine.notificationPermissionCalls, 1);
        expect(fakeEngine.enqueuedTasks, hasLength(1));

        // Subsequent enqueues reuse the session guard and do not re-prompt.
        await repository.enqueue(_buildRequest(contentId: 'perm-2'));
        expect(fakeEngine.notificationPermissionCalls, 1);
        expect(fakeEngine.enqueuedTasks, hasLength(2));
      },
    );

    test(
      'recovers prior-session paused engine task ID on hydrate and attempts Range resume before fresh enqueue',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter()
          ..pausedEngineTaskIdByContentId['paused-ok'] = 'paused-ok#prev_1'
          ..pausedEngineTaskIdByContentId['paused-expired'] =
              'paused-expired#prev_2';
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
          nowMs: () => clockMs,
        );
        repository = DownloadRepository(manager: manager);

        for (final id in <String>['paused-ok', 'paused-expired']) {
          await database.downloadTaskDao.upsert(
            DownloadTaskRecord(
              contentId: id,
              programmeId: '1916834567890123456',
              programmeName: '四川新闻联播',
              dateId: '1916834567890123999',
              broadcastDate: '2026-12-25',
              title: '跨重启暂停-$id',
              coverUrl: null,
              sourceUrl: 'https://fscgc.scgchc.com/sctv/$id.mp4',
              qualityLabel: '原画',
              sanitizedFilename: '2026-12-25_$id.mp4',
              status: DownloadStatus.paused,
              downloadedBytes: 512,
              totalBytes: 1024,
            ).toCompanion(),
          );
        }

        await repository.initialize();

        // Valid prior-session resume data triggers engine.resume instead of enqueue.
        await repository.resume('paused-ok');
        expect(fakeEngine.resumedIds, equals(<String>['paused-ok#prev_1']));
        expect(fakeEngine.enqueuedTasks, isEmpty);

        // Expired resume data falls back cleanly to a fresh enqueue.
        fakeEngine.resumeShouldFail = true;
        await repository.resume('paused-expired');
        expect(
          fakeEngine.resumedIds,
          equals(<String>['paused-ok#prev_1', 'paused-expired#prev_2']),
        );
        expect(fakeEngine.enqueuedTasks, hasLength(1));
        expect(
          _contentIdOf(fakeEngine.enqueuedTasks.single.taskId),
          'paused-expired',
        );
      },
    );

    test(
      'reconciles orphaned prior-session downloading rows to failed and promotes queued tasks',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter()
          ..activeEngineTaskIds.add('still-live#prev_7');
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
          nowMs: () => clockMs,
        );
        repository = DownloadRepository(manager: manager);

        await database.downloadTaskDao.upsert(
          const DownloadTaskRecord(
            contentId: 'orphaned-1',
            programmeId: '1916834567890123456',
            programmeName: '四川新闻联播',
            dateId: '1916834567890123999',
            broadcastDate: '2026-12-25',
            title: '崩溃遗留任务',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/sctv/orphan.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-25_崩溃遗留任务.mp4',
            status: DownloadStatus.downloading,
          ).toCompanion(),
        );
        await database.downloadTaskDao.upsert(
          const DownloadTaskRecord(
            contentId: 'still-live',
            programmeId: '1916834567890123456',
            programmeName: '四川新闻联播',
            dateId: '1916834567890123999',
            broadcastDate: '2026-12-25',
            title: '仍在下载任务',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/sctv/live.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-25_仍在下载任务.mp4',
            status: DownloadStatus.downloading,
          ).toCompanion(),
        );
        await database.downloadTaskDao.upsert(
          const DownloadTaskRecord(
            contentId: 'queued-waiting',
            programmeId: '1916834567890123456',
            programmeName: '四川新闻联播',
            dateId: '1916834567890123999',
            broadcastDate: '2026-12-25',
            title: '排队等待任务',
            coverUrl: null,
            sourceUrl: 'https://fscgc.scgchc.com/sctv/queued.mp4',
            qualityLabel: '原画',
            sanitizedFilename: '2026-12-25_排队等待任务.mp4',
            status: DownloadStatus.queued,
          ).toCompanion(),
        );

        await repository.initialize();
        await pumpEventQueue();

        final orphanRow = await database.downloadTaskDao.getByContentId(
          'orphaned-1',
        );
        expect(orphanRow?.status, DownloadStatus.failed);
        expect(orphanRow?.errorMessage, '下载已中断，请点击重试');

        final liveRow = await database.downloadTaskDao.getByContentId(
          'still-live',
        );
        expect(liveRow?.status, DownloadStatus.downloading);

        // Freed slot from orphaned-1 allowed queued-waiting to start immediately.
        final queuedRow = await database.downloadTaskDao.getByContentId(
          'queued-waiting',
        );
        expect(queuedRow?.status, DownloadStatus.downloading);
        expect(
          fakeEngine.enqueuedTasks.map((t) => _contentIdOf(t.taskId)),
          equals(<String>['queued-waiting']),
        );

        // Pausing still-live immediately targets its pinned prior-session engineTaskId.
        await repository.pause('still-live');
        expect(fakeEngine.pausedIds, equals(<String>['still-live#prev_7']));
      },
    );

    test(
      'auto-initializes engine on enqueue when initialize() was not called first',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter();
        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
          nowMs: () => clockMs,
        );
        repository = DownloadRepository(manager: manager);

        expect(fakeEngine.initialized, isFalse);
        await repository.enqueue(_buildRequest(contentId: 'lazy-init'));
        expect(fakeEngine.initialized, isTrue);

        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: fakeEngine.latestTaskIdFor('lazy-init'),
            status: DownloadEngineTaskStatus.completed,
          ),
        );
        await pumpEventQueue();

        expect(
          (await database.downloadTaskDao.getByContentId('lazy-init'))?.status,
          DownloadStatus.completed,
        );
      },
    );

    test(
      'BackgroundDownloaderAdapter delegates Android content:// existence via contentUriExists bridge',
      () async {
        final existingUris = <String>{
          'content://media/external/video/media/42',
        };
        final adapter = BackgroundDownloaderAdapter(
          platform: TargetPlatform.android,
          contentUriExists: (uri) async => existingUris.contains(uri),
        );
        addTearDown(adapter.dispose);

        expect(
          await adapter.fileExists(
            sharedStoragePath: 'content://media/external/video/media/42',
          ),
          isTrue,
        );
        expect(
          await adapter.fileExists(
            sharedStoragePath: 'content://media/external/video/media/999',
          ),
          isFalse,
        );
      },
    );

    test(
      'rapid pause then resume ignores delayed TaskStatus.paused echo from earlier pause',
      () async {
        await repository.initialize();
        await repository.enqueue(_buildRequest(contentId: 'rapid-toggle'));
        final taskId = fakeEngine.latestTaskIdFor('rapid-toggle');

        await repository.pause('rapid-toggle');
        await repository.resume('rapid-toggle');

        // Delayed OS callback from the earlier pause arrives after resume.
        fakeEngine.emitStatus(
          DownloadEngineStatusEvent(
            taskId: taskId,
            status: DownloadEngineTaskStatus.paused,
          ),
        );
        await pumpEventQueue();

        final row = await database.downloadTaskDao.getByContentId(
          'rapid-toggle',
        );
        expect(row?.status, DownloadStatus.downloading);
      },
    );

    test(
      'lazy enqueue without initialize() reconciles prior-session downloading orphans without deadlocking slots',
      () async {
        await repository.dispose();
        preferencesRepository.dispose();
        await database.close();

        final prefsStore = InMemoryPreferencesStore();
        database = SctvDatabase(NativeDatabase.memory());
        preferencesRepository = PreferencesRepository(prefsStore);
        fakeEngine = _FakeDownloadEngineAdapter();

        // Seed 2 orphaned downloading rows from a crashed previous session.
        for (final id in const <String>['orphan-a', 'orphan-b']) {
          await database.downloadTaskDao.upsert(
            DownloadTaskRecord(
              contentId: id,
              programmeId: 'p1',
              programmeName: '四川新闻联播',
              dateId: 'd1',
              broadcastDate: '2026-12-25',
              title: '旧任务 $id',
              coverUrl: null,
              sourceUrl: 'https://fscgc.scgchc.com/sctv/$id.mp4',
              qualityLabel: '原画',
              sanitizedFilename: '$id.mp4',
              status: DownloadStatus.downloading,
              createdAtEpochMs: 100,
              updatedAtEpochMs: 100,
            ).toCompanion(),
          );
        }

        manager = SctvDownloadManager(
          database: database,
          preferencesRepository: preferencesRepository,
          engine: fakeEngine,
          nowMs: () => clockMs,
        );
        repository = DownloadRepository(manager: manager);

        // Enqueue lazily without initialize(); orphans must be reconciled so
        // the new task starts immediately rather than staying stuck queued.
        await repository.enqueue(_buildRequest(contentId: 'fresh-task'));

        expect(
          (await database.downloadTaskDao.getByContentId('orphan-a'))?.status,
          DownloadStatus.failed,
        );
        expect(
          (await database.downloadTaskDao.getByContentId('fresh-task'))?.status,
          DownloadStatus.downloading,
        );
      },
    );
  });
}
