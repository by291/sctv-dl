import 'package:sctv_mobile/core/model/model.dart';

import '../database/sctv_database.dart';

/// Repository managing persisted playback history backed by Drift SQLite.
///
/// Entries are ordered most-recently-updated first (`updated_at_epoch_ms DESC`,
/// tie-broken by `content_id ASC`) and atomically capped at
/// [WatchHistoryDao.defaultMaxEntries] (100) rows on every [upsert].
class WatchHistoryRepository {
  final SctvDatabase _database;

  /// Creates a [WatchHistoryRepository] backed by [_database].
  WatchHistoryRepository(this._database);

  /// Streams all watch history entries ordered most-recently-updated first.
  Stream<List<WatchHistoryEntry>> watchAll() {
    return _database.watchHistoryDao.watchAll().map(
          (rows) => List<WatchHistoryEntry>.unmodifiable(
            rows.map((row) => row.toDomain()),
          ),
        );
  }

  /// Fetches a single watch history entry by [contentId], or `null` if absent.
  Future<WatchHistoryEntry?> getByContentId(String contentId) async {
    final row = await _database.watchHistoryDao.getByContentId(contentId);
    return row?.toDomain();
  }

  /// Atomically upserts [entry] and trims `watch_history` to the 100 most recent rows.
  Future<void> upsert(WatchHistoryEntry entry) {
    return _database.watchHistoryDao.upsertAndTrim(entry.toCompanion());
  }

  /// Deletes the history entry matching [contentId], if present.
  Future<void> remove(String contentId) async {
    await _database.watchHistoryDao.deleteByContentId(contentId);
  }

  /// Removes every row from `watch_history`.
  Future<void> clearAll() async {
    await _database.watchHistoryDao.clearAll();
  }
}
