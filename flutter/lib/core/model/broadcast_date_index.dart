import 'package:collection/collection.dart';

import 'formatters.dart';
import 'programme_models.dart';

/// Precomputed immutable lookup index for a programme's full broadcast archive.
///
/// Long-running programmes such as `四川新闻联播` span 10+ years (3,400+ rows)
/// and may carry multiple distinct [BroadcastDate.id] editions on the same
/// calendar [BroadcastDate.date]. Calendar values are validated strictly against
/// the Gregorian calendar so impossible dates (such as `2021-02-30` or non-leap
/// `2025-02-29`) are never indexed.
final class BroadcastDateIndex {
  final List<String> _orderedUniqueDates;
  final Set<String> _availableDates;
  final Set<int> _availableYears;
  final Set<int> _availableYearMonths;
  final int? _minYear;
  final int? _maxYear;
  final int? _minYearMonth;
  final int? _maxYearMonth;
  final Map<String, List<BroadcastDate>> _editionsByDate;
  final Map<String, int> _positionByDate;

  BroadcastDateIndex._({
    required List<String> orderedUniqueDates,
    required Set<String> availableDates,
    required Set<int> availableYears,
    required Set<int> availableYearMonths,
    required int? minYear,
    required int? maxYear,
    required int? minYearMonth,
    required int? maxYearMonth,
    required Map<String, List<BroadcastDate>> editionsByDate,
    required Map<String, int> positionByDate,
  }) : _orderedUniqueDates = orderedUniqueDates,
       _availableDates = availableDates,
       _availableYears = availableYears,
       _availableYearMonths = availableYearMonths,
       _minYear = minYear,
       _maxYear = maxYear,
       _minYearMonth = minYearMonth,
       _maxYearMonth = maxYearMonth,
       _editionsByDate = editionsByDate,
       _positionByDate = positionByDate;

  /// Encodes a `(year, month)` pair (`month` in `1..12`) into a monotonically
  /// increasing integer key used by [availableYearMonths].
  static int encodeYearMonth(int year, int month) => year * 12 + (month - 1);

  /// Decodes an integer key produced by [encodeYearMonth] back to `(year, month)`.
  static ({int year, int month}) decodeYearMonth(int encoded) =>
      (year: encoded ~/ 12, month: (encoded % 12) + 1);

  /// Builds an immutable [BroadcastDateIndex] from raw upstream [dates].
  ///
  /// Entries with blank or duplicate [BroadcastDate.id] values are skipped
  /// defensively, and entries with invalid calendar dates are omitted from the
  /// indexed views. Distinct IDs sharing the same calendar date remain grouped
  /// in upstream order so callers map index `0` to `第 1 档`, index `1` to
  /// `第 2 档`, and so on.
  factory BroadcastDateIndex.fromDates(List<BroadcastDate> dates) {
    final seenIds = <String>{};
    final mutableByDate = <String, List<BroadcastDate>>{};
    final years = <int>{};
    final yearMonths = <int>{};
    int? minYear;
    int? maxYear;
    int? minYearMonth;
    int? maxYearMonth;

    for (final entry in dates) {
      if (entry.id.trim().isEmpty || !seenIds.add(entry.id)) {
        continue;
      }

      final parsed = parseStrictIsoDate(entry.date);
      if (parsed == null) {
        continue;
      }

      final ym = encodeYearMonth(parsed.year, parsed.month);
      years.add(parsed.year);
      yearMonths.add(ym);

      if (minYear == null || parsed.year < minYear) {
        minYear = parsed.year;
      }
      if (maxYear == null || parsed.year > maxYear) {
        maxYear = parsed.year;
      }
      if (minYearMonth == null || ym < minYearMonth) {
        minYearMonth = ym;
      }
      if (maxYearMonth == null || ym > maxYearMonth) {
        maxYearMonth = ym;
      }

      mutableByDate.putIfAbsent(entry.date, () => <BroadcastDate>[]).add(entry);
    }

    // Sort descending so index 0 is always the newest broadcast regardless of
    // upstream response ordering.
    final sortedDates = mutableByDate.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    final positionByDate = <String, int>{
      for (var i = 0; i < sortedDates.length; i++) sortedDates[i]: i,
    };

    final editionsByDate = <String, List<BroadcastDate>>{
      for (final entry in mutableByDate.entries)
        entry.key: List<BroadcastDate>.unmodifiable(entry.value),
    };

    return BroadcastDateIndex._(
      orderedUniqueDates: List<String>.unmodifiable(sortedDates),
      availableDates: Set<String>.unmodifiable(sortedDates),
      availableYears: Set<int>.unmodifiable(years),
      availableYearMonths: Set<int>.unmodifiable(yearMonths),
      minYear: minYear,
      maxYear: maxYear,
      minYearMonth: minYearMonth,
      maxYearMonth: maxYearMonth,
      editionsByDate: editionsByDate,
      positionByDate: positionByDate,
    );
  }

  /// Distinct valid `YYYY-MM-DD` broadcast dates sorted descending (newest first).
  List<String> get orderedUniqueDates => _orderedUniqueDates;

  /// O(1) availability set of valid `YYYY-MM-DD` dates with at least one edition.
  Set<String> get availableDates => _availableDates;

  /// Precomputed O(1) availability set of Gregorian years present in the archive.
  Set<int> get availableYears => _availableYears;

  /// Precomputed O(1) availability set of `(year, month)` keys encoded with
  /// [encodeYearMonth].
  Set<int> get availableYearMonths => _availableYearMonths;

  /// Earliest year present in the archive, or `null` when empty.
  int? get minYear => _minYear;

  /// Latest year present in the archive, or `null` when empty.
  int? get maxYear => _maxYear;

  /// Earliest encoded `(year, month)` present in the archive, or `null` when empty.
  int? get minYearMonth => _minYearMonth;

  /// Latest encoded `(year, month)` present in the archive, or `null` when empty.
  int? get maxYearMonth => _maxYearMonth;

  /// Returns all broadcast editions aired on [date] in upstream order, or an
  /// empty unmodifiable list when none exist.
  List<BroadcastDate> editionsForDate(String date) =>
      _editionsByDate[date] ?? const <BroadcastDate>[];

  /// Returns the adjacent older (chronologically previous) broadcast date
  /// relative to [date], or `null` when [date] is not indexed or is earliest.
  ///
  /// Because [orderedUniqueDates] is sorted newest-first, stepping older
  /// advances the index by `+1`.
  String? previousDateOf(String date) => _adjacentDateOf(date, offset: 1);

  /// Returns the adjacent newer (chronologically next) broadcast date relative
  /// to [date], or `null` when [date] is not indexed or is latest.
  ///
  /// Because [orderedUniqueDates] is sorted newest-first, stepping newer
  /// decrements the index by `-1`.
  String? nextDateOf(String date) => _adjacentDateOf(date, offset: -1);

  /// Resolves [targetDate] when it exists in the archive, or snaps in O(log N)
  /// to the nearest earlier broadcast date when that calendar day had no broadcast.
  ///
  /// Falls back to the earliest archived date when [targetDate] precedes the
  /// entire archive. Returns `null` when the index is empty or [targetDate]
  /// fails strict `YYYY-MM-DD` calendar validation.
  String? findClosestBroadcastDate(String targetDate) {
    if (_orderedUniqueDates.isEmpty || parseStrictIsoDate(targetDate) == null) {
      return null;
    }

    if (_availableDates.contains(targetDate)) {
      return targetDate;
    }

    // `_orderedUniqueDates` is sorted descending, so descending comparator
    // `(a, b) => b.compareTo(a)` finds the first index where date < targetDate.
    final insertionIndex = lowerBound<String>(
      _orderedUniqueDates,
      targetDate,
      compare: (a, b) => b.compareTo(a),
    );

    if (insertionIndex >= _orderedUniqueDates.length) {
      return _orderedUniqueDates.last;
    }

    return _orderedUniqueDates[insertionIndex];
  }

  String? _adjacentDateOf(String date, {required int offset}) {
    final currentIndex = _positionByDate[date];
    if (currentIndex == null) {
      return null;
    }

    final targetIndex = currentIndex + offset;
    if (targetIndex < 0 || targetIndex >= _orderedUniqueDates.length) {
      return null;
    }

    return _orderedUniqueDates[targetIndex];
  }
}
