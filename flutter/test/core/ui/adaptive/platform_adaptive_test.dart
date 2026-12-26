import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

Widget _wrapWithPlatform({
  required TargetPlatform platform,
  required Brightness brightness,
  required Widget child,
}) {
  final theme = brightness == Brightness.dark
      ? SctvTheme.dark()
      : SctvTheme.light();
  return MaterialApp(
    key: ValueKey<String>('${platform.name}-${brightness.name}'),
    theme: theme.copyWith(platform: platform),
    home: Scaffold(body: child),
  );
}

void main() {
  group('SctvTheme & SctvExtraColors', () {
    test('light and dark brand tokens match SCTV design system', () {
      final light = SctvTheme.light();
      final dark = SctvTheme.dark();

      expect(light.colorScheme.primary, const Color(0xFFD92D3B));
      expect(light.scaffoldBackgroundColor, const Color(0xFFF6F6F8));
      expect(light.cardColor, const Color(0xFFFFFFFF));
      expect(light.extension<SctvExtraColors>(), isNotNull);
      expect(
        light.extension<SctvExtraColors>()!.cinemaSurface,
        const Color(0xFF050608),
      );

      expect(dark.colorScheme.primary, const Color(0xFFF04856));
      expect(dark.scaffoldBackgroundColor, const Color(0xFF0D0F14));
      expect(dark.cardColor, const Color(0xFF151821));
      expect(dark.extension<SctvExtraColors>(), isNotNull);
      expect(
        dark.extension<SctvExtraColors>()!.subtleSurface,
        const Color(0xFF1C202C),
      );
      expect(
        dark.extension<SctvExtraColors>()!.cinemaSurface,
        const Color(0xFF050608),
      );
    });

    test('SctvExtraColors copyWith and lerp work cleanly', () {
      const a = SctvExtraColors.light;
      const b = SctvExtraColors.dark;

      final copied = a.copyWith(cinemaSurface: const Color(0xFF112233));
      expect(copied.cinemaSurface, const Color(0xFF112233));
      expect(copied.subtleSurface, a.subtleSurface);

      final lerped = a.lerp(b, 0.5);
      expect(
        lerped.subtleSurface,
        Color.lerp(a.subtleSurface, b.subtleSurface, 0.5),
      );
      expect(a.lerp(null, 0.5), a);
    });

    test('dynamicScheme overrides primary when supplied', () {
      final dynamicLight = ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: Brightness.light,
      );
      final theme = SctvTheme.light(dynamicScheme: dynamicLight);
      expect(theme.colorScheme.primary, isNot(const Color(0xFFD92D3B)));
      expect(theme.extension<SctvExtraColors>(), isNotNull);
    });
  });

  group('Platform detection & adaptive dialogs', () {
    testWidgets(
      'showAdaptiveConfirmDialog renders CupertinoAlertDialog on iOS',
      (tester) async {
        bool? confirmed;

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.iOS,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  confirmed = await showAdaptiveConfirmDialog(
                    context,
                    title: '清空收藏',
                    message: '确认清空所有收藏视频？',
                    confirmLabel: '清空',
                    destructive: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byType(CupertinoAlertDialog), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);

        await tester.tap(find.text('清空'));
        await tester.pumpAndSettle();

        expect(confirmed, isTrue);
      },
    );

    testWidgets(
      'showAdaptiveConfirmDialog renders Material AlertDialog on Android',
      (tester) async {
        bool? confirmed;

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.dark,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  confirmed = await showAdaptiveConfirmDialog(
                    context,
                    title: '删除下载',
                    message: '确认删除该任务？',
                    confirmLabel: '删除',
                    destructive: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.byType(CupertinoAlertDialog), findsNothing);

        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        expect(confirmed, isFalse);
      },
    );

    testWidgets(
      'showAdaptiveModalSheet renders title and body on iOS and Android',
      (tester) async {
        for (final platform in <TargetPlatform>[
          TargetPlatform.iOS,
          TargetPlatform.android,
        ]) {
          await tester.pumpWidget(
            _wrapWithPlatform(
              platform: platform,
              brightness: Brightness.light,
              child: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    await showAdaptiveModalSheet<void>(
                      context,
                      title: '播放设置',
                      builder: (_) => const Text('Sheet Body'),
                    );
                  },
                  child: const Text('Show Sheet'),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Show Sheet'));
          await tester.pumpAndSettle();

          expect(find.text('播放设置'), findsOneWidget);
          expect(find.text('Sheet Body'), findsOneWidget);

          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets('showAdaptiveModalSheet respects keyboard inset on Android', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light().copyWith(platform: TargetPlatform.android),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await showAdaptiveModalSheet<void>(
                    context,
                    title: '搜索',
                    builder: (_) => const SizedBox(
                      height: 80,
                      child: Center(child: Text('Sheet Input')),
                    ),
                  );
                },
                child: const Text('Open Android Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Android Sheet'));
      await tester.pumpAndSettle();

      // Default test surface height is 600; with 300px keyboard inset, sheet
      // content must remain strictly above y = 300.
      final sheetBottom = tester.getBottomLeft(find.text('Sheet Input')).dy;
      expect(sheetBottom, lessThanOrEqualTo(300));
    });

    testWidgets(
      'showAdaptiveModalSheet caps tall content below status bar on iOS',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: SctvTheme.light().copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(padding: const EdgeInsets.only(top: 59, bottom: 34)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    await showAdaptiveModalSheet<void>(
                      context,
                      title: '历史日历',
                      builder: (_) => const SingleChildScrollView(
                        child: SizedBox(height: 2000),
                      ),
                    );
                  },
                  child: const Text('Open iOS Sheet'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open iOS Sheet'));
        await tester.pumpAndSettle();

        final sheetRect = tester.getRect(
          find.byKey(const ValueKey<String>('adaptive-sheet-surface')),
        );
        expect(sheetRect.top, greaterThanOrEqualTo(59));
        expect(sheetRect.height, lessThanOrEqualTo(600 * 0.9));
      },
    );
  });

  group('Adaptive scroll physics & refresh', () {
    testWidgets(
      'adaptiveScrollPhysics returns Bouncing on iOS and Clamping on Android',
      (tester) async {
        ScrollPhysics? iosPhysics;
        ScrollPhysics? androidPhysics;

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.iOS,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) {
                iosPhysics = adaptiveScrollPhysics(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(iosPhysics, isA<BouncingScrollPhysics>());

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) {
                androidPhysics = adaptiveScrollPhysics(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(androidPhysics, isA<ClampingScrollPhysics>());
      },
    );

    testWidgets('AdaptiveRefreshScrollView chooses platform refresh control', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithPlatform(
          platform: TargetPlatform.iOS,
          brightness: Brightness.light,
          child: AdaptiveRefreshScrollView(
            onRefresh: () async {},
            slivers: const <Widget>[SliverToBoxAdapter(child: Text('Item'))],
          ),
        ),
      );
      expect(
        find.byType(CupertinoSliverRefreshControl, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(RefreshIndicator), findsNothing);

      await tester.pumpWidget(
        _wrapWithPlatform(
          platform: TargetPlatform.android,
          brightness: Brightness.light,
          child: AdaptiveRefreshScrollView(
            onRefresh: () async {},
            slivers: const <Widget>[SliverToBoxAdapter(child: Text('Item'))],
          ),
        ),
      );
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.byType(CupertinoSliverRefreshControl), findsNothing);
    });

    testWidgets(
      'AdaptiveRefreshScrollView triggers refresh on a short Android list',
      (tester) async {
        var refreshed = false;

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: AdaptiveRefreshScrollView(
              onRefresh: () async {
                refreshed = true;
              },
              slivers: const <Widget>[
                SliverToBoxAdapter(
                  child: SizedBox(height: 48, child: Text('Short Item')),
                ),
              ],
            ),
          ),
        );

        await tester.fling(find.text('Short Item'), const Offset(0, 300), 1000);
        await tester.pumpAndSettle();

        expect(refreshed, isTrue);
      },
    );
  });

  group('AdaptivePressCard, AdaptiveSwitch, buildAdaptivePage & feedback', () {
    testWidgets('AdaptivePressCard disables Material InkWell on iOS', (
      tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        _wrapWithPlatform(
          platform: TargetPlatform.iOS,
          brightness: Brightness.light,
          child: AdaptivePressCard(
            onTap: () => tapped = true,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Card'),
            ),
          ),
        ),
      );

      expect(find.byType(InkWell), findsNothing);
      await tester.tap(find.text('Card'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets('AdaptivePressCard uses Material InkWell on Android', (
      tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        _wrapWithPlatform(
          platform: TargetPlatform.android,
          brightness: Brightness.light,
          child: AdaptivePressCard(
            onTap: () => tapped = true,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Card'),
            ),
          ),
        ),
      );

      expect(find.byType(InkWell), findsOneWidget);
      await tester.tap(find.text('Card'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets(
      'buildAdaptivePage returns CupertinoPage on iOS and MaterialPage on Android',
      (tester) async {
        Page<void>? iosPage;
        Page<void>? androidPage;

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.iOS,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) {
                iosPage = buildAdaptivePage<void>(
                  context: context,
                  key: const ValueKey<String>('watch'),
                  child: const SizedBox.shrink(),
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(iosPage, isA<CupertinoPage<void>>());

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) {
                androidPage = buildAdaptivePage<void>(
                  context: context,
                  key: const ValueKey<String>('watch'),
                  child: const SizedBox.shrink(),
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(androidPage, isA<MaterialPage<void>>());
      },
    );

    testWidgets(
      'AdaptiveSegmentedControl renders Cupertino on iOS and Material on Android',
      (tester) async {
        var selected = 'a';
        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.iOS,
            brightness: Brightness.light,
            child: StatefulBuilder(
              builder: (context, setState) => AdaptiveSegmentedControl<String>(
                selected: selected,
                segments: const <String, String>{'a': '进行中', 'b': '已完成'},
                onChanged: (next) => setState(() => selected = next),
              ),
            ),
          ),
        );
        expect(
          find.byType(CupertinoSlidingSegmentedControl<String>),
          findsOneWidget,
        );
        await tester.tap(find.text('已完成'));
        await tester.pumpAndSettle();
        expect(selected, 'b');

        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: StatefulBuilder(
              builder: (context, setState) => AdaptiveSegmentedControl<String>(
                selected: selected,
                segments: const <String, String>{'a': '进行中', 'b': '已完成'},
                onChanged: (next) => setState(() => selected = next),
              ),
            ),
          ),
        );
        expect(find.byType(SegmentedButton<String>), findsOneWidget);
        await tester.tap(find.text('进行中'));
        await tester.pumpAndSettle();
        expect(selected, 'a');
      },
    );

    testWidgets(
      'showAdaptiveConfirmDialogWithToggle returns toggle state on confirm',
      (tester) async {
        ({bool confirmed, bool toggleValue})? result;
        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showAdaptiveConfirmDialogWithToggle(
                    context,
                    title: '删除视频',
                    message: '确认删除？',
                    toggleLabel: '同时删除本地文件',
                    confirmLabel: '删除',
                    destructive: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('同时删除本地文件'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();

        expect(result, (confirmed: true, toggleValue: true));
      },
    );

    testWidgets('AdaptiveTopBar and MediaEntryTile render cleanly', (
      tester,
    ) async {
      var backTapped = false;
      var cardTapped = false;
      await tester.pumpWidget(
        _wrapWithPlatform(
          platform: TargetPlatform.android,
          brightness: Brightness.light,
          child: Column(
            children: <Widget>[
              AdaptiveTopBar(
                title: '观看历史',
                showBackButton: true,
                onBack: () => backTapped = true,
                trailing: AdaptiveTextActionButton(
                  label: '清空',
                  destructive: true,
                  onPressed: () {},
                ),
              ),
              MediaEntryTile(
                title: '四川新闻联播晚间版',
                subtitle: '四川新闻联播 · 2026-12-25',
                progressFraction: 0.96,
                statusLabel: '已看完',
                statusHighlighted: true,
                onTap: () => cardTapped = true,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.tap(find.text('四川新闻联播晚间版'));
      expect(backTapped, isTrue);
      expect(cardTapped, isTrue);
    });

    testWidgets(
      'showAdaptiveFeedback shows SnackBar on Android and overlay pill on iOS',
      (tester) async {
        var undoneAndroid = false;
        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.android,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAdaptiveFeedback(
                  context,
                  message: '已取消收藏',
                  actionLabel: '撤销',
                  onAction: () => undoneAndroid = true,
                ),
                child: const Text('Trigger'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Trigger'));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsOneWidget);
        await tester.tap(find.text('撤销'));
        await tester.pumpAndSettle();
        expect(undoneAndroid, isTrue);

        var undoneIos = false;
        await tester.pumpWidget(
          _wrapWithPlatform(
            platform: TargetPlatform.iOS,
            brightness: Brightness.light,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAdaptiveFeedback(
                  context,
                  message: '已取消收藏',
                  actionLabel: '撤销',
                  onAction: () => undoneIos = true,
                ),
                child: const Text('Trigger'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Trigger'));
        await tester.pump();
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text('已取消收藏'), findsOneWidget);
        await tester.tap(find.text('撤销'));
        await tester.pumpAndSettle();
        expect(undoneIos, isTrue);
      },
    );

    testWidgets(
      'showAdaptiveFeedback clears caller bottom padding (e.g. frosted CupertinoTabBar) on iOS',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: SctvTheme.light().copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => MediaQuery(
              // Simulate root overlay seeing only the 34px home indicator.
              data: MediaQuery.of(
                context,
              ).copyWith(padding: const EdgeInsets.only(bottom: 34)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (outerContext) => MediaQuery(
                  // Simulate AdaptiveAppShell(extendBody: true) exposing 84px tab bar + safe area.
                  data: MediaQuery.of(
                    outerContext,
                  ).copyWith(padding: const EdgeInsets.only(bottom: 84)),
                  child: Builder(
                    builder: (tabContext) => ElevatedButton(
                      onPressed: () => showAdaptiveFeedback(
                        tabContext,
                        message: '已加入收藏',
                        bottomOffset: 8,
                      ),
                      child: const Text('Tab Trigger'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Tab Trigger'));
        await tester.pump();

        final bannerRect = tester.getRect(find.text('已加入收藏'));
        // Default test surface height is 600: bottom clearance must exceed
        // 84 (tab bar + safe area) + 8 (extra bottomOffset) + 16 (margin) = 108.
        expect(600 - bannerRect.bottom, greaterThanOrEqualTo(108));
      },
    );
  });
}
