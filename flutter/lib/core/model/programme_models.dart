import 'package:freezed_annotation/freezed_annotation.dart';

part 'programme_models.freezed.dart';

/// Normalized SCTV programme entry returned by the catalogue endpoint.
///
/// All identifiers remain [String] values because upstream serializes 19-digit
/// Snowflake IDs as strings that can exceed safe integer precision on some runtimes.
@freezed
abstract class Programme with _$Programme {
  /// Creates an immutable [Programme].
  const factory Programme({
    /// Upstream programme identifier.
    required String id,

    /// Display name of the programme (for example, `四川新闻联播`).
    required String name,

    /// Validated cover image URL, or `null` when absent or rejected.
    required String? coverUrl,
  }) = _Programme;
}

/// Single broadcast edition entry for a programme.
///
/// Multiple distinct [id] values may legitimately share the same calendar [date]
/// (for example, morning and evening editions aired on the same day).
@freezed
abstract class BroadcastDate with _$BroadcastDate {
  /// Creates an immutable [BroadcastDate].
  const factory BroadcastDate({
    /// Upstream broadcast edition identifier.
    required String id,

    /// Calendar broadcast date string (typically `YYYY-MM-DD`).
    required String date,
  }) = _BroadcastDate;
}

/// Normalized clip or full-episode entry within a broadcast edition.
///
/// When a historical row carries a missing or untrusted video URL, only that row
/// degrades to `playable = false` when neither [videoUrl] nor [standardVideoUrl]
/// is available, keeping sibling items usable.
@freezed
abstract class ProgrammeContent with _$ProgrammeContent {
  /// Creates an immutable [ProgrammeContent].
  const factory ProgrammeContent({
    /// Upstream content identifier.
    required String id,

    /// Display title of the clip or episode.
    required String title,

    /// Validated cover image URL, or `null` when absent or rejected.
    required String? coverUrl,

    /// Validated primary (original-quality) MP4 stream URL, or `null` when unavailable.
    required String? videoUrl,

    /// Validated standard-definition MP4 stream URL, or `null` when unavailable.
    required String? standardVideoUrl,

    /// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), or `null` if omitted.
    required String? pubTime,

    /// Whether this entry has at least one trusted playable stream URL.
    required bool playable,
  }) = _ProgrammeContent;
}

/// Snapshot of a cached broadcast clip supplied by the data cache for instant
/// zero-network Quick Jump search.
@freezed
abstract class CachedEditionClip with _$CachedEditionClip {
  /// Creates an immutable [CachedEditionClip].
  const factory CachedEditionClip({
    /// Identifier of the parent programme.
    required String programmeId,

    /// Display name of the parent programme.
    required String programmeName,

    /// Identifier of the broadcast edition containing [content].
    required String dateId,

    /// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unknown.
    required String? broadcastDate,

    /// Normalized clip or episode entry.
    required ProgrammeContent content,
  }) = _CachedEditionClip;
}
