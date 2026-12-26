import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';
import 'package:sctv_mobile/features/settings/settings_screen.dart';

import '../../fakes/fake_repositories.dart';

void main() {
  group('SettingsScreen', () {
    late FakePreferencesRepository prefsRepo;
    late FakeProgrammeRepository programmeRepo;
    late _FakeImageCacheManager imageCacheManager;

    setUp(() {
      prefsRepo = FakePreferencesRepository();
      programmeRepo = FakeProgrammeRepository();
      imageCacheManager = _FakeImageCacheManager();
    });

    tearDown(() {
      programmeRepo.dispose();
      prefsRepo.dispose();
    });

    Widget buildTestApp() {
      final router = createSctvRouter(
        initialLocation: SctvRoutes.home,
        homeBuilder: (context, state) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => context.push(SctvRoutes.settings),
              child: const Text('OPEN_SETTINGS'),
            ),
          ),
        ),
        settingsBuilder: (context, state) => const SettingsScreen(),
      );
      addTearDown(router.dispose);

      return ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          programmeRepositoryProvider.overrideWithValue(programmeRepo),
          imageCacheManagerProvider.overrideWithValue(imageCacheManager),
          activeDownloadCountProvider.overrideWithValue(0),
        ],
        child: SctvApp(router: router),
      );
    }

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.text('OPEN_SETTINGS'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'iOS hides dynamic color toggle and shows Files app storage location',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(buildTestApp());
        await tester.pumpAndSettle();
        await openSettings(tester);

        expect(find.text('设置'), findsOneWidget);
        expect(find.byIcon(CupertinoIcons.back), findsOneWidget);
        expect(find.text('外观'), findsOneWidget);
        expect(find.text('主题模式'), findsOneWidget);
        expect(find.text('跟随壁纸动态取色'), findsNothing);
        expect(find.text('自动播放'), findsOneWidget);
        expect(find.text('自动连播'), findsOneWidget);
        expect(find.text('默认倍速'), findsOneWidget);
        expect(find.text('默认下载画质'), findsOneWidget);
        expect(find.text('仅 Wi-Fi 下载'), findsOneWidget);
        expect(find.text('文件 App → 观察四川 → SCTV'), findsOneWidget);
        expect(find.text('Movies/SCTV'), findsNothing);
      },
    );

    testWidgets(
      'Android exposes dynamic color, theme, playback, download preferences, storage path, and cache clearing',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        _setViewport(tester, const Size(412, 915));
        addTearDown(() => _resetViewport(tester));

        await tester.pumpWidget(buildTestApp());
        await tester.pumpAndSettle();
        await openSettings(tester);

        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        expect(find.text('跟随壁纸动态取色'), findsOneWidget);
        expect(find.text('Movies/SCTV'), findsOneWidget);
        expect(find.text('文件 App → 观察四川 → SCTV'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey<String>('settings-dynamic-color-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.useDynamicColor, isTrue);

        await tester.tap(find.text('深色'));
        await tester.pumpAndSettle();
        expect(prefsRepo.current.themeMode, equals(ThemePreference.dark));

        await tester.tap(
          find.byKey(const ValueKey<String>('settings-auto-play-switch')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-auto-play-next-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.autoPlay, isFalse);
        expect(prefsRepo.current.autoPlayNext, isFalse);

        await tester.ensureVisible(find.text('1.5x'));
        await tester.tap(find.text('1.5x'));
        await tester.pumpAndSettle();
        expect(prefsRepo.current.defaultPlaybackSpeed, equals(1.5));

        await tester.ensureVisible(find.text('标清优先'));
        await tester.tap(find.text('标清优先'));
        await tester.pumpAndSettle();
        expect(
          prefsRepo.current.defaultDownloadQuality,
          equals(DownloadQuality.standard),
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('settings-wifi-only-switch')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-wifi-only-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.wifiOnlyDownloads, isTrue);

        await tester.ensureVisible(find.text('清除图片与元数据缓存'));
        await tester.tap(find.text('清除图片与元数据缓存'));
        await tester.pumpAndSettle();
        expect(programmeRepo.clearCacheCalls, equals(1));
        expect(imageCacheManager.emptyCacheCalls, equals(1));
        expect(find.text('已清除图片与元数据缓存'), findsOneWidget);
      },
    );
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
}

void _resetViewport(WidgetTester tester) {
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

class _FakeImageCacheManager extends Fake implements SctvImageCacheManager {
  int emptyCacheCalls = 0;

  @override
  Future<void> emptyCache() async {
    emptyCacheCalls++;
  }
}
