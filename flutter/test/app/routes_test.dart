import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/app/sctv_app.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/model/model.dart';

import '../fakes/fake_repositories.dart';

void main() {
  group('GoRouter guards & SctvApp startup', () {
    testWidgets(
      '/watch without programmeId or offlineContentId redirects to /home',
      (tester) async {
        final prefsRepo = FakePreferencesRepository();
        final downloadRepo = FakeDownloadRepository();
        addTearDown(prefsRepo.dispose);
        addTearDown(downloadRepo.dispose);

        final router = createSctvRouter(
          initialLocation: SctvRoutes.watchPath,
          homeBuilder: (_, _) => const Scaffold(body: Text('HOME_SENTINEL')),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesRepositoryProvider.overrideWithValue(prefsRepo),
              downloadRepositoryProvider.overrideWithValue(downloadRepo),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('HOME_SENTINEL'), findsOneWidget);
      },
    );

    testWidgets(
      'unknown route renders calm errorBuilder fallback with home button',
      (tester) async {
        final prefsRepo = FakePreferencesRepository();
        final downloadRepo = FakeDownloadRepository();
        addTearDown(prefsRepo.dispose);
        addTearDown(downloadRepo.dispose);

        final router = createSctvRouter(
          initialLocation: '/does-not-exist',
          homeBuilder: (_, _) => const Scaffold(body: Text('HOME_SENTINEL')),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesRepositoryProvider.overrideWithValue(prefsRepo),
              downloadRepositoryProvider.overrideWithValue(downloadRepo),
            ],
            child: SctvApp(router: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('页面不存在'), findsOneWidget);
        await tester.tap(find.text('返回首页'));
        await tester.pumpAndSettle();
        expect(find.text('HOME_SENTINEL'), findsOneWidget);
      },
    );

    testWidgets('SctvApp applies persisted dark theme immediately on frame 1', (
      tester,
    ) async {
      final prefsRepo = FakePreferencesRepository(
        const UserPreferences(themeMode: ThemePreference.dark),
      );
      final downloadRepo = FakeDownloadRepository();
      addTearDown(prefsRepo.dispose);
      addTearDown(downloadRepo.dispose);

      final router = createSctvRouter(
        homeBuilder: (context, _) => Scaffold(
          body: Text('brightness:${Theme.of(context).brightness.name}'),
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
          ],
          child: SctvApp(router: router),
        ),
      );

      // Assert BEFORE pumpAndSettle to verify zero frame-1 light theme flash.
      expect(find.text('brightness:dark'), findsOneWidget);
    });

    testWidgets('SctvApp flushes playback progress on app pause lifecycle', (
      tester,
    ) async {
      final prefsRepo = FakePreferencesRepository();
      final downloadRepo = FakeDownloadRepository();
      final flushHook = SctvPlaybackFlushHook();
      var flushCount = 0;
      flushHook.attach(() async {
        flushCount++;
      });
      addTearDown(prefsRepo.dispose);
      addTearDown(downloadRepo.dispose);

      final router = createSctvRouter(
        homeBuilder: (_, _) => const Scaffold(body: Text('HOME_SENTINEL')),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
            sctvPlaybackFlushHookProvider.overrideWithValue(flushHook),
          ],
          child: SctvApp(router: router),
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(flushCount, greaterThanOrEqualTo(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    });
  });
}
