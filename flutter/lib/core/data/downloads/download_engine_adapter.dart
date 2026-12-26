import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sctv_mobile/core/model/model.dart';

/// Lifecycle states emitted by a [DownloadEngineAdapter].
enum DownloadEngineTaskStatus {
  /// Task is queued inside the underlying OS downloader.
  enqueued,

  /// Task is actively transferring bytes.
  running,

  /// Task is paused and may be resumed via HTTP `Range`.
  paused,

  /// Task finished transferring to staging storage and is ready for export.
  completed,

  /// Task failed due to network, HTTP, filesystem, or resume error.
  failed,

  /// Task was canceled by the user or system.
  canceled,
}

/// Immutable request dispatched from [SctvDownloadManager] to a [DownloadEngineAdapter].
final class DownloadEngineTask {
  /// Stable task identifier (matches `DownloadTaskRecord.contentId`).
  final String taskId;

  /// Validated upstream media URL (`scgchc.com` or `sctv-tf.com`).
  final String url;

  /// Sanitized `.mp4` filename produced by [sanitizeVideoFilename].
  final String filename;

  /// Request headers built strictly via `buildTrustedRefererHeaders`.
  final Map<String, String> headers;

  /// Whether execution must wait for Wi-Fi / unmetered connectivity.
  final bool requiresWiFi;

  /// Whether the underlying task supports HTTP `Range` pause/resume.
  final bool allowPause;

  /// Human-readable title displayed in native OS notifications.
  final String displayName;

  /// Creates an immutable [DownloadEngineTask].
  const DownloadEngineTask({
    required this.taskId,
    required this.url,
    required this.filename,
    required this.headers,
    required this.requiresWiFi,
    required this.allowPause,
    required this.displayName,
  });
}

/// Status transition emitted by a [DownloadEngineAdapter].
final class DownloadEngineStatusEvent {
  /// Identifier of the task whose state changed.
  final String taskId;

  /// Normalized lifecycle status.
  final DownloadEngineTaskStatus status;

  /// Localized failure detail when [status] is [DownloadEngineTaskStatus.failed].
  final String? errorMessage;

  /// Optional absolute staging file path when reported by the adapter.
  final String? stagingFilePath;

  /// Optional HTTP response code returned by upstream, when known.
  final int? responseStatusCode;

  /// Creates an immutable [DownloadEngineStatusEvent].
  const DownloadEngineStatusEvent({
    required this.taskId,
    required this.status,
    this.errorMessage,
    this.stagingFilePath,
    this.responseStatusCode,
  });
}

/// Byte transfer progress emitted by a [DownloadEngineAdapter].
final class DownloadEngineProgressEvent {
  /// Identifier of the active task.
  final String taskId;

  /// Fraction completed in `[0.0, 1.0]`, or a negative sentinel if non-numeric.
  final double progress;

  /// Expected total file size in bytes, or `-1` while unknown.
  final int totalBytes;

  /// Bytes transferred so far, or `-1` if the adapter did not compute an exact count.
  final int downloadedBytes;

  /// Instantaneous download throughput in bytes per second.
  final int speedBytesPerSec;

  /// Creates an immutable [DownloadEngineProgressEvent].
  const DownloadEngineProgressEvent({
    required this.taskId,
    required this.progress,
    required this.totalBytes,
    this.downloadedBytes = -1,
    this.speedBytesPerSec = 0,
  });
}

/// Paths produced after exporting a completed staging file to durable storage.
final class ExportedFileResult {
  /// App-readable path or URI used for zero-network offline playback.
  final String? localFilePath;

  /// User-visible storage path (`Movies/SCTV/...` on Android, `Documents/SCTV/...` on iOS).
  final String sharedStoragePath;

  /// Creates an immutable [ExportedFileResult].
  const ExportedFileResult({
    required this.localFilePath,
    required this.sharedStoragePath,
  });
}

/// Abstraction over `background_downloader` and local/shared file operations so
/// queue scheduling, export, and recovery logic stay 100% unit-testable.
abstract interface class DownloadEngineAdapter {
  /// Broadcast stream of normalized task lifecycle events.
  Stream<DownloadEngineStatusEvent> get statusEvents;

  /// Broadcast stream of live byte-transfer progress updates.
  Stream<DownloadEngineProgressEvent> get progressEvents;

  /// Initializes native callbacks, tracking, notifications, and background recovery.
  Future<void> initialize();

  /// Requests OS notification permission contextually before starting a
  /// user-initiated download, degrading silently if denied or unsupported.
  Future<void> ensureNotificationPermission();

  /// Looks up a recoverable prior-session paused engine task ID corresponding
  /// to [contentId], or returns `null` when no resumable record exists.
  Future<String?> findPausedEngineTaskId(String contentId);

  /// Returns the set of engine task IDs currently active (`enqueued`,
  /// `running`, or `waitingToRetry`) in the underlying OS downloader, or `null`
  /// if the engine cannot be queried safely.
  Future<Set<String>?> listActiveEngineTaskIds();

  /// Submits [task] to the underlying download engine.
  Future<bool> enqueue(DownloadEngineTask task);

  /// Requests pausing the active task matching [taskId].
  Future<bool> pause(String taskId);

  /// Requests resuming the paused task matching [taskId].
  Future<bool> resume(String taskId);

  /// Cancels the task matching [taskId] if active or paused.
  Future<bool> cancel(String taskId);

  /// Moves a finished staging file into platform-appropriate public storage.
  Future<ExportedFileResult> exportCompletedFile({
    required DownloadEngineTask task,
    String? stagingFilePath,
  });

  /// Checks whether the exported file at [localFilePath] or [sharedStoragePath]
  /// still exists on disk without throwing on permission or I/O errors.
  Future<bool> fileExists({String? localFilePath, String? sharedStoragePath});

  /// Deletes the exported file at [localFilePath] or [sharedStoragePath] if present.
  Future<void> deleteLocalFile({
    String? localFilePath,
    String? sharedStoragePath,
  });

  /// Releases callbacks and stream controllers owned by this adapter.
  Future<void> dispose();
}

/// Production [DownloadEngineAdapter] backed by [FileDownloader] from
/// `package:background_downloader`.
///
/// - Android downloads into app-private staging and exports completed MP4s via
///   `moveToSharedStorage(..., SharedStorage.video, directory: 'SCTV')` into
///   public `Movies/SCTV/<filename>` (`MediaStore`).
/// - iOS downloads into app-private staging and atomically moves completed MP4s
///   into `Documents/SCTV/<filename>` so they appear in Apple's Files app while
///   remaining directly playable offline.
class BackgroundDownloaderAdapter implements DownloadEngineAdapter {
  /// Dedicated `background_downloader` group isolating SCTV tasks from defaults.
  static const String downloadGroup = 'sctv_downloads';

  /// Subfolder under `applicationSupport` used while transfers are in flight.
  static const String stagingDirectory = 'downloads_staging';

  /// Export subfolder inside `Movies/` (Android) or `Documents/` (iOS).
  static const String exportDirectory = 'SCTV';

  static const MethodChannel _mediaStoreChannel = MethodChannel(
    'com.sctv.dl/media_store',
  );
  static const int _bytesPerDecimalMegabyte = 1000 * 1000;
  static const int _maxCollisionSuffixAttempts = 999;

  final TargetPlatform? _platformOverride;
  final Future<Directory> Function() _documentsDirectoryProvider;
  final Future<bool> Function(String contentUri) _contentUriExists;
  final Map<String, DownloadTask> _tasksById = <String, DownloadTask>{};
  final StreamController<DownloadEngineStatusEvent> _statusController =
      StreamController<DownloadEngineStatusEvent>.broadcast();
  final StreamController<DownloadEngineProgressEvent> _progressController =
      StreamController<DownloadEngineProgressEvent>.broadcast();

  FileDownloader? _downloader;
  bool _initialized = false;
  bool _notificationPermissionRequested = false;

  /// Creates a [BackgroundDownloaderAdapter].
  ///
  /// [downloader], [platform], [documentsDirectoryProvider], and
  /// [contentUriExists] are injectable for deterministic testing without
  /// invoking platform channels.
  BackgroundDownloaderAdapter({
    FileDownloader? downloader,
    TargetPlatform? platform,
    Future<Directory> Function()? documentsDirectoryProvider,
    Future<bool> Function(String contentUri)? contentUriExists,
  }) : _downloader = downloader,
       _platformOverride = platform,
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
       _contentUriExists = contentUriExists ?? _defaultContentUriExists;

  TargetPlatform get _platform => _platformOverride ?? defaultTargetPlatform;

  FileDownloader get _requireDownloader => _downloader ??= FileDownloader();

  @override
  Stream<DownloadEngineStatusEvent> get statusEvents =>
      _statusController.stream;

  @override
  Stream<DownloadEngineProgressEvent> get progressEvents =>
      _progressController.stream;

  @override
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    final downloader = _requireDownloader;
    await downloader.configure(
      globalConfig: (Config.requestTimeout, sctvReceiveTimeout),
      // background_downloader's Config.runInForeground accepts only
      // Config.always, Config.never, or a bool (passing Config.whenAble
      // throws an AssertionError and aborts callback registration).
      androidConfig: (Config.runInForeground, Config.always),
    );

    downloader.configureNotificationForGroup(
      downloadGroup,
      running: const TaskNotification('正在下载', '{displayName} · {progress}'),
      complete: const TaskNotification('下载完成', '{displayName}'),
      error: const TaskNotification('下载失败', '{displayName}'),
      paused: const TaskNotification('下载已暂停', '{displayName}'),
      canceled: const TaskNotification('下载已取消', '{displayName}'),
      progressBar: true,
    );

    downloader.registerCallbacks(
      group: downloadGroup,
      taskStatusCallback: _onStatusUpdate,
      taskProgressCallback: _onProgressUpdate,
    );

    // Track only our group without auto-rescheduling killed tasks so the
    // manager's max-2 concurrency queue remains the single source of truth.
    await downloader.trackTasksInGroup(
      downloadGroup,
      markDownloadedComplete: true,
    );
    await downloader.resumeFromBackground();
    _initialized = true;
  }

  @override
  Future<void> ensureNotificationPermission() async {
    if (_platform != TargetPlatform.android ||
        _notificationPermissionRequested) {
      return;
    }
    // Flip the guard before awaiting so concurrent enqueues cannot fire
    // overlapping Android permission prompts.
    _notificationPermissionRequested = true;
    try {
      await _requireDownloader.permissions.request(
        PermissionType.notifications,
      );
    } catch (_) {
      // Denial or platform error must never block downloads; transfers proceed
      // cleanly without OS progress notifications.
    }
  }

  @override
  Future<String?> findPausedEngineTaskId(String contentId) async {
    try {
      final records = await _requireDownloader.database.allRecords(
        group: downloadGroup,
      );
      TaskRecord? newestMatch;
      for (final record in records) {
        if (record.status != TaskStatus.paused) {
          continue;
        }
        final taskId = record.taskId;
        final matches = taskId == contentId || taskId.startsWith('$contentId#');
        if (!matches) {
          continue;
        }
        if (newestMatch == null ||
            record.task.creationTime.isAfter(newestMatch.task.creationTime)) {
          newestMatch = record;
        }
      }
      if (newestMatch == null) {
        return null;
      }
      final task = newestMatch.task;
      if (task is DownloadTask) {
        _tasksById[newestMatch.taskId] = task;
      }
      return newestMatch.taskId;
    } catch (_) {
      // Degrade cleanly to a fresh enqueue when prior-session DB lookup fails.
      return null;
    }
  }

  @override
  Future<Set<String>?> listActiveEngineTaskIds() async {
    try {
      final tasks = await _requireDownloader.allTasks(
        group: downloadGroup,
        includeTasksWaitingToRetry: true,
      );
      final activeIds = <String>{};
      for (final task in tasks) {
        activeIds.add(task.taskId);
        if (task is DownloadTask) {
          _tasksById[task.taskId] = task;
        }
      }
      return activeIds;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> enqueue(DownloadEngineTask task) async {
    final downloadTask = _buildDownloadTask(task);
    _tasksById[task.taskId] = downloadTask;
    return _requireDownloader.enqueue(downloadTask);
  }

  @override
  Future<bool> pause(String taskId) async {
    final task = await _resolveTask(taskId);
    if (task == null) {
      return false;
    }
    return _requireDownloader.pause(task);
  }

  @override
  Future<bool> resume(String taskId) async {
    final task = await _resolveTask(taskId);
    if (task == null) {
      return false;
    }
    return _requireDownloader.resume(task);
  }

  @override
  Future<bool> cancel(String taskId) async {
    _tasksById.remove(taskId);
    return _requireDownloader.cancelTaskWithId(taskId);
  }

  @override
  Future<ExportedFileResult> exportCompletedFile({
    required DownloadEngineTask task,
    String? stagingFilePath,
  }) async {
    if (_platform == TargetPlatform.android) {
      return _exportOnAndroid(task: task, stagingFilePath: stagingFilePath);
    }
    return _exportOnIos(task: task, stagingFilePath: stagingFilePath);
  }

  @override
  Future<bool> fileExists({
    String? localFilePath,
    String? sharedStoragePath,
  }) async {
    for (final rawPath in <String?>[localFilePath, sharedStoragePath]) {
      if (rawPath == null || rawPath.trim().isEmpty) {
        continue;
      }
      if (await _singlePathExists(rawPath)) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> deleteLocalFile({
    String? localFilePath,
    String? sharedStoragePath,
  }) async {
    final uniquePaths = <String>{
      if (localFilePath != null && localFilePath.trim().isNotEmpty)
        localFilePath,
      if (sharedStoragePath != null && sharedStoragePath.trim().isNotEmpty)
        sharedStoragePath,
    };

    for (final rawPath in uniquePaths) {
      await _deleteSinglePath(rawPath);
    }
  }

  @override
  Future<void> dispose() async {
    if (_initialized) {
      _downloader?.unregisterCallbacks(group: downloadGroup);
      _initialized = false;
    }
    _tasksById.clear();
    if (!_statusController.isClosed) {
      await _statusController.close();
    }
    if (!_progressController.isClosed) {
      await _progressController.close();
    }
  }

  DownloadTask _buildDownloadTask(DownloadEngineTask task) {
    return DownloadTask(
      taskId: task.taskId,
      url: task.url,
      filename: task.filename,
      headers: task.headers,
      directory: stagingDirectory,
      baseDirectory: BaseDirectory.applicationSupport,
      group: downloadGroup,
      updates: Updates.statusAndProgress,
      requiresWiFi: task.requiresWiFi,
      allowPause: task.allowPause,
      displayName: task.displayName,
    );
  }

  Future<Task?> _resolveTask(String taskId) async {
    final cached = _tasksById[taskId];
    if (cached != null) {
      return cached;
    }
    final downloader = _requireDownloader;
    final activeTask = await downloader.taskForId(taskId);
    if (activeTask != null) {
      return activeTask;
    }
    final record = await downloader.database.recordForId(taskId);
    return record?.task;
  }

  Future<ExportedFileResult> _exportOnAndroid({
    required DownloadEngineTask task,
    String? stagingFilePath,
  }) async {
    final downloadTask = _tasksById[task.taskId] ?? _buildDownloadTask(task);
    final downloader = _requireDownloader;
    final sharedPath = stagingFilePath != null && stagingFilePath.isNotEmpty
        ? await downloader.moveFileToSharedStorage(
            stagingFilePath,
            SharedStorage.video,
            directory: exportDirectory,
            mimeType: 'video/mp4',
          )
        : await downloader.moveToSharedStorage(
            downloadTask,
            SharedStorage.video,
            directory: exportDirectory,
            mimeType: 'video/mp4',
          );

    if (sharedPath == null || sharedPath.isEmpty) {
      throw const StorageFailure(message: '无法导出视频到 Movies/SCTV 目录');
    }

    // moveToSharedStorage removes the staging file on success; guard cleanup
    // strictly for defensive parity if a custom staging path remained.
    if (stagingFilePath != null &&
        stagingFilePath.isNotEmpty &&
        stagingFilePath != sharedPath) {
      await _deleteFileQuietly(stagingFilePath);
    }
    _tasksById.remove(task.taskId);

    return ExportedFileResult(
      localFilePath: sharedPath,
      sharedStoragePath: sharedPath,
    );
  }

  Future<ExportedFileResult> _exportOnIos({
    required DownloadEngineTask task,
    String? stagingFilePath,
  }) async {
    final resolvedStaging =
        stagingFilePath != null && stagingFilePath.isNotEmpty
        ? stagingFilePath
        : await (_tasksById[task.taskId] ?? _buildDownloadTask(task))
              .filePath();

    final stagingFile = File(resolvedStaging);
    if (!await stagingFile.exists()) {
      throw const StorageFailure(message: '下载临时文件不存在，请重试');
    }

    final documentsDir = await _documentsDirectoryProvider();
    final targetDir = Directory(p.join(documentsDir.path, exportDirectory));
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final destinationPath = await _resolveUniqueDestination(
      targetDir,
      task.filename,
    );
    await _moveFileAtomically(stagingFile, destinationPath);
    _tasksById.remove(task.taskId);

    return ExportedFileResult(
      localFilePath: destinationPath,
      sharedStoragePath: destinationPath,
    );
  }

  Future<void> _moveFileAtomically(File source, String destinationPath) async {
    try {
      await source.rename(destinationPath);
    } on FileSystemException {
      // Cross-volume moves cannot rename directly; fall back to copy + delete.
      await source.copy(destinationPath);
      await _deleteFileQuietly(source.path);
    }
  }

  Future<String> _resolveUniqueDestination(
    Directory targetDir,
    String filename,
  ) async {
    var candidate = p.join(targetDir.path, filename);
    if (!await File(candidate).exists()) {
      return candidate;
    }

    final extension = p.extension(filename);
    final stem = p.basenameWithoutExtension(filename);

    for (var attempt = 1; attempt <= _maxCollisionSuffixAttempts; attempt++) {
      final suffixedName = _appendCollisionSuffix(
        stem: stem,
        extension: extension,
        attempt: attempt,
      );
      candidate = p.join(targetDir.path, suffixedName);
      if (!await File(candidate).exists()) {
        return candidate;
      }
    }

    throw const StorageFailure(message: '目标目录存在过多同名视频文件');
  }

  String _appendCollisionSuffix({
    required String stem,
    required String extension,
    required int attempt,
  }) {
    final suffix = ' ($attempt)$extension';
    final maxStemBytes = sctvMaxFilenameUtf8Bytes - utf8.encode(suffix).length;
    final boundedStem = clampToUtf8Bytes(stem, maxStemBytes);
    return '$boundedStem$suffix';
  }

  Future<bool> _singlePathExists(String rawPath) async {
    try {
      if (rawPath.startsWith('content://')) {
        return await _contentUriExists(rawPath);
      }
      final filePath = _normalizeFilePath(rawPath);
      if (filePath == null) {
        return false;
      }
      return await File(filePath).exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteSinglePath(String rawPath) async {
    try {
      if (rawPath.startsWith('content://')) {
        final uri = Uri.tryParse(rawPath);
        if (uri != null) {
          await _requireDownloader.uri.deleteFile(uri);
        }
        return;
      }

      final filePath = _normalizeFilePath(rawPath);
      if (filePath == null) {
        return;
      }

      // Delete only the exact filesystem path returned by moveToSharedStorage
      // (or iOS Documents/SCTV export). Avoid background_downloader's
      // pathInSharedStorage lookup on Android because it queries MediaStore by
      // DISPLAY_NAME alone without filtering RELATIVE_PATH, which could match
      // an unrelated video with the same filename in DCIM/ or Download/.
      await _deleteFileQuietly(filePath);
    } catch (_) {
      // Deleting an already-removed file must degrade gracefully without throwing.
    }
  }

  Future<void> _deleteFileQuietly(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore missing files or transient deletion failures during cleanup.
    }
  }

  String? _normalizeFilePath(String rawPath) {
    if (rawPath.startsWith('file://')) {
      final uri = Uri.tryParse(rawPath);
      if (uri == null) {
        return null;
      }
      return uri.toFilePath();
    }
    return rawPath;
  }

  void _onStatusUpdate(TaskStatusUpdate update) {
    if (_statusController.isClosed) {
      return;
    }
    final task = update.task;
    if (task is DownloadTask) {
      _tasksById[task.taskId] = task;
    }

    final mappedStatus = _mapTaskStatus(update.status);
    final errorMessage = switch (update.status) {
      TaskStatus.notFound => '视频链接已失效（404）',
      TaskStatus.failed => _formatTaskException(update.exception),
      _ => null,
    };

    _statusController.add(
      DownloadEngineStatusEvent(
        taskId: task.taskId,
        status: mappedStatus,
        errorMessage: errorMessage,
        responseStatusCode: update.responseStatusCode,
      ),
    );
  }

  void _onProgressUpdate(TaskProgressUpdate update) {
    if (_progressController.isClosed ||
        !update.progress.isFinite ||
        update.progress < 0) {
      return;
    }

    final clampedProgress = update.progress.clamp(0.0, 1.0);
    final totalBytes = update.expectedFileSize >= 0
        ? update.expectedFileSize
        : -1;
    final downloadedBytes = totalBytes > 0
        ? (clampedProgress * totalBytes).round()
        : -1;
    final speedBytesPerSec = update.networkSpeed >= 0
        ? (update.networkSpeed * _bytesPerDecimalMegabyte).round()
        : 0;

    _progressController.add(
      DownloadEngineProgressEvent(
        taskId: update.task.taskId,
        progress: clampedProgress,
        totalBytes: totalBytes,
        downloadedBytes: downloadedBytes,
        speedBytesPerSec: speedBytesPerSec,
      ),
    );
  }

  DownloadEngineTaskStatus _mapTaskStatus(TaskStatus status) {
    return switch (status) {
      TaskStatus.enqueued => DownloadEngineTaskStatus.enqueued,
      TaskStatus.running ||
      TaskStatus.waitingToRetry => DownloadEngineTaskStatus.running,
      TaskStatus.paused => DownloadEngineTaskStatus.paused,
      TaskStatus.complete => DownloadEngineTaskStatus.completed,
      TaskStatus.notFound ||
      TaskStatus.failed => DownloadEngineTaskStatus.failed,
      TaskStatus.canceled => DownloadEngineTaskStatus.canceled,
    };
  }

  String _formatTaskException(TaskException? exception) {
    return switch (exception) {
      TaskHttpException(:final httpResponseCode) when httpResponseCode > 0 =>
        '下载失败（HTTP $httpResponseCode）',
      TaskConnectionException() => '网络连接中断，请检查网络后重试',
      TaskFileSystemException() => '本地存储空间不足或无法写入',
      TaskResumeException() => '断点续传失败，请重新下载',
      TaskUrlException() => '视频下载地址无效',
      _ => '下载失败，请重试',
    };
  }

  static Future<bool> _defaultContentUriExists(String contentUri) async {
    try {
      final exists = await _mediaStoreChannel.invokeMethod<bool>(
        'contentUriExists',
        <String, Object>{'uri': contentUri},
      );
      return exists ?? false;
    } catch (_) {
      return false;
    }
  }
}
