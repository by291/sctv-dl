import 'package:sctv_mobile/core/model/model.dart';

import '../database/sctv_database.dart';

/// Repository managing locally bookmarked single videos backed by Drift SQLite.
///
/// Entries are ordered most-recently-saved first (`saved_at_epoch_ms DESC`,
/// tie-broken by `content_id ASC`) and atomically capped at
/// [SavedVideoDao.defaultMaxEntries] (500) rows on every write.
class SavedVideoRepository {
  final SctvDatabase _database;

  /// Creates a [SavedVideoRepository] backed by [_database].
  SavedVideoRepository(this._database);

  /// Streams all saved video bookmarks ordered most-recently-saved first.
  Stream<List<SavedVideoEntry>> watchAll() {
    return _database.savedVideoDao.watchAll().map(
          (rows) => List<SavedVideoEntry>.unmodifiable(
            rows.map((row) => row.toDomain()),
          ),
        );
  }

  /// Streams whether [contentId] is currently saved, omitting duplicate values.
  Stream<bool> watchIsSaved(String contentId) {
    return _database.savedVideoDao.watchIsSaved(contentId);
  }

  /// Atomically toggles bookmark membership for [entry].
  ///
  /// Returns `true` when [entry] was inserted (trimming to 500 rows), or `false`
  /// when an existing bookmark with the same `contentId` was removed.
  Future<bool> toggle(SavedVideoEntry entry) {
    return _database.savedVideoDao.toggle(entry.toCompanion());
  }

  /// Atomically inserts or updates [entry] while preserving its `savedAtEpochMs`.
  ///
  /// Intended for Undo flows restoring a recently removed bookmark at its
  /// original chronological position.
  Future<void> save(SavedVideoEntry entry) {
    return _database.savedVideoDao.upsertAndTrim(entry.toCompanion());
  }

  /// Deletes the saved bookmark matching [contentId], if present.
  Future<void> remove(String contentId) async {
    await _database.savedVideoDao.deleteByContentId(contentId);
  }

  /// Removes every row from `saved_videos`.
  Future<void> clearAll() async {
    await _database.savedVideoDao.clearAll();
  }
}
