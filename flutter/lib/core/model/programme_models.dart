/// Sentinel distinguishing an omitted `copyWith` argument from an explicit `null`.
const Object _unset = Object();

/// Normalized SCTV programme entry returned by the catalogue endpoint.
///
/// All identifiers remain [String] values because upstream serializes 19-digit
/// Snowflake IDs as strings that can exceed safe integer precision on some runtimes.
final class Programme {
  /// Upstream programme identifier.
  final String id;

  /// Display name of the programme (for example, `四川新闻联播`).
  final String name;

  /// Validated cover image URL, or `null` when absent or rejected.
  final String? coverUrl;

  /// Creates an immutable [Programme].
  const Programme({
    required this.id,
    required this.name,
    required this.coverUrl,
  });

  /// Returns a copy with the specified fields replaced.
  ///
  /// Passing `coverUrl: null` explicitly clears the cover image URL.
  Programme copyWith({
    String? id,
    String? name,
    Object? coverUrl = _unset,
  }) {
    return Programme(
      id: id ?? this.id,
      name: name ?? this.name,
      coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Programme &&
          other.id == id &&
          other.name == name &&
          other.coverUrl == coverUrl;

  @override
  int get hashCode => Object.hash(id, name, coverUrl);

  @override
  String toString() => 'Programme(id: $id, name: $name, coverUrl: $coverUrl)';
}

/// Single broadcast edition entry for a programme.
///
/// Multiple distinct [id] values may legitimately share the same calendar [date]
/// (for example, morning and evening editions aired on the same day).
final class BroadcastDate {
  /// Upstream broadcast edition identifier.
  final String id;

  /// Calendar broadcast date string (typically `YYYY-MM-DD`).
  final String date;

  /// Creates an immutable [BroadcastDate].
  const BroadcastDate({
    required this.id,
    required this.date,
  });

  /// Returns a copy with the specified fields replaced.
  BroadcastDate copyWith({
    String? id,
    String? date,
  }) {
    return BroadcastDate(
      id: id ?? this.id,
      date: date ?? this.date,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BroadcastDate && other.id == id && other.date == date;

  @override
  int get hashCode => Object.hash(id, date);

  @override
  String toString() => 'BroadcastDate(id: $id, date: $date)';
}

/// Normalized clip or full-episode entry within a broadcast edition.
///
/// When a historical row carries a missing or untrusted video URL, only that row
/// degrades to `videoUrl = null` and `playable = false` so sibling items remain usable.
final class ProgrammeContent {
  /// Upstream content identifier.
  final String id;

  /// Display title of the clip or episode.
  final String title;

  /// Validated cover image URL, or `null` when absent or rejected.
  final String? coverUrl;

  /// Validated primary (original-quality) MP4 stream URL, or `null` when unavailable.
  final String? videoUrl;

  /// Validated standard-definition MP4 stream URL, or `null` when unavailable.
  final String? standardVideoUrl;

  /// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), or `null` if omitted.
  final String? pubTime;

  /// Whether this entry has a trusted playable stream URL.
  final bool playable;

  /// Creates an immutable [ProgrammeContent].
  const ProgrammeContent({
    required this.id,
    required this.title,
    required this.coverUrl,
    required this.videoUrl,
    required this.standardVideoUrl,
    required this.pubTime,
    required this.playable,
  });

  /// Returns a copy with the specified fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear their current value.
  ProgrammeContent copyWith({
    String? id,
    String? title,
    Object? coverUrl = _unset,
    Object? videoUrl = _unset,
    Object? standardVideoUrl = _unset,
    Object? pubTime = _unset,
    bool? playable,
  }) {
    return ProgrammeContent(
      id: id ?? this.id,
      title: title ?? this.title,
      coverUrl: identical(coverUrl, _unset) ? this.coverUrl : coverUrl as String?,
      videoUrl: identical(videoUrl, _unset) ? this.videoUrl : videoUrl as String?,
      standardVideoUrl: identical(standardVideoUrl, _unset)
          ? this.standardVideoUrl
          : standardVideoUrl as String?,
      pubTime: identical(pubTime, _unset) ? this.pubTime : pubTime as String?,
      playable: playable ?? this.playable,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProgrammeContent &&
          other.id == id &&
          other.title == title &&
          other.coverUrl == coverUrl &&
          other.videoUrl == videoUrl &&
          other.standardVideoUrl == standardVideoUrl &&
          other.pubTime == pubTime &&
          other.playable == playable;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        coverUrl,
        videoUrl,
        standardVideoUrl,
        pubTime,
        playable,
      );

  @override
  String toString() =>
      'ProgrammeContent(id: $id, title: $title, pubTime: $pubTime, playable: $playable)';
}

/// Snapshot of a cached broadcast clip supplied by the data cache for instant
/// zero-network Quick Jump search.
final class CachedEditionClip {
  /// Identifier of the parent programme.
  final String programmeId;

  /// Display name of the parent programme.
  final String programmeName;

  /// Identifier of the broadcast edition containing [content].
  final String dateId;

  /// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unknown.
  final String? broadcastDate;

  /// Normalized clip or episode entry.
  final ProgrammeContent content;

  /// Creates an immutable [CachedEditionClip].
  const CachedEditionClip({
    required this.programmeId,
    required this.programmeName,
    required this.dateId,
    required this.broadcastDate,
    required this.content,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CachedEditionClip &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.dateId == dateId &&
          other.broadcastDate == broadcastDate &&
          other.content == content;

  @override
  int get hashCode => Object.hash(
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        content,
      );

  @override
  String toString() =>
      'CachedEditionClip(programmeId: $programmeId, dateId: $dateId, contentId: ${content.id})';
}
