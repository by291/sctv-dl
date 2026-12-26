import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:sctv_mobile/core/model/model.dart';

part 'sctv_database.g.dart';

/// SQLite table backing playback resume positions and the Home "继续观看" shelf.
///
/// Indexed on `updated_at_epoch_ms` so reverse-chronological queries and the
/// 100-entry LRU trim stay fast without scanning the full table. All upstream
/// IDs are stored as text because 19-digit Snowflake identifiers exceed safe
/// floating-point precision on some runtimes.
@DataClassName('WatchHistoryRow')
@TableIndex(name: 'idx_watch_history_updated_at', columns: {#updatedAtEpochMs})
class WatchHistoryTable extends Table {
  @override
  String get tableName => 'watch_history';

  /// Identifier of the watched clip or episode (primary key).
  TextColumn get contentId => text().named('content_id')();

  /// Identifier of the parent programme.
  TextColumn get programmeId => text().named('programme_id')();

  /// Display name of the parent programme at the time of playback.
  TextColumn get programmeName => text().named('programme_name')();

  /// Identifier of the broadcast edition containing this video.
  TextColumn get dateId => text().named('date_id')();

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  TextColumn get broadcastDate => text().named('broadcast_date').nullable()();

  /// Display title of the watched clip or episode.
  TextColumn get title => text().named('title')();

  /// Validated cover image URL, or `null` when unavailable.
  TextColumn get coverUrl => text().named('cover_url').nullable()();

  /// Last saved playback position in milliseconds.
  IntColumn get positionMs => integer().named('position_ms')();

  /// Total video duration in milliseconds (`0` when unknown).
  IntColumn get durationMs => integer().named('duration_ms')();

  /// Unix epoch timestamp in milliseconds when progress was last updated.
  IntColumn get updatedAtEpochMs => integer().named('updated_at_epoch_ms')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{contentId};
}

/// SQLite table backing locally bookmarked single videos.
///
/// Indexed on `saved_at_epoch_ms` so reverse-chronological queries and the
/// 500-entry retention cap avoid full-table scans. Ephemeral stream URLs are
/// intentionally excluded so opening a bookmark always resolves fresh URLs or
/// verified offline files.
@DataClassName('SavedVideoRow')
@TableIndex(name: 'idx_saved_videos_saved_at', columns: {#savedAtEpochMs})
class SavedVideosTable extends Table {
  @override
  String get tableName => 'saved_videos';

  /// Identifier of the bookmarked clip or episode (primary key).
  TextColumn get contentId => text().named('content_id')();

  /// Identifier of the parent programme.
  TextColumn get programmeId => text().named('programme_id')();

  /// Display name of the parent programme when bookmarked.
  TextColumn get programmeName => text().named('programme_name')();

  /// Identifier of the broadcast edition containing this video.
  TextColumn get dateId => text().named('date_id')();

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  TextColumn get broadcastDate => text().named('broadcast_date').nullable()();

  /// Display title of the bookmarked clip or episode.
  TextColumn get title => text().named('title')();

  /// Validated cover image URL, or `null` when unavailable.
  TextColumn get coverUrl => text().named('cover_url').nullable()();

  /// Unix epoch timestamp in milliseconds when the bookmark was created.
  IntColumn get savedAtEpochMs => integer().named('saved_at_epoch_ms')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{contentId};
}

/// SQLite table persisting resumable offline MP4 download tasks across restarts.
///
/// Keyed by `content_id` so each upstream clip maps to at most one record.
/// [status] stores the enum name rather than its ordinal to avoid brittle
/// migrations if enum values are reordered or added later.
@DataClassName('DownloadTaskRow')
@TableIndex(name: 'idx_download_tasks_updated_at', columns: {#updatedAtEpochMs})
class DownloadTasksTable extends Table {
  @override
  String get tableName => 'download_tasks';

  /// Identifier of the video content being downloaded (primary key).
  TextColumn get contentId => text().named('content_id')();

  /// Identifier of the parent programme.
  TextColumn get programmeId => text().named('programme_id')();

  /// Display name of the parent programme.
  TextColumn get programmeName => text().named('programme_name')();

  /// Identifier of the broadcast edition.
  TextColumn get dateId => text().named('date_id')();

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  TextColumn get broadcastDate => text().named('broadcast_date').nullable()();

  /// Display title of the video.
  TextColumn get title => text().named('title')();

  /// Validated cover image URL, or `null` when unavailable.
  TextColumn get coverUrl => text().named('cover_url').nullable()();

  /// Validated upstream media URL selected for this task.
  TextColumn get sourceUrl => text().named('source_url')();

  /// Human-readable quality label (for example, `原画` or `标清`).
  TextColumn get qualityLabel => text().named('quality_label')();

  /// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
  TextColumn get sanitizedFilename => text().named('sanitized_filename')();

  /// Serialized [DownloadStatus] stored via Drift's built-in `textEnum`.
  TextColumn get status => textEnum<DownloadStatus>().named('status')();

  /// Bytes transferred so far.
  IntColumn get downloadedBytes =>
      integer().named('downloaded_bytes').withDefault(const Constant<int>(0))();

  /// Expected total file size in bytes, or `-1` while unknown.
  IntColumn get totalBytes =>
      integer().named('total_bytes').withDefault(const Constant<int>(-1))();

  /// Instantaneous transfer speed in bytes per second.
  IntColumn get speedBytesPerSec => integer()
      .named('speed_bytes_per_sec')
      .withDefault(const Constant<int>(0))();

  /// App-private staging or local readable file path, or `null` if unset.
  TextColumn get localFilePath => text().named('local_file_path').nullable()();

  /// Exported public storage URI or path, or `null` if not yet exported.
  TextColumn get sharedStoragePath =>
      text().named('shared_storage_path').nullable()();

  /// Localized failure detail when [status] is [DownloadStatus.failed].
  TextColumn get errorMessage => text().named('error_message').nullable()();

  /// Unix epoch timestamp in milliseconds when the task was created.
  IntColumn get createdAtEpochMs => integer()
      .named('created_at_epoch_ms')
      .withDefault(const Constant<int>(0))();

  /// Unix epoch timestamp in milliseconds when the task was last updated.
  IntColumn get updatedAtEpochMs => integer()
      .named('updated_at_epoch_ms')
      .withDefault(const Constant<int>(0))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{contentId};
}

/// Data access object for [WatchHistoryTable] with deterministic LRU trimming.
///
/// Queries tie-break equal timestamps by `content_id ASC` so [watchAll] and
/// [trimToLimit] agree on which entries are retained.
@DriftAccessor(tables: <Type>[WatchHistoryTable])
class WatchHistoryDao extends DatabaseAccessor<SctvDatabase>
    with _$WatchHistoryDaoMixin {
  /// Default maximum number of watch history rows retained on upsert.
  static const int defaultMaxEntries = 100;

  /// Creates a [WatchHistoryDao] attached to [db].
  WatchHistoryDao(super.db);

  /// Streams all history rows ordered most-recently-updated first.
  Stream<List<WatchHistoryRow>> watchAll() {
    return (select(watchHistoryTable)
          ..orderBy(<OrderingTerm Function($WatchHistoryTableTable)>[
            (row) => OrderingTerm.desc(row.updatedAtEpochMs),
            (row) => OrderingTerm.asc(row.contentId),
          ]))
        .watch();
  }

  /// Looks up a single watch history row by [contentId].
  Future<WatchHistoryRow?> getByContentId(String contentId) {
    return (select(
      watchHistoryTable,
    )..where((row) => row.contentId.equals(contentId))).getSingleOrNull();
  }

  /// Atomically upserts [entry] and evicts rows beyond [maxEntries].
  ///
  /// Negative limits are coerced to `0` because SQLite treats `LIMIT -1` as
  /// unbounded. Skips [trimToLimit] when updating an existing row (for example,
  /// during periodic 5-second playback progress writes) or while total rows
  /// remain within [safeLimit], avoiding a `DELETE ... NOT IN` subquery and
  /// redundant Drift table-invalidation triggers on every tick.
  Future<void> upsertAndTrim(
    WatchHistoryTableCompanion entry, {
    int maxEntries = defaultMaxEntries,
  }) {
    final safeLimit = maxEntries < 0 ? 0 : maxEntries;
    return transaction(() async {
      final existed =
          entry.contentId.present &&
          await getByContentId(entry.contentId.value) != null;
      await into(watchHistoryTable).insertOnConflictUpdate(entry);

      if (safeLimit == 0 || !existed) {
        final countRow = await customSelect(
          'SELECT COUNT(*) AS cnt FROM watch_history',
        ).getSingle();
        if (countRow.read<int>('cnt') > safeLimit) {
          await trimToLimit(safeLimit);
        }
      }
    });
  }

  /// Deletes all rows outside the top [maxEntries] most-recently-updated entries.
  Future<int> trimToLimit(int maxEntries) {
    final safeLimit = maxEntries < 0 ? 0 : maxEntries;
    return customUpdate(
      'DELETE FROM watch_history '
      'WHERE content_id NOT IN ('
      '  SELECT content_id FROM watch_history '
      '  ORDER BY updated_at_epoch_ms DESC, content_id ASC '
      '  LIMIT ?'
      ')',
      variables: <Variable<Object>>[Variable.withInt(safeLimit)],
      updates: <TableInfo<Table, Object?>>{watchHistoryTable},
    );
  }

  /// Deletes the history row matching [contentId], if present.
  Future<int> deleteByContentId(String contentId) {
    return (delete(
      watchHistoryTable,
    )..where((row) => row.contentId.equals(contentId))).go();
  }

  /// Removes every row from `watch_history`.
  Future<int> clearAll() => delete(watchHistoryTable).go();
}

/// Data access object for [SavedVideosTable] with atomic toggle and retention cap.
///
/// Queries tie-break equal timestamps by `content_id ASC` so [watchAll] and
/// [trimToLimit] agree on deterministic ordering.
@DriftAccessor(tables: <Type>[SavedVideosTable])
class SavedVideoDao extends DatabaseAccessor<SctvDatabase>
    with _$SavedVideoDaoMixin {
  /// Default maximum number of saved video bookmarks retained on upsert.
  static const int defaultMaxEntries = 500;

  /// Creates a [SavedVideoDao] attached to [db].
  SavedVideoDao(super.db);

  /// Streams all saved video rows ordered most-recently-saved first.
  Stream<List<SavedVideoRow>> watchAll() {
    return (select(savedVideosTable)
          ..orderBy(<OrderingTerm Function($SavedVideosTableTable)>[
            (row) => OrderingTerm.desc(row.savedAtEpochMs),
            (row) => OrderingTerm.asc(row.contentId),
          ]))
        .watch();
  }

  /// Streams whether [contentId] is currently bookmarked, deduplicating unchanged emissions.
  Stream<bool> watchIsSaved(String contentId) {
    return (select(savedVideosTable)
          ..where((row) => row.contentId.equals(contentId)))
        .watchSingleOrNull()
        .map((row) => row != null)
        .distinct();
  }

  /// Looks up a single saved video row by [contentId].
  Future<SavedVideoRow?> getByContentId(String contentId) {
    return (select(
      savedVideosTable,
    )..where((row) => row.contentId.equals(contentId))).getSingleOrNull();
  }

  /// Atomically upserts [entry] and evicts rows beyond [maxEntries].
  ///
  /// Negative limits are coerced to `0` because SQLite treats `LIMIT -1` as
  /// unbounded. Skips [trimToLimit] when updating an existing row or while
  /// total rows remain within [safeLimit], avoiding redundant subqueries and
  /// table-invalidation broadcasts.
  Future<void> upsertAndTrim(
    SavedVideosTableCompanion entry, {
    int maxEntries = defaultMaxEntries,
  }) {
    final safeLimit = maxEntries < 0 ? 0 : maxEntries;
    return transaction(() async {
      final existed =
          entry.contentId.present &&
          await getByContentId(entry.contentId.value) != null;
      await into(savedVideosTable).insertOnConflictUpdate(entry);

      if (safeLimit == 0 || !existed) {
        final countRow = await customSelect(
          'SELECT COUNT(*) AS cnt FROM saved_videos',
        ).getSingle();
        if (countRow.read<int>('cnt') > safeLimit) {
          await trimToLimit(safeLimit);
        }
      }
    });
  }

  /// Atomically toggles bookmark state for [entry].
  ///
  /// Returns `true` when inserted, or `false` when an existing row was removed.
  Future<bool> toggle(
    SavedVideosTableCompanion entry, {
    int maxEntries = defaultMaxEntries,
  }) {
    if (!entry.contentId.present) {
      throw ArgumentError.value(
        entry,
        'entry',
        'SavedVideosTableCompanion.contentId must be present when toggling.',
      );
    }

    final safeLimit = maxEntries < 0 ? 0 : maxEntries;
    return transaction(() async {
      final contentId = entry.contentId.value;
      final existing = await getByContentId(contentId);
      if (existing != null) {
        await deleteByContentId(contentId);
        return false;
      }

      await into(savedVideosTable).insertOnConflictUpdate(entry);
      final countRow = await customSelect(
        'SELECT COUNT(*) AS cnt FROM saved_videos',
      ).getSingle();
      if (countRow.read<int>('cnt') > safeLimit) {
        await trimToLimit(safeLimit);
      }
      return true;
    });
  }

  /// Deletes all rows outside the top [maxEntries] most-recently-saved entries.
  Future<int> trimToLimit(int maxEntries) {
    final safeLimit = maxEntries < 0 ? 0 : maxEntries;
    return customUpdate(
      'DELETE FROM saved_videos '
      'WHERE content_id NOT IN ('
      '  SELECT content_id FROM saved_videos '
      '  ORDER BY saved_at_epoch_ms DESC, content_id ASC '
      '  LIMIT ?'
      ')',
      variables: <Variable<Object>>[Variable.withInt(safeLimit)],
      updates: <TableInfo<Table, Object?>>{savedVideosTable},
    );
  }

  /// Deletes the saved video row matching [contentId], if present.
  Future<int> deleteByContentId(String contentId) {
    return (delete(
      savedVideosTable,
    )..where((row) => row.contentId.equals(contentId))).go();
  }

  /// Removes every row from `saved_videos`.
  Future<int> clearAll() => delete(savedVideosTable).go();
}

/// Data access object for [DownloadTasksTable].
@DriftAccessor(tables: <Type>[DownloadTasksTable])
class DownloadTaskDao extends DatabaseAccessor<SctvDatabase>
    with _$DownloadTaskDaoMixin {
  /// Creates a [DownloadTaskDao] attached to [db].
  DownloadTaskDao(super.db);

  /// Streams all download task rows ordered most-recently-updated first.
  Stream<List<DownloadTaskRow>> watchAll() {
    return (select(downloadTasksTable)
          ..orderBy(<OrderingTerm Function($DownloadTasksTableTable)>[
            (row) => OrderingTerm.desc(row.updatedAtEpochMs),
            (row) => OrderingTerm.asc(row.contentId),
          ]))
        .watch();
  }

  /// Looks up a single download task row by [contentId].
  Future<DownloadTaskRow?> getByContentId(String contentId) {
    return (select(
      downloadTasksTable,
    )..where((row) => row.contentId.equals(contentId))).getSingleOrNull();
  }

  /// Inserts or updates [entry] keyed by `content_id`.
  Future<void> upsert(DownloadTasksTableCompanion entry) {
    return into(downloadTasksTable).insertOnConflictUpdate(entry);
  }

  /// Deletes the download task row matching [contentId], if present.
  Future<int> deleteByContentId(String contentId) {
    return (delete(
      downloadTasksTable,
    )..where((row) => row.contentId.equals(contentId))).go();
  }

  /// Removes every row from `download_tasks`.
  Future<int> clearAll() => delete(downloadTasksTable).go();
}

/// Drift SQLite database storing watch history, bookmarks, and download tasks.
@DriftDatabase(
  tables: <Type>[WatchHistoryTable, SavedVideosTable, DownloadTasksTable],
  daos: <Type>[WatchHistoryDao, SavedVideoDao, DownloadTaskDao],
)
class SctvDatabase extends _$SctvDatabase {
  /// Creates an [SctvDatabase] backed by [e] (for example, `NativeDatabase.memory()`).
  SctvDatabase(super.e);

  /// Opens the persistent on-device SQLite database named `sctv_mobile`.
  factory SctvDatabase.open() {
    return SctvDatabase(driftDatabase(name: 'sctv_mobile'));
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
    },
  );
}

/// Domain mapping helpers for [WatchHistoryRow].
extension WatchHistoryRowMapping on WatchHistoryRow {
  /// Converts this SQLite row into an immutable [WatchHistoryEntry].
  WatchHistoryEntry toDomain() {
    return WatchHistoryEntry(
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: broadcastDate,
      contentId: contentId,
      title: title,
      coverUrl: coverUrl,
      positionMs: positionMs,
      durationMs: durationMs,
      updatedAtEpochMs: updatedAtEpochMs,
    );
  }
}

/// Companion mapping helpers for [WatchHistoryEntry].
extension WatchHistoryEntryMapping on WatchHistoryEntry {
  /// Converts this domain model into a [WatchHistoryTableCompanion] for upsert.
  WatchHistoryTableCompanion toCompanion() {
    return WatchHistoryTableCompanion.insert(
      contentId: contentId,
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: Value<String?>(broadcastDate),
      title: title,
      coverUrl: Value<String?>(coverUrl),
      positionMs: positionMs,
      durationMs: durationMs,
      updatedAtEpochMs: updatedAtEpochMs,
    );
  }
}

/// Domain mapping helpers for [SavedVideoRow].
extension SavedVideoRowMapping on SavedVideoRow {
  /// Converts this SQLite row into an immutable [SavedVideoEntry].
  SavedVideoEntry toDomain() {
    return SavedVideoEntry(
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: broadcastDate,
      contentId: contentId,
      title: title,
      coverUrl: coverUrl,
      savedAtEpochMs: savedAtEpochMs,
    );
  }
}

/// Companion mapping helpers for [SavedVideoEntry].
extension SavedVideoEntryMapping on SavedVideoEntry {
  /// Converts this domain model into a [SavedVideosTableCompanion] for upsert.
  SavedVideosTableCompanion toCompanion() {
    return SavedVideosTableCompanion.insert(
      contentId: contentId,
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: Value<String?>(broadcastDate),
      title: title,
      coverUrl: Value<String?>(coverUrl),
      savedAtEpochMs: savedAtEpochMs,
    );
  }
}

/// Domain mapping helpers for [DownloadTaskRow].
extension DownloadTaskRowMapping on DownloadTaskRow {
  /// Converts this SQLite row into an immutable [DownloadTaskRecord].
  ///
  /// Unrecognized [status] values degrade safely to [DownloadStatus.failed] so
  /// corrupted persisted state never auto-starts or masquerades as completed.
  DownloadTaskRecord toDomain() {
    return DownloadTaskRecord(
      contentId: contentId,
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: broadcastDate,
      title: title,
      coverUrl: coverUrl,
      sourceUrl: sourceUrl,
      qualityLabel: qualityLabel,
      sanitizedFilename: sanitizedFilename,
      status: status,
      downloadedBytes: downloadedBytes,
      totalBytes: totalBytes,
      speedBytesPerSec: speedBytesPerSec,
      localFilePath: localFilePath,
      sharedStoragePath: sharedStoragePath,
      errorMessage: errorMessage,
      createdAtEpochMs: createdAtEpochMs,
      updatedAtEpochMs: updatedAtEpochMs,
    );
  }
}

/// Companion mapping helpers for [DownloadTaskRecord].
extension DownloadTaskRecordMapping on DownloadTaskRecord {
  /// Converts this domain model into a [DownloadTasksTableCompanion] for upsert.
  DownloadTasksTableCompanion toCompanion() {
    return DownloadTasksTableCompanion.insert(
      contentId: contentId,
      programmeId: programmeId,
      programmeName: programmeName,
      dateId: dateId,
      broadcastDate: Value<String?>(broadcastDate),
      title: title,
      coverUrl: Value<String?>(coverUrl),
      sourceUrl: sourceUrl,
      qualityLabel: qualityLabel,
      sanitizedFilename: sanitizedFilename,
      status: status,
      downloadedBytes: Value<int>(downloadedBytes),
      totalBytes: Value<int>(totalBytes),
      speedBytesPerSec: Value<int>(speedBytesPerSec),
      localFilePath: Value<String?>(localFilePath),
      sharedStoragePath: Value<String?>(sharedStoragePath),
      errorMessage: Value<String?>(errorMessage),
      createdAtEpochMs: Value<int>(createdAtEpochMs),
      updatedAtEpochMs: Value<int>(updatedAtEpochMs),
    );
  }
}
