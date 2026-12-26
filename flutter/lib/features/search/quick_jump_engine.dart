import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:sctv_mobile/core/model/model.dart';

import 'pinyin_matcher.dart';

const int _minArchiveYear = 2000;
const int _maxArchiveYear = 2099;

const int _maxDefaultProgrammes = 6;
const int _maxDefaultSaved = 3;
const int _maxDefaultHistory = 3;
const int _maxDateJumpItems = 4;
const int _maxProgrammeMatches = 6;
const int _maxProgrammeWithDateMatches = 4;
const int _maxSavedMatches = 4;
const int _maxHistoryMatches = 4;
const int _maxLatestClipMatches = 5;

// Smaller than the 10-point tier gap so pinning breaks ties without promoting
// a weaker substring match above a stronger prefix or exact match.
const int _pinnedScoreBonus = 5;

// Keeps direct clip-title matches ahead of entries that matched only via their
// parent programme name.
const int _programmeFallbackScorePenalty = 10;

final RegExp _whitespacePattern = RegExp(r'\s+');

// Full 4-digit year with matching `-`, `/`, `.`, or Chinese `年月日` delimiters.
final RegExp _fullDelimitedDatePattern = RegExp(
  r'(?:^|(?<=[^\d]))(\d{4})(?:([-/.])(\d{1,2})\2(\d{1,2})|年(\d{1,2})月(\d{1,2})[日号]?)(?=$|[^\d])',
);

// Guards mixed-delimiter 3-part dates (such as `2025-10/01`) so they never
// fall through to the month-day pattern and partially match `10/01`.
final RegExp _mixedFullDatePattern = RegExp(
  r'(?:^|(?<=[^\d]))\d{4}[-/.]\d{1,2}[-/.]\d{1,2}(?=$|[^\d])',
);

// Compact 8-digit `YYYYMMDD` bounded away from 19-digit Snowflake IDs.
final RegExp _compactDatePattern = RegExp(
  r'(?:^|(?<=[^\d]))(\d{4})(\d{2})(\d{2})(?=$|[^\d])',
);

// Month-day with `-`, `/`, `.`, or `M月D日` delimiters.
final RegExp _monthDayDatePattern = RegExp(
  r'(?:^|(?<=[^\d]))(\d{1,2})(?:([-/.])(\d{1,2})|月(\d{1,2})[日号]?)(?=$|[^\d])',
);

const List<({String token, int offsetDays})> _relativeOffsets =
    <({String token, int offsetDays})>[
      (token: '今天', offsetDays: 0),
      (token: '昨天', offsetDays: -1),
      (token: '前天', offsetDays: -2),
    ];

/// Section category used to group and render Quick Jump search results.
enum QuickJumpGroupKind {
  /// Direct calendar jump targets combining a programme and parsed date intent.
  dateJump,

  /// Matching programme entries.
  programme,

  /// Bookmarked videos from `我的收藏`.
  saved,

  /// Playback history entries from `观看历史` / `最近观看`.
  history,

  /// Clips harvested from already-cached broadcast editions (`最新播出`).
  latestClip,
}

/// Normalized calendar date extracted from a Quick Jump search query.
final class ParsedDateIntent {
  /// Normalized `YYYY-MM-DD` calendar date string.
  final String isoDate;

  /// Concise label shown in UI badges (for example, `昨天` or `2025-10-01`).
  final String label;

  /// Creates an immutable [ParsedDateIntent].
  const ParsedDateIntent({required this.isoDate, required this.label});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedDateIntent &&
          other.isoDate == isoDate &&
          other.label == label;

  @override
  int get hashCode => Object.hash(isoDate, label);

  @override
  String toString() => 'ParsedDateIntent(isoDate: $isoDate, label: $label)';
}

/// Structured representation of a user's Quick Jump search input.
final class ParsedSearchQuery {
  /// Trimmed raw query string.
  final String raw;

  /// Remaining non-date keyword tokens collapsed to single spaces.
  final String keyword;

  /// Valid calendar date intent extracted from the query, if any.
  final ParsedDateIntent? dateIntent;

  /// Creates an immutable [ParsedSearchQuery].
  const ParsedSearchQuery({
    required this.raw,
    required this.keyword,
    required this.dateIntent,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedSearchQuery &&
          other.raw == raw &&
          other.keyword == keyword &&
          other.dateIntent == dateIntent;

  @override
  int get hashCode => Object.hash(raw, keyword, dateIntent);

  @override
  String toString() =>
      'ParsedSearchQuery(raw: $raw, keyword: $keyword, dateIntent: $dateIntent)';
}

/// Typed navigation action carried by a selectable [QuickJumpItem].
sealed class QuickJumpAction {
  /// Creates a [QuickJumpAction].
  const QuickJumpAction();
}

/// Opens the latest broadcast edition of [programme].
final class OpenProgrammeAction extends QuickJumpAction {
  /// Target programme.
  final Programme programme;

  /// Creates an [OpenProgrammeAction].
  const OpenProgrammeAction(this.programme);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenProgrammeAction && other.programme == programme;

  @override
  int get hashCode => programme.hashCode;

  @override
  String toString() => 'OpenProgrammeAction(${programme.id})';
}

/// Opens a programme positioned on [isoDate] (or the closest earlier edition).
final class OpenDateAction extends QuickJumpAction {
  /// Target programme identifier.
  final String programmeId;

  /// Target programme display name.
  final String programmeName;

  /// Normalized `YYYY-MM-DD` date requested by the user.
  final String isoDate;

  /// Creates an [OpenDateAction].
  const OpenDateAction({
    required this.programmeId,
    required this.programmeName,
    required this.isoDate,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenDateAction &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.isoDate == isoDate;

  @override
  int get hashCode => Object.hash(programmeId, programmeName, isoDate);

  @override
  String toString() => 'OpenDateAction($programmeId, $isoDate)';
}

/// Opens and plays a specific clip within a broadcast edition.
final class PlayClipAction extends QuickJumpAction {
  /// Parent programme identifier.
  final String programmeId;

  /// Parent broadcast edition identifier.
  final String dateId;

  /// Target clip identifier.
  final String videoId;

  /// Creates a [PlayClipAction].
  const PlayClipAction({
    required this.programmeId,
    required this.dateId,
    required this.videoId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayClipAction &&
          other.programmeId == programmeId &&
          other.dateId == dateId &&
          other.videoId == videoId;

  @override
  int get hashCode => Object.hash(programmeId, dateId, videoId);

  @override
  String toString() => 'PlayClipAction($programmeId, $dateId, $videoId)';
}

/// Resumes playback for a previously watched [WatchHistoryEntry].
final class ResumeHistoryAction extends QuickJumpAction {
  /// History record to resume.
  final WatchHistoryEntry entry;

  /// Creates a [ResumeHistoryAction].
  const ResumeHistoryAction(this.entry);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResumeHistoryAction && other.entry == entry;

  @override
  int get hashCode => entry.hashCode;

  @override
  String toString() => 'ResumeHistoryAction(${entry.contentId})';
}

/// Display-ready selectable row rendered inside a [QuickJumpGroup].
final class QuickJumpItem {
  /// Stable unique identifier across groups.
  final String id;

  /// Category of this result row.
  final QuickJumpGroupKind kind;

  /// Primary row title.
  final String title;

  /// Optional secondary metadata text (for example, `四川新闻联播 · 2026-01-10`).
  final String? subtitle;

  /// Optional validated cover thumbnail URL.
  final String? coverUrl;

  /// Optional concise badge label (`置顶`, `已收藏`, `已看完`, `剩 MM:SS`, `暂无视频`).
  final String? badge;

  /// Whether selecting this row resolves to a playable item or valid route.
  final bool playable;

  /// Navigation action triggered on selection.
  final QuickJumpAction action;

  /// Creates an immutable [QuickJumpItem].
  const QuickJumpItem({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.coverUrl,
    this.badge,
    this.playable = true,
    required this.action,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuickJumpItem &&
          other.id == id &&
          other.kind == kind &&
          other.title == title &&
          other.subtitle == subtitle &&
          other.coverUrl == coverUrl &&
          other.badge == badge &&
          other.playable == playable &&
          other.action == action;

  @override
  int get hashCode =>
      Object.hash(id, kind, title, subtitle, coverUrl, badge, playable, action);

  @override
  String toString() => 'QuickJumpItem(id: $id, kind: $kind, title: $title)';
}

/// Named section of Quick Jump search results.
final class QuickJumpGroup {
  static const ListEquality<QuickJumpItem> _itemsEquality =
      ListEquality<QuickJumpItem>();

  /// Category identifying this section.
  final QuickJumpGroupKind kind;

  /// Localized Chinese section heading.
  final String title;

  /// Ordered immutable rows within this section.
  final List<QuickJumpItem> items;

  /// Creates an immutable [QuickJumpGroup].
  const QuickJumpGroup({
    required this.kind,
    required this.title,
    required this.items,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuickJumpGroup &&
          other.kind == kind &&
          other.title == title &&
          _itemsEquality.equals(other.items, items);

  @override
  int get hashCode => Object.hash(kind, title, _itemsEquality.hash(items));

  @override
  String toString() =>
      'QuickJumpGroup(kind: $kind, title: $title, items: ${items.length})';
}

/// Output produced by [QuickJumpEngine.search].
final class QuickJumpResult {
  static const ListEquality<QuickJumpGroup> _groupsEquality =
      ListEquality<QuickJumpGroup>();

  /// Parsed query intent extracted from the user's raw input.
  final ParsedSearchQuery parsedQuery;

  /// Ordered non-empty result sections.
  final List<QuickJumpGroup> groups;

  /// Creates an immutable [QuickJumpResult].
  const QuickJumpResult({required this.parsedQuery, required this.groups});

  /// Whether no result groups matched.
  bool get isEmpty => groups.isEmpty;

  /// Whether at least one result group matched.
  bool get isNotEmpty => groups.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuickJumpResult &&
          other.parsedQuery == parsedQuery &&
          _groupsEquality.equals(other.groups, groups);

  @override
  int get hashCode => Object.hash(parsedQuery, _groupsEquality.hash(groups));

  @override
  String toString() =>
      'QuickJumpResult(parsedQuery: $parsedQuery, groups: ${groups.length})';
}

/// Parses [rawQuery] into an optional calendar [ParsedDateIntent] and the
/// remaining normalized keyword text.
///
/// Supported formats:
/// - Relative Chinese keywords: `今天`, `昨天`, `前天`.
/// - Full 4-digit dates (`2000..2099`): `YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY.MM.DD`,
///   `YYYY年M月D日/号`, and compact 8-digit `YYYYMMDD`.
/// - Month-day dates: `M-D`, `M/D`, `M.D`, `M月D日/号`. Future month-days relative
///   to [now] roll back one year; `2月29日` in non-leap years rolls back to the
///   most recent leap year.
/// - Invalid or out-of-range date tokens are skipped so later valid tokens (for
///   example, `'1999-01-01 昨天'`) still resolve cleanly.
ParsedSearchQuery parseQuickJumpQuery(String rawQuery, {DateTime? now}) {
  final raw = rawQuery.trim();
  if (raw.isEmpty) {
    return const ParsedSearchQuery(raw: '', keyword: '', dateIntent: null);
  }

  final effectiveNow = now ?? DateTime.now();
  final referenceDate = DateTime(
    effectiveNow.year,
    effectiveNow.month,
    effectiveNow.day,
  );

  final span = _extractDateSpan(raw, referenceDate);
  if (span == null) {
    return ParsedSearchQuery(
      raw: raw,
      keyword: raw.replaceAll(_whitespacePattern, ' '),
      dateIntent: null,
    );
  }

  final remaining = '${raw.substring(0, span.start)} ${raw.substring(span.end)}'
      .replaceAll(_whitespacePattern, ' ')
      .trim();

  return ParsedSearchQuery(
    raw: raw,
    keyword: remaining,
    dateIntent: span.intent,
  );
}

/// Pure-Dart ranking and deduplication engine powering Quick Jump search across
/// date intents, programmes, bookmarks, watch history, and cached edition clips.
class QuickJumpEngine {
  final PinyinMatcher _pinyinMatcher;

  /// Creates a [QuickJumpEngine] using [pinyinMatcher] for relevance scoring.
  QuickJumpEngine({PinyinMatcher? pinyinMatcher})
    : _pinyinMatcher = pinyinMatcher ?? PinyinMatcher();

  /// Evaluates [rawQuery] over in-memory client datasets and returns ordered
  /// non-empty result groups strictly deduplicated by `contentId` across clip
  /// sections (`我的收藏` → `观看历史` / `最近观看` → `最新播出`).
  QuickJumpResult search({
    required String rawQuery,
    required List<Programme> programmes,
    required List<String> pinnedProgrammeIds,
    required List<SavedVideoEntry> savedVideos,
    required List<WatchHistoryEntry> watchHistory,
    required List<CachedEditionClip> cachedClips,
    DateTime? now,
  }) {
    final parsed = parseQuickJumpQuery(rawQuery, now: now);
    final pinnedSet = pinnedProgrammeIds.toSet();
    final orderedProgrammes = _orderProgrammesWithPins(
      programmes,
      pinnedProgrammeIds,
    );

    if (parsed.raw.isEmpty) {
      return QuickJumpResult(
        parsedQuery: parsed,
        groups: List<QuickJumpGroup>.unmodifiable(
          _buildEmptyQueryGroups(
            orderedProgrammes: orderedProgrammes,
            pinnedSet: pinnedSet,
            savedVideos: savedVideos,
            watchHistory: watchHistory,
          ),
        ),
      );
    }

    final dateIntent = parsed.dateIntent;
    if (dateIntent != null) {
      return QuickJumpResult(
        parsedQuery: parsed,
        groups: List<QuickJumpGroup>.unmodifiable(
          _buildDateIntentGroups(
            dateIntent: dateIntent,
            keyword: parsed.keyword,
            orderedProgrammes: orderedProgrammes,
            pinnedSet: pinnedSet,
          ),
        ),
      );
    }

    return QuickJumpResult(
      parsedQuery: parsed,
      groups: List<QuickJumpGroup>.unmodifiable(
        _buildKeywordGroups(
          keyword: parsed.keyword,
          orderedProgrammes: orderedProgrammes,
          pinnedSet: pinnedSet,
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
        ),
      ),
    );
  }

  List<QuickJumpGroup> _buildEmptyQueryGroups({
    required List<Programme> orderedProgrammes,
    required Set<String> pinnedSet,
    required List<SavedVideoEntry> savedVideos,
    required List<WatchHistoryEntry> watchHistory,
  }) {
    final groups = <QuickJumpGroup>[];
    final seenContentIds = <String>{};

    if (orderedProgrammes.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.programme,
          title: '节目',
          items: List<QuickJumpItem>.unmodifiable(
            orderedProgrammes
                .take(_maxDefaultProgrammes)
                .map((programme) => _toProgrammeItem(programme, pinnedSet)),
          ),
        ),
      );
    }

    if (savedVideos.isNotEmpty) {
      final topSaved = <SavedVideoEntry>[];
      for (final entry in savedVideos) {
        if (topSaved.length >= _maxDefaultSaved) {
          break;
        }
        if (seenContentIds.add(entry.contentId)) {
          topSaved.add(entry);
        }
      }

      if (topSaved.isNotEmpty) {
        groups.add(
          QuickJumpGroup(
            kind: QuickJumpGroupKind.saved,
            title: '我的收藏',
            items: List<QuickJumpItem>.unmodifiable(
              topSaved.map(_toSavedVideoItem),
            ),
          ),
        );
      }
    }

    final topHistory = <WatchHistoryEntry>[];
    for (final entry in watchHistory) {
      if (topHistory.length >= _maxDefaultHistory) {
        break;
      }
      // Exclude videos already surfaced in `我的收藏` to avoid duplicate rows.
      if (seenContentIds.add(entry.contentId)) {
        topHistory.add(entry);
      }
    }

    if (topHistory.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.history,
          title: '最近观看',
          items: List<QuickJumpItem>.unmodifiable(
            topHistory.map(_toHistoryItem),
          ),
        ),
      );
    }

    return groups;
  }

  List<QuickJumpGroup> _buildDateIntentGroups({
    required ParsedDateIntent dateIntent,
    required String keyword,
    required List<Programme> orderedProgrammes,
    required Set<String> pinnedSet,
  }) {
    final groups = <QuickJumpGroup>[];

    final rankedMatches = keyword.isNotEmpty
        ? _scoreAndRankProgrammes(
            keyword: keyword,
            programmes: orderedProgrammes,
            pinnedSet: pinnedSet,
            limit: math.max(_maxDateJumpItems, _maxProgrammeWithDateMatches),
          )
        : const <Programme>[];
    final targetProgrammes = keyword.isNotEmpty
        ? rankedMatches.take(_maxDateJumpItems).toList(growable: false)
        : orderedProgrammes.take(_maxDateJumpItems).toList(growable: false);

    if (targetProgrammes.isNotEmpty) {
      final subtitle = dateIntent.label != dateIntent.isoDate
          ? dateIntent.label
          : null;
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.dateJump,
          title: '日期直达',
          items: List<QuickJumpItem>.unmodifiable(
            targetProgrammes.map(
              (programme) => QuickJumpItem(
                id: 'date-jump:${programme.id}:${dateIntent.isoDate}',
                kind: QuickJumpGroupKind.dateJump,
                title: '${programme.name} · ${dateIntent.isoDate}',
                subtitle: subtitle,
                action: OpenDateAction(
                  programmeId: programme.id,
                  programmeName: programme.name,
                  isoDate: dateIntent.isoDate,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (keyword.isNotEmpty && rankedMatches.isNotEmpty) {
      final matchedProgrammes = rankedMatches
          .take(_maxProgrammeWithDateMatches)
          .toList(growable: false);
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.programme,
          title: '节目',
          items: List<QuickJumpItem>.unmodifiable(
            matchedProgrammes.map(
              (programme) => _toProgrammeItem(programme, pinnedSet),
            ),
          ),
        ),
      );
    }

    return groups;
  }

  List<QuickJumpGroup> _buildKeywordGroups({
    required String keyword,
    required List<Programme> orderedProgrammes,
    required Set<String> pinnedSet,
    required List<SavedVideoEntry> savedVideos,
    required List<WatchHistoryEntry> watchHistory,
    required List<CachedEditionClip> cachedClips,
  }) {
    final groups = <QuickJumpGroup>[];
    final seenContentIds = <String>{};

    final programmeScoreCache = <String, int?>{};

    final matchedProgrammes = _scoreAndRankProgrammes(
      keyword: keyword,
      programmes: orderedProgrammes,
      pinnedSet: pinnedSet,
      limit: _maxProgrammeMatches,
      programmeScoreCache: programmeScoreCache,
    );
    if (matchedProgrammes.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.programme,
          title: '节目',
          items: List<QuickJumpItem>.unmodifiable(
            matchedProgrammes.map(
              (programme) => _toProgrammeItem(programme, pinnedSet),
            ),
          ),
        ),
      );
    }

    final scoredSaved = _scoreSavedEntries(
      keyword,
      savedVideos,
      programmeScoreCache: programmeScoreCache,
    );
    final topSaved = _takeDistinct<SavedVideoEntry>(
      scoredSaved,
      limit: _maxSavedMatches,
      idOf: (entry) => entry.contentId,
      seenIds: seenContentIds,
    );
    if (topSaved.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.saved,
          title: '我的收藏',
          items: List<QuickJumpItem>.unmodifiable(
            topSaved.map(_toSavedVideoItem),
          ),
        ),
      );
    }

    final scoredHistory = _scoreHistoryEntries(
      keyword,
      watchHistory,
      excludedIds: seenContentIds,
      programmeScoreCache: programmeScoreCache,
    );
    final topHistory = _takeDistinct<WatchHistoryEntry>(
      scoredHistory,
      limit: _maxHistoryMatches,
      idOf: (entry) => entry.contentId,
      seenIds: seenContentIds,
    );
    if (topHistory.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.history,
          title: '观看历史',
          items: List<QuickJumpItem>.unmodifiable(
            topHistory.map(_toHistoryItem),
          ),
        ),
      );
    }

    final scoredClips = _scoreCachedClips(
      keyword,
      cachedClips,
      excludedIds: seenContentIds,
    );
    final topClips = _takeDistinct<CachedEditionClip>(
      scoredClips,
      limit: _maxLatestClipMatches,
      idOf: (clip) => clip.content.id,
      seenIds: seenContentIds,
    );
    if (topClips.isNotEmpty) {
      groups.add(
        QuickJumpGroup(
          kind: QuickJumpGroupKind.latestClip,
          title: '最新播出',
          items: List<QuickJumpItem>.unmodifiable(
            topClips.map(_toCachedClipItem),
          ),
        ),
      );
    }

    return groups;
  }

  List<_ScoredItem<SavedVideoEntry>> _scoreSavedEntries(
    String keyword,
    List<SavedVideoEntry> savedVideos, {
    required Map<String, int?> programmeScoreCache,
  }) {
    final scored = <_ScoredItem<SavedVideoEntry>>[];
    for (var i = 0; i < savedVideos.length; i++) {
      final entry = savedVideos[i];
      final bestScore = _scoreClipWithProgrammeFallback(
        keyword: keyword,
        title: entry.title,
        programmeName: entry.programmeName,
        programmeScoreCache: programmeScoreCache,
      );
      if (bestScore != null) {
        scored.add(_ScoredItem<SavedVideoEntry>(entry, bestScore, i));
      }
    }

    scored.sort(_compareScored);
    return scored;
  }

  List<_ScoredItem<WatchHistoryEntry>> _scoreHistoryEntries(
    String keyword,
    List<WatchHistoryEntry> watchHistory, {
    required Set<String> excludedIds,
    required Map<String, int?> programmeScoreCache,
  }) {
    final scored = <_ScoredItem<WatchHistoryEntry>>[];
    for (var i = 0; i < watchHistory.length; i++) {
      final entry = watchHistory[i];
      if (excludedIds.contains(entry.contentId)) {
        continue;
      }

      final bestScore = _scoreClipWithProgrammeFallback(
        keyword: keyword,
        title: entry.title,
        programmeName: entry.programmeName,
        programmeScoreCache: programmeScoreCache,
      );
      if (bestScore != null) {
        scored.add(_ScoredItem<WatchHistoryEntry>(entry, bestScore, i));
      }
    }

    scored.sort(_compareScored);
    return scored;
  }

  List<_ScoredItem<CachedEditionClip>> _scoreCachedClips(
    String keyword,
    List<CachedEditionClip> cachedClips, {
    required Set<String> excludedIds,
  }) {
    final scored = <_ScoredItem<CachedEditionClip>>[];
    for (var i = 0; i < cachedClips.length; i++) {
      final clip = cachedClips[i];
      if (excludedIds.contains(clip.content.id)) {
        continue;
      }

      final score = _pinyinMatcher.scoreMatch(clip.content.title, keyword);
      if (score != null) {
        scored.add(_ScoredItem<CachedEditionClip>(clip, score, i));
      }
    }

    // Keep playable clips ahead of unavailable entries so dead sources never
    // crowd out actionable results.
    scored.sort((a, b) {
      final playableCompare =
          (b.value.content.playable ? 1 : 0) -
          (a.value.content.playable ? 1 : 0);
      if (playableCompare != 0) {
        return playableCompare;
      }
      return _compareScored(a, b);
    });
    return scored;
  }

  int? _scoreClipWithProgrammeFallback({
    required String keyword,
    required String title,
    required String programmeName,
    required Map<String, int?> programmeScoreCache,
  }) {
    final titleScore = _pinyinMatcher.scoreMatch(title, keyword);
    final rawProgrammeScore = programmeScoreCache.containsKey(programmeName)
        ? programmeScoreCache[programmeName]
        : (programmeScoreCache[programmeName] = _pinyinMatcher.scoreMatch(
            programmeName,
            keyword,
          ));
    final programmeScore = rawProgrammeScore == null
        ? null
        : rawProgrammeScore - _programmeFallbackScorePenalty;

    if (titleScore == null) {
      return programmeScore;
    }
    if (programmeScore == null) {
      return titleScore;
    }
    return titleScore >= programmeScore ? titleScore : programmeScore;
  }

  List<Programme> _scoreAndRankProgrammes({
    required String keyword,
    required List<Programme> programmes,
    required Set<String> pinnedSet,
    required int limit,
    Map<String, int?>? programmeScoreCache,
  }) {
    final scored = <_ScoredItem<Programme>>[];
    for (var i = 0; i < programmes.length; i++) {
      final programme = programmes[i];
      final int? baseScore;
      if (programmeScoreCache != null &&
          programmeScoreCache.containsKey(programme.name)) {
        baseScore = programmeScoreCache[programme.name];
      } else {
        baseScore = _pinyinMatcher.scoreMatch(programme.name, keyword);
        if (programmeScoreCache != null) {
          programmeScoreCache[programme.name] = baseScore;
        }
      }
      if (baseScore == null) {
        continue;
      }

      final bonus = pinnedSet.contains(programme.id) ? _pinnedScoreBonus : 0;
      scored.add(_ScoredItem<Programme>(programme, baseScore + bonus, i));
    }

    scored.sort(_compareScored);
    final seenIds = <String>{};
    return _takeDistinct<Programme>(
      scored,
      limit: limit,
      idOf: (programme) => programme.id,
      seenIds: seenIds,
    );
  }

  /// Preserves exact [pinnedProgrammeIds] ordering ahead of remaining catalogue
  /// entries so Search matches Home's pinned programme sequence.
  static List<Programme> _orderProgrammesWithPins(
    List<Programme> programmes,
    List<String> pinnedProgrammeIds,
  ) {
    if (programmes.isEmpty) {
      return const <Programme>[];
    }

    final byId = <String, Programme>{};
    for (final programme in programmes) {
      byId.putIfAbsent(programme.id, () => programme);
    }

    final placedIds = <String>{};
    final ordered = <Programme>[];

    for (final pinnedId in pinnedProgrammeIds) {
      final programme = byId[pinnedId];
      if (programme != null && placedIds.add(programme.id)) {
        ordered.add(programme);
      }
    }

    for (final programme in programmes) {
      if (placedIds.add(programme.id)) {
        ordered.add(programme);
      }
    }

    return ordered;
  }

  static QuickJumpItem _toProgrammeItem(
    Programme programme,
    Set<String> pinnedSet,
  ) {
    return QuickJumpItem(
      id: 'programme:${programme.id}',
      kind: QuickJumpGroupKind.programme,
      title: programme.name,
      coverUrl: programme.coverUrl,
      badge: pinnedSet.contains(programme.id) ? '置顶' : null,
      action: OpenProgrammeAction(programme),
    );
  }

  static QuickJumpItem _toSavedVideoItem(SavedVideoEntry entry) {
    return QuickJumpItem(
      id: 'saved:${entry.contentId}',
      kind: QuickJumpGroupKind.saved,
      title: entry.title.trim().isEmpty ? entry.programmeName : entry.title,
      subtitle: _formatSubtitle(entry.programmeName, entry.broadcastDate),
      coverUrl: entry.coverUrl,
      badge: '已收藏',
      action: PlayClipAction(
        programmeId: entry.programmeId,
        dateId: entry.dateId,
        videoId: entry.contentId,
      ),
    );
  }

  static QuickJumpItem _toHistoryItem(WatchHistoryEntry entry) {
    return QuickJumpItem(
      id: 'history:${entry.contentId}',
      kind: QuickJumpGroupKind.history,
      title: entry.title.trim().isEmpty ? entry.programmeName : entry.title,
      subtitle: _formatSubtitle(entry.programmeName, entry.broadcastDate),
      coverUrl: entry.coverUrl,
      badge: _formatProgressBadge(entry.positionMs, entry.durationMs),
      action: ResumeHistoryAction(entry),
    );
  }

  static QuickJumpItem _toCachedClipItem(CachedEditionClip clip) {
    return QuickJumpItem(
      id: 'cached-clip:${clip.programmeId}:${clip.dateId}:${clip.content.id}',
      kind: QuickJumpGroupKind.latestClip,
      title: clip.content.title,
      subtitle: _formatSubtitle(clip.programmeName, clip.broadcastDate),
      coverUrl: clip.content.coverUrl,
      badge: clip.content.playable ? null : '暂无视频',
      playable: clip.content.playable,
      action: PlayClipAction(
        programmeId: clip.programmeId,
        dateId: clip.dateId,
        videoId: clip.content.id,
      ),
    );
  }

  static String _formatSubtitle(String programmeName, String? broadcastDate) {
    final date = broadcastDate?.trim();
    if (date == null || date.isEmpty) {
      return programmeName;
    }
    return '$programmeName · $date';
  }

  static String? _formatProgressBadge(int positionMs, int durationMs) {
    if (durationMs <= 0) {
      return null;
    }

    final safePositionMs = positionMs < 0 ? 0 : positionMs;
    if (isWatchCompleted(positionMs: safePositionMs, durationMs: durationMs) ||
        durationMs - safePositionMs < 1000) {
      return '已看完';
    }
    if (safePositionMs == 0) {
      return null;
    }

    return '剩 ${formatDurationMs(durationMs - safePositionMs)}';
  }

  static int _compareScored<T>(_ScoredItem<T> a, _ScoredItem<T> b) {
    final scoreDiff = b.score.compareTo(a.score);
    if (scoreDiff != 0) {
      return scoreDiff;
    }
    return a.originalIndex.compareTo(b.originalIndex);
  }

  static List<T> _takeDistinct<T>(
    List<_ScoredItem<T>> scored, {
    required int limit,
    required String Function(T value) idOf,
    required Set<String> seenIds,
  }) {
    final selected = <T>[];
    for (final candidate in scored) {
      if (selected.length >= limit) {
        break;
      }
      if (seenIds.add(idOf(candidate.value))) {
        selected.add(candidate.value);
      }
    }
    return selected;
  }
}

final class _ScoredItem<T> {
  final T value;
  final int score;
  final int originalIndex;

  const _ScoredItem(this.value, this.score, this.originalIndex);
}

final class _MatchedDateSpan {
  final int start;
  final int end;
  final ParsedDateIntent intent;

  const _MatchedDateSpan({
    required this.start,
    required this.end,
    required this.intent,
  });
}

_MatchedDateSpan? _extractDateSpan(String raw, DateTime referenceDate) {
  // Record all spans covered by 3-part full/mixed date tokens so invalid full
  // tokens (e.g. `1999-01-01` or `2025-10/01`) cannot be partially re-matched
  // as month-day tokens like `01-01` or `10/01`.
  final blockedMonthDayRanges = <(int start, int end)>[];

  for (final fullMatch in _fullDelimitedDatePattern.allMatches(raw)) {
    blockedMonthDayRanges.add((fullMatch.start, fullMatch.end));
    final year = int.parse(fullMatch.group(1)!);
    final month = int.parse(fullMatch.group(3) ?? fullMatch.group(5)!);
    final day = int.parse(fullMatch.group(4) ?? fullMatch.group(6)!);
    final resolved = _parseArchiveDate(year, month, day);
    if (resolved != null) {
      final isoDate = formatIsoDate(
        resolved.year,
        resolved.month,
        resolved.day,
      );
      return _MatchedDateSpan(
        start: fullMatch.start,
        end: fullMatch.end,
        intent: ParsedDateIntent(isoDate: isoDate, label: isoDate),
      );
    }
  }

  for (final mixedMatch in _mixedFullDatePattern.allMatches(raw)) {
    blockedMonthDayRanges.add((mixedMatch.start, mixedMatch.end));
  }

  for (final compactMatch in _compactDatePattern.allMatches(raw)) {
    final year = int.parse(compactMatch.group(1)!);
    final month = int.parse(compactMatch.group(2)!);
    final day = int.parse(compactMatch.group(3)!);
    final resolved = _parseArchiveDate(year, month, day);
    if (resolved != null) {
      final isoDate = formatIsoDate(
        resolved.year,
        resolved.month,
        resolved.day,
      );
      return _MatchedDateSpan(
        start: compactMatch.start,
        end: compactMatch.end,
        intent: ParsedDateIntent(isoDate: isoDate, label: isoDate),
      );
    }
  }

  for (final monthDayMatch in _monthDayDatePattern.allMatches(raw)) {
    final overlapsFullDate = blockedMonthDayRanges.any(
      (range) => monthDayMatch.start < range.$2 && monthDayMatch.end > range.$1,
    );
    if (overlapsFullDate) {
      continue;
    }

    final month = int.parse(monthDayMatch.group(1)!);
    final day = int.parse(monthDayMatch.group(3) ?? monthDayMatch.group(4)!);
    final resolved = _resolveMonthDay(
      month: month,
      day: day,
      referenceDate: referenceDate,
    );
    if (resolved != null) {
      final isoDate = formatIsoDate(
        resolved.year,
        resolved.month,
        resolved.day,
      );
      return _MatchedDateSpan(
        start: monthDayMatch.start,
        end: monthDayMatch.end,
        intent: ParsedDateIntent(isoDate: isoDate, label: isoDate),
      );
    }
  }

  for (final relative in _relativeOffsets) {
    final index = raw.indexOf(relative.token);
    if (index != -1) {
      final shifted = DateTime(
        referenceDate.year,
        referenceDate.month,
        referenceDate.day + relative.offsetDays,
      );
      return _MatchedDateSpan(
        start: index,
        end: index + relative.token.length,
        intent: ParsedDateIntent(
          isoDate: formatIsoDate(shifted.year, shifted.month, shifted.day),
          label: relative.token,
        ),
      );
    }
  }

  return null;
}

DateTime? _parseArchiveDate(int year, int month, int day) {
  if (year < _minArchiveYear ||
      year > _maxArchiveYear ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31) {
    return null;
  }

  final candidate = DateTime(year, month, day);
  if (candidate.year != year ||
      candidate.month != month ||
      candidate.day != day) {
    return null;
  }

  return candidate;
}

DateTime? _resolveMonthDay({
  required int month,
  required int day,
  required DateTime referenceDate,
}) {
  final refYear = referenceDate.year;
  final currentYearCandidate = _parseArchiveDate(refYear, month, day);

  if (currentYearCandidate != null) {
    // Roll back one year when a month-day token would otherwise point into the
    // future relative to `referenceDate` (e.g. searching `10-1` on `2026-01-10`).
    return currentYearCandidate.isAfter(referenceDate)
        ? _parseArchiveDate(refYear - 1, month, day)
        : currentYearCandidate;
  }

  // Allow searching Feb 29 in non-leap years by rolling to the previous leap year.
  if (month == 2 && day == 29) {
    for (
      var probeYear = refYear - 1;
      probeYear >= _minArchiveYear;
      probeYear--
    ) {
      final leapCandidate = _parseArchiveDate(probeYear, 2, 29);
      if (leapCandidate != null) {
        return leapCandidate;
      }
    }
  }

  return null;
}
