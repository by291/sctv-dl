import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sctv_mobile/core/model/model.dart';

import '../repositories/download_repository.dart';
import '../stream_replay.dart';

/// Shared cache of verified on-device file availability for completed downloads.
///
/// Prevents Downloads and Watch screens from repeatedly probing the filesystem
/// or Android `MediaStore` on every high-frequency active download progress
/// tick, while supporting explicit re-verification on pull-to-refresh or
/// `AppLifecycleState.resumed`.
class LocalFileAvailabilityStore {
  static const int _maxConcurrentChecks = 4;
  static const MapEquality<String, bool> _mapEquality =
      MapEquality<String, bool>();

  final DownloadRepository _downloadRepository;
  final ReplayValueStream<Map<String, bool>> _availabilityStream =
      ReplayValueStream<Map<String, bool>>(const <String, bool>{});
  final Map<String, bool> _cache = <String, bool>{};
  final Map<String, Completer<bool>> _inFlightByKey =
      <String, Completer<bool>>{};

  int _recheckEpoch = 0;
  bool _disposed = false;

  /// Creates a [LocalFileAvailabilityStore] delegating probes to [_downloadRepository].
  LocalFileAvailabilityStore(this._downloadRepository);

  /// Latest verified availability snapshot keyed by storage key ([cacheKeyFor]).
  Map<String, bool> get current => _availabilityStream.current;

  /// Streams verified availability snapshots whenever a probe completes or is invalidated.
  Stream<Map<String, bool>> watchAvailability() => _availabilityStream.watch();

  /// Derives a stable cache key for [task]'s exported file path(s), or `null`
  /// when the task carries no local or shared storage path.
  static String? cacheKeyFor(DownloadTaskRecord task) {
    final shared = task.sharedStoragePath?.trim();
    final local = task.localFilePath?.trim();
    final hasShared = shared != null && shared.isNotEmpty;
    final hasLocal = local != null && local.isNotEmpty;

    if (!hasShared && !hasLocal) {
      return null;
    }

    return '${shared ?? ''}|${local ?? ''}';
  }

  /// Returns whether [task] is currently known to be readable (`true` while
  /// unchecked so UI avoids flashing "missing" before the initial probe finishes).
  bool isKnownAvailable(DownloadTaskRecord task) {
    if (task.status != DownloadStatus.completed) {
      return true;
    }

    final key = cacheKeyFor(task);
    if (key == null) {
      return false;
    }

    return _cache[key] ?? true;
  }

  /// Verifies a single completed [task], reusing cached results unless
  /// [forceRecheck] is `true`.
  Future<bool> checkTask(
    DownloadTaskRecord task, {
    bool forceRecheck = false,
  }) async {
    if (_disposed || task.status != DownloadStatus.completed) {
      return false;
    }

    final key = cacheKeyFor(task);
    if (key == null) {
      return false;
    }

    if (!forceRecheck && _cache.containsKey(key)) {
      return _cache[key]!;
    }

    final existing = !forceRecheck ? _inFlightByKey[key] : null;
    if (existing != null) {
      return existing.future;
    }

    final epoch = _recheckEpoch;
    final completer = Completer<bool>();
    _inFlightByKey[key] = completer;

    try {
      final exists = await _safeProbe(task);
      if (!_disposed && epoch == _recheckEpoch) {
        _cache[key] = exists;
        _emitCurrent();
      }
      if (!completer.isCompleted) {
        completer.complete(exists);
      }
      return exists;
    } finally {
      if (identical(_inFlightByKey[key], completer)) {
        _inFlightByKey.remove(key);
      }
    }
  }

  /// Verifies all completed entries in [tasks] using bounded concurrency and
  /// returns the subset whose files exist on device.
  ///
  /// When [forceRecheck] is `true`, any earlier in-flight verification wave is
  /// superseded via epoch token so stale results cannot overwrite fresh checks.
  Future<List<DownloadTaskRecord>> verifyCompletedTasks(
    List<DownloadTaskRecord> tasks, {
    bool forceRecheck = false,
  }) async {
    if (_disposed) {
      return const <DownloadTaskRecord>[];
    }

    final completed = tasks
        .where((task) => task.status == DownloadStatus.completed)
        .toList(growable: false);

    if (forceRecheck) {
      _recheckEpoch++;
      _inFlightByKey.clear();
    }

    final epoch = _recheckEpoch;
    final toCheck = <DownloadTaskRecord>[];
    final seenKeys = <String>{};

    for (final task in completed) {
      final key = cacheKeyFor(task);
      if (key == null) {
        continue;
      }
      if (!seenKeys.add(key)) {
        continue;
      }
      if (forceRecheck ||
          (!_cache.containsKey(key) && !_inFlightByKey.containsKey(key))) {
        toCheck.add(task);
      }
    }

    if (toCheck.isNotEmpty) {
      var cursor = 0;
      final workerCount = toCheck.length < _maxConcurrentChecks
          ? toCheck.length
          : _maxConcurrentChecks;

      Future<void> runWorker() async {
        while (!_disposed &&
            epoch == _recheckEpoch &&
            cursor < toCheck.length) {
          final task = toCheck[cursor++];
          final key = cacheKeyFor(task);
          if (key == null) {
            continue;
          }

          final completer = Completer<bool>();
          _inFlightByKey[key] = completer;

          try {
            final exists = await _safeProbe(task);
            if (!_disposed && epoch == _recheckEpoch) {
              _cache[key] = exists;
            }
            if (!completer.isCompleted) {
              completer.complete(exists);
            }
          } finally {
            if (identical(_inFlightByKey[key], completer)) {
              _inFlightByKey.remove(key);
            }
          }
        }
      }

      await Future.wait<void>(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      );

      if (!_disposed && epoch == _recheckEpoch) {
        _emitCurrent();
      }
    }

    return completed
        .where((task) {
          final key = cacheKeyFor(task);
          return key != null && _cache[key] == true;
        })
        .toList(growable: false);
  }

  /// Marks [task]'s storage key as unavailable immediately after a playback or
  /// share failure detects an externally deleted file.
  void markUnavailable(DownloadTaskRecord task) {
    final key = cacheKeyFor(task);
    if (key == null || _disposed) {
      return;
    }

    _cache[key] = false;
    _emitCurrent();
  }

  /// Drops cached verification state for [task] (for example, on retry/delete).
  void invalidate(DownloadTaskRecord task) {
    final key = cacheKeyFor(task);
    if (key == null || _disposed) {
      return;
    }

    if (_cache.remove(key) != null) {
      _emitCurrent();
    }
  }

  /// Closes the underlying broadcast stream and clears in-memory state.
  Future<void> dispose() async {
    _disposed = true;
    _inFlightByKey.clear();
    _cache.clear();
    await _availabilityStream.close();
  }

  Future<bool> _safeProbe(DownloadTaskRecord task) async {
    try {
      return await _downloadRepository.verifyLocalFileExists(task);
    } catch (_) {
      return false;
    }
  }

  void _emitCurrent() {
    _availabilityStream.emit(
      Map<String, bool>.unmodifiable(_cache),
      equals: _mapEquality.equals,
    );
  }
}
