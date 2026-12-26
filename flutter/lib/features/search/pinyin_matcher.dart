import 'dart:collection';

import 'package:lpinyin/lpinyin.dart';

/// Pure-Dart Chinese and pinyin relevance scorer backed by `lpinyin` with
/// explicit Sichuan place-name polyphone overrides, UTF-16 surrogate-safe
/// Unicode scalar iteration, and an instance-scoped bounded LRU cache.
class PinyinMatcher {
  // Sized to hold bookmarks (up to 500), watch history (100), programmes, and
  // cached edition clips simultaneously without LRU thrashing on keystrokes.
  static const int _maxCacheEntries = 4000;

  static final RegExp _whitespacePattern = RegExp(r'\s+');
  static final RegExp _asciiQueryPattern = RegExp(r'^[a-z0-9]+$');

  // Phrase-level overrides guarantee canonical Sichuan place-name readings
  // take primary priority (`chongqing`/`cq`, `dujiangyan`/`djy`, `leshan`/`ls`,
  // `langzhong`/`lz`) while keeping alternate dictionary readings searchable.
  static const Map<String, List<List<String>>> _sichuanPhraseOverrides =
      <String, List<List<String>>>{
        '都江堰': <List<String>>[
          <String>['du', 'dou'],
          <String>['jiang'],
          <String>['yan'],
        ],
        '重庆': <List<String>>[
          <String>['chong', 'zhong'],
          <String>['qing'],
        ],
        '乐山': <List<String>>[
          <String>['le', 'yue'],
          <String>['shan'],
        ],
        '阆中': <List<String>>[
          <String>['lang'],
          <String>['zhong'],
        ],
      };

  // Ordered longest-first so longer multi-character terms always win.
  static final List<String> _overridePhrases =
      _sichuanPhraseOverrides.keys.toList()
        ..sort((a, b) => b.length.compareTo(a.length));

  // Character-level fallback overrides for high-frequency Sichuan and news
  // polyphones when they appear outside the phrase map above.
  static const Map<String, List<String>> _charPolyphoneOverrides =
      <String, List<String>>{
        '重': <String>['chong', 'zhong'],
        '都': <String>['du', 'dou'],
        '乐': <String>['le', 'yue'],
        '阆': <String>['lang'],
        '长': <String>['chang', 'zhang'],
        '行': <String>['xing', 'hang'],
        '朝': <String>['chao', 'zhao'],
        '藏': <String>['zang', 'cang'],
        '广': <String>['guang'],
      };

  // Instance-scoped bounded LRU cache (evicts least-recently-used key when full)
  // so repeated keystrokes stay fast without leaking mutable global state.
  final LinkedHashMap<String, _PinyinIndexEntry> _cache =
      LinkedHashMap<String, _PinyinIndexEntry>();

  /// Creates a [PinyinMatcher] with its own bounded LRU cache.
  PinyinMatcher();

  /// Computes a deterministic relevance score for [query] against [candidate].
  ///
  /// Returns `null` when [query] does not match [candidate] (or when either is
  /// blank). Higher scores indicate stronger matches:
  /// - `100`: exact literal match (case-insensitive)
  /// - `90`: literal prefix match
  /// - `80`: literal substring match
  /// - `70`: pinyin initials prefix match (polyphone-aware)
  /// - `60`: pinyin initials substring match (polyphone-aware)
  /// - `50`: full-pinyin prefix match (polyphone-aware, supports partial syllable)
  /// - `40`: full-pinyin substring match (polyphone-aware, supports partial syllable)
  /// - `30`: multi-token whitespace-separated AND match
  int? scoreMatch(String candidate, String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty || candidate.isEmpty) {
      return null;
    }

    final entry = _getOrBuildEntry(candidate);
    final directScore = _scoreSingleTerm(normalizedQuery, entry);
    if (directScore != null) {
      return directScore;
    }

    final tokens = normalizedQuery
        .split(_whitespacePattern)
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.length <= 1) {
      return null;
    }

    for (final token in tokens) {
      if (_scoreSingleTerm(token, entry) == null) {
        return null;
      }
    }

    return 30;
  }

  _PinyinIndexEntry _getOrBuildEntry(String candidate) {
    final existing = _cache.remove(candidate);
    if (existing != null) {
      // Reinsert at tail so LinkedHashMap order reflects recency of use.
      _cache[candidate] = existing;
      return existing;
    }

    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }

    final entry = _buildEntry(candidate);
    _cache[candidate] = entry;
    return entry;
  }

  static _PinyinIndexEntry _buildEntry(String candidate) {
    final normalized = candidate.toLowerCase();
    final simplified = ChineseHelper.convertToSimplifiedChinese(candidate);
    final tokens = <List<String>>[];
    final fullBuilder = StringBuffer();
    final initialsBuilder = StringBuffer();
    var hasPolyphone = false;

    // Walk full Unicode scalar values (runes) so non-BMP emoji and CJK
    // Extension B surrogate pairs never split into lone UTF-16 code units.
    final iterator = RuneIterator(simplified);
    while (iterator.moveNext()) {
      final rawIndex = iterator.rawIndex;
      final matchedPhrase = _matchOverridePhrase(simplified, rawIndex);
      if (matchedPhrase != null) {
        final phraseReadings = _sichuanPhraseOverrides[matchedPhrase]!;
        for (final readings in phraseReadings) {
          if (readings.length > 1) {
            hasPolyphone = true;
          }
          tokens.add(readings);
          final primary = readings.first;
          fullBuilder.write(primary);
          initialsBuilder.write(primary[0]);
        }

        // Advance past the remaining runes belonging to `matchedPhrase`.
        final remainingRunes = matchedPhrase.runes.length - 1;
        for (var i = 0; i < remainingRunes; i++) {
          iterator.moveNext();
        }
        continue;
      }

      final charText = iterator.currentAsString;
      final readings = _readingsForChar(charText);
      if (readings.isNotEmpty) {
        if (readings.length > 1) {
          hasPolyphone = true;
        }
        tokens.add(readings);
        final primary = readings.first;
        fullBuilder.write(primary);
        initialsBuilder.write(primary[0]);
      }
    }

    return _PinyinIndexEntry(
      normalized: normalized,
      primaryFullPinyin: fullBuilder.toString(),
      primaryInitials: initialsBuilder.toString(),
      tokens: tokens,
      hasPolyphone: hasPolyphone,
    );
  }

  static String? _matchOverridePhrase(String text, int startIndex) {
    for (final phrase in _overridePhrases) {
      if (text.startsWith(phrase, startIndex)) {
        return phrase;
      }
    }
    return null;
  }

  static List<String> _readingsForChar(String ch) {
    final override = _charPolyphoneOverrides[ch];
    if (override != null) {
      return override;
    }

    final lower = ch.toLowerCase();
    if (_asciiQueryPattern.hasMatch(lower)) {
      return <String>[lower];
    }

    // `convertToPinyinArray` safely returns an empty list for punctuation,
    // spaces, emoji, and unknown characters without throwing `PinyinException`.
    final rawReadings = PinyinHelper.convertToPinyinArray(
      ch,
      PinyinFormat.WITHOUT_TONE,
    );
    if (rawReadings.isEmpty) {
      return const <String>[];
    }

    final unique = <String>{};
    for (final reading in rawReadings) {
      final normalized = reading.toLowerCase();
      if (normalized.isNotEmpty) {
        unique.add(normalized);
      }
    }

    return unique.isEmpty ? const <String>[] : unique.toList();
  }

  static int? _scoreSingleTerm(String term, _PinyinIndexEntry entry) {
    if (entry.normalized == term) {
      return 100;
    }

    if (entry.normalized.startsWith(term)) {
      return 90;
    }

    if (entry.normalized.contains(term)) {
      return 80;
    }

    final compactTerm = term.replaceAll(_whitespacePattern, '');
    if (compactTerm.isEmpty || !_asciiQueryPattern.hasMatch(compactTerm)) {
      return null;
    }

    if (entry.primaryInitials.startsWith(compactTerm)) {
      return 70;
    }

    if (entry.hasPolyphone &&
        _matchesInitials(entry.tokens, compactTerm, prefixOnly: true)) {
      return 70;
    }

    if (entry.primaryInitials.contains(compactTerm)) {
      return 60;
    }

    if (entry.hasPolyphone &&
        _matchesInitials(entry.tokens, compactTerm, prefixOnly: false)) {
      return 60;
    }

    if (entry.primaryFullPinyin.startsWith(compactTerm)) {
      return 50;
    }

    if (entry.hasPolyphone &&
        _matchesFullPinyin(entry.tokens, compactTerm, prefixOnly: true)) {
      return 50;
    }

    if (entry.primaryFullPinyin.contains(compactTerm)) {
      return 40;
    }

    if (entry.hasPolyphone &&
        _matchesFullPinyin(entry.tokens, compactTerm, prefixOnly: false)) {
      return 40;
    }

    return null;
  }

  static bool _matchesInitials(
    List<List<String>> tokens,
    String query, {
    required bool prefixOnly,
  }) {
    if (query.length > tokens.length) {
      return false;
    }

    final maxStart = prefixOnly ? 0 : tokens.length - query.length;
    for (var startIndex = 0; startIndex <= maxStart; startIndex++) {
      if (_matchesInitialsAt(tokens, startIndex, query)) {
        return true;
      }
    }

    return false;
  }

  static bool _matchesInitialsAt(
    List<List<String>> tokens,
    int startIndex,
    String query,
  ) {
    for (var offset = 0; offset < query.length; offset++) {
      final expectedInitial = query[offset];
      final readings = tokens[startIndex + offset];
      if (!readings.any((reading) => reading[0] == expectedInitial)) {
        return false;
      }
    }

    return true;
  }

  static bool _matchesFullPinyin(
    List<List<String>> tokens,
    String query, {
    required bool prefixOnly,
  }) {
    if (tokens.isEmpty) {
      return false;
    }

    final maxStart = prefixOnly ? 0 : tokens.length - 1;
    for (var startIndex = 0; startIndex <= maxStart; startIndex++) {
      final failedStates = <int>{};
      if (_matchesFullPinyinAt(
        tokens,
        tokenIdx: startIndex,
        query: query,
        queryPos: 0,
        failedStates: failedStates,
      )) {
        return true;
      }
    }

    return false;
  }

  // Memoizes failed `(tokenIdx, queryPos)` states to prevent exponential
  // backtracking on long news headlines containing multiple polyphones.
  static bool _matchesFullPinyinAt(
    List<List<String>> tokens, {
    required int tokenIdx,
    required String query,
    required int queryPos,
    required Set<int> failedStates,
  }) {
    if (queryPos == query.length) {
      return true;
    }

    if (tokenIdx >= tokens.length) {
      return false;
    }

    final stateKey = tokenIdx * (query.length + 1) + queryPos;
    if (failedStates.contains(stateKey)) {
      return false;
    }

    final remaining = query.length - queryPos;
    for (final reading in tokens[tokenIdx]) {
      if (reading.length <= remaining) {
        if (query.startsWith(reading, queryPos) &&
            _matchesFullPinyinAt(
              tokens,
              tokenIdx: tokenIdx + 1,
              query: query,
              queryPos: queryPos + reading.length,
              failedStates: failedStates,
            )) {
          return true;
        }
      } else if (reading.startsWith(query.substring(queryPos))) {
        // Allow matching a partial trailing syllable during incremental typing
        // (for example, `chongq` matching `chongqing`).
        return true;
      }
    }

    failedStates.add(stateKey);
    return false;
  }
}

final class _PinyinIndexEntry {
  final String normalized;
  final String primaryFullPinyin;
  final String primaryInitials;
  final List<List<String>> tokens;
  final bool hasPolyphone;

  const _PinyinIndexEntry({
    required this.normalized,
    required this.primaryFullPinyin,
    required this.primaryInitials,
    required this.tokens,
    required this.hasPolyphone,
  });
}
