import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sctv_mobile/core/model/model.dart';

import '../cache/singleflight_ttl_cache.dart';
import '../network/upstream_programme_data_source.dart';
import '../stream_replay.dart';

/// Composite cache key keeping duplicate calendar dates with distinct edition
/// IDs isolated.
final class _ContentsCacheKey {
  final String programmeId;
  final String dateId;

  const _ContentsCacheKey({required this.programmeId, required this.dateId});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ContentsCacheKey &&
          other.programmeId == programmeId &&
          other.dateId == dateId;

  @override
  int get hashCode => Object.hash(programmeId, dateId);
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
  static const ListEquality<CachedEditionClip> _clipsEquality =
      ListEquality<CachedEditionClip>();

  final UpstreamProgrammeDataSource _upstreamDataSource;
  final int Function() _nowMs;
  final SingleflightTtlCache<String, List<Programme>> _programmesCache;
  final SingleflightTtlCache<String, List<BroadcastDate>> _datesCache;
  final SingleflightTtlCache<_ContentsCacheKey, List<ProgrammeContent>>
  _contentsCache;

  final Map<String, String> _programmeNames = <String, String>{};
  final Map<String, Map<String, String>> _broadcastDatesByProgramme =
      <String, Map<String, String>>{};
  final ReplayValueStream<List<CachedEditionClip>> _cachedClipsStream =
      ReplayValueStream<List<CachedEditionClip>>(const <CachedEditionClip>[]);

  int? _cachedClipsEarliestExpiryMs;
  bool _cachedClipsDirty = false;

  /// Creates a [ProgrammeRepository] backed by [_upstreamDataSource].
  ///
  /// Supply [nowMs] in tests to advance cache time deterministically.
  ProgrammeRepository(this._upstreamDataSource, {int Function()? nowMs})
    : _nowMs = nowMs ?? _systemNowMs,
      _programmesCache = SingleflightTtlCache<String, List<Programme>>(
        maxEntries: _maxProgrammesEntries,
        nowMs: nowMs ?? _systemNowMs,
      ),
      _datesCache = SingleflightTtlCache<String, List<BroadcastDate>>(
        maxEntries: _maxDatesEntries,
        nowMs: nowMs ?? _systemNowMs,
      ),
      _contentsCache =
          SingleflightTtlCache<_ContentsCacheKey, List<ProgrammeContent>>(
            maxEntries: _maxContentsEntries,
            nowMs: nowMs ?? _systemNowMs,
          );

  /// Returns currently cached (unexpired) programmes without issuing a network
  /// request, or `null` when the catalogue cache is cold or expired.
  List<Programme>? get cachedProgrammes =>
      _programmesCache.peek(_programmesCacheKey);

  /// Snapshot of currently cached, unexpired broadcast clips ordered
  /// most-recently-accessed edition first.
  ///
  /// Rebuilds lazily when invalidated OR when the earliest cached edition TTL
  /// has elapsed so expired clips are never served indefinitely.
  List<CachedEditionClip> get currentCachedClips {
    final earliestExpiry = _cachedClipsEarliestExpiryMs;
    final hasExpiredEntry =
        earliestExpiry != null && _nowMs() >= earliestExpiry;
    if (_cachedClipsDirty || hasExpiredEntry) {
      _rebuildCachedClips();
    }
    return _cachedClipsStream.current;
  }

  /// Broadcast stream emitting [currentCachedClips] immediately on subscription
  /// and whenever cached editions or enrichment metadata change.
  Stream<List<CachedEditionClip>> watchCachedClips() =>
      _cachedClipsStream.watch(resolveInitial: () => currentCachedClips);

  /// Loads the programme catalogue (cached for [programmesTtl]).
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) {
    return _programmesCache.getOrLoad(
      key: _programmesCacheKey,
      ttl: programmesTtl,
      forceRefresh: forceRefresh,
      loader: _upstreamDataSource.fetchProgrammes,
      onCommit: (programmes) {
        // Replace programme names atomically so removed programmes do not linger.
        _programmeNames
          ..clear()
          ..addEntries(
            programmes.map((p) => MapEntry<String, String>(p.id, p.name)),
          );
        _markCachedClipsChanged();
      },
    );
  }

  /// Loads all broadcast dates for [programmeId] (cached for [datesTtl]).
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
          for (final entry in dates) entry.id: entry.date,
        };
        _pruneBroadcastDateLookup();
        _markCachedClipsChanged();
      },
    );
  }

  /// Loads all clips/episodes for `(programmeId, dateId)` (cached for [contentsTtl]).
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
      onCommit: (_) => _markCachedClipsChanged(),
    );
  }

  /// Evicts all in-memory programme, date, and content caches.
  void clearCache() {
    _programmesCache.clear();
    _datesCache.clear();
    _contentsCache.clear();
    _programmeNames.clear();
    _broadcastDatesByProgramme.clear();
    _cachedClipsEarliestExpiryMs = null;
    _cachedClipsDirty = false;
    _cachedClipsStream.emit(
      const <CachedEditionClip>[],
      equals: _clipsEquality.equals,
    );
  }

  /// Releases the underlying broadcast stream controller.
  void dispose() {
    unawaited(_cachedClipsStream.close());
  }

  void _pruneBroadcastDateLookup() {
    final activeProgrammeIds = <String>{
      ..._datesCache.snapshotKeys(),
      for (final key in _contentsCache.snapshotKeys()) key.programmeId,
    };
    _broadcastDatesByProgramme.removeWhere(
      (programmeId, _) => !activeProgrammeIds.contains(programmeId),
    );
  }

  void _markCachedClipsChanged() {
    if (_cachedClipsStream.hasListeners) {
      _rebuildCachedClips();
    } else {
      _cachedClipsDirty = true;
    }
  }

  void _rebuildCachedClips() {
    _cachedClipsDirty = false;
    final snapshot = _contentsCache.snapshotWithExpiry();
    _cachedClipsEarliestExpiryMs = snapshot.earliestExpiryMs;

    if (snapshot.values.isEmpty) {
      _cachedClipsStream.emit(
        const <CachedEditionClip>[],
        equals: _clipsEquality.equals,
      );
      return;
    }

    // Reverse LRU->MRU order so most-recently-accessed editions rank first.
    final entries = snapshot.values.entries.toList(growable: false).reversed;
    final clips = <CachedEditionClip>[];

    for (final entry in entries) {
      final programmeId = entry.key.programmeId;
      final dateId = entry.key.dateId;
      final programmeName = _programmeNames[programmeId] ?? programmeId;
      final broadcastDate = _broadcastDatesByProgramme[programmeId]?[dateId];

      for (final content in entry.value) {
        clips.add(
          CachedEditionClip(
            programmeId: programmeId,
            programmeName: programmeName,
            dateId: dateId,
            broadcastDate: broadcastDate,
            content: content,
          ),
        );
      }
    }

    _cachedClipsStream.emit(
      List<CachedEditionClip>.unmodifiable(clips),
      equals: _clipsEquality.equals,
    );
  }

  static int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;
}
