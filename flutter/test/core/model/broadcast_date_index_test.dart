import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';

void main() {
  group('BroadcastDateIndex', () {
    test('handles empty input cleanly', () {
      final index = BroadcastDateIndex.fromDates(const []);

      expect(index.orderedUniqueDates, isEmpty);
      expect(index.availableDates, isEmpty);
      expect(index.editionsForDate('2025-10-01'), isEmpty);
      expect(index.findClosestBroadcastDate('2025-10-01'), isNull);
      expect(index.previousDateOf('2025-10-01'), isNull);
      expect(index.nextDateOf('2025-10-01'), isNull);
      expect(index.minYear, isNull);
      expect(index.maxYear, isNull);
    });

    test(
      'preserves duplicate calendar dates as ordered editions and deduplicates identical IDs',
      () {
        final index = BroadcastDateIndex.fromDates(const [
          BroadcastDate(id: '10790', date: '2021-06-08'),
          BroadcastDate(id: '10789', date: '2021-06-08'),
          BroadcastDate(id: '10790', date: '2021-06-08'),
          BroadcastDate(id: '   ', date: '2021-06-07'),
          BroadcastDate(id: 'bad-date-1', date: '2021-02-30'),
          BroadcastDate(id: 'bad-date-2', date: '2025-02-29'),
          BroadcastDate(id: '10788', date: '2021-06-06'),
          BroadcastDate(id: '10791', date: '2024-02-29'),
        ]);

        expect(index.orderedUniqueDates, [
          '2024-02-29',
          '2021-06-08',
          '2021-06-06',
        ]);
        expect(index.availableDates, {
          '2024-02-29',
          '2021-06-08',
          '2021-06-06',
        });
        expect(index.availableYears, {2021, 2024});
        expect(index.availableYearMonths, {
          BroadcastDateIndex.encodeYearMonth(2024, 2),
          BroadcastDateIndex.encodeYearMonth(2021, 6),
        });
        expect(index.minYear, 2021);
        expect(index.maxYear, 2024);

        // Upstream order is preserved so callers map index 0 -> 第 1 档, index 1 -> 第 2 档.
        expect(index.editionsForDate('2021-06-08'), const [
          BroadcastDate(id: '10790', date: '2021-06-08'),
          BroadcastDate(id: '10789', date: '2021-06-08'),
        ]);
        expect(index.editionsForDate('2021-02-30'), isEmpty);
        expect(index.editionsForDate('2025-02-29'), isEmpty);
      },
    );

    test('steps to adjacent older and newer broadcast dates', () {
      final index = BroadcastDateIndex.fromDates(const [
        BroadcastDate(id: '1', date: '2025-10-01'),
        BroadcastDate(id: '2', date: '2025-10-05'),
        BroadcastDate(id: '3', date: '2025-10-03'),
        BroadcastDate(id: '4', date: '2025-10-03'),
      ]);

      expect(index.orderedUniqueDates, [
        '2025-10-05',
        '2025-10-03',
        '2025-10-01',
      ]);

      expect(index.nextDateOf('2025-10-05'), isNull);
      expect(index.previousDateOf('2025-10-05'), '2025-10-03');

      expect(index.nextDateOf('2025-10-03'), '2025-10-05');
      expect(index.previousDateOf('2025-10-03'), '2025-10-01');

      expect(index.nextDateOf('2025-10-01'), '2025-10-03');
      expect(index.previousDateOf('2025-10-01'), isNull);

      expect(index.previousDateOf('2025-10-02'), isNull);
      expect(index.nextDateOf('2025-10-02'), isNull);
    });

    test(
      'findClosestBroadcastDate resolves exact, earlier fallback, earliest archive, and rejects invalid dates',
      () {
        final index = BroadcastDateIndex.fromDates(const [
          BroadcastDate(id: '103', date: '2025-10-10'),
          BroadcastDate(id: '102', date: '2025-10-05'),
          BroadcastDate(id: '101', date: '2025-10-01'),
        ]);

        expect(index.findClosestBroadcastDate('2025-10-05'), '2025-10-05');
        expect(index.findClosestBroadcastDate('2025-10-08'), '2025-10-05');
        expect(index.findClosestBroadcastDate('2025-12-31'), '2025-10-10');
        expect(index.findClosestBroadcastDate('2019-01-01'), '2025-10-01');
        expect(index.findClosestBroadcastDate('2025-02-30'), isNull);
        expect(index.findClosestBroadcastDate('not-a-date'), isNull);
      },
    );

    test('exposes unmodifiable views', () {
      final index = BroadcastDateIndex.fromDates(const [
        BroadcastDate(id: '1', date: '2025-10-01'),
      ]);

      expect(
        () => index.orderedUniqueDates.add('2025-10-02'),
        throwsUnsupportedError,
      );
      expect(
        () => index.availableDates.add('2025-10-02'),
        throwsUnsupportedError,
      );
      expect(() => index.availableYears.add(2026), throwsUnsupportedError);
      expect(
        () => index.availableYearMonths.add(
          BroadcastDateIndex.encodeYearMonth(2026, 1),
        ),
        throwsUnsupportedError,
      );
      expect(
        () => index
            .editionsForDate('2025-10-01')
            .add(const BroadcastDate(id: '2', date: '2025-10-01')),
        throwsUnsupportedError,
      );
    });
  });
}
