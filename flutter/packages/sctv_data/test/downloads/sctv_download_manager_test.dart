import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sctv_data/sctv_data.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Deterministic in-memory [DownloadEngineAdapter] for unit testing queue,
/// header injection, throttling, export, and external-deletion resilience.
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
  final Map<String, DownloadEngineTask> tasksById = <String, DownloadEngineTask>{};
  final Set<String> existingPaths = <String>{};

  bool initialized = false;
  bool disposed = false;
  bool useIosPaths = false;
  bool throwOnFileExists = false;
  bool throwOnExport = false;
  bool resumeShouldFail = false;

  @override
  Stream<DownloadEngineStatusEvent> get statusEvents => _statusController.stream;

  @override
  Stream<DownloadEngineProgressEvent> get progressEvents =>
      _progressController.stream;

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<bool> enqueue(DownloadEngineTask task) async {
    enqueuedTasks.add(task);
    tasksById[task.taskId] = task;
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
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    database = SctvDatabase(NativeDatabase.memory());
    preferencesRepository = PreferencesRepository(prefs);
    fakeEngine = _FakeDownloadEngineAdapter();
    manager = SctvDownloadManager(
      database: database,
      preferencesRepository: preferencesRepository,
      engine: fakeEngine,
      nowMs: () => clockMs,
    );
    repository = DownloadRepository(
      manager: manager,
      database: database,
    );
    await repository.initialize();
  });

  tearDown(() async {
    await repository.dispose();
    preferencesRepository.dispose();
    await database.close();
  });

  group('URL validation and request resolution', () {
    test('rejects untrusted URL with MalformedFailure without persisting or enqueueing', () async {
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
      expect(await database.downloadTaskDao.getByContentId('bad-url'), isNull);
    });

    test('rejects untrusted standardVideoUrl when standard quality is selected', () async {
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
    });

    test('attaches trusted Referer header, wifi-only flag, and sanitized filename', () async {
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
    });

    test('respects defaultDownloadQuality and falls back from standard to original when missing', () async {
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

      final fallbackRow =
          await database.downloadTaskDao.getByContentId('fallback-item');
      expect(fallbackRow?.toDomain().qualityLabel, '原画');
      expect(
        fallbackRow?.toDomain().sourceUrl,
        'https://fscgc.scgchc.com/sctv/hd-only.mp4',
      );
    });
  });

  group('Concurrency queue and lifecycle transitions', () {
    test('enforces max 2 concurrent active downloads and promotes queued tasks on completion', () async {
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

      expect(fakeEngine.enqueuedTasks.map((t) => t.taskId), <String>[
        'clip-1',
        'clip-2',
      ]);
      expect(
        (await database.downloadTaskDao.getByContentId('clip-1'))?.status,
        DownloadStatus.downloading.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('clip-2'))?.status,
        DownloadStatus.downloading.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('clip-3'))?.status,
        DownloadStatus.queued.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('clip-4'))?.status,
        DownloadStatus.queued.name,
      );

      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'clip-1',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      expect(fakeEngine.enqueuedTasks.map((t) => t.taskId), <String>[
        'clip-1',
        'clip-2',
        'clip-3',
      ]);
      expect(
        (await database.downloadTaskDao.getByContentId('clip-1'))?.status,
        DownloadStatus.completed.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('clip-3'))?.status,
        DownloadStatus.downloading.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('clip-4'))?.status,
        DownloadStatus.queued.name,
      );

      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'clip-2',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      expect(fakeEngine.enqueuedTasks.map((t) => t.taskId), <String>[
        'clip-1',
        'clip-2',
        'clip-3',
        'clip-4',
      ]);
      expect(activeCounts, containsAllInOrder(<int>[0, 4, 3, 2]));
      await countSub.cancel();
    });

    test('persists pause, resume, pauseAll, resumeAll, and cancel accurately to Drift', () async {
      await repository.enqueueBatch(<DownloadRequest>[
        _buildRequest(contentId: 'c1', title: '片段一'),
        _buildRequest(contentId: 'c2', title: '片段二'),
        _buildRequest(contentId: 'c3', title: '片段三'),
      ]);

      await repository.pause('c1');
      await pumpEventQueue();
      expect(
        (await database.downloadTaskDao.getByContentId('c1'))?.status,
        DownloadStatus.paused.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('c3'))?.status,
        DownloadStatus.downloading.name,
      );

      // Resuming c1 while c2 and c3 occupy both active slots queues c1 instead of exceeding 2.
      await repository.resume('c1');
      await pumpEventQueue();
      expect(
        (await database.downloadTaskDao.getByContentId('c1'))?.status,
        DownloadStatus.queued.name,
      );

      await repository.pauseAll();
      await pumpEventQueue();
      for (final id in <String>['c1', 'c2', 'c3']) {
        expect(
          (await database.downloadTaskDao.getByContentId(id))?.status,
          DownloadStatus.paused.name,
        );
      }

      await repository.resumeAll();
      await pumpEventQueue();
      final resumedStatuses = await Future.wait(
        <String>['c1', 'c2', 'c3'].map(
          (id) async => (await database.downloadTaskDao.getByContentId(id))?.status,
        ),
      );
      expect(
        resumedStatuses.where((s) => s == DownloadStatus.downloading.name).length,
        2,
      );
      expect(
        resumedStatuses.where((s) => s == DownloadStatus.queued.name).length,
        1,
      );

      await repository.cancel('c1');
      await pumpEventQueue();
      expect(
        (await database.downloadTaskDao.getByContentId('c1'))?.status,
        DownloadStatus.canceled.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('c2'))?.status,
        DownloadStatus.downloading.name,
      );
      expect(
        (await database.downloadTaskDao.getByContentId('c3'))?.status,
        DownloadStatus.downloading.name,
      );
    });

    test('streams live progress updates while throttling Drift writes to ~450 ms', () async {
      await repository.enqueue(_buildRequest(contentId: 'prog-1'));
      final latestSnapshots = <List<DownloadTaskRecord>>[];
      final sub = repository.watchAll().listen(latestSnapshots.add);
      await pumpEventQueue();

      clockMs = 10000;
      fakeEngine.emitProgress(
        const DownloadEngineProgressEvent(
          taskId: 'prog-1',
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
        const DownloadEngineProgressEvent(
          taskId: 'prog-1',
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
        (await database.downloadTaskDao.getByContentId('prog-1'))?.downloadedBytes,
        250,
      );

      // Past throttle window: Drift persists the newer snapshot.
      clockMs = 10500;
      fakeEngine.emitProgress(
        const DownloadEngineProgressEvent(
          taskId: 'prog-1',
          progress: 0.75,
          totalBytes: 1000,
          downloadedBytes: 750,
          speedBytesPerSec: 300000,
        ),
      );
      await pumpEventQueue();

      expect(
        (await database.downloadTaskDao.getByContentId('prog-1'))?.downloadedBytes,
        750,
      );
      await sub.cancel();
    });
  });

  group('Platform export and external deletion resilience', () {
    test('exports completed files to Android Movies/SCTV and iOS Documents/SCTV', () async {
      fakeEngine.useIosPaths = false;
      await repository.enqueue(
        _buildRequest(
          contentId: 'android-exp',
          title: '安卓新闻',
          broadcastDate: '2026-12-25',
        ),
      );
      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'android-exp',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      final androidRecord =
          await repository.getCompletedByContentId('android-exp');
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
        const DownloadEngineStatusEvent(
          taskId: 'ios-exp',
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
    });

    test('records localized failure when export throws and advances queued tasks', () async {
      fakeEngine.throwOnExport = true;
      await repository.enqueueBatch(<DownloadRequest>[
        _buildRequest(contentId: 'exp-fail-1'),
        _buildRequest(contentId: 'exp-fail-2'),
        _buildRequest(contentId: 'exp-fail-3'),
      ]);

      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'exp-fail-1',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      final failedRow =
          await database.downloadTaskDao.getByContentId('exp-fail-1');
      expect(failedRow?.status, DownloadStatus.failed.name);
      expect(failedRow?.errorMessage, '导出失败：存储空间不足');
      expect(
        (await database.downloadTaskDao.getByContentId('exp-fail-3'))?.status,
        DownloadStatus.downloading.name,
      );
    });

    test('verifyLocalFileExists detects externally deleted files safely and retry re-downloads cleanly', () async {
      await repository.enqueue(
        _buildRequest(
          contentId: 'ext-del',
          title: '离线回看',
          broadcastDate: '2026-12-25',
        ),
      );
      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'ext-del',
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
        DownloadStatus.downloading.name,
      );

      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'ext-del',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      final redownloaded = await repository.getCompletedByContentId('ext-del');
      expect(redownloaded, isNotNull);
      expect(await repository.verifyLocalFileExists(redownloaded!), isTrue);
    });

    test('delete removes Drift row and deletes local file only when requested', () async {
      await repository.enqueue(_buildRequest(contentId: 'del-keep'));
      await repository.enqueue(_buildRequest(contentId: 'del-wipe'));
      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'del-keep',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      fakeEngine.emitStatus(
        const DownloadEngineStatusEvent(
          taskId: 'del-wipe',
          status: DownloadEngineTaskStatus.completed,
        ),
      );
      await pumpEventQueue();

      await repository.delete('del-keep', deleteLocalFile: false);
      expect(await database.downloadTaskDao.getByContentId('del-keep'), isNull);
      expect(fakeEngine.deletedPaths, isEmpty);

      await repository.delete('del-wipe', deleteLocalFile: true);
      expect(await database.downloadTaskDao.getByContentId('del-wipe'), isNull);
      expect(fakeEngine.deletedPaths, hasLength(1));
    });
  });

  group('BackgroundDownloaderAdapter iOS file export', () {
    test('moves staging file into Documents/SCTV and suffixes duplicate filenames', () async {
      final tempRoot = await Directory.systemTemp.createTemp('sctv_dl_ios_test_');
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
      final task = const DownloadEngineTask(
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
    });
  });
}
