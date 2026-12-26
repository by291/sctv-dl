import 'package:sctv_mobile/core/model/model.dart';

import '../database/sctv_database.dart';
import '../downloads/sctv_download_manager.dart';

/// Repository exposing reactive offline download state and queue actions backed
/// by [SctvDownloadManager] and Drift SQLite (`download_tasks`).
class DownloadRepository {
  final SctvDownloadManager _manager;
  final SctvDatabase _database;

  /// Creates a [DownloadRepository] wrapping [_manager] and [_database].
  DownloadRepository({
    required SctvDownloadManager manager,
    required SctvDatabase database,
  })  : _manager = manager,
        _database = database;

  /// Initializes the underlying download engine and hydrates persisted tasks.
  Future<void> initialize() => _manager.initialize();

  /// Streams all download task records ordered most-recently-updated first.
  Stream<List<DownloadTaskRecord>> watchAll() => _manager.watchAll();

  /// Streams the live count of active (`queued + downloading`) download tasks.
  Stream<int> watchActiveCount() => _manager.watchActiveCount();

  /// Returns the completed [DownloadTaskRecord] for [contentId], or `null` if
  /// no completed record exists.
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async {
    final row = await _database.downloadTaskDao.getByContentId(contentId);
    final record = row?.toDomain();
    if (record == null || record.status != DownloadStatus.completed) {
      return null;
    }
    return record;
  }

  /// Checks whether the local or shared video file backing [task] still exists
  /// without throwing on missing files or storage errors.
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) {
    return _manager.verifyLocalFileExists(task);
  }

  /// Validates and enqueues a single download [request].
  Future<void> enqueue(DownloadRequest request) => _manager.enqueue(request);

  /// Validates and enqueues a batch of download [requests].
  Future<void> enqueueBatch(List<DownloadRequest> requests) {
    return _manager.enqueueBatch(requests);
  }

  /// Pauses the download matching [contentId].
  Future<void> pause(String contentId) => _manager.pause(contentId);

  /// Resumes the paused download matching [contentId].
  Future<void> resume(String contentId) => _manager.resume(contentId);

  /// Pauses all queued and active downloads.
  Future<void> pauseAll() => _manager.pauseAll();

  /// Re-queues all paused downloads and starts up to the concurrency limit.
  Future<void> resumeAll() => _manager.resumeAll();

  /// Retries a failed, canceled, or externally deleted completed download.
  Future<void> retry(String contentId) => _manager.retry(contentId);

  /// Cancels the download matching [contentId].
  Future<void> cancel(String contentId) => _manager.cancel(contentId);

  /// Deletes the download record matching [contentId] and optionally removes its
  /// exported local/shared video file.
  Future<void> delete(String contentId, {required bool deleteLocalFile}) {
    return _manager.delete(contentId, deleteLocalFile: deleteLocalFile);
  }

  /// Releases subscriptions and engine resources held by this repository.
  Future<void> dispose() => _manager.dispose();
}
