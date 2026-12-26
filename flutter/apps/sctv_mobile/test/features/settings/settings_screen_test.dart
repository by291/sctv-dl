import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_data/sctv_data.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/features/settings/settings_screen.dart';
import 'package:sctv_ui/sctv_ui.dart';

void main() {
  group('SettingsScreen', () {
    late _FakePreferencesRepository prefsRepo;
    late _FakeProgrammeRepository programmeRepo;
    late _FakeImageCacheManager imageCacheManager;

    setUp(() {
      prefsRepo = _FakePreferencesRepository();
      programmeRepo = _FakeProgrammeRepository();
      imageCacheManager = _FakeImageCacheManager();
    });

    tearDown(() {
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
          userPreferencesProvider.overrideWith((ref) => prefsRepo.watch()),
          activeDownloadCountProvider.overrideWith(
            (ref) => Stream<int>.value(0),
          ),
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
        expect(find.text('文件 App → 四川观察 → SCTV'), findsOneWidget);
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
        expect(find.text('文件 App → 四川观察 → SCTV'), findsNothing);

        // Toggle Android dynamic color.
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-dynamic-color-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.useDynamicColor, isTrue);

        // Change theme mode to 深色.
        await tester.tap(find.text('主题模式'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('深色'));
        await tester.pumpAndSettle();
        expect(prefsRepo.current.themeMode, equals(ThemePreference.dark));

        // Toggle 自动播放 and 自动连播.
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-auto-play-switch')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-auto-play-next-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.autoPlay, isFalse);
        expect(prefsRepo.current.autoPlayNext, isFalse);

        // Change 默认倍速 to 1.5x.
        await tester.tap(find.text('默认倍速'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1.5x'));
        await tester.pumpAndSettle();
        expect(prefsRepo.current.defaultPlaybackSpeed, equals(1.5));

        // Change 默认下载画质 to 标清优先.
        await tester.ensureVisible(find.text('默认下载画质'));
        await tester.tap(find.text('默认下载画质'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('标清优先'));
        await tester.pumpAndSettle();
        expect(
          prefsRepo.current.defaultDownloadQuality,
          equals(DownloadQuality.standard),
        );

        // Toggle 仅 Wi-Fi 下载.
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('settings-wifi-only-switch')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-wifi-only-switch')),
        );
        await tester.pumpAndSettle();
        expect(prefsRepo.current.wifiOnlyDownloads, isTrue);

        // Clear image and metadata cache.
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

class _FakePreferencesRepository implements PreferencesRepository {
  UserPreferences _current = UserPreferences.defaults;
  final StreamController<UserPreferences> _controller =
      StreamController<UserPreferences>.broadcast();

  void _commit(UserPreferences next) {
    _current = next;
    _controller.add(next);
  }

  @override
  UserPreferences get current => _current;

  @override
  void dispose() {
    unawaited(_controller.close());
  }

  @override
  Future<void> setAutoPlay(bool enabled) async {
    _commit(_current.copyWith(autoPlay: enabled));
  }

  @override
  Future<void> setAutoPlayNext(bool enabled) async {
    _commit(_current.copyWith(autoPlayNext: enabled));
  }

  @override
  Future<void> setDefaultDownloadQuality(DownloadQuality quality) async {
    _commit(_current.copyWith(defaultDownloadQuality: quality));
  }

  @override
  Future<void> setDefaultPlaybackSpeed(double speed) async {
    _commit(_current.copyWith(defaultPlaybackSpeed: speed));
  }

  @override
  Future<void> setThemeMode(ThemePreference mode) async {
    _commit(_current.copyWith(themeMode: mode));
  }

  @override
  Future<void> setUseDynamicColor(bool enabled) async {
    _commit(_current.copyWith(useDynamicColor: enabled));
  }

  @override
  Future<void> setWifiOnlyDownloads(bool enabled) async {
    _commit(_current.copyWith(wifiOnlyDownloads: enabled));
  }

  @override
  Future<void> togglePin(String programmeId) async {}

  @override
  Stream<UserPreferences> watch() {
    return Stream<UserPreferences>.multi(
      (controller) {
        controller.add(_current);
        final sub = _controller.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = sub.cancel;
      },
      isBroadcast: true,
    );
  }
}

class _FakeProgrammeRepository implements ProgrammeRepository {
  int clearCacheCalls = 0;

  @override
  void clearCache() {
    clearCacheCalls++;
  }

  @override
  List<CachedEditionClip> get currentCachedClips => const <CachedEditionClip>[];

  @override
  Future<List<ProgrammeContent>> getContents(
    String programmeId,
    String dateId, {
    bool forceRefresh = false,
  }) async =>
      const <ProgrammeContent>[];

  @override
  Future<List<BroadcastDate>> getDates(
    String programmeId, {
    bool forceRefresh = false,
  }) async =>
      const <BroadcastDate>[];

  @override
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) async =>
      const <Programme>[];

  @override
  Stream<List<CachedEditionClip>> watchCachedClips() =>
      const Stream<List<CachedEditionClip>>.empty();
}

class _FakeImageCacheManager implements SctvImageCacheManager {
  int emptyCacheCalls = 0;

  @override
  Future<void> emptyCache() async {
    emptyCacheCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
