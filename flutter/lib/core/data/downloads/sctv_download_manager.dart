import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:sctv_mobile/core/model/model.dart';

import '../database/sctv_database.dart';
import '../network/sctv_http_client.dart';
import '../preferences/preferences_repository.dart';
import 'download_engine_adapter.dart';

/// Input payload describing a single offline MP4 download request.
final class DownloadRequest {
  /// Identifier of the clip or episode (primary key in `download_tasks`).
  final String contentId;

  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme.
  final String programmeName;

  /// Identifier of the broadcast edition containing this clip.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Display title of the video.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Primary (original-quality) MP4 stream URL, or `null` when unavailable.
  final String? videoUrl;

  /// Optional standard-definition MP4 stream URL, or `null` when unavailable.
  final String? standardVideoUrl;

  /// Optional explicit quality override; defaults to
  /// [PreferencesRepository.current.defaultDownloadQuality] when `null`.
  final DownloadQuality? preferredQuality;

  /// Creates an immutable [DownloadRequest].
  const DownloadRequest({
    required this.contentId,
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.title,
    required this.coverUrl,
    required this.videoUrl,
    this.standardVideoUrl,
    this.preferredQuality,
  });
}

/// Queue coordinator enforcing max concurrency, trusted-host `Referer` headers,
/// throttled progress persistence, platform export, and Drift durability.
class SctvDownloadManager {
  /// Maximum number of active downloading tasks allowed simultaneously.
  static const int maxConcurrentDownloads = 2;

  /// Minimum interval between intermediate SQLite progress writes per task.
  static const Duration defaultProgressPersistInterval = Duration(
    milliseconds: 450,
  );

  /// Minimum interval between progress-driven stream snapshot broadcasts.
  ///
  /// Lifecycle status transitions (`queued`, `downloading`, `paused`,
  /// `completed`, `failed`, `canceled`) bypass this throttle and emit
  /// immediately so controls stay responsive.
  static const Duration defaultProgressEmitInterval = Duration(
    milliseconds: 200,
  );

  static const String _originalQualityLabel = '原画';
  static const String _standardQualityLabel = '标清';
  static const String _untrustedUrlMessage = '视频下载地址无效或不受信任';
  static const String _enqueueFailedMessage = '无法启动下载任务，请重试';
  static const String _interruptedDownloadMessage = '下载已中断，请点击重试';

  static final RegExp _attemptTaskIdPattern = RegExp(r'^(.+)#[A-Za-z0-9_-]+$');

  static const int _maxSupersededEntries = 256;

  final SctvDatabase _database;
  final PreferencesRepository _preferencesRepository;
  final DownloadEngineAdapter _engine;
  final int Function() _nowMs;
  final Duration _progressPersistInterval;
  final Duration _progressEmitInterval;
  final String _sessionNonce = _createSessionNonce();

  final Map<String, DownloadTaskRecord> _tasks = <String, DownloadTaskRecord>{};
  final Map<String, int> _lastProgressPersistMs = <String, int>{};
  final Map<String, String> _activeEngineTaskIdByContentId = <String, String>{};
  final Map<String, String> _contentIdByEngineTaskId = <String, String>{};
  final LinkedHashSet<String> _supersededEngineTaskIds =
      LinkedHashSet<String>();
  final Map<String, int> _expectedPauseAckCount = <String, int>{};
  final Set<String> _activeIds = <String>{};
  final Set<String> _hydratedDownloadingIds = <String>{};
  final Set<String> _pausedInEngineIds = <String>{};
  final Set<String> _exportingEngineTaskIds = <String>{};
  final List<String> _pendingQueue = <String>[];
  final StreamController<List<DownloadTaskRecord>> _tasksController =
      StreamController<List<DownloadTaskRecord>>.broadcast();

  StreamSubscription<DownloadEngineStatusEvent>? _statusSubscription;
  StreamSubscription<DownloadEngineProgressEvent>? _progressSubscription;
  Timer? _pendingProgressEmitTimer;
  int? _lastProgressEmitMs;
  Future<void> _serialOp = Future<void>.value();
  int _attemptSequence = 0;
  bool _hydrated = false;
  bool _reconciled = false;
  bool _engineInitialized = false;
  bool _notificationPermissionEnsured = false;
  bool _disposed = false;

  /// Creates an [SctvDownloadManager].
  ///
  /// Inject [nowMs], [progressPersistInterval], and [progressEmitInterval] in
  /// tests to control persistence and broadcast throttling deterministically.
  SctvDownloadManager({
    required SctvDatabase database,
    required PreferencesRepository preferencesRepository,
    required DownloadEngineAdapter engine,
    int Function()? nowMs,
    Duration progressPersistInterval = defaultProgressPersistInterval,
    Duration progressEmitInterval = defaultProgressEmitInterval,
  }) : _database = database,
       _preferencesRepository = preferencesRepository,
       _engine = engine,
       _nowMs = nowMs ?? _systemNowMs,
       _progressPersistInterval = progressPersistInterval,
       _progressEmitInterval = progressEmitInterval;

  /// Initializes the underlying engine, hydrates persisted rows from Drift,
  /// subscribes to live updates, and drains eligible queued tasks.
  ///
  /// Event subscriptions are attached *before* [DownloadEngineAdapter.initialize]
  /// so updates replayed during startup (`trackTasksInGroup` /
  /// `resumeFromBackground`) queue behind initialization's lock instead of
  /// being dropped on the broadcast streams.
  Future<void> initialize() async {
    await _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureEngineInitializedLocked();
      await _ensureHydratedLocked(deferReconcile: true);
      _emitSnapshot();
    });
    // Reconcile prior-session downloading rows in a follow-up serialized turn
    // so status updates replayed during `_engine.initialize()` are applied
    // first before checking whether any hydrated `downloading` row is orphaned.
    await _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _reconcileOrphanedDownloadingTasksLocked();
      await _drainQueueLocked();
      _emitSnapshot();
    });
  }

  /// Returns the completed [DownloadTaskRecord] for [contentId] from the
  /// hydrated manager state, or `null` if no completed task exists.
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) {
    return _runSerialized(() async {
      if (_disposed) {
        return null;
      }
      await _ensureHydratedLocked();
      final record = _tasks[contentId];
      if (record == null || record.status != DownloadStatus.completed) {
        return null;
      }
      return record;
    });
  }

  Future<void> _ensureEngineInitializedLocked() async {
    if (_engineInitialized || _disposed) {
      return;
    }
    final statusSub = _engine.statusEvents.listen(_onStatusEvent);
    final progressSub = _engine.progressEvents.listen(_onProgressEvent);
    try {
      await _engine.initialize();
    } catch (_) {
      await statusSub.cancel();
      await progressSub.cancel();
      rethrow;
    }
    _statusSubscription = statusSub;
    _progressSubscription = progressSub;
    _engineInitialized = true;
  }

  /// Broadcast stream of all download task records ordered most-recently-updated
  /// first (`updatedAtEpochMs DESC`, tie-broken by `contentId ASC`).
  ///
  /// Emits smooth in-memory progress updates while durable lifecycle transitions
  /// and throttled progress snapshots persist to Drift.
  Stream<List<DownloadTaskRecord>> watchAll() {
    return Stream<List<DownloadTaskRecord>>.multi((controller) {
      if (_disposed) {
        unawaited(controller.close());
        return;
      }
      if (_hydrated) {
        controller.add(_sortedTasks());
      } else {
        unawaited(_hydrateAndEmit());
      }
      final subscription = _tasksController.stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  /// Streams the count of active (`queued + downloading`) tasks, omitting
  /// unchanged emissions.
  Stream<int> watchActiveCount() {
    return watchAll()
        .map(
          (tasks) => tasks
              .where(
                (task) =>
                    task.status == DownloadStatus.queued ||
                    task.status == DownloadStatus.downloading,
              )
              .length,
        )
        .distinct();
  }

  /// Validates and enqueues a single [request].
  ///
  /// Throws [MalformedFailure] if `contentId` is blank or the selected media URL
  /// fails [isTrustedMediaUrl].
  Future<void> enqueue(DownloadRequest request) {
    return enqueueBatch(<DownloadRequest>[request]);
  }

  /// Validates all [requests] atomically, persists eligible items as `queued`,
  /// and starts up to [maxConcurrentDownloads] immediately.
  Future<void> enqueueBatch(List<DownloadRequest> requests) async {
    if (requests.isEmpty) {
      return;
    }

    final preferredDefault =
        _preferencesRepository.current.defaultDownloadQuality;
    final resolved = <_ResolvedRequest>[
      for (final request in requests)
        _resolveAndValidate(request, preferredDefault),
    ];

    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureEngineInitializedLocked();
      await _ensureHydratedLocked();
      var changed = false;

      for (final item in resolved) {
        final existing = _tasks[item.request.contentId];
        if (existing != null) {
          if (existing.status == DownloadStatus.queued ||
              existing.status == DownloadStatus.downloading ||
              existing.status == DownloadStatus.paused) {
            continue;
          }
          if (existing.status == DownloadStatus.completed &&
              await _safeFileExists(existing)) {
            continue;
          }
        }

        final now = _nowMs();
        final record = DownloadTaskRecord(
          contentId: item.request.contentId,
          programmeId: item.request.programmeId,
          programmeName: item.request.programmeName,
          dateId: item.request.dateId,
          broadcastDate: item.request.broadcastDate,
          title: item.request.title,
          coverUrl: item.request.coverUrl,
          sourceUrl: item.sourceUrl,
          qualityLabel: item.qualityLabel,
          sanitizedFilename: sanitizeVideoFilename(
            title: item.request.title,
            date: item.request.broadcastDate,
          ),
          status: DownloadStatus.queued,
          downloadedBytes: 0,
          totalBytes: -1,
          speedBytesPerSec: 0,
          localFilePath: null,
          sharedStoragePath: null,
          errorMessage: null,
          createdAtEpochMs: existing?.createdAtEpochMs ?? now,
          updatedAtEpochMs: now,
        );

        _supersedeCurrentAttemptLocked(record.contentId);
        _pausedInEngineIds.remove(record.contentId);
        _lastProgressPersistMs.remove(record.contentId);
        _tasks[record.contentId] = record;
        if (!_pendingQueue.contains(record.contentId)) {
          _pendingQueue.add(record.contentId);
        }
        await _persistLocked(record);
        changed = true;
      }

      if (changed) {
        _emitSnapshot();
        await _ensureNotificationPermissionOnceLocked();
        await _drainQueueLocked();
      }
    });
  }

  /// Pauses a `queued` or `downloading` task and promotes the next queued task
  /// when an active slot opens.
  Future<void> pause(String contentId) {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureHydratedLocked();
      final changed = await _pauseOneLocked(contentId);
      if (changed) {
        _emitSnapshot();
        await _drainQueueLocked();
      }
    });
  }

  /// Resumes a `paused` task, or queues it if [maxConcurrentDownloads] slots
  /// are already occupied.
  Future<void> resume(String contentId) {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureEngineInitializedLocked();
      await _ensureHydratedLocked();
      final record = _tasks[contentId];
      if (record == null || record.status != DownloadStatus.paused) {
        return;
      }

      final queued = record.copyWith(
        status: DownloadStatus.queued,
        speedBytesPerSec: 0,
        errorMessage: null,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = queued;
      if (!_pendingQueue.contains(contentId)) {
        _pendingQueue.add(contentId);
      }
      await _persistLocked(queued);
      _emitSnapshot();
      await _ensureNotificationPermissionOnceLocked();
      await _drainQueueLocked();
    });
  }

  /// Pauses all `queued` and `downloading` tasks without promoting queued items.
  Future<void> pauseAll() {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureHydratedLocked();
      var changed = false;

      // Pause queued tasks first so pausing active slots never triggers promotion.
      final queuedIds = _tasks.values
          .where((task) => task.status == DownloadStatus.queued)
          .map((task) => task.contentId)
          .toList(growable: false);
      _pendingQueue.clear();
      for (final id in queuedIds) {
        if (await _pauseOneLocked(id)) {
          changed = true;
        }
      }

      final activeIds = _tasks.values
          .where((task) => task.status == DownloadStatus.downloading)
          .map((task) => task.contentId)
          .toList(growable: false);
      for (final id in activeIds) {
        if (await _pauseOneLocked(id)) {
          changed = true;
        }
      }

      if (changed) {
        _emitSnapshot();
      }
    });
  }

  /// Re-queues every `paused` task in creation order and starts up to
  /// [maxConcurrentDownloads] immediately.
  Future<void> resumeAll() {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureEngineInitializedLocked();
      await _ensureHydratedLocked();
      final pausedTasks =
          _tasks.values
              .where((task) => task.status == DownloadStatus.paused)
              .toList(growable: false)
            ..sort((a, b) {
              final byCreated = a.createdAtEpochMs.compareTo(
                b.createdAtEpochMs,
              );
              return byCreated != 0
                  ? byCreated
                  : a.contentId.compareTo(b.contentId);
            });

      if (pausedTasks.isEmpty) {
        return;
      }

      for (final record in pausedTasks) {
        final queued = record.copyWith(
          status: DownloadStatus.queued,
          speedBytesPerSec: 0,
          errorMessage: null,
          updatedAtEpochMs: _nowMs(),
        );
        _tasks[record.contentId] = queued;
        if (!_pendingQueue.contains(record.contentId)) {
          _pendingQueue.add(record.contentId);
        }
        await _persistLocked(queued);
      }

      _emitSnapshot();
      await _ensureNotificationPermissionOnceLocked();
      await _drainQueueLocked();
    });
  }

  /// Resets progress and storage paths for [contentId] and re-queues it from
  /// scratch (used for failed, canceled, or externally deleted completed items).
  ///
  /// Any prior engine attempt is canceled and superseded via generation token
  /// so late async `canceled` or progress callbacks cannot clobber the retry.
  Future<void> retry(String contentId) {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureEngineInitializedLocked();
      await _ensureHydratedLocked();
      final existing = _tasks[contentId];
      if (existing == null) {
        return;
      }
      if (!isTrustedMediaUrl(existing.sourceUrl)) {
        throw const MalformedFailure(message: _untrustedUrlMessage);
      }

      final wasPausedInEngine = _pausedInEngineIds.remove(contentId);
      final wasActive = _activeIds.remove(contentId);
      final previousEngineTaskId = _supersedeCurrentAttemptLocked(contentId);
      if (wasPausedInEngine ||
          wasActive ||
          existing.status == DownloadStatus.downloading ||
          existing.status == DownloadStatus.paused) {
        await _cancelEngineQuietly(previousEngineTaskId);
      }
      _pendingQueue.remove(contentId);
      _lastProgressPersistMs.remove(contentId);

      final reset = existing.copyWith(
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: -1,
        speedBytesPerSec: 0,
        localFilePath: null,
        sharedStoragePath: null,
        errorMessage: null,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = reset;
      _pendingQueue.add(contentId);
      await _persistLocked(reset);
      _emitSnapshot();
      await _ensureNotificationPermissionOnceLocked();
      await _drainQueueLocked();
    });
  }

  /// Cancels [contentId] and starts the next `queued` task if an active slot freed up.
  Future<void> cancel(String contentId) {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureHydratedLocked();
      final existing = _tasks[contentId];
      if (existing == null) {
        return;
      }

      _pendingQueue.remove(contentId);
      _pausedInEngineIds.remove(contentId);
      _lastProgressPersistMs.remove(contentId);
      final wasActive = _activeIds.remove(contentId);
      final previousEngineTaskId = _supersedeCurrentAttemptLocked(contentId);
      if (wasActive ||
          existing.status == DownloadStatus.downloading ||
          existing.status == DownloadStatus.paused) {
        await _cancelEngineQuietly(previousEngineTaskId);
      }

      if (_disposed) {
        return;
      }
      // Re-read after awaiting engine cancellation so fresh byte counters are preserved.
      final latest = _tasks[contentId];
      if (latest == null) {
        return;
      }

      final canceled = latest.copyWith(
        status: DownloadStatus.canceled,
        speedBytesPerSec: 0,
        errorMessage: null,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = canceled;
      await _persistLocked(canceled);
      _emitSnapshot();
      await _drainQueueLocked();
    });
  }

  /// Deletes [contentId] from Drift and optionally removes its exported local file.
  Future<void> delete(String contentId, {required bool deleteLocalFile}) {
    return _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureHydratedLocked();
      final existing = _tasks.remove(contentId);
      _pendingQueue.remove(contentId);
      _pausedInEngineIds.remove(contentId);
      _lastProgressPersistMs.remove(contentId);
      final wasActive = _activeIds.remove(contentId);
      final previousEngineTaskId = _supersedeCurrentAttemptLocked(contentId);

      if (wasActive ||
          existing?.status == DownloadStatus.downloading ||
          existing?.status == DownloadStatus.paused) {
        await _cancelEngineQuietly(previousEngineTaskId);
      }

      await _database.downloadTaskDao.deleteByContentId(contentId);

      if (deleteLocalFile && existing != null) {
        await _deleteLocalFileQuietly(existing);
      }

      _emitSnapshot();
      await _drainQueueLocked();
    });
  }

  /// Checks whether the exported file backing [task] exists without throwing.
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) async {
    if (task.status != DownloadStatus.completed) {
      return false;
    }
    return _safeFileExists(task);
  }

  /// Cancels stream subscriptions and disposes the engine adapter.
  Future<void> dispose() async {
    _disposed = true;
    _pendingProgressEmitTimer?.cancel();
    _pendingProgressEmitTimer = null;
    await _statusSubscription?.cancel();
    await _progressSubscription?.cancel();
    _statusSubscription = null;
    _progressSubscription = null;
    if (!_tasksController.isClosed) {
      await _tasksController.close();
    }
    await _engine.dispose();
  }

  Future<void> _hydrateAndEmit() async {
    await _runSerialized(() async {
      if (_disposed) {
        return;
      }
      await _ensureHydratedLocked();
      _emitSnapshot();
    });
  }

  Future<void> _ensureHydratedLocked({bool deferReconcile = false}) async {
    if (_hydrated) {
      if (!deferReconcile && !_reconciled) {
        await _reconcileOrphanedDownloadingTasksLocked();
      }
      return;
    }
    final rows = await _database.downloadTaskDao.watchAll().first;
    final queued = <DownloadTaskRecord>[];
    for (final row in rows) {
      final record = row.toDomain();
      _tasks[record.contentId] = record;
      if (record.status == DownloadStatus.downloading) {
        _activeIds.add(record.contentId);
        _hydratedDownloadingIds.add(record.contentId);
      } else if (record.status == DownloadStatus.queued) {
        queued.add(record);
      } else if (record.status == DownloadStatus.paused) {
        await _recoverPausedEngineTaskLocked(record.contentId);
      }
    }
    queued.sort((a, b) {
      final byCreated = a.createdAtEpochMs.compareTo(b.createdAtEpochMs);
      return byCreated != 0 ? byCreated : a.contentId.compareTo(b.contentId);
    });
    for (final item in queued) {
      if (!_pendingQueue.contains(item.contentId)) {
        _pendingQueue.add(item.contentId);
      }
    }
    _hydrated = true;

    // Reconcile immediately on lazy entry points (when initialize() was not
    // called first) so prior-session downloading rows cannot deadlock slots.
    if (!deferReconcile) {
      await _reconcileOrphanedDownloadingTasksLocked();
    }
  }

  /// Reconciles prior-session `downloading` rows against the OS downloader's
  /// active task list after replayed startup events have run.
  ///
  /// - Rows still running in the native engine have their exact prior-session
  ///   task ID pinned immediately so Pause/Cancel work before the next tick.
  /// - Orphaned rows whose OS worker no longer exists are marked `failed` and
  ///   evicted from `_activeIds` so they never stay stuck at `0 B` or starve
  ///   queued downloads.
  Future<void> _reconcileOrphanedDownloadingTasksLocked() async {
    if (_reconciled) {
      return;
    }
    _reconciled = true;

    final hydratedIds = List<String>.of(_hydratedDownloadingIds);
    _hydratedDownloadingIds.clear();
    if (hydratedIds.isEmpty) {
      return;
    }

    final candidates = <DownloadTaskRecord>[];
    for (final contentId in hydratedIds) {
      final record = _tasks[contentId];
      if (record == null ||
          record.status != DownloadStatus.downloading ||
          _activeEngineTaskIdByContentId.containsKey(contentId) ||
          _isExportingContentLocked(contentId)) {
        continue;
      }
      candidates.add(record);
    }
    if (candidates.isEmpty) {
      return;
    }

    Set<String>? activeEngineTaskIds;
    try {
      activeEngineTaskIds = await _engine.listActiveEngineTaskIds();
    } catch (_) {
      activeEngineTaskIds = null;
    }
    if (activeEngineTaskIds == null) {
      return;
    }

    for (final record in candidates) {
      final matchedTaskId = _findMatchingEngineTaskId(
        record.contentId,
        activeEngineTaskIds,
      );
      if (matchedTaskId != null) {
        _activeEngineTaskIdByContentId[record.contentId] = matchedTaskId;
        _contentIdByEngineTaskId[matchedTaskId] = record.contentId;
        continue;
      }

      _activeIds.remove(record.contentId);
      _pausedInEngineIds.remove(record.contentId);
      _lastProgressPersistMs.remove(record.contentId);
      _supersedeCurrentAttemptLocked(record.contentId);
      await _failTaskLocked(record, _interruptedDownloadMessage);
    }
  }

  bool _isExportingContentLocked(String contentId) {
    final currentEngineTaskId = _activeEngineTaskIdByContentId[contentId];
    if (currentEngineTaskId != null &&
        _exportingEngineTaskIds.contains(currentEngineTaskId)) {
      return true;
    }
    return _exportingEngineTaskIds.any(
      (taskId) => taskId == contentId || taskId.startsWith('$contentId#'),
    );
  }

  String? _findMatchingEngineTaskId(
    String contentId,
    Set<String> activeEngineTaskIds,
  ) {
    for (final taskId in activeEngineTaskIds) {
      if (taskId == contentId || taskId.startsWith('$contentId#')) {
        return taskId;
      }
    }
    return null;
  }

  /// Requests Android notification permission once per session on the first
  /// user-initiated download, never blocking enqueueing on denial or failure.
  Future<void> _ensureNotificationPermissionOnceLocked() async {
    if (_notificationPermissionEnsured) {
      return;
    }
    _notificationPermissionEnsured = true;
    try {
      await _engine.ensureNotificationPermission();
    } catch (_) {
      // Never block queue progression when permission handling fails.
    }
  }

  /// Re-associates a persisted `paused` row with its prior-session OS engine
  /// task ID so [resume] attempts native HTTP `Range` continuation before
  /// falling back to a fresh enqueue.
  Future<void> _recoverPausedEngineTaskLocked(String contentId) async {
    if (_activeEngineTaskIdByContentId.containsKey(contentId)) {
      return;
    }
    String? recoveredTaskId;
    try {
      recoveredTaskId = await _engine.findPausedEngineTaskId(contentId);
    } catch (_) {
      recoveredTaskId = null;
    }
    if (recoveredTaskId == null || recoveredTaskId.isEmpty) {
      return;
    }
    _activeEngineTaskIdByContentId[contentId] = recoveredTaskId;
    _contentIdByEngineTaskId[recoveredTaskId] = contentId;
    _pausedInEngineIds.add(contentId);
  }

  Future<void> _drainQueueLocked() async {
    while (_activeIds.length < maxConcurrentDownloads &&
        _pendingQueue.isNotEmpty) {
      final nextId = _pendingQueue.removeAt(0);
      final record = _tasks[nextId];
      if (record == null || record.status != DownloadStatus.queued) {
        continue;
      }

      if (_pausedInEngineIds.remove(nextId)) {
        final resumed = await _resumeEngineTaskLocked(record);
        if (resumed) {
          continue;
        }
      }

      await _startTaskLocked(record);
    }
  }

  Future<bool> _resumeEngineTaskLocked(DownloadTaskRecord record) async {
    if (!isTrustedMediaUrl(record.sourceUrl)) {
      await _failTaskLocked(record, _untrustedUrlMessage);
      return true;
    }

    final engineTaskId =
        _activeEngineTaskIdByContentId[record.contentId] ??
        _registerNewAttemptLocked(record.contentId);
    _activeIds.add(record.contentId);
    final downloading = record.copyWith(
      status: DownloadStatus.downloading,
      speedBytesPerSec: 0,
      errorMessage: null,
      updatedAtEpochMs: _nowMs(),
    );
    _tasks[record.contentId] = downloading;
    await _persistLocked(downloading);
    _emitSnapshot();

    var resumed = false;
    try {
      resumed = await _engine.resume(engineTaskId);
    } catch (_) {
      resumed = false;
    }

    if (!resumed) {
      _activeIds.remove(record.contentId);
      _supersedeCurrentAttemptLocked(record.contentId);
      await _cancelEngineQuietly(engineTaskId);
      return false;
    }
    return true;
  }

  Future<void> _startTaskLocked(DownloadTaskRecord record) async {
    if (!isTrustedMediaUrl(record.sourceUrl)) {
      await _failTaskLocked(record, _untrustedUrlMessage);
      return;
    }

    final engineTaskId = _registerNewAttemptLocked(record.contentId);
    final engineTask = _toEngineTask(record, engineTaskId: engineTaskId);
    _activeIds.add(record.contentId);
    final downloading = record.copyWith(
      status: DownloadStatus.downloading,
      speedBytesPerSec: 0,
      errorMessage: null,
      updatedAtEpochMs: _nowMs(),
    );
    _tasks[record.contentId] = downloading;
    await _persistLocked(downloading);
    _emitSnapshot();

    try {
      final accepted = await _engine.enqueue(engineTask);
      if (!accepted) {
        _activeIds.remove(record.contentId);
        _supersedeCurrentAttemptLocked(record.contentId);
        await _failTaskLocked(downloading, _enqueueFailedMessage);
      }
    } catch (_) {
      _activeIds.remove(record.contentId);
      _supersedeCurrentAttemptLocked(record.contentId);
      await _failTaskLocked(downloading, _enqueueFailedMessage);
    }
  }

  Future<bool> _pauseOneLocked(String contentId) async {
    final existing = _tasks[contentId];
    if (existing == null) {
      return false;
    }

    if (existing.status == DownloadStatus.queued) {
      _pendingQueue.remove(contentId);
      _lastProgressPersistMs.remove(contentId);
      final paused = existing.copyWith(
        status: DownloadStatus.paused,
        speedBytesPerSec: 0,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = paused;
      await _persistLocked(paused);
      return true;
    }

    if (existing.status == DownloadStatus.downloading) {
      final engineTaskId =
          _activeEngineTaskIdByContentId[contentId] ?? contentId;
      // Transfer bytes are already finished once export starts; only cancel/delete apply.
      if (_exportingEngineTaskIds.contains(engineTaskId)) {
        return false;
      }

      var pauseAccepted = true;
      try {
        pauseAccepted = await _engine.pause(engineTaskId);
      } catch (_) {
        pauseAccepted = false;
      }
      if (!pauseAccepted || _disposed) {
        return false;
      }

      // Absorb the matching async TaskStatus.paused echo from the OS engine so
      // a rapid pause -> resume cannot be re-paused by the delayed callback.
      _expectedPauseAckCount[engineTaskId] =
          (_expectedPauseAckCount[engineTaskId] ?? 0) + 1;

      _activeIds.remove(contentId);
      _pausedInEngineIds.add(contentId);
      _lastProgressPersistMs.remove(contentId);

      // Re-read after awaiting _engine.pause so fresh byte counters written by
      // _onProgressEvent during the await are preserved.
      final latest = _tasks[contentId];
      if (latest == null) {
        return false;
      }

      final paused = latest.copyWith(
        status: DownloadStatus.paused,
        speedBytesPerSec: 0,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = paused;
      await _persistLocked(paused);
      return true;
    }

    return false;
  }

  void _onStatusEvent(DownloadEngineStatusEvent event) {
    if (_disposed) {
      return;
    }
    unawaited(
      _runSerialized(() async {
        if (_disposed) {
          return;
        }
        await _ensureHydratedLocked();
        await _handleStatusEventLocked(event);
      }),
    );
  }

  Future<void> _handleStatusEventLocked(DownloadEngineStatusEvent event) async {
    final contentId = _resolveActiveContentId(event.taskId);
    if (contentId == null) {
      return;
    }
    final record = _tasks[contentId];
    if (record == null) {
      return;
    }

    // Pin recovered prior-session engine taskIds so pause/cancel/export use the
    // exact ID emitted by the OS downloader.
    if (!_activeEngineTaskIdByContentId.containsKey(contentId)) {
      _activeEngineTaskIdByContentId[contentId] = event.taskId;
      _contentIdByEngineTaskId[event.taskId] = contentId;
    }

    switch (event.status) {
      case DownloadEngineTaskStatus.enqueued:
      case DownloadEngineTaskStatus.running:
        if (_activeIds.contains(contentId) &&
            record.status == DownloadStatus.queued) {
          final running = record.copyWith(
            status: DownloadStatus.downloading,
            speedBytesPerSec: 0,
            errorMessage: null,
            updatedAtEpochMs: _nowMs(),
          );
          _tasks[contentId] = running;
          await _persistLocked(running);
          _emitSnapshot();
        }
      case DownloadEngineTaskStatus.paused:
        final pendingAcks = _expectedPauseAckCount[event.taskId] ?? 0;
        if (pendingAcks > 0) {
          if (pendingAcks == 1) {
            _expectedPauseAckCount.remove(event.taskId);
          } else {
            _expectedPauseAckCount[event.taskId] = pendingAcks - 1;
          }
          return;
        }

        if (record.status == DownloadStatus.paused ||
            record.status == DownloadStatus.canceled ||
            record.status == DownloadStatus.completed ||
            record.status == DownloadStatus.failed) {
          return;
        }
        _activeIds.remove(contentId);
        _pausedInEngineIds.add(contentId);
        _lastProgressPersistMs.remove(contentId);
        final paused = record.copyWith(
          status: DownloadStatus.paused,
          speedBytesPerSec: 0,
          updatedAtEpochMs: _nowMs(),
        );
        _tasks[contentId] = paused;
        await _persistLocked(paused);
        _emitSnapshot();
        await _drainQueueLocked();
      case DownloadEngineTaskStatus.completed:
        _scheduleExportLocked(record, event);
      case DownloadEngineTaskStatus.failed:
        if (record.status == DownloadStatus.canceled ||
            record.status == DownloadStatus.completed) {
          return;
        }
        _activeIds.remove(contentId);
        _pausedInEngineIds.remove(contentId);
        _lastProgressPersistMs.remove(contentId);
        _supersedeCurrentAttemptLocked(contentId);
        await _failTaskLocked(record, event.errorMessage ?? '下载失败，请重试');
        await _drainQueueLocked();
      case DownloadEngineTaskStatus.canceled:
        if (record.status == DownloadStatus.canceled ||
            record.status == DownloadStatus.completed) {
          return;
        }
        _activeIds.remove(contentId);
        _pausedInEngineIds.remove(contentId);
        _lastProgressPersistMs.remove(contentId);
        _supersedeCurrentAttemptLocked(contentId);
        final canceled = record.copyWith(
          status: DownloadStatus.canceled,
          speedBytesPerSec: 0,
          errorMessage: null,
          updatedAtEpochMs: _nowMs(),
        );
        _tasks[contentId] = canceled;
        await _persistLocked(canceled);
        _emitSnapshot();
        await _drainQueueLocked();
    }
  }

  /// Claims the export guard under `_serialOp` and runs the potentially slow
  /// file copy/move *outside* the global lock so queue commands and progress
  /// updates remain responsive during multi-hundred-MB exports.
  void _scheduleExportLocked(
    DownloadTaskRecord record,
    DownloadEngineStatusEvent event,
  ) {
    final engineTaskId = event.taskId;
    if (record.status == DownloadStatus.completed ||
        record.status == DownloadStatus.canceled ||
        !_exportingEngineTaskIds.add(engineTaskId)) {
      return;
    }

    final engineTask = _toEngineTask(record, engineTaskId: engineTaskId);
    unawaited(
      _runExportAndFinalize(
        contentId: record.contentId,
        engineTask: engineTask,
        stagingFilePath: event.stagingFilePath,
      ),
    );
  }

  Future<void> _runExportAndFinalize({
    required String contentId,
    required DownloadEngineTask engineTask,
    required String? stagingFilePath,
  }) async {
    ExportedFileResult? exported;
    Object? exportError;

    try {
      exported = await _engine.exportCompletedFile(
        task: engineTask,
        stagingFilePath: stagingFilePath,
      );
    } catch (error) {
      exportError = error;
    }

    await _runSerialized(() async {
      _exportingEngineTaskIds.remove(engineTask.taskId);
      if (_disposed) {
        return;
      }

      final latest = _tasks[contentId];
      final isCurrentAttempt =
          _activeEngineTaskIdByContentId[contentId] == engineTask.taskId;
      final isCanceledOrDeleted =
          latest == null || latest.status == DownloadStatus.canceled;

      if (isCanceledOrDeleted || !isCurrentAttempt) {
        if (exported != null) {
          await _deleteExportedPathsQuietly(exported);
        }
        return;
      }

      _activeIds.remove(contentId);
      _pausedInEngineIds.remove(contentId);
      _lastProgressPersistMs.remove(contentId);
      _supersedeCurrentAttemptLocked(contentId);

      if (exportError != null || exported == null) {
        final message = exportError is ProgrammeFailure
            ? exportError.message
            : '保存视频文件失败';
        await _failTaskLocked(latest, message);
        await _drainQueueLocked();
        return;
      }

      final completed = latest.copyWith(
        status: DownloadStatus.completed,
        downloadedBytes: latest.totalBytes > 0
            ? latest.totalBytes
            : latest.downloadedBytes,
        speedBytesPerSec: 0,
        localFilePath: exported.localFilePath,
        sharedStoragePath: exported.sharedStoragePath,
        errorMessage: null,
        updatedAtEpochMs: _nowMs(),
      );
      _tasks[contentId] = completed;
      await _persistLocked(completed);
      _emitSnapshot();
      await _drainQueueLocked();
    });
  }

  void _onProgressEvent(DownloadEngineProgressEvent event) {
    if (_disposed ||
        !_hydrated ||
        !event.progress.isFinite ||
        event.progress < 0) {
      return;
    }
    final contentId = _resolveActiveContentId(event.taskId);
    if (contentId == null) {
      return;
    }
    final existing = _tasks[contentId];
    if (existing == null || existing.status != DownloadStatus.downloading) {
      return;
    }

    final resolvedTotal = event.totalBytes > 0
        ? event.totalBytes
        : existing.totalBytes;
    final resolvedDownloaded = event.downloadedBytes >= 0
        ? event.downloadedBytes
        : (resolvedTotal > 0
              ? (event.progress.clamp(0.0, 1.0) * resolvedTotal).round()
              : existing.downloadedBytes);
    final resolvedSpeed = event.speedBytesPerSec >= 0
        ? event.speedBytesPerSec
        : 0;

    // Keep updatedAtEpochMs steady on intermediate progress ticks so active
    // downloads do not jump around in the list order every ~450 ms.
    final updated = existing.copyWith(
      downloadedBytes: resolvedDownloaded,
      totalBytes: resolvedTotal,
      speedBytesPerSec: resolvedSpeed,
    );
    _tasks[contentId] = updated;
    _scheduleProgressEmit();

    final now = _nowMs();
    final lastPersist = _lastProgressPersistMs[contentId];
    if (lastPersist == null ||
        now - lastPersist >= _progressPersistInterval.inMilliseconds) {
      _lastProgressPersistMs[contentId] = now;
      final engineTaskId = event.taskId;
      unawaited(
        _runSerialized(() async {
          if (_disposed) {
            return;
          }
          if (_resolveActiveContentId(engineTaskId) != contentId) {
            return;
          }
          final current = _tasks[contentId];
          if (current == null || current.status != DownloadStatus.downloading) {
            return;
          }
          await _persistLocked(current);
        }),
      );
    }
  }

  String _registerNewAttemptLocked(String contentId) {
    final engineTaskId = '$contentId#${_sessionNonce}_${++_attemptSequence}';
    _activeEngineTaskIdByContentId[contentId] = engineTaskId;
    _contentIdByEngineTaskId[engineTaskId] = contentId;
    return engineTaskId;
  }

  /// Marks the active attempt as superseded and prunes old attempt maps so
  /// late async callbacks carrying that ID are dropped without unbounded growth.
  String _supersedeCurrentAttemptLocked(String contentId) {
    final previous =
        _activeEngineTaskIdByContentId.remove(contentId) ?? contentId;
    _contentIdByEngineTaskId.remove(previous);
    _expectedPauseAckCount.remove(previous);

    _supersededEngineTaskIds.remove(previous);
    _supersededEngineTaskIds.add(previous);
    while (_supersededEngineTaskIds.length > _maxSupersededEntries) {
      _supersededEngineTaskIds.remove(_supersededEngineTaskIds.first);
    }
    return previous;
  }

  String? _resolveActiveContentId(String engineTaskId) {
    if (_supersededEngineTaskIds.contains(engineTaskId)) {
      return null;
    }

    final mappedContentId = _contentIdByEngineTaskId[engineTaskId];
    if (mappedContentId != null) {
      return _activeEngineTaskIdByContentId[mappedContentId] == engineTaskId
          ? mappedContentId
          : null;
    }

    // Handle events recovered after a process restart whose taskId originated
    // in a previous session (`contentId#<nonce>_<seq>`).
    final match = _attemptTaskIdPattern.firstMatch(engineTaskId);
    if (match != null) {
      final candidateContentId = match.group(1)!;
      if (_tasks.containsKey(candidateContentId) &&
          !_activeEngineTaskIdByContentId.containsKey(candidateContentId)) {
        return candidateContentId;
      }
    }

    return null;
  }

  Future<void> _failTaskLocked(
    DownloadTaskRecord record,
    String errorMessage,
  ) async {
    final failed = record.copyWith(
      status: DownloadStatus.failed,
      speedBytesPerSec: 0,
      errorMessage: errorMessage,
      updatedAtEpochMs: _nowMs(),
    );
    _tasks[record.contentId] = failed;
    await _persistLocked(failed);
    _emitSnapshot();
  }

  Future<void> _persistLocked(DownloadTaskRecord record) {
    return _database.downloadTaskDao.upsert(record.toCompanion());
  }

  DownloadEngineTask _toEngineTask(
    DownloadTaskRecord record, {
    required String engineTaskId,
  }) {
    return DownloadEngineTask(
      taskId: engineTaskId,
      url: record.sourceUrl,
      filename: record.sanitizedFilename,
      headers: buildTrustedRefererHeaders(record.sourceUrl),
      requiresWiFi: _preferencesRepository.current.wifiOnlyDownloads,
      allowPause: true,
      displayName: record.title,
    );
  }

  Future<bool> _safeFileExists(DownloadTaskRecord record) async {
    try {
      return await _engine.fileExists(
        localFilePath: record.localFilePath,
        sharedStoragePath: record.sharedStoragePath,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _cancelEngineQuietly(String engineTaskId) async {
    try {
      await _engine.cancel(engineTaskId);
    } catch (_) {
      // Best-effort cancellation; DB state transition proceeds cleanly.
    }
  }

  Future<void> _deleteLocalFileQuietly(DownloadTaskRecord record) async {
    try {
      await _engine.deleteLocalFile(
        localFilePath: record.localFilePath,
        sharedStoragePath: record.sharedStoragePath,
      );
    } catch (_) {
      // Externally deleted or inaccessible files must not crash deletion.
    }
  }

  Future<void> _deleteExportedPathsQuietly(ExportedFileResult exported) async {
    try {
      await _engine.deleteLocalFile(
        localFilePath: exported.localFilePath,
        sharedStoragePath: exported.sharedStoragePath,
      );
    } catch (_) {
      // Best-effort cleanup for tasks canceled or superseded mid-export.
    }
  }

  List<DownloadTaskRecord> _sortedTasks() {
    final list = _tasks.values.toList(growable: false)
      ..sort((a, b) {
        final byUpdated = b.updatedAtEpochMs.compareTo(a.updatedAtEpochMs);
        return byUpdated != 0 ? byUpdated : a.contentId.compareTo(b.contentId);
      });
    return List<DownloadTaskRecord>.unmodifiable(list);
  }

  /// Broadcasts the current sorted snapshot immediately for lifecycle status
  /// transitions and clears any pending coalesced progress timer so stale
  /// progress ticks never follow a status change.
  void _emitSnapshot() {
    _pendingProgressEmitTimer?.cancel();
    _pendingProgressEmitTimer = null;
    _lastProgressEmitMs = null;
    if (!_disposed && !_tasksController.isClosed) {
      _tasksController.add(_sortedTasks());
    }
  }

  /// Coalesces rapid in-flight progress updates to at most one stream snapshot
  /// per [_progressEmitInterval] using a leading-edge emit plus a single
  /// trailing timer so UI subscribers stay smooth without dropping the final
  /// byte count before completion or pause.
  void _scheduleProgressEmit() {
    if (_disposed || _tasksController.isClosed) {
      return;
    }

    final intervalMs = _progressEmitInterval.inMilliseconds;
    final now = _nowMs();
    if (intervalMs <= 0 ||
        _lastProgressEmitMs == null ||
        now - _lastProgressEmitMs! >= intervalMs) {
      _pendingProgressEmitTimer?.cancel();
      _pendingProgressEmitTimer = null;
      _lastProgressEmitMs = now;
      _tasksController.add(_sortedTasks());
      return;
    }

    if (_pendingProgressEmitTimer != null) {
      return;
    }

    final remainingMs = intervalMs - (now - _lastProgressEmitMs!);
    _pendingProgressEmitTimer = Timer(
      Duration(milliseconds: remainingMs.clamp(1, intervalMs)),
      () {
        _pendingProgressEmitTimer = null;
        if (_disposed || _tasksController.isClosed) {
          return;
        }
        _lastProgressEmitMs = _nowMs();
        _tasksController.add(_sortedTasks());
      },
    );
  }

  /// Serializes state-mutating operations so concurrent UI taps and engine
  /// callbacks never race on active slot accounting or Drift writes.
  Future<T> _runSerialized<T>(Future<T> Function() action) {
    final next = _serialOp.then<T>((_) => action());
    _serialOp = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  static _ResolvedRequest _resolveAndValidate(
    DownloadRequest request,
    DownloadQuality preferredDefault,
  ) {
    if (!validateEntityId(request.contentId)) {
      throw const MalformedFailure(message: '视频标识无效');
    }

    final preferred = request.preferredQuality ?? preferredDefault;
    final (String? selectedUrl, String qualityLabel) = _selectStreamAndQuality(
      request,
      preferred,
    );

    if (selectedUrl == null || !isTrustedMediaUrl(selectedUrl)) {
      throw const MalformedFailure(message: _untrustedUrlMessage);
    }

    return _ResolvedRequest(
      request: request,
      sourceUrl: selectedUrl,
      qualityLabel: qualityLabel,
    );
  }

  static (String?, String) _selectStreamAndQuality(
    DownloadRequest request,
    DownloadQuality preferred,
  ) {
    final hasStandard = _hasText(request.standardVideoUrl);
    final hasOriginal = _hasText(request.videoUrl);

    if (preferred == DownloadQuality.standard) {
      if (hasStandard) {
        return (request.standardVideoUrl!, _standardQualityLabel);
      }
      if (hasOriginal) {
        return (request.videoUrl!, _originalQualityLabel);
      }
      return (null, _originalQualityLabel);
    }

    if (hasOriginal) {
      return (request.videoUrl!, _originalQualityLabel);
    }
    if (hasStandard) {
      return (request.standardVideoUrl!, _standardQualityLabel);
    }
    return (null, _originalQualityLabel);
  }

  static bool _hasText(String? value) => value != null && value.isNotEmpty;

  static int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;

  static String _createSessionNonce() {
    final random = Random.secure();
    final micros = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final high = random.nextInt(0x10000).toRadixString(16).padLeft(4, '0');
    final low = random.nextInt(0x10000).toRadixString(16).padLeft(4, '0');
    return '${micros}_$high$low';
  }
}

final class _ResolvedRequest {
  final DownloadRequest request;
  final String sourceUrl;
  final String qualityLabel;

  const _ResolvedRequest({
    required this.request,
    required this.sourceUrl,
    required this.qualityLabel,
  });
}
