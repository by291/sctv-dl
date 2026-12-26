// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sctv_database.dart';

// ignore_for_file: type=lint
mixin _$WatchHistoryDaoMixin on DatabaseAccessor<SctvDatabase> {
  $WatchHistoryTableTable get watchHistoryTable =>
      attachedDatabase.watchHistoryTable;
  WatchHistoryDaoManager get managers => WatchHistoryDaoManager(this);
}

class WatchHistoryDaoManager {
  final _$WatchHistoryDaoMixin _db;
  WatchHistoryDaoManager(this._db);
  $$WatchHistoryTableTableTableManager get watchHistoryTable =>
      $$WatchHistoryTableTableTableManager(
        _db.attachedDatabase,
        _db.watchHistoryTable,
      );
}

mixin _$SavedVideoDaoMixin on DatabaseAccessor<SctvDatabase> {
  $SavedVideosTableTable get savedVideosTable =>
      attachedDatabase.savedVideosTable;
  SavedVideoDaoManager get managers => SavedVideoDaoManager(this);
}

class SavedVideoDaoManager {
  final _$SavedVideoDaoMixin _db;
  SavedVideoDaoManager(this._db);
  $$SavedVideosTableTableTableManager get savedVideosTable =>
      $$SavedVideosTableTableTableManager(
        _db.attachedDatabase,
        _db.savedVideosTable,
      );
}

mixin _$DownloadTaskDaoMixin on DatabaseAccessor<SctvDatabase> {
  $DownloadTasksTableTable get downloadTasksTable =>
      attachedDatabase.downloadTasksTable;
  DownloadTaskDaoManager get managers => DownloadTaskDaoManager(this);
}

class DownloadTaskDaoManager {
  final _$DownloadTaskDaoMixin _db;
  DownloadTaskDaoManager(this._db);
  $$DownloadTasksTableTableTableManager get downloadTasksTable =>
      $$DownloadTasksTableTableTableManager(
        _db.attachedDatabase,
        _db.downloadTasksTable,
      );
}

class $WatchHistoryTableTable extends WatchHistoryTable
    with TableInfo<$WatchHistoryTableTable, WatchHistoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WatchHistoryTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _contentIdMeta = const VerificationMeta(
    'contentId',
  );
  @override
  late final GeneratedColumn<String> contentId = GeneratedColumn<String>(
    'content_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeIdMeta = const VerificationMeta(
    'programmeId',
  );
  @override
  late final GeneratedColumn<String> programmeId = GeneratedColumn<String>(
    'programme_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeNameMeta = const VerificationMeta(
    'programmeName',
  );
  @override
  late final GeneratedColumn<String> programmeName = GeneratedColumn<String>(
    'programme_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateIdMeta = const VerificationMeta('dateId');
  @override
  late final GeneratedColumn<String> dateId = GeneratedColumn<String>(
    'date_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _broadcastDateMeta = const VerificationMeta(
    'broadcastDate',
  );
  @override
  late final GeneratedColumn<String> broadcastDate = GeneratedColumn<String>(
    'broadcast_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMsMeta = const VerificationMeta(
    'positionMs',
  );
  @override
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtEpochMsMeta = const VerificationMeta(
    'updatedAtEpochMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtEpochMs = GeneratedColumn<int>(
    'updated_at_epoch_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    positionMs,
    durationMs,
    updatedAtEpochMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'watch_history';
  @override
  VerificationContext validateIntegrity(
    Insertable<WatchHistoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('content_id')) {
      context.handle(
        _contentIdMeta,
        contentId.isAcceptableOrUnknown(data['content_id']!, _contentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_contentIdMeta);
    }
    if (data.containsKey('programme_id')) {
      context.handle(
        _programmeIdMeta,
        programmeId.isAcceptableOrUnknown(
          data['programme_id']!,
          _programmeIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeIdMeta);
    }
    if (data.containsKey('programme_name')) {
      context.handle(
        _programmeNameMeta,
        programmeName.isAcceptableOrUnknown(
          data['programme_name']!,
          _programmeNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeNameMeta);
    }
    if (data.containsKey('date_id')) {
      context.handle(
        _dateIdMeta,
        dateId.isAcceptableOrUnknown(data['date_id']!, _dateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_dateIdMeta);
    }
    if (data.containsKey('broadcast_date')) {
      context.handle(
        _broadcastDateMeta,
        broadcastDate.isAcceptableOrUnknown(
          data['broadcast_date']!,
          _broadcastDateMeta,
        ),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('position_ms')) {
      context.handle(
        _positionMsMeta,
        positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMsMeta);
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('updated_at_epoch_ms')) {
      context.handle(
        _updatedAtEpochMsMeta,
        updatedAtEpochMs.isAcceptableOrUnknown(
          data['updated_at_epoch_ms']!,
          _updatedAtEpochMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtEpochMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {contentId};
  @override
  WatchHistoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WatchHistoryRow(
      contentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_id'],
      )!,
      programmeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_id'],
      )!,
      programmeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_name'],
      )!,
      dateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_id'],
      )!,
      broadcastDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}broadcast_date'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      positionMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position_ms'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      updatedAtEpochMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_epoch_ms'],
      )!,
    );
  }

  @override
  $WatchHistoryTableTable createAlias(String alias) {
    return $WatchHistoryTableTable(attachedDatabase, alias);
  }
}

class WatchHistoryRow extends DataClass implements Insertable<WatchHistoryRow> {
  /// Identifier of the watched clip or episode (primary key).
  final String contentId;

  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme at the time of playback.
  final String programmeName;

  /// Identifier of the broadcast edition containing this video.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Display title of the watched clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Last saved playback position in milliseconds.
  final int positionMs;

  /// Total video duration in milliseconds (`0` when unknown).
  final int durationMs;

  /// Unix epoch timestamp in milliseconds when progress was last updated.
  final int updatedAtEpochMs;
  const WatchHistoryRow({
    required this.contentId,
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    this.broadcastDate,
    required this.title,
    this.coverUrl,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAtEpochMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['content_id'] = Variable<String>(contentId);
    map['programme_id'] = Variable<String>(programmeId);
    map['programme_name'] = Variable<String>(programmeName);
    map['date_id'] = Variable<String>(dateId);
    if (!nullToAbsent || broadcastDate != null) {
      map['broadcast_date'] = Variable<String>(broadcastDate);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    map['position_ms'] = Variable<int>(positionMs);
    map['duration_ms'] = Variable<int>(durationMs);
    map['updated_at_epoch_ms'] = Variable<int>(updatedAtEpochMs);
    return map;
  }

  WatchHistoryTableCompanion toCompanion(bool nullToAbsent) {
    return WatchHistoryTableCompanion(
      contentId: Value(contentId),
      programmeId: Value(programmeId),
      programmeName: Value(programmeName),
      dateId: Value(dateId),
      broadcastDate: broadcastDate == null && nullToAbsent
          ? const Value.absent()
          : Value(broadcastDate),
      title: Value(title),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      positionMs: Value(positionMs),
      durationMs: Value(durationMs),
      updatedAtEpochMs: Value(updatedAtEpochMs),
    );
  }

  factory WatchHistoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WatchHistoryRow(
      contentId: serializer.fromJson<String>(json['contentId']),
      programmeId: serializer.fromJson<String>(json['programmeId']),
      programmeName: serializer.fromJson<String>(json['programmeName']),
      dateId: serializer.fromJson<String>(json['dateId']),
      broadcastDate: serializer.fromJson<String?>(json['broadcastDate']),
      title: serializer.fromJson<String>(json['title']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      positionMs: serializer.fromJson<int>(json['positionMs']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      updatedAtEpochMs: serializer.fromJson<int>(json['updatedAtEpochMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'contentId': serializer.toJson<String>(contentId),
      'programmeId': serializer.toJson<String>(programmeId),
      'programmeName': serializer.toJson<String>(programmeName),
      'dateId': serializer.toJson<String>(dateId),
      'broadcastDate': serializer.toJson<String?>(broadcastDate),
      'title': serializer.toJson<String>(title),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'positionMs': serializer.toJson<int>(positionMs),
      'durationMs': serializer.toJson<int>(durationMs),
      'updatedAtEpochMs': serializer.toJson<int>(updatedAtEpochMs),
    };
  }

  WatchHistoryRow copyWith({
    String? contentId,
    String? programmeId,
    String? programmeName,
    String? dateId,
    Value<String?> broadcastDate = const Value.absent(),
    String? title,
    Value<String?> coverUrl = const Value.absent(),
    int? positionMs,
    int? durationMs,
    int? updatedAtEpochMs,
  }) => WatchHistoryRow(
    contentId: contentId ?? this.contentId,
    programmeId: programmeId ?? this.programmeId,
    programmeName: programmeName ?? this.programmeName,
    dateId: dateId ?? this.dateId,
    broadcastDate: broadcastDate.present
        ? broadcastDate.value
        : this.broadcastDate,
    title: title ?? this.title,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    positionMs: positionMs ?? this.positionMs,
    durationMs: durationMs ?? this.durationMs,
    updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
  );
  WatchHistoryRow copyWithCompanion(WatchHistoryTableCompanion data) {
    return WatchHistoryRow(
      contentId: data.contentId.present ? data.contentId.value : this.contentId,
      programmeId: data.programmeId.present
          ? data.programmeId.value
          : this.programmeId,
      programmeName: data.programmeName.present
          ? data.programmeName.value
          : this.programmeName,
      dateId: data.dateId.present ? data.dateId.value : this.dateId,
      broadcastDate: data.broadcastDate.present
          ? data.broadcastDate.value
          : this.broadcastDate,
      title: data.title.present ? data.title.value : this.title,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      positionMs: data.positionMs.present
          ? data.positionMs.value
          : this.positionMs,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      updatedAtEpochMs: data.updatedAtEpochMs.present
          ? data.updatedAtEpochMs.value
          : this.updatedAtEpochMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WatchHistoryRow(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('positionMs: $positionMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('updatedAtEpochMs: $updatedAtEpochMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    positionMs,
    durationMs,
    updatedAtEpochMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WatchHistoryRow &&
          other.contentId == this.contentId &&
          other.programmeId == this.programmeId &&
          other.programmeName == this.programmeName &&
          other.dateId == this.dateId &&
          other.broadcastDate == this.broadcastDate &&
          other.title == this.title &&
          other.coverUrl == this.coverUrl &&
          other.positionMs == this.positionMs &&
          other.durationMs == this.durationMs &&
          other.updatedAtEpochMs == this.updatedAtEpochMs);
}

class WatchHistoryTableCompanion extends UpdateCompanion<WatchHistoryRow> {
  final Value<String> contentId;
  final Value<String> programmeId;
  final Value<String> programmeName;
  final Value<String> dateId;
  final Value<String?> broadcastDate;
  final Value<String> title;
  final Value<String?> coverUrl;
  final Value<int> positionMs;
  final Value<int> durationMs;
  final Value<int> updatedAtEpochMs;
  final Value<int> rowid;
  const WatchHistoryTableCompanion({
    this.contentId = const Value.absent(),
    this.programmeId = const Value.absent(),
    this.programmeName = const Value.absent(),
    this.dateId = const Value.absent(),
    this.broadcastDate = const Value.absent(),
    this.title = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.updatedAtEpochMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WatchHistoryTableCompanion.insert({
    required String contentId,
    required String programmeId,
    required String programmeName,
    required String dateId,
    this.broadcastDate = const Value.absent(),
    required String title,
    this.coverUrl = const Value.absent(),
    required int positionMs,
    required int durationMs,
    required int updatedAtEpochMs,
    this.rowid = const Value.absent(),
  }) : contentId = Value(contentId),
       programmeId = Value(programmeId),
       programmeName = Value(programmeName),
       dateId = Value(dateId),
       title = Value(title),
       positionMs = Value(positionMs),
       durationMs = Value(durationMs),
       updatedAtEpochMs = Value(updatedAtEpochMs);
  static Insertable<WatchHistoryRow> custom({
    Expression<String>? contentId,
    Expression<String>? programmeId,
    Expression<String>? programmeName,
    Expression<String>? dateId,
    Expression<String>? broadcastDate,
    Expression<String>? title,
    Expression<String>? coverUrl,
    Expression<int>? positionMs,
    Expression<int>? durationMs,
    Expression<int>? updatedAtEpochMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (contentId != null) 'content_id': contentId,
      if (programmeId != null) 'programme_id': programmeId,
      if (programmeName != null) 'programme_name': programmeName,
      if (dateId != null) 'date_id': dateId,
      if (broadcastDate != null) 'broadcast_date': broadcastDate,
      if (title != null) 'title': title,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (positionMs != null) 'position_ms': positionMs,
      if (durationMs != null) 'duration_ms': durationMs,
      if (updatedAtEpochMs != null) 'updated_at_epoch_ms': updatedAtEpochMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WatchHistoryTableCompanion copyWith({
    Value<String>? contentId,
    Value<String>? programmeId,
    Value<String>? programmeName,
    Value<String>? dateId,
    Value<String?>? broadcastDate,
    Value<String>? title,
    Value<String?>? coverUrl,
    Value<int>? positionMs,
    Value<int>? durationMs,
    Value<int>? updatedAtEpochMs,
    Value<int>? rowid,
  }) {
    return WatchHistoryTableCompanion(
      contentId: contentId ?? this.contentId,
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: broadcastDate ?? this.broadcastDate,
      title: title ?? this.title,
      coverUrl: coverUrl ?? this.coverUrl,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (contentId.present) {
      map['content_id'] = Variable<String>(contentId.value);
    }
    if (programmeId.present) {
      map['programme_id'] = Variable<String>(programmeId.value);
    }
    if (programmeName.present) {
      map['programme_name'] = Variable<String>(programmeName.value);
    }
    if (dateId.present) {
      map['date_id'] = Variable<String>(dateId.value);
    }
    if (broadcastDate.present) {
      map['broadcast_date'] = Variable<String>(broadcastDate.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (updatedAtEpochMs.present) {
      map['updated_at_epoch_ms'] = Variable<int>(updatedAtEpochMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WatchHistoryTableCompanion(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('positionMs: $positionMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('updatedAtEpochMs: $updatedAtEpochMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SavedVideosTableTable extends SavedVideosTable
    with TableInfo<$SavedVideosTableTable, SavedVideoRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedVideosTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _contentIdMeta = const VerificationMeta(
    'contentId',
  );
  @override
  late final GeneratedColumn<String> contentId = GeneratedColumn<String>(
    'content_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeIdMeta = const VerificationMeta(
    'programmeId',
  );
  @override
  late final GeneratedColumn<String> programmeId = GeneratedColumn<String>(
    'programme_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeNameMeta = const VerificationMeta(
    'programmeName',
  );
  @override
  late final GeneratedColumn<String> programmeName = GeneratedColumn<String>(
    'programme_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateIdMeta = const VerificationMeta('dateId');
  @override
  late final GeneratedColumn<String> dateId = GeneratedColumn<String>(
    'date_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _broadcastDateMeta = const VerificationMeta(
    'broadcastDate',
  );
  @override
  late final GeneratedColumn<String> broadcastDate = GeneratedColumn<String>(
    'broadcast_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _savedAtEpochMsMeta = const VerificationMeta(
    'savedAtEpochMs',
  );
  @override
  late final GeneratedColumn<int> savedAtEpochMs = GeneratedColumn<int>(
    'saved_at_epoch_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    savedAtEpochMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_videos';
  @override
  VerificationContext validateIntegrity(
    Insertable<SavedVideoRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('content_id')) {
      context.handle(
        _contentIdMeta,
        contentId.isAcceptableOrUnknown(data['content_id']!, _contentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_contentIdMeta);
    }
    if (data.containsKey('programme_id')) {
      context.handle(
        _programmeIdMeta,
        programmeId.isAcceptableOrUnknown(
          data['programme_id']!,
          _programmeIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeIdMeta);
    }
    if (data.containsKey('programme_name')) {
      context.handle(
        _programmeNameMeta,
        programmeName.isAcceptableOrUnknown(
          data['programme_name']!,
          _programmeNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeNameMeta);
    }
    if (data.containsKey('date_id')) {
      context.handle(
        _dateIdMeta,
        dateId.isAcceptableOrUnknown(data['date_id']!, _dateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_dateIdMeta);
    }
    if (data.containsKey('broadcast_date')) {
      context.handle(
        _broadcastDateMeta,
        broadcastDate.isAcceptableOrUnknown(
          data['broadcast_date']!,
          _broadcastDateMeta,
        ),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('saved_at_epoch_ms')) {
      context.handle(
        _savedAtEpochMsMeta,
        savedAtEpochMs.isAcceptableOrUnknown(
          data['saved_at_epoch_ms']!,
          _savedAtEpochMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_savedAtEpochMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {contentId};
  @override
  SavedVideoRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedVideoRow(
      contentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_id'],
      )!,
      programmeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_id'],
      )!,
      programmeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_name'],
      )!,
      dateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_id'],
      )!,
      broadcastDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}broadcast_date'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      savedAtEpochMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}saved_at_epoch_ms'],
      )!,
    );
  }

  @override
  $SavedVideosTableTable createAlias(String alias) {
    return $SavedVideosTableTable(attachedDatabase, alias);
  }
}

class SavedVideoRow extends DataClass implements Insertable<SavedVideoRow> {
  /// Identifier of the bookmarked clip or episode (primary key).
  final String contentId;

  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme when bookmarked.
  final String programmeName;

  /// Identifier of the broadcast edition containing this video.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Display title of the bookmarked clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Unix epoch timestamp in milliseconds when the bookmark was created.
  final int savedAtEpochMs;
  const SavedVideoRow({
    required this.contentId,
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    this.broadcastDate,
    required this.title,
    this.coverUrl,
    required this.savedAtEpochMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['content_id'] = Variable<String>(contentId);
    map['programme_id'] = Variable<String>(programmeId);
    map['programme_name'] = Variable<String>(programmeName);
    map['date_id'] = Variable<String>(dateId);
    if (!nullToAbsent || broadcastDate != null) {
      map['broadcast_date'] = Variable<String>(broadcastDate);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    map['saved_at_epoch_ms'] = Variable<int>(savedAtEpochMs);
    return map;
  }

  SavedVideosTableCompanion toCompanion(bool nullToAbsent) {
    return SavedVideosTableCompanion(
      contentId: Value(contentId),
      programmeId: Value(programmeId),
      programmeName: Value(programmeName),
      dateId: Value(dateId),
      broadcastDate: broadcastDate == null && nullToAbsent
          ? const Value.absent()
          : Value(broadcastDate),
      title: Value(title),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      savedAtEpochMs: Value(savedAtEpochMs),
    );
  }

  factory SavedVideoRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedVideoRow(
      contentId: serializer.fromJson<String>(json['contentId']),
      programmeId: serializer.fromJson<String>(json['programmeId']),
      programmeName: serializer.fromJson<String>(json['programmeName']),
      dateId: serializer.fromJson<String>(json['dateId']),
      broadcastDate: serializer.fromJson<String?>(json['broadcastDate']),
      title: serializer.fromJson<String>(json['title']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      savedAtEpochMs: serializer.fromJson<int>(json['savedAtEpochMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'contentId': serializer.toJson<String>(contentId),
      'programmeId': serializer.toJson<String>(programmeId),
      'programmeName': serializer.toJson<String>(programmeName),
      'dateId': serializer.toJson<String>(dateId),
      'broadcastDate': serializer.toJson<String?>(broadcastDate),
      'title': serializer.toJson<String>(title),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'savedAtEpochMs': serializer.toJson<int>(savedAtEpochMs),
    };
  }

  SavedVideoRow copyWith({
    String? contentId,
    String? programmeId,
    String? programmeName,
    String? dateId,
    Value<String?> broadcastDate = const Value.absent(),
    String? title,
    Value<String?> coverUrl = const Value.absent(),
    int? savedAtEpochMs,
  }) => SavedVideoRow(
    contentId: contentId ?? this.contentId,
    programmeId: programmeId ?? this.programmeId,
    programmeName: programmeName ?? this.programmeName,
    dateId: dateId ?? this.dateId,
    broadcastDate: broadcastDate.present
        ? broadcastDate.value
        : this.broadcastDate,
    title: title ?? this.title,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    savedAtEpochMs: savedAtEpochMs ?? this.savedAtEpochMs,
  );
  SavedVideoRow copyWithCompanion(SavedVideosTableCompanion data) {
    return SavedVideoRow(
      contentId: data.contentId.present ? data.contentId.value : this.contentId,
      programmeId: data.programmeId.present
          ? data.programmeId.value
          : this.programmeId,
      programmeName: data.programmeName.present
          ? data.programmeName.value
          : this.programmeName,
      dateId: data.dateId.present ? data.dateId.value : this.dateId,
      broadcastDate: data.broadcastDate.present
          ? data.broadcastDate.value
          : this.broadcastDate,
      title: data.title.present ? data.title.value : this.title,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      savedAtEpochMs: data.savedAtEpochMs.present
          ? data.savedAtEpochMs.value
          : this.savedAtEpochMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedVideoRow(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('savedAtEpochMs: $savedAtEpochMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    savedAtEpochMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedVideoRow &&
          other.contentId == this.contentId &&
          other.programmeId == this.programmeId &&
          other.programmeName == this.programmeName &&
          other.dateId == this.dateId &&
          other.broadcastDate == this.broadcastDate &&
          other.title == this.title &&
          other.coverUrl == this.coverUrl &&
          other.savedAtEpochMs == this.savedAtEpochMs);
}

class SavedVideosTableCompanion extends UpdateCompanion<SavedVideoRow> {
  final Value<String> contentId;
  final Value<String> programmeId;
  final Value<String> programmeName;
  final Value<String> dateId;
  final Value<String?> broadcastDate;
  final Value<String> title;
  final Value<String?> coverUrl;
  final Value<int> savedAtEpochMs;
  final Value<int> rowid;
  const SavedVideosTableCompanion({
    this.contentId = const Value.absent(),
    this.programmeId = const Value.absent(),
    this.programmeName = const Value.absent(),
    this.dateId = const Value.absent(),
    this.broadcastDate = const Value.absent(),
    this.title = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.savedAtEpochMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedVideosTableCompanion.insert({
    required String contentId,
    required String programmeId,
    required String programmeName,
    required String dateId,
    this.broadcastDate = const Value.absent(),
    required String title,
    this.coverUrl = const Value.absent(),
    required int savedAtEpochMs,
    this.rowid = const Value.absent(),
  }) : contentId = Value(contentId),
       programmeId = Value(programmeId),
       programmeName = Value(programmeName),
       dateId = Value(dateId),
       title = Value(title),
       savedAtEpochMs = Value(savedAtEpochMs);
  static Insertable<SavedVideoRow> custom({
    Expression<String>? contentId,
    Expression<String>? programmeId,
    Expression<String>? programmeName,
    Expression<String>? dateId,
    Expression<String>? broadcastDate,
    Expression<String>? title,
    Expression<String>? coverUrl,
    Expression<int>? savedAtEpochMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (contentId != null) 'content_id': contentId,
      if (programmeId != null) 'programme_id': programmeId,
      if (programmeName != null) 'programme_name': programmeName,
      if (dateId != null) 'date_id': dateId,
      if (broadcastDate != null) 'broadcast_date': broadcastDate,
      if (title != null) 'title': title,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (savedAtEpochMs != null) 'saved_at_epoch_ms': savedAtEpochMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedVideosTableCompanion copyWith({
    Value<String>? contentId,
    Value<String>? programmeId,
    Value<String>? programmeName,
    Value<String>? dateId,
    Value<String?>? broadcastDate,
    Value<String>? title,
    Value<String?>? coverUrl,
    Value<int>? savedAtEpochMs,
    Value<int>? rowid,
  }) {
    return SavedVideosTableCompanion(
      contentId: contentId ?? this.contentId,
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: broadcastDate ?? this.broadcastDate,
      title: title ?? this.title,
      coverUrl: coverUrl ?? this.coverUrl,
      savedAtEpochMs: savedAtEpochMs ?? this.savedAtEpochMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (contentId.present) {
      map['content_id'] = Variable<String>(contentId.value);
    }
    if (programmeId.present) {
      map['programme_id'] = Variable<String>(programmeId.value);
    }
    if (programmeName.present) {
      map['programme_name'] = Variable<String>(programmeName.value);
    }
    if (dateId.present) {
      map['date_id'] = Variable<String>(dateId.value);
    }
    if (broadcastDate.present) {
      map['broadcast_date'] = Variable<String>(broadcastDate.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (savedAtEpochMs.present) {
      map['saved_at_epoch_ms'] = Variable<int>(savedAtEpochMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedVideosTableCompanion(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('savedAtEpochMs: $savedAtEpochMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DownloadTasksTableTable extends DownloadTasksTable
    with TableInfo<$DownloadTasksTableTable, DownloadTaskRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DownloadTasksTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _contentIdMeta = const VerificationMeta(
    'contentId',
  );
  @override
  late final GeneratedColumn<String> contentId = GeneratedColumn<String>(
    'content_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeIdMeta = const VerificationMeta(
    'programmeId',
  );
  @override
  late final GeneratedColumn<String> programmeId = GeneratedColumn<String>(
    'programme_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _programmeNameMeta = const VerificationMeta(
    'programmeName',
  );
  @override
  late final GeneratedColumn<String> programmeName = GeneratedColumn<String>(
    'programme_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateIdMeta = const VerificationMeta('dateId');
  @override
  late final GeneratedColumn<String> dateId = GeneratedColumn<String>(
    'date_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _broadcastDateMeta = const VerificationMeta(
    'broadcastDate',
  );
  @override
  late final GeneratedColumn<String> broadcastDate = GeneratedColumn<String>(
    'broadcast_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceUrlMeta = const VerificationMeta(
    'sourceUrl',
  );
  @override
  late final GeneratedColumn<String> sourceUrl = GeneratedColumn<String>(
    'source_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _qualityLabelMeta = const VerificationMeta(
    'qualityLabel',
  );
  @override
  late final GeneratedColumn<String> qualityLabel = GeneratedColumn<String>(
    'quality_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sanitizedFilenameMeta = const VerificationMeta(
    'sanitizedFilename',
  );
  @override
  late final GeneratedColumn<String> sanitizedFilename =
      GeneratedColumn<String>(
        'sanitized_filename',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  @override
  late final GeneratedColumnWithTypeConverter<DownloadStatus, String> status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DownloadStatus>(
        $DownloadTasksTableTable.$converterstatus,
      );
  static const VerificationMeta _downloadedBytesMeta = const VerificationMeta(
    'downloadedBytes',
  );
  @override
  late final GeneratedColumn<int> downloadedBytes = GeneratedColumn<int>(
    'downloaded_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _totalBytesMeta = const VerificationMeta(
    'totalBytes',
  );
  @override
  late final GeneratedColumn<int> totalBytes = GeneratedColumn<int>(
    'total_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(-1),
  );
  static const VerificationMeta _speedBytesPerSecMeta = const VerificationMeta(
    'speedBytesPerSec',
  );
  @override
  late final GeneratedColumn<int> speedBytesPerSec = GeneratedColumn<int>(
    'speed_bytes_per_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _localFilePathMeta = const VerificationMeta(
    'localFilePath',
  );
  @override
  late final GeneratedColumn<String> localFilePath = GeneratedColumn<String>(
    'local_file_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sharedStoragePathMeta = const VerificationMeta(
    'sharedStoragePath',
  );
  @override
  late final GeneratedColumn<String> sharedStoragePath =
      GeneratedColumn<String>(
        'shared_storage_path',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _errorMessageMeta = const VerificationMeta(
    'errorMessage',
  );
  @override
  late final GeneratedColumn<String> errorMessage = GeneratedColumn<String>(
    'error_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtEpochMsMeta = const VerificationMeta(
    'createdAtEpochMs',
  );
  @override
  late final GeneratedColumn<int> createdAtEpochMs = GeneratedColumn<int>(
    'created_at_epoch_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _updatedAtEpochMsMeta = const VerificationMeta(
    'updatedAtEpochMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtEpochMs = GeneratedColumn<int>(
    'updated_at_epoch_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    sourceUrl,
    qualityLabel,
    sanitizedFilename,
    status,
    downloadedBytes,
    totalBytes,
    speedBytesPerSec,
    localFilePath,
    sharedStoragePath,
    errorMessage,
    createdAtEpochMs,
    updatedAtEpochMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'download_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DownloadTaskRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('content_id')) {
      context.handle(
        _contentIdMeta,
        contentId.isAcceptableOrUnknown(data['content_id']!, _contentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_contentIdMeta);
    }
    if (data.containsKey('programme_id')) {
      context.handle(
        _programmeIdMeta,
        programmeId.isAcceptableOrUnknown(
          data['programme_id']!,
          _programmeIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeIdMeta);
    }
    if (data.containsKey('programme_name')) {
      context.handle(
        _programmeNameMeta,
        programmeName.isAcceptableOrUnknown(
          data['programme_name']!,
          _programmeNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_programmeNameMeta);
    }
    if (data.containsKey('date_id')) {
      context.handle(
        _dateIdMeta,
        dateId.isAcceptableOrUnknown(data['date_id']!, _dateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_dateIdMeta);
    }
    if (data.containsKey('broadcast_date')) {
      context.handle(
        _broadcastDateMeta,
        broadcastDate.isAcceptableOrUnknown(
          data['broadcast_date']!,
          _broadcastDateMeta,
        ),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('source_url')) {
      context.handle(
        _sourceUrlMeta,
        sourceUrl.isAcceptableOrUnknown(data['source_url']!, _sourceUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceUrlMeta);
    }
    if (data.containsKey('quality_label')) {
      context.handle(
        _qualityLabelMeta,
        qualityLabel.isAcceptableOrUnknown(
          data['quality_label']!,
          _qualityLabelMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_qualityLabelMeta);
    }
    if (data.containsKey('sanitized_filename')) {
      context.handle(
        _sanitizedFilenameMeta,
        sanitizedFilename.isAcceptableOrUnknown(
          data['sanitized_filename']!,
          _sanitizedFilenameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sanitizedFilenameMeta);
    }
    if (data.containsKey('downloaded_bytes')) {
      context.handle(
        _downloadedBytesMeta,
        downloadedBytes.isAcceptableOrUnknown(
          data['downloaded_bytes']!,
          _downloadedBytesMeta,
        ),
      );
    }
    if (data.containsKey('total_bytes')) {
      context.handle(
        _totalBytesMeta,
        totalBytes.isAcceptableOrUnknown(data['total_bytes']!, _totalBytesMeta),
      );
    }
    if (data.containsKey('speed_bytes_per_sec')) {
      context.handle(
        _speedBytesPerSecMeta,
        speedBytesPerSec.isAcceptableOrUnknown(
          data['speed_bytes_per_sec']!,
          _speedBytesPerSecMeta,
        ),
      );
    }
    if (data.containsKey('local_file_path')) {
      context.handle(
        _localFilePathMeta,
        localFilePath.isAcceptableOrUnknown(
          data['local_file_path']!,
          _localFilePathMeta,
        ),
      );
    }
    if (data.containsKey('shared_storage_path')) {
      context.handle(
        _sharedStoragePathMeta,
        sharedStoragePath.isAcceptableOrUnknown(
          data['shared_storage_path']!,
          _sharedStoragePathMeta,
        ),
      );
    }
    if (data.containsKey('error_message')) {
      context.handle(
        _errorMessageMeta,
        errorMessage.isAcceptableOrUnknown(
          data['error_message']!,
          _errorMessageMeta,
        ),
      );
    }
    if (data.containsKey('created_at_epoch_ms')) {
      context.handle(
        _createdAtEpochMsMeta,
        createdAtEpochMs.isAcceptableOrUnknown(
          data['created_at_epoch_ms']!,
          _createdAtEpochMsMeta,
        ),
      );
    }
    if (data.containsKey('updated_at_epoch_ms')) {
      context.handle(
        _updatedAtEpochMsMeta,
        updatedAtEpochMs.isAcceptableOrUnknown(
          data['updated_at_epoch_ms']!,
          _updatedAtEpochMsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {contentId};
  @override
  DownloadTaskRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DownloadTaskRow(
      contentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_id'],
      )!,
      programmeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_id'],
      )!,
      programmeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}programme_name'],
      )!,
      dateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_id'],
      )!,
      broadcastDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}broadcast_date'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      sourceUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_url'],
      )!,
      qualityLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quality_label'],
      )!,
      sanitizedFilename: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sanitized_filename'],
      )!,
      status: $DownloadTasksTableTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      downloadedBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}downloaded_bytes'],
      )!,
      totalBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_bytes'],
      )!,
      speedBytesPerSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}speed_bytes_per_sec'],
      )!,
      localFilePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_file_path'],
      ),
      sharedStoragePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shared_storage_path'],
      ),
      errorMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_message'],
      ),
      createdAtEpochMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_epoch_ms'],
      )!,
      updatedAtEpochMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_epoch_ms'],
      )!,
    );
  }

  @override
  $DownloadTasksTableTable createAlias(String alias) {
    return $DownloadTasksTableTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DownloadStatus, String, String> $converterstatus =
      const EnumNameConverter<DownloadStatus>(DownloadStatus.values);
}

class DownloadTaskRow extends DataClass implements Insertable<DownloadTaskRow> {
  /// Identifier of the video content being downloaded (primary key).
  final String contentId;

  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme.
  final String programmeName;

  /// Identifier of the broadcast edition.
  final String dateId;

  /// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
  final String? broadcastDate;

  /// Display title of the video.
  final String title;

  /// Validated cover image URL, or `null` when unavailable.
  final String? coverUrl;

  /// Validated upstream media URL selected for this task.
  final String sourceUrl;

  /// Human-readable quality label (for example, `原画` or `标清`).
  final String qualityLabel;

  /// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
  final String sanitizedFilename;

  /// Serialized [DownloadStatus] stored via Drift's built-in `textEnum`.
  final DownloadStatus status;

  /// Bytes transferred so far.
  final int downloadedBytes;

  /// Expected total file size in bytes, or `-1` while unknown.
  final int totalBytes;

  /// Instantaneous transfer speed in bytes per second.
  final int speedBytesPerSec;

  /// App-private staging or local readable file path, or `null` if unset.
  final String? localFilePath;

  /// Exported public storage URI or path, or `null` if not yet exported.
  final String? sharedStoragePath;

  /// Localized failure detail when [status] is [DownloadStatus.failed].
  final String? errorMessage;

  /// Unix epoch timestamp in milliseconds when the task was created.
  final int createdAtEpochMs;

  /// Unix epoch timestamp in milliseconds when the task was last updated.
  final int updatedAtEpochMs;
  const DownloadTaskRow({
    required this.contentId,
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    this.broadcastDate,
    required this.title,
    this.coverUrl,
    required this.sourceUrl,
    required this.qualityLabel,
    required this.sanitizedFilename,
    required this.status,
    required this.downloadedBytes,
    required this.totalBytes,
    required this.speedBytesPerSec,
    this.localFilePath,
    this.sharedStoragePath,
    this.errorMessage,
    required this.createdAtEpochMs,
    required this.updatedAtEpochMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['content_id'] = Variable<String>(contentId);
    map['programme_id'] = Variable<String>(programmeId);
    map['programme_name'] = Variable<String>(programmeName);
    map['date_id'] = Variable<String>(dateId);
    if (!nullToAbsent || broadcastDate != null) {
      map['broadcast_date'] = Variable<String>(broadcastDate);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    map['source_url'] = Variable<String>(sourceUrl);
    map['quality_label'] = Variable<String>(qualityLabel);
    map['sanitized_filename'] = Variable<String>(sanitizedFilename);
    {
      map['status'] = Variable<String>(
        $DownloadTasksTableTable.$converterstatus.toSql(status),
      );
    }
    map['downloaded_bytes'] = Variable<int>(downloadedBytes);
    map['total_bytes'] = Variable<int>(totalBytes);
    map['speed_bytes_per_sec'] = Variable<int>(speedBytesPerSec);
    if (!nullToAbsent || localFilePath != null) {
      map['local_file_path'] = Variable<String>(localFilePath);
    }
    if (!nullToAbsent || sharedStoragePath != null) {
      map['shared_storage_path'] = Variable<String>(sharedStoragePath);
    }
    if (!nullToAbsent || errorMessage != null) {
      map['error_message'] = Variable<String>(errorMessage);
    }
    map['created_at_epoch_ms'] = Variable<int>(createdAtEpochMs);
    map['updated_at_epoch_ms'] = Variable<int>(updatedAtEpochMs);
    return map;
  }

  DownloadTasksTableCompanion toCompanion(bool nullToAbsent) {
    return DownloadTasksTableCompanion(
      contentId: Value(contentId),
      programmeId: Value(programmeId),
      programmeName: Value(programmeName),
      dateId: Value(dateId),
      broadcastDate: broadcastDate == null && nullToAbsent
          ? const Value.absent()
          : Value(broadcastDate),
      title: Value(title),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      sourceUrl: Value(sourceUrl),
      qualityLabel: Value(qualityLabel),
      sanitizedFilename: Value(sanitizedFilename),
      status: Value(status),
      downloadedBytes: Value(downloadedBytes),
      totalBytes: Value(totalBytes),
      speedBytesPerSec: Value(speedBytesPerSec),
      localFilePath: localFilePath == null && nullToAbsent
          ? const Value.absent()
          : Value(localFilePath),
      sharedStoragePath: sharedStoragePath == null && nullToAbsent
          ? const Value.absent()
          : Value(sharedStoragePath),
      errorMessage: errorMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(errorMessage),
      createdAtEpochMs: Value(createdAtEpochMs),
      updatedAtEpochMs: Value(updatedAtEpochMs),
    );
  }

  factory DownloadTaskRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DownloadTaskRow(
      contentId: serializer.fromJson<String>(json['contentId']),
      programmeId: serializer.fromJson<String>(json['programmeId']),
      programmeName: serializer.fromJson<String>(json['programmeName']),
      dateId: serializer.fromJson<String>(json['dateId']),
      broadcastDate: serializer.fromJson<String?>(json['broadcastDate']),
      title: serializer.fromJson<String>(json['title']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      sourceUrl: serializer.fromJson<String>(json['sourceUrl']),
      qualityLabel: serializer.fromJson<String>(json['qualityLabel']),
      sanitizedFilename: serializer.fromJson<String>(json['sanitizedFilename']),
      status: $DownloadTasksTableTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      downloadedBytes: serializer.fromJson<int>(json['downloadedBytes']),
      totalBytes: serializer.fromJson<int>(json['totalBytes']),
      speedBytesPerSec: serializer.fromJson<int>(json['speedBytesPerSec']),
      localFilePath: serializer.fromJson<String?>(json['localFilePath']),
      sharedStoragePath: serializer.fromJson<String?>(
        json['sharedStoragePath'],
      ),
      errorMessage: serializer.fromJson<String?>(json['errorMessage']),
      createdAtEpochMs: serializer.fromJson<int>(json['createdAtEpochMs']),
      updatedAtEpochMs: serializer.fromJson<int>(json['updatedAtEpochMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'contentId': serializer.toJson<String>(contentId),
      'programmeId': serializer.toJson<String>(programmeId),
      'programmeName': serializer.toJson<String>(programmeName),
      'dateId': serializer.toJson<String>(dateId),
      'broadcastDate': serializer.toJson<String?>(broadcastDate),
      'title': serializer.toJson<String>(title),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'sourceUrl': serializer.toJson<String>(sourceUrl),
      'qualityLabel': serializer.toJson<String>(qualityLabel),
      'sanitizedFilename': serializer.toJson<String>(sanitizedFilename),
      'status': serializer.toJson<String>(
        $DownloadTasksTableTable.$converterstatus.toJson(status),
      ),
      'downloadedBytes': serializer.toJson<int>(downloadedBytes),
      'totalBytes': serializer.toJson<int>(totalBytes),
      'speedBytesPerSec': serializer.toJson<int>(speedBytesPerSec),
      'localFilePath': serializer.toJson<String?>(localFilePath),
      'sharedStoragePath': serializer.toJson<String?>(sharedStoragePath),
      'errorMessage': serializer.toJson<String?>(errorMessage),
      'createdAtEpochMs': serializer.toJson<int>(createdAtEpochMs),
      'updatedAtEpochMs': serializer.toJson<int>(updatedAtEpochMs),
    };
  }

  DownloadTaskRow copyWith({
    String? contentId,
    String? programmeId,
    String? programmeName,
    String? dateId,
    Value<String?> broadcastDate = const Value.absent(),
    String? title,
    Value<String?> coverUrl = const Value.absent(),
    String? sourceUrl,
    String? qualityLabel,
    String? sanitizedFilename,
    DownloadStatus? status,
    int? downloadedBytes,
    int? totalBytes,
    int? speedBytesPerSec,
    Value<String?> localFilePath = const Value.absent(),
    Value<String?> sharedStoragePath = const Value.absent(),
    Value<String?> errorMessage = const Value.absent(),
    int? createdAtEpochMs,
    int? updatedAtEpochMs,
  }) => DownloadTaskRow(
    contentId: contentId ?? this.contentId,
    programmeId: programmeId ?? this.programmeId,
    programmeName: programmeName ?? this.programmeName,
    dateId: dateId ?? this.dateId,
    broadcastDate: broadcastDate.present
        ? broadcastDate.value
        : this.broadcastDate,
    title: title ?? this.title,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    qualityLabel: qualityLabel ?? this.qualityLabel,
    sanitizedFilename: sanitizedFilename ?? this.sanitizedFilename,
    status: status ?? this.status,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    totalBytes: totalBytes ?? this.totalBytes,
    speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
    localFilePath: localFilePath.present
        ? localFilePath.value
        : this.localFilePath,
    sharedStoragePath: sharedStoragePath.present
        ? sharedStoragePath.value
        : this.sharedStoragePath,
    errorMessage: errorMessage.present ? errorMessage.value : this.errorMessage,
    createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
    updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
  );
  DownloadTaskRow copyWithCompanion(DownloadTasksTableCompanion data) {
    return DownloadTaskRow(
      contentId: data.contentId.present ? data.contentId.value : this.contentId,
      programmeId: data.programmeId.present
          ? data.programmeId.value
          : this.programmeId,
      programmeName: data.programmeName.present
          ? data.programmeName.value
          : this.programmeName,
      dateId: data.dateId.present ? data.dateId.value : this.dateId,
      broadcastDate: data.broadcastDate.present
          ? data.broadcastDate.value
          : this.broadcastDate,
      title: data.title.present ? data.title.value : this.title,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      sourceUrl: data.sourceUrl.present ? data.sourceUrl.value : this.sourceUrl,
      qualityLabel: data.qualityLabel.present
          ? data.qualityLabel.value
          : this.qualityLabel,
      sanitizedFilename: data.sanitizedFilename.present
          ? data.sanitizedFilename.value
          : this.sanitizedFilename,
      status: data.status.present ? data.status.value : this.status,
      downloadedBytes: data.downloadedBytes.present
          ? data.downloadedBytes.value
          : this.downloadedBytes,
      totalBytes: data.totalBytes.present
          ? data.totalBytes.value
          : this.totalBytes,
      speedBytesPerSec: data.speedBytesPerSec.present
          ? data.speedBytesPerSec.value
          : this.speedBytesPerSec,
      localFilePath: data.localFilePath.present
          ? data.localFilePath.value
          : this.localFilePath,
      sharedStoragePath: data.sharedStoragePath.present
          ? data.sharedStoragePath.value
          : this.sharedStoragePath,
      errorMessage: data.errorMessage.present
          ? data.errorMessage.value
          : this.errorMessage,
      createdAtEpochMs: data.createdAtEpochMs.present
          ? data.createdAtEpochMs.value
          : this.createdAtEpochMs,
      updatedAtEpochMs: data.updatedAtEpochMs.present
          ? data.updatedAtEpochMs.value
          : this.updatedAtEpochMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTaskRow(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('qualityLabel: $qualityLabel, ')
          ..write('sanitizedFilename: $sanitizedFilename, ')
          ..write('status: $status, ')
          ..write('downloadedBytes: $downloadedBytes, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('speedBytesPerSec: $speedBytesPerSec, ')
          ..write('localFilePath: $localFilePath, ')
          ..write('sharedStoragePath: $sharedStoragePath, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAtEpochMs: $createdAtEpochMs, ')
          ..write('updatedAtEpochMs: $updatedAtEpochMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    contentId,
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    title,
    coverUrl,
    sourceUrl,
    qualityLabel,
    sanitizedFilename,
    status,
    downloadedBytes,
    totalBytes,
    speedBytesPerSec,
    localFilePath,
    sharedStoragePath,
    errorMessage,
    createdAtEpochMs,
    updatedAtEpochMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DownloadTaskRow &&
          other.contentId == this.contentId &&
          other.programmeId == this.programmeId &&
          other.programmeName == this.programmeName &&
          other.dateId == this.dateId &&
          other.broadcastDate == this.broadcastDate &&
          other.title == this.title &&
          other.coverUrl == this.coverUrl &&
          other.sourceUrl == this.sourceUrl &&
          other.qualityLabel == this.qualityLabel &&
          other.sanitizedFilename == this.sanitizedFilename &&
          other.status == this.status &&
          other.downloadedBytes == this.downloadedBytes &&
          other.totalBytes == this.totalBytes &&
          other.speedBytesPerSec == this.speedBytesPerSec &&
          other.localFilePath == this.localFilePath &&
          other.sharedStoragePath == this.sharedStoragePath &&
          other.errorMessage == this.errorMessage &&
          other.createdAtEpochMs == this.createdAtEpochMs &&
          other.updatedAtEpochMs == this.updatedAtEpochMs);
}

class DownloadTasksTableCompanion extends UpdateCompanion<DownloadTaskRow> {
  final Value<String> contentId;
  final Value<String> programmeId;
  final Value<String> programmeName;
  final Value<String> dateId;
  final Value<String?> broadcastDate;
  final Value<String> title;
  final Value<String?> coverUrl;
  final Value<String> sourceUrl;
  final Value<String> qualityLabel;
  final Value<String> sanitizedFilename;
  final Value<DownloadStatus> status;
  final Value<int> downloadedBytes;
  final Value<int> totalBytes;
  final Value<int> speedBytesPerSec;
  final Value<String?> localFilePath;
  final Value<String?> sharedStoragePath;
  final Value<String?> errorMessage;
  final Value<int> createdAtEpochMs;
  final Value<int> updatedAtEpochMs;
  final Value<int> rowid;
  const DownloadTasksTableCompanion({
    this.contentId = const Value.absent(),
    this.programmeId = const Value.absent(),
    this.programmeName = const Value.absent(),
    this.dateId = const Value.absent(),
    this.broadcastDate = const Value.absent(),
    this.title = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.qualityLabel = const Value.absent(),
    this.sanitizedFilename = const Value.absent(),
    this.status = const Value.absent(),
    this.downloadedBytes = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.speedBytesPerSec = const Value.absent(),
    this.localFilePath = const Value.absent(),
    this.sharedStoragePath = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.createdAtEpochMs = const Value.absent(),
    this.updatedAtEpochMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DownloadTasksTableCompanion.insert({
    required String contentId,
    required String programmeId,
    required String programmeName,
    required String dateId,
    this.broadcastDate = const Value.absent(),
    required String title,
    this.coverUrl = const Value.absent(),
    required String sourceUrl,
    required String qualityLabel,
    required String sanitizedFilename,
    required DownloadStatus status,
    this.downloadedBytes = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.speedBytesPerSec = const Value.absent(),
    this.localFilePath = const Value.absent(),
    this.sharedStoragePath = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.createdAtEpochMs = const Value.absent(),
    this.updatedAtEpochMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : contentId = Value(contentId),
       programmeId = Value(programmeId),
       programmeName = Value(programmeName),
       dateId = Value(dateId),
       title = Value(title),
       sourceUrl = Value(sourceUrl),
       qualityLabel = Value(qualityLabel),
       sanitizedFilename = Value(sanitizedFilename),
       status = Value(status);
  static Insertable<DownloadTaskRow> custom({
    Expression<String>? contentId,
    Expression<String>? programmeId,
    Expression<String>? programmeName,
    Expression<String>? dateId,
    Expression<String>? broadcastDate,
    Expression<String>? title,
    Expression<String>? coverUrl,
    Expression<String>? sourceUrl,
    Expression<String>? qualityLabel,
    Expression<String>? sanitizedFilename,
    Expression<String>? status,
    Expression<int>? downloadedBytes,
    Expression<int>? totalBytes,
    Expression<int>? speedBytesPerSec,
    Expression<String>? localFilePath,
    Expression<String>? sharedStoragePath,
    Expression<String>? errorMessage,
    Expression<int>? createdAtEpochMs,
    Expression<int>? updatedAtEpochMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (contentId != null) 'content_id': contentId,
      if (programmeId != null) 'programme_id': programmeId,
      if (programmeName != null) 'programme_name': programmeName,
      if (dateId != null) 'date_id': dateId,
      if (broadcastDate != null) 'broadcast_date': broadcastDate,
      if (title != null) 'title': title,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (qualityLabel != null) 'quality_label': qualityLabel,
      if (sanitizedFilename != null) 'sanitized_filename': sanitizedFilename,
      if (status != null) 'status': status,
      if (downloadedBytes != null) 'downloaded_bytes': downloadedBytes,
      if (totalBytes != null) 'total_bytes': totalBytes,
      if (speedBytesPerSec != null) 'speed_bytes_per_sec': speedBytesPerSec,
      if (localFilePath != null) 'local_file_path': localFilePath,
      if (sharedStoragePath != null) 'shared_storage_path': sharedStoragePath,
      if (errorMessage != null) 'error_message': errorMessage,
      if (createdAtEpochMs != null) 'created_at_epoch_ms': createdAtEpochMs,
      if (updatedAtEpochMs != null) 'updated_at_epoch_ms': updatedAtEpochMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DownloadTasksTableCompanion copyWith({
    Value<String>? contentId,
    Value<String>? programmeId,
    Value<String>? programmeName,
    Value<String>? dateId,
    Value<String?>? broadcastDate,
    Value<String>? title,
    Value<String?>? coverUrl,
    Value<String>? sourceUrl,
    Value<String>? qualityLabel,
    Value<String>? sanitizedFilename,
    Value<DownloadStatus>? status,
    Value<int>? downloadedBytes,
    Value<int>? totalBytes,
    Value<int>? speedBytesPerSec,
    Value<String?>? localFilePath,
    Value<String?>? sharedStoragePath,
    Value<String?>? errorMessage,
    Value<int>? createdAtEpochMs,
    Value<int>? updatedAtEpochMs,
    Value<int>? rowid,
  }) {
    return DownloadTasksTableCompanion(
      contentId: contentId ?? this.contentId,
      programmeId: programmeId ?? this.programmeId,
      programmeName: programmeName ?? this.programmeName,
      dateId: dateId ?? this.dateId,
      broadcastDate: broadcastDate ?? this.broadcastDate,
      title: title ?? this.title,
      coverUrl: coverUrl ?? this.coverUrl,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      sanitizedFilename: sanitizedFilename ?? this.sanitizedFilename,
      status: status ?? this.status,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      localFilePath: localFilePath ?? this.localFilePath,
      sharedStoragePath: sharedStoragePath ?? this.sharedStoragePath,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (contentId.present) {
      map['content_id'] = Variable<String>(contentId.value);
    }
    if (programmeId.present) {
      map['programme_id'] = Variable<String>(programmeId.value);
    }
    if (programmeName.present) {
      map['programme_name'] = Variable<String>(programmeName.value);
    }
    if (dateId.present) {
      map['date_id'] = Variable<String>(dateId.value);
    }
    if (broadcastDate.present) {
      map['broadcast_date'] = Variable<String>(broadcastDate.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (sourceUrl.present) {
      map['source_url'] = Variable<String>(sourceUrl.value);
    }
    if (qualityLabel.present) {
      map['quality_label'] = Variable<String>(qualityLabel.value);
    }
    if (sanitizedFilename.present) {
      map['sanitized_filename'] = Variable<String>(sanitizedFilename.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $DownloadTasksTableTable.$converterstatus.toSql(status.value),
      );
    }
    if (downloadedBytes.present) {
      map['downloaded_bytes'] = Variable<int>(downloadedBytes.value);
    }
    if (totalBytes.present) {
      map['total_bytes'] = Variable<int>(totalBytes.value);
    }
    if (speedBytesPerSec.present) {
      map['speed_bytes_per_sec'] = Variable<int>(speedBytesPerSec.value);
    }
    if (localFilePath.present) {
      map['local_file_path'] = Variable<String>(localFilePath.value);
    }
    if (sharedStoragePath.present) {
      map['shared_storage_path'] = Variable<String>(sharedStoragePath.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (createdAtEpochMs.present) {
      map['created_at_epoch_ms'] = Variable<int>(createdAtEpochMs.value);
    }
    if (updatedAtEpochMs.present) {
      map['updated_at_epoch_ms'] = Variable<int>(updatedAtEpochMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTasksTableCompanion(')
          ..write('contentId: $contentId, ')
          ..write('programmeId: $programmeId, ')
          ..write('programmeName: $programmeName, ')
          ..write('dateId: $dateId, ')
          ..write('broadcastDate: $broadcastDate, ')
          ..write('title: $title, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('qualityLabel: $qualityLabel, ')
          ..write('sanitizedFilename: $sanitizedFilename, ')
          ..write('status: $status, ')
          ..write('downloadedBytes: $downloadedBytes, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('speedBytesPerSec: $speedBytesPerSec, ')
          ..write('localFilePath: $localFilePath, ')
          ..write('sharedStoragePath: $sharedStoragePath, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAtEpochMs: $createdAtEpochMs, ')
          ..write('updatedAtEpochMs: $updatedAtEpochMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$SctvDatabase extends GeneratedDatabase {
  _$SctvDatabase(QueryExecutor e) : super(e);
  $SctvDatabaseManager get managers => $SctvDatabaseManager(this);
  late final $WatchHistoryTableTable watchHistoryTable =
      $WatchHistoryTableTable(this);
  late final $SavedVideosTableTable savedVideosTable = $SavedVideosTableTable(
    this,
  );
  late final $DownloadTasksTableTable downloadTasksTable =
      $DownloadTasksTableTable(this);
  late final Index idxWatchHistoryUpdatedAt = Index(
    'idx_watch_history_updated_at',
    'CREATE INDEX idx_watch_history_updated_at ON watch_history (updated_at_epoch_ms)',
  );
  late final Index idxSavedVideosSavedAt = Index(
    'idx_saved_videos_saved_at',
    'CREATE INDEX idx_saved_videos_saved_at ON saved_videos (saved_at_epoch_ms)',
  );
  late final Index idxDownloadTasksUpdatedAt = Index(
    'idx_download_tasks_updated_at',
    'CREATE INDEX idx_download_tasks_updated_at ON download_tasks (updated_at_epoch_ms)',
  );
  late final WatchHistoryDao watchHistoryDao = WatchHistoryDao(
    this as SctvDatabase,
  );
  late final SavedVideoDao savedVideoDao = SavedVideoDao(this as SctvDatabase);
  late final DownloadTaskDao downloadTaskDao = DownloadTaskDao(
    this as SctvDatabase,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    watchHistoryTable,
    savedVideosTable,
    downloadTasksTable,
    idxWatchHistoryUpdatedAt,
    idxSavedVideosSavedAt,
    idxDownloadTasksUpdatedAt,
  ];
}

typedef $$WatchHistoryTableTableCreateCompanionBuilder =
    WatchHistoryTableCompanion Function({
      required String contentId,
      required String programmeId,
      required String programmeName,
      required String dateId,
      Value<String?> broadcastDate,
      required String title,
      Value<String?> coverUrl,
      required int positionMs,
      required int durationMs,
      required int updatedAtEpochMs,
      Value<int> rowid,
    });
typedef $$WatchHistoryTableTableUpdateCompanionBuilder =
    WatchHistoryTableCompanion Function({
      Value<String> contentId,
      Value<String> programmeId,
      Value<String> programmeName,
      Value<String> dateId,
      Value<String?> broadcastDate,
      Value<String> title,
      Value<String?> coverUrl,
      Value<int> positionMs,
      Value<int> durationMs,
      Value<int> updatedAtEpochMs,
      Value<int> rowid,
    });

class $$WatchHistoryTableTableFilterComposer
    extends Composer<_$SctvDatabase, $WatchHistoryTableTable> {
  $$WatchHistoryTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WatchHistoryTableTableOrderingComposer
    extends Composer<_$SctvDatabase, $WatchHistoryTableTable> {
  $$WatchHistoryTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WatchHistoryTableTableAnnotationComposer
    extends Composer<_$SctvDatabase, $WatchHistoryTableTable> {
  $$WatchHistoryTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get contentId =>
      $composableBuilder(column: $table.contentId, builder: (column) => column);

  GeneratedColumn<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dateId =>
      $composableBuilder(column: $table.dateId, builder: (column) => column);

  GeneratedColumn<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => column,
  );
}

class $$WatchHistoryTableTableTableManager
    extends
        RootTableManager<
          _$SctvDatabase,
          $WatchHistoryTableTable,
          WatchHistoryRow,
          $$WatchHistoryTableTableFilterComposer,
          $$WatchHistoryTableTableOrderingComposer,
          $$WatchHistoryTableTableAnnotationComposer,
          $$WatchHistoryTableTableCreateCompanionBuilder,
          $$WatchHistoryTableTableUpdateCompanionBuilder,
          (
            WatchHistoryRow,
            BaseReferences<
              _$SctvDatabase,
              $WatchHistoryTableTable,
              WatchHistoryRow
            >,
          ),
          WatchHistoryRow,
          PrefetchHooks Function()
        > {
  $$WatchHistoryTableTableTableManager(
    _$SctvDatabase db,
    $WatchHistoryTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WatchHistoryTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WatchHistoryTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WatchHistoryTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> contentId = const Value.absent(),
                Value<String> programmeId = const Value.absent(),
                Value<String> programmeName = const Value.absent(),
                Value<String> dateId = const Value.absent(),
                Value<String?> broadcastDate = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int> updatedAtEpochMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WatchHistoryTableCompanion(
                contentId: contentId,
                programmeId: programmeId,
                programmeName: programmeName,
                dateId: dateId,
                broadcastDate: broadcastDate,
                title: title,
                coverUrl: coverUrl,
                positionMs: positionMs,
                durationMs: durationMs,
                updatedAtEpochMs: updatedAtEpochMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String contentId,
                required String programmeId,
                required String programmeName,
                required String dateId,
                Value<String?> broadcastDate = const Value.absent(),
                required String title,
                Value<String?> coverUrl = const Value.absent(),
                required int positionMs,
                required int durationMs,
                required int updatedAtEpochMs,
                Value<int> rowid = const Value.absent(),
              }) => WatchHistoryTableCompanion.insert(
                contentId: contentId,
                programmeId: programmeId,
                programmeName: programmeName,
                dateId: dateId,
                broadcastDate: broadcastDate,
                title: title,
                coverUrl: coverUrl,
                positionMs: positionMs,
                durationMs: durationMs,
                updatedAtEpochMs: updatedAtEpochMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WatchHistoryTableTableProcessedTableManager =
    ProcessedTableManager<
      _$SctvDatabase,
      $WatchHistoryTableTable,
      WatchHistoryRow,
      $$WatchHistoryTableTableFilterComposer,
      $$WatchHistoryTableTableOrderingComposer,
      $$WatchHistoryTableTableAnnotationComposer,
      $$WatchHistoryTableTableCreateCompanionBuilder,
      $$WatchHistoryTableTableUpdateCompanionBuilder,
      (
        WatchHistoryRow,
        BaseReferences<
          _$SctvDatabase,
          $WatchHistoryTableTable,
          WatchHistoryRow
        >,
      ),
      WatchHistoryRow,
      PrefetchHooks Function()
    >;
typedef $$SavedVideosTableTableCreateCompanionBuilder =
    SavedVideosTableCompanion Function({
      required String contentId,
      required String programmeId,
      required String programmeName,
      required String dateId,
      Value<String?> broadcastDate,
      required String title,
      Value<String?> coverUrl,
      required int savedAtEpochMs,
      Value<int> rowid,
    });
typedef $$SavedVideosTableTableUpdateCompanionBuilder =
    SavedVideosTableCompanion Function({
      Value<String> contentId,
      Value<String> programmeId,
      Value<String> programmeName,
      Value<String> dateId,
      Value<String?> broadcastDate,
      Value<String> title,
      Value<String?> coverUrl,
      Value<int> savedAtEpochMs,
      Value<int> rowid,
    });

class $$SavedVideosTableTableFilterComposer
    extends Composer<_$SctvDatabase, $SavedVideosTableTable> {
  $$SavedVideosTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get savedAtEpochMs => $composableBuilder(
    column: $table.savedAtEpochMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SavedVideosTableTableOrderingComposer
    extends Composer<_$SctvDatabase, $SavedVideosTableTable> {
  $$SavedVideosTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get savedAtEpochMs => $composableBuilder(
    column: $table.savedAtEpochMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SavedVideosTableTableAnnotationComposer
    extends Composer<_$SctvDatabase, $SavedVideosTableTable> {
  $$SavedVideosTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get contentId =>
      $composableBuilder(column: $table.contentId, builder: (column) => column);

  GeneratedColumn<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dateId =>
      $composableBuilder(column: $table.dateId, builder: (column) => column);

  GeneratedColumn<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<int> get savedAtEpochMs => $composableBuilder(
    column: $table.savedAtEpochMs,
    builder: (column) => column,
  );
}

class $$SavedVideosTableTableTableManager
    extends
        RootTableManager<
          _$SctvDatabase,
          $SavedVideosTableTable,
          SavedVideoRow,
          $$SavedVideosTableTableFilterComposer,
          $$SavedVideosTableTableOrderingComposer,
          $$SavedVideosTableTableAnnotationComposer,
          $$SavedVideosTableTableCreateCompanionBuilder,
          $$SavedVideosTableTableUpdateCompanionBuilder,
          (
            SavedVideoRow,
            BaseReferences<
              _$SctvDatabase,
              $SavedVideosTableTable,
              SavedVideoRow
            >,
          ),
          SavedVideoRow,
          PrefetchHooks Function()
        > {
  $$SavedVideosTableTableTableManager(
    _$SctvDatabase db,
    $SavedVideosTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedVideosTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedVideosTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedVideosTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> contentId = const Value.absent(),
                Value<String> programmeId = const Value.absent(),
                Value<String> programmeName = const Value.absent(),
                Value<String> dateId = const Value.absent(),
                Value<String?> broadcastDate = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<int> savedAtEpochMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SavedVideosTableCompanion(
                contentId: contentId,
                programmeId: programmeId,
                programmeName: programmeName,
                dateId: dateId,
                broadcastDate: broadcastDate,
                title: title,
                coverUrl: coverUrl,
                savedAtEpochMs: savedAtEpochMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String contentId,
                required String programmeId,
                required String programmeName,
                required String dateId,
                Value<String?> broadcastDate = const Value.absent(),
                required String title,
                Value<String?> coverUrl = const Value.absent(),
                required int savedAtEpochMs,
                Value<int> rowid = const Value.absent(),
              }) => SavedVideosTableCompanion.insert(
                contentId: contentId,
                programmeId: programmeId,
                programmeName: programmeName,
                dateId: dateId,
                broadcastDate: broadcastDate,
                title: title,
                coverUrl: coverUrl,
                savedAtEpochMs: savedAtEpochMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SavedVideosTableTableProcessedTableManager =
    ProcessedTableManager<
      _$SctvDatabase,
      $SavedVideosTableTable,
      SavedVideoRow,
      $$SavedVideosTableTableFilterComposer,
      $$SavedVideosTableTableOrderingComposer,
      $$SavedVideosTableTableAnnotationComposer,
      $$SavedVideosTableTableCreateCompanionBuilder,
      $$SavedVideosTableTableUpdateCompanionBuilder,
      (
        SavedVideoRow,
        BaseReferences<_$SctvDatabase, $SavedVideosTableTable, SavedVideoRow>,
      ),
      SavedVideoRow,
      PrefetchHooks Function()
    >;
typedef $$DownloadTasksTableTableCreateCompanionBuilder =
    DownloadTasksTableCompanion Function({
      required String contentId,
      required String programmeId,
      required String programmeName,
      required String dateId,
      Value<String?> broadcastDate,
      required String title,
      Value<String?> coverUrl,
      required String sourceUrl,
      required String qualityLabel,
      required String sanitizedFilename,
      required DownloadStatus status,
      Value<int> downloadedBytes,
      Value<int> totalBytes,
      Value<int> speedBytesPerSec,
      Value<String?> localFilePath,
      Value<String?> sharedStoragePath,
      Value<String?> errorMessage,
      Value<int> createdAtEpochMs,
      Value<int> updatedAtEpochMs,
      Value<int> rowid,
    });
typedef $$DownloadTasksTableTableUpdateCompanionBuilder =
    DownloadTasksTableCompanion Function({
      Value<String> contentId,
      Value<String> programmeId,
      Value<String> programmeName,
      Value<String> dateId,
      Value<String?> broadcastDate,
      Value<String> title,
      Value<String?> coverUrl,
      Value<String> sourceUrl,
      Value<String> qualityLabel,
      Value<String> sanitizedFilename,
      Value<DownloadStatus> status,
      Value<int> downloadedBytes,
      Value<int> totalBytes,
      Value<int> speedBytesPerSec,
      Value<String?> localFilePath,
      Value<String?> sharedStoragePath,
      Value<String?> errorMessage,
      Value<int> createdAtEpochMs,
      Value<int> updatedAtEpochMs,
      Value<int> rowid,
    });

class $$DownloadTasksTableTableFilterComposer
    extends Composer<_$SctvDatabase, $DownloadTasksTableTable> {
  $$DownloadTasksTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get qualityLabel => $composableBuilder(
    column: $table.qualityLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sanitizedFilename => $composableBuilder(
    column: $table.sanitizedFilename,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DownloadStatus, DownloadStatus, String>
  get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get speedBytesPerSec => $composableBuilder(
    column: $table.speedBytesPerSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sharedStoragePath => $composableBuilder(
    column: $table.sharedStoragePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtEpochMs => $composableBuilder(
    column: $table.createdAtEpochMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DownloadTasksTableTableOrderingComposer
    extends Composer<_$SctvDatabase, $DownloadTasksTableTable> {
  $$DownloadTasksTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get contentId => $composableBuilder(
    column: $table.contentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dateId => $composableBuilder(
    column: $table.dateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get qualityLabel => $composableBuilder(
    column: $table.qualityLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sanitizedFilename => $composableBuilder(
    column: $table.sanitizedFilename,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get speedBytesPerSec => $composableBuilder(
    column: $table.speedBytesPerSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sharedStoragePath => $composableBuilder(
    column: $table.sharedStoragePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtEpochMs => $composableBuilder(
    column: $table.createdAtEpochMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DownloadTasksTableTableAnnotationComposer
    extends Composer<_$SctvDatabase, $DownloadTasksTableTable> {
  $$DownloadTasksTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get contentId =>
      $composableBuilder(column: $table.contentId, builder: (column) => column);

  GeneratedColumn<String> get programmeId => $composableBuilder(
    column: $table.programmeId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get programmeName => $composableBuilder(
    column: $table.programmeName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dateId =>
      $composableBuilder(column: $table.dateId, builder: (column) => column);

  GeneratedColumn<String> get broadcastDate => $composableBuilder(
    column: $table.broadcastDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => column);

  GeneratedColumn<String> get qualityLabel => $composableBuilder(
    column: $table.qualityLabel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sanitizedFilename => $composableBuilder(
    column: $table.sanitizedFilename,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DownloadStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get speedBytesPerSec => $composableBuilder(
    column: $table.speedBytesPerSec,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sharedStoragePath => $composableBuilder(
    column: $table.sharedStoragePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtEpochMs => $composableBuilder(
    column: $table.createdAtEpochMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtEpochMs => $composableBuilder(
    column: $table.updatedAtEpochMs,
    builder: (column) => column,
  );
}

class $$DownloadTasksTableTableTableManager
    extends
        RootTableManager<
          _$SctvDatabase,
          $DownloadTasksTableTable,
          DownloadTaskRow,
          $$DownloadTasksTableTableFilterComposer,
          $$DownloadTasksTableTableOrderingComposer,
          $$DownloadTasksTableTableAnnotationComposer,
          $$DownloadTasksTableTableCreateCompanionBuilder,
          $$DownloadTasksTableTableUpdateCompanionBuilder,
          (
            DownloadTaskRow,
            BaseReferences<
              _$SctvDatabase,
              $DownloadTasksTableTable,
              DownloadTaskRow
            >,
          ),
          DownloadTaskRow,
          PrefetchHooks Function()
        > {
  $$DownloadTasksTableTableTableManager(
    _$SctvDatabase db,
    $DownloadTasksTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DownloadTasksTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DownloadTasksTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DownloadTasksTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> contentId = const Value.absent(),
                Value<String> programmeId = const Value.absent(),
                Value<String> programmeName = const Value.absent(),
                Value<String> dateId = const Value.absent(),
                Value<String?> broadcastDate = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<String> sourceUrl = const Value.absent(),
                Value<String> qualityLabel = const Value.absent(),
                Value<String> sanitizedFilename = const Value.absent(),
                Value<DownloadStatus> status = const Value.absent(),
                Value<int> downloadedBytes = const Value.absent(),
                Value<int> totalBytes = const Value.absent(),
                Value<int> speedBytesPerSec = const Value.absent(),
                Value<String?> localFilePath = const Value.absent(),
                Value<String?> sharedStoragePath = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int> createdAtEpochMs = const Value.absent(),
                Value<int> updatedAtEpochMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DownloadTasksTableCompanion(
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
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String contentId,
                required String programmeId,
                required String programmeName,
                required String dateId,
                Value<String?> broadcastDate = const Value.absent(),
                required String title,
                Value<String?> coverUrl = const Value.absent(),
                required String sourceUrl,
                required String qualityLabel,
                required String sanitizedFilename,
                required DownloadStatus status,
                Value<int> downloadedBytes = const Value.absent(),
                Value<int> totalBytes = const Value.absent(),
                Value<int> speedBytesPerSec = const Value.absent(),
                Value<String?> localFilePath = const Value.absent(),
                Value<String?> sharedStoragePath = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int> createdAtEpochMs = const Value.absent(),
                Value<int> updatedAtEpochMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DownloadTasksTableCompanion.insert(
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
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DownloadTasksTableTableProcessedTableManager =
    ProcessedTableManager<
      _$SctvDatabase,
      $DownloadTasksTableTable,
      DownloadTaskRow,
      $$DownloadTasksTableTableFilterComposer,
      $$DownloadTasksTableTableOrderingComposer,
      $$DownloadTasksTableTableAnnotationComposer,
      $$DownloadTasksTableTableCreateCompanionBuilder,
      $$DownloadTasksTableTableUpdateCompanionBuilder,
      (
        DownloadTaskRow,
        BaseReferences<
          _$SctvDatabase,
          $DownloadTasksTableTable,
          DownloadTaskRow
        >,
      ),
      DownloadTaskRow,
      PrefetchHooks Function()
    >;

class $SctvDatabaseManager {
  final _$SctvDatabase _db;
  $SctvDatabaseManager(this._db);
  $$WatchHistoryTableTableTableManager get watchHistoryTable =>
      $$WatchHistoryTableTableTableManager(_db, _db.watchHistoryTable);
  $$SavedVideosTableTableTableManager get savedVideosTable =>
      $$SavedVideosTableTableTableManager(_db, _db.savedVideosTable);
  $$DownloadTasksTableTableTableManager get downloadTasksTable =>
      $$DownloadTasksTableTableTableManager(_db, _db.downloadTasksTable);
}
