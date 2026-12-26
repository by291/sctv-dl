import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:sctv_mobile/features/watch/widgets/historical_calendar_sheet.dart';

void main() {
  group('HistoricalCalendarSheet', () {
    late BroadcastDateIndex dateIndex;

    setUp(() {
      dateIndex = BroadcastDateIndex.fromDates(const <BroadcastDate>[
        BroadcastDate(id: 'd-2026-12-26-1', date: '2026-12-26'),
        BroadcastDate(id: 'd-2026-12-26-2', date: '2026-12-26'),
        BroadcastDate(id: 'd-2026-12-24', date: '2026-12-24'),
        BroadcastDate(id: 'd-2026-11-15', date: '2026-11-15'),
        BroadcastDate(id: 'd-2026-10-08', date: '2026-10-08'),
      ]);
    });

    Future<HistoricalCalendarSelection?> openSheet(
      WidgetTester tester, {
      String? selectedDate = '2026-12-24',
      String? selectedEditionId = 'd-2026-12-24',
      double textScale = 1.0,
      DateTime Function()? now,
    }) async {
      HistoricalCalendarSelection? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    result = await showHistoricalCalendarSheet(
                      context,
                      dateIndex: dateIndex,
                      selectedDate: selectedDate,
                      selectedEditionId: selectedEditionId,
                      now: now ?? () => DateTime(2026, 12, 26),
                    );
                  },
                  child: const Text('OPEN_CALENDAR'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_CALENDAR'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets(
      'horizontal PageView swipe changes month, updates header, and clears multi-edition tray',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await openSheet(tester, selectedDate: '2026-12-24');

        expect(find.text('2026年12月'), findsOneWidget);

        // Tap multi-edition day 2026-12-26 to open the inline edition tray.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-day-2026-12-26')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026-12-26 共 2 档播出'), findsOneWidget);

        // Swipe right (previous month: Nov 2026).
        final pager = find.byKey(
          const ValueKey<String>('calendar-month-pager'),
        );
        expect(pager, findsOneWidget);
        await tester.fling(pager, const Offset(300, 0), 1200);
        await tester.pumpAndSettle();

        expect(find.text('2026年11月'), findsOneWidget);
        // Pending multi-edition tray from December must be cleared on swipe.
        expect(find.text('2026-12-26 共 2 档播出'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('calendar-day-2026-11-15')),
          findsOneWidget,
        );

        // Swipe right again to Oct 2026 (earliest month).
        await tester.fling(pager, const Offset(300, 0), 1200);
        await tester.pumpAndSettle();
        expect(find.text('2026年10月'), findsOneWidget);

        // Attempting to swipe past minYearMonth stays clamped on Oct 2026.
        await tester.fling(pager, const Offset(300, 0), 1200);
        await tester.pumpAndSettle();
        expect(find.text('2026年10月'), findsOneWidget);
        final prevButton = tester.widget<IconButton>(
          find.byKey(const ValueKey<String>('calendar-prev-button')),
        );
        expect(prevButton.onPressed, isNull);
      },
    );

    testWidgets(
      'prev/next header buttons animate PageView and mode switches clear pending multi-edition tray',
      (tester) async {
        await openSheet(tester, selectedDate: '2026-12-26');

        // Starts on 2026-12-26 (multi-edition), so tray is visible initially.
        expect(find.text('2026年12月'), findsOneWidget);
        expect(find.text('2026-12-26 共 2 档播出'), findsOneWidget);

        // Next month button is disabled at maxYearMonth.
        final nextButton = tester.widget<IconButton>(
          find.byKey(const ValueKey<String>('calendar-next-button')),
        );
        expect(nextButton.onPressed, isNull);

        // Tapping prev button animates PageView to 2026-11 and clears tray.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-prev-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026年11月'), findsOneWidget);
        expect(find.text('2026-12-26 共 2 档播出'), findsNothing);

        // Tapping next button animates back to 2026-12.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-next-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026年12月'), findsOneWidget);

        // Open tray again, then switch Day -> Month -> tray must clear.
        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-day-2026-12-26')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026-12-26 共 2 档播出'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('calendar-view-trigger')),
        );
        await tester.pumpAndSettle();
        expect(find.text('2026年'), findsOneWidget);
        expect(find.text('2026-12-26 共 2 档播出'), findsNothing);
      },
    );

    testWidgets(
      'renders cleanly without overflow at 1.8x accessibility text scale',
      (tester) async {
        await openSheet(tester, selectedDate: '2026-12-26', textScale: 1.8);

        expect(find.text('选择播出日期'), findsOneWidget);
        expect(find.text('2026年12月'), findsOneWidget);
        expect(find.text('2026-12-26 共 2 档播出'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
