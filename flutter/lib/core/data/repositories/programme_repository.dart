import 'dart:async';
import 'dart:collection';

import 'package:sctv_mobile/core/model/model.dart';

import '../network/upstream_programme_data_source.dart';

/// Composite cache key keeping duplicate calendar dates with distinct edition
/// IDs isolated.
final class _ContentsCacheKey {
  final String programmeId;
  final String dateId;

  const _ContentsCacheKey({
    required this.programmeId,
    required this.dateId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ContentsCacheKey &&
          other.programmeId == programmeId &&
          other.dateId == dateId;

  @override
  int get hashCode => Object.hash(programmeId, dateId);
}

final class _CacheEntry<V> {
  final V value;
  final int expiresAtMs;
  final int version;

  const _CacheEntry({
    required this.value,
    required this.expiresAtMs,
    required this.version,
  });
}

final class _InFlightEntry<V> {
  final Future<V> future;
  final int version;

  const _InFlightEntry({
    required this.future,
    required this.version,
  });
}

/// Bounded in-memory LRU TTL cache with singleflight request coalescing.
///
/// - [LinkedHashMap] insertion order tracks recency (head = LRU, tail = MRU).
/// - Unexpired hits promote entries to the tail; capacity enforcement removes
///   expired entries before evicting the least-recently-used live key.
/// - Failed loads are never cached.
/// - Monotonic [version] and [clearEpoch] counters prevent slower older loads
///   from overwriting newer refreshes or repopulating the cache after [clear].
final class _SingleflightTtlCache<K, V> {
  final int _maxEntries;
  final int Function() _nowMs;

  final LinkedHashMap<K, _CacheEntry<V>> _entries =
      LinkedHashMap<K, _CacheEntry<V>>();
  final Map<K, _InFlightEntry<V>> _inFlight = <K, _InFlightEntry<V>>{};

  int _sequence = 0;
  int _clearEpoch = 0;

  _SingleflightTtlCache({
    required int maxEntries,
    required int Function() nowMs,
  })  : _maxEntries = maxEntries,
        _nowMs = nowMs;

  Future<V> getOrLoad({
    required K key,
    required Duration ttl,
    required bool forceRefresh,
    required Future<V> Function() loader,
    void Function(V value)? onCommit,
  }) {
    final currentTime = _nowMs();

    if (!forceRefresh) {
      final cached = _entries[key];
      if (cached != null) {
        if (cached.expiresAtMs > currentTime) {
          // Re-insert to promote hot entries to the MRU tail.
          _entries.remove(key);
          _entries[key] = cached;
          return Future<V>.value(cached.value);
        }
        _entries.remove(key);
      }

      final active = _inFlight[key];
      if (active != null) {
        return active.future;
      }
    }

    final version = ++_sequence;
    final epoch = _clearEpoch;
    final completer = Completer<V>();

    // Register the slot before calling loader so synchronous throws or
    // completions cannot race with slot cleanup.
    _inFlight[key] = _InFlightEntry<V>(
      future: completer.future,
      version: version,
    );

    _driveLoad(
      key: key,
      ttlMs: ttl.inMilliseconds,
      version: version,
      epoch: epoch,
      loader: loader,
      onCommit: onCommit,
      completer: completer,
    );

    return completer.future;
  }

  Future<void> _driveLoad({
    required K key,
    required int ttlMs,
    required int version,
    required int epoch,
    required Future<V> Function() loader,
    required void Function(V value)? onCommit,
    required Completer<V> completer,
  }) async {
    try {
      final value = await loader();
      final committed = _commitIfLatest(
        key: key,
        value: value,
        ttlMs: ttlMs,
        version: version,
        epoch: epoch,
      );
      if (committed) {
        onCommit?.call(value);
      }
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    } catch (error, stackTrace) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
    } finally {
      // Only clear our own slot; a concurrent forceRefresh may have replaced it.
      if (_inFlight[key]?.version == version) {
        _inFlight.remove(key);
      }
    }
  }

  void clear() {
    _clearEpoch++;
    _entries.clear();
    _inFlight.clear();
  }

  Set<K> snapshotKeys() {
    final currentTime = _nowMs();
    final liveKeys = <K>{};
    final expiredKeys = <K>[];

    _entries.forEach((key, entry) {
      if (entry.expiresAtMs > currentTime) {
        liveKeys.add(key);
      } else {
        expiredKeys.add(key);
      }
    });

    for (final key in expiredKeys) {
      _entries.remove(key);
    }

    return liveKeys;
  }

  Map<K, V> snapshotValues() {
    final currentTime = _nowMs();
    final snapshot = <K, V>{};
    final expiredKeys = <K>[];

    _entries.forEach((key, entry) {
      if (entry.expiresAtMs > currentTime) {
        snapshot[key] = entry.value;
      } else {
        expiredKeys.add(key);
      }
    });

    for (final key in expiredKeys) {
      _entries.remove(key);
    }

    return snapshot;
  }

  bool _commitIfLatest({
    required K key,
    required V value,
    required int ttlMs,
    required int version,
    required int epoch,
  }) {
    if (ttlMs <= 0 || epoch != _clearEpoch) {
      return false;
    }

    final active = _inFlight[key];
    if (active != null && active.version > version) {
      return false;
    }

    final existing = _entries[key];
    if (existing != null && existing.version > version) {
      return false;
    }

    final currentTime = _nowMs();
    _entries.remove(key);
    _entries[key] = _CacheEntry<V>(
      value: value,
      expiresAtMs: currentTime + ttlMs,
      version: version,
    );

    _enforceCapacity(currentTime);
    return true;
  }

  void _enforceCapacity(int currentTime) {
    if (_entries.length <= _maxEntries) {
      return;
    }

    final expiredKeys = <K>[];
    _entries.forEach((key, entry) {
      if (entry.expiresAtMs <= currentTime) {
        expiredKeys.add(key);
      }
    });
    for (final key in expiredKeys) {
      _entries.remove(key);
    }

    while (_entries.length > _maxEntries && _entries.isNotEmpty) {
      _entries.remove(_entries.keys.first);
    }
  }
}

/// Repository serving SCTV programmes, broadcast dates, and episode lists with
/// bounded singleflight TTL caching and a reactive clip index for Quick Jump.
class ProgrammeRepository {
  /// Cache lifetime for the programme catalogue (5 minutes).
  static const Duration programmesTtl = Duration(minutes: 5);

  /// Cache lifetime for per-programme broadcast date lists (2 minutes).
  static const Duration datesTtl = Duration(minutes: 2);

  /// Cache lifetime for per-edition content lists (1 minute).
  static const Duration contentsTtl = Duration(minutes: 1);

  static const String _programmesCacheKey = 'all';
  static const int _maxProgrammesEntries = 1;
  static const int _maxDatesEntries = 64;
  static const int _maxContentsEntries = 64;

  final UpstreamProgrammeDataSource _upstreamDataSource;
  final _SingleflightTtlCache<String, List<Programme>> _programmesCache;
  final _SingleflightTtlCache<String, List<BroadcastDate>> _datesCache;
  final _SingleflightTtlCache<_ContentsCacheKey, List<ProgrammeContent>>
      _contentsCache;

  final Map<String, String> _programmeNames = <String, String>{};
  final Map<String, Map<String, String>> _broadcastDatesByProgramme =
      <String, Map<String, String>>{};
  final StreamController<List<CachedEditionClip>> _cachedClipsController =
      StreamController<List<CachedEditionClip>>.broadcast();

  List<CachedEditionClip> _currentCachedClips = const <CachedEditionClip>[];
  bool _cachedClipsDirty = false;

  /// Creates a [ProgrammeRepository] backed by [_upstreamDataSource].
  ///
  /// Supply [nowMs] in tests to advance cache time deterministically.
  ProgrammeRepository(
    this._upstreamDataSource, {
    int Function()? nowMs,
  })  : _programmesCache = _SingleflightTtlCache<String, List<Programme>>(
          maxEntries: _maxProgrammesEntries,
          nowMs: nowMs ?? _systemNowMs,
        ),
        _datesCache = _SingleflightTtlCache<String, List<BroadcastDate>>(
          maxEntries: _maxDatesEntries,
          nowMs: nowMs ?? _systemNowMs,
        ),
        _contentsCache =
            _SingleflightTtlCache<_ContentsCacheKey, List<ProgrammeContent>>(
          maxEntries: _maxContentsEntries,
          nowMs: nowMs ?? _systemNowMs,
        );

  /// Snapshot of currently cached broadcast clips ordered most-recently-accessed
  /// edition first.
  ///
  /// Rebuilt lazily on read when no [watchCachedClips] listeners are attached
  /// so normal browsing does not allocate a flattened clip list on every cache
  /// commit.
  List<CachedEditionClip> get currentCachedClips {
    if (_cachedClipsDirty) {
      _rebuildCachedClips();
    }
    return _currentCachedClips;
  }

  /// Broadcast stream emitting [currentCachedClips] immediately on subscription
  /// and whenever cached editions or enrichment metadata change.
  Stream<List<CachedEditionClip>> watchCachedClips() {
    return Stream<List<CachedEditionClip>>.multi(
      (controller) {
        controller.add(currentCachedClips);
        final subscription = _cachedClipsController.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
      },
      isBroadcast: true,
    );
  }

  /// Loads the programme catalogue (cached for [programmesTtl]).
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) {
    return _programmesCache.getOrLoad(
      key: _programmesCacheKey,
      ttl: programmesTtl,
      forceRefresh: forceRefresh,
      loader: _upstreamDataSource.fetchProgrammes,
      // Only update enrichment metadata when this load wins cache commit so
      // slower pre-refresh responses cannot regress clip labels.
      onCommit: (programmes) {
        for (final programme in programmes) {
          _programmeNames[programme.id] = programme.name;
        }
        _markCachedClipsDirty();
      },
    );
  }

  /// Loads broadcast dates for [programmeId] (cached for [datesTtl], LRU cap 64).
  Future<List<BroadcastDate>> getDates(
    String programmeId, {
    bool forceRefresh = false,
  }) {
    return _datesCache.getOrLoad(
      key: programmeId,
      ttl: datesTtl,
      forceRefresh: forceRefresh,
      loader: () => _upstreamDataSource.fetchDates(programmeId),
      onCommit: (dates) {
        _broadcastDatesByProgramme[programmeId] = <String, String>{
          for (final broadcastDate in dates)
            broadcastDate.id: broadcastDate.date,
        };
        _pruneBroadcastDates();
        _markCachedClipsDirty();
      },
    );
  }

  /// Loads clips for [programmeId] and [dateId] (cached for [contentsTtl],
  /// LRU cap 64) and publishes them into [watchCachedClips].
  ///
  /// Cache hits promote the entry in LRU order without rebuilding the flattened
  /// clip index on every repeat visit.
  Future<List<ProgrammeContent>> getContents(
    String programmeId,
    String dateId, {
    bool forceRefresh = false,
  }) {
    final key = _ContentsCacheKey(programmeId: programmeId, dateId: dateId);
    return _contentsCache.getOrLoad(
      key: key,
      ttl: contentsTtl,
      forceRefresh: forceRefresh,
      loader: () => _upstreamDataSource.fetchContents(programmeId, dateId),
      onCommit: (_) => _markCachedClipsDirty(),
    );
  }

  /// Clears all in-memory metadata caches and empties [currentCachedClips].
  ///
  /// Any in-flight pre-clear requests are prevented from repopulating caches or
  /// metadata maps upon completion.
  void clearCache() {
    _programmesCache.clear();
    _datesCache.clear();
    _contentsCache.clear();
    _programmeNames.clear();
    _broadcastDatesByProgramme.clear();
    _cachedClipsDirty = false;
    _publishCachedClips(const <CachedEditionClip>[]);
  }

  /// Marks the flattened clip index stale and rebuilds immediately only when
  /// [watchCachedClips] has active listeners; otherwise defers the rebuild
  /// until [currentCachedClips] or [watchCachedClips] is next read.
  void _markCachedClipsDirty() {
    _cachedClipsDirty = true;
    if (_cachedClipsController.hasListener) {
      _rebuildCachedClips();
    }
  }

  /// Drops broadcast date lookup tables for programmes no longer retained in
  /// either `_datesCache` or `_contentsCache` so memory stays bounded by the
  /// 64-entry LRU caps.
  void _pruneBroadcastDates() {
    if (_broadcastDatesByProgramme.isEmpty) {
      return;
    }
    final liveDateProgrammes = _datesCache.snapshotKeys();
    final liveContentProgrammes = _contentsCache
        .snapshotKeys()
        .map((key) => key.programmeId)
        .toSet();
    _broadcastDatesByProgramme.removeWhere(
      (programmeId, _) =>
          !liveDateProgrammes.contains(programmeId) &&
          !liveContentProgrammes.contains(programmeId),
    );
  }

  void _rebuildCachedClips() {
    _cachedClipsDirty = false;
    final snapshot = _contentsCache.snapshotValues();
    _pruneBroadcastDates();
    if (snapshot.isEmpty) {
      _publishCachedClips(const <CachedEditionClip>[]);
      return;
    }

    // Reverse LRU-to-MRU snapshot order so recently browsed editions rank first.
    final entries = snapshot.entries.toList(growable: false);
    final clips = <CachedEditionClip>[];

    for (var i = entries.length - 1; i >= 0; i--) {
      final key = entries[i].key;
      final contents = entries[i].value;
      final programmeName = _programmeNames[key.programmeId] ?? key.programmeId;
      final broadcastDate =
          _broadcastDatesByProgramme[key.programmeId]?[key.dateId];

      for (final content in contents) {
        clips.add(
          CachedEditionClip(
            programmeId: key.programmeId,
            programmeName: programmeName,
            dateId: key.dateId,
            broadcastDate: broadcastDate,
            content: content,
          ),
        );
      }
    }

    _publishCachedClips(List<CachedEditionClip>.unmodifiable(clips));
  }

  void _publishCachedClips(List<CachedEditionClip> next) {
    if (_listEquals(_currentCachedClips, next)) {
      return;
    }
    _currentCachedClips = next;
    _cachedClipsController.add(next);
  }

  static int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}
