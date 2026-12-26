import 'dart:async';
import 'dart:collection';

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

  const _InFlightEntry({required this.future, required this.version});
}

/// Snapshot of live, unexpired cache entries along with the earliest expiration
/// timestamp (`null` when empty) so callers can detect TTL expiry cheaply.
final class CacheSnapshot<K, V> {
  /// Unexpired cached values keyed by cache key in LRU→MRU order.
  final Map<K, V> values;

  /// Earliest expiration timestamp among [values], or `null` when empty.
  final int? earliestExpiryMs;

  /// Creates an immutable [CacheSnapshot].
  const CacheSnapshot({required this.values, required this.earliestExpiryMs});
}

/// Bounded in-memory LRU TTL cache with singleflight request coalescing.
///
/// - [LinkedHashMap] insertion order tracks recency (head = LRU, tail = MRU).
/// - Unexpired hits promote entries to the tail; capacity enforcement removes
///   expired entries before evicting the least-recently-used live key.
/// - Failed loads are never cached.
/// - Per-key `_highestStartedVersion` and `_clearEpoch` prevent a slow earlier
///   request from committing stale data even when a newer `forceRefresh` fails.
final class SingleflightTtlCache<K, V> {
  final int _maxEntries;
  final int Function() _nowMs;

  final LinkedHashMap<K, _CacheEntry<V>> _entries =
      LinkedHashMap<K, _CacheEntry<V>>();
  final Map<K, _InFlightEntry<V>> _inFlight = <K, _InFlightEntry<V>>{};
  final Map<K, int> _highestStartedVersion = <K, int>{};

  int _sequence = 0;
  int _clearEpoch = 0;

  /// Creates a [SingleflightTtlCache] holding at most [maxEntries] live keys.
  SingleflightTtlCache({required int maxEntries, required int Function() nowMs})
    : _maxEntries = maxEntries,
      _nowMs = nowMs;

  /// Returns an unexpired cached value for [key] without triggering a load, or
  /// `null` when absent or expired.
  V? peek(K key) {
    final cached = _entries[key];
    if (cached == null) {
      return null;
    }

    if (cached.expiresAtMs <= _nowMs()) {
      _entries.remove(key);
      return null;
    }

    return cached.value;
  }

  /// Resolves [key] from cache or coalesced in-flight request, or starts a new
  /// [loader] invocation when absent, expired, or [forceRefresh] is `true`.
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
          // Promote hot hits to the MRU tail.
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

    // Record the highest started version before invoking loader so a failed
    // forceRefresh still blocks an older in-flight request from committing.
    _highestStartedVersion[key] = version;
    _inFlight[key] = _InFlightEntry<V>(
      future: completer.future,
      version: version,
    );

    unawaited(
      _driveLoad(
        key: key,
        ttlMs: ttl.inMilliseconds,
        version: version,
        epoch: epoch,
        loader: loader,
        onCommit: onCommit,
        completer: completer,
      ),
    );

    return completer.future;
  }

  /// Evicts all entries, in-flight slots, and invalidates pending loads.
  void clear() {
    _clearEpoch++;
    _entries.clear();
    _inFlight.clear();
    _highestStartedVersion.clear();
  }

  /// Returns all currently unexpired keys and purges expired entries.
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

  /// Returns a snapshot of all currently unexpired values plus the earliest
  /// expiration timestamp, purging expired entries along the way.
  CacheSnapshot<K, V> snapshotWithExpiry() {
    final currentTime = _nowMs();
    final snapshot = <K, V>{};
    final expiredKeys = <K>[];
    int? earliestExpiryMs;

    _entries.forEach((key, entry) {
      if (entry.expiresAtMs > currentTime) {
        snapshot[key] = entry.value;
        if (earliestExpiryMs == null || entry.expiresAtMs < earliestExpiryMs!) {
          earliestExpiryMs = entry.expiresAtMs;
        }
      } else {
        expiredKeys.add(key);
      }
    });

    for (final key in expiredKeys) {
      _entries.remove(key);
    }

    return CacheSnapshot<K, V>(
      values: snapshot,
      earliestExpiryMs: earliestExpiryMs,
    );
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
      if (_inFlight[key]?.version == version) {
        _inFlight.remove(key);
      }
    }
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

    final highestStarted = _highestStartedVersion[key];
    if (highestStarted != null && highestStarted > version) {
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
      final evictedKey = _entries.keys.first;
      _entries.remove(evictedKey);
      if (!_inFlight.containsKey(evictedKey)) {
        _highestStartedVersion.remove(evictedKey);
      }
    }
  }
}
