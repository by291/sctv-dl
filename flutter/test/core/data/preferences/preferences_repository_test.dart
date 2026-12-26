import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PreferencesRepository', () {
    test('returns defaults on empty store and emits current snapshot immediately', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repository = PreferencesRepository(prefs);
      addTearDown(repository.dispose);

      expect(repository.current, UserPreferences.defaults);
      expect(await repository.watch().first, UserPreferences.defaults);
    });

    test('persists every preference field across repository recreation', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repository = PreferencesRepository(prefs);

      await repository.setThemeMode(ThemePreference.dark);
      await repository.setUseDynamicColor(true);
      await repository.togglePin('1916834567890123456');
      await repository.togglePin('1916834567890123777');
      await repository.setDefaultPlaybackSpeed(1.5);
      await repository.setAutoPlay(false);
      await repository.setAutoPlayNext(true);
      await repository.setDefaultDownloadQuality(DownloadQuality.standard);
      await repository.setWifiOnlyDownloads(true);

      const expected = UserPreferences(
        themeMode: ThemePreference.dark,
        useDynamicColor: true,
        pinnedProgrammeIds: <String>[
          '1916834567890123456',
          '1916834567890123777',
        ],
        defaultPlaybackSpeed: 1.5,
        autoPlay: false,
        autoPlayNext: true,
        defaultDownloadQuality: DownloadQuality.standard,
        wifiOnlyDownloads: true,
      );
      expect(repository.current, expected);
      repository.dispose();

      // Re-instantiate over the same backing store to verify disk round-trip.
      final reloaded = PreferencesRepository(prefs);
      addTearDown(reloaded.dispose);
      expect(reloaded.current, expected);
      expect(await reloaded.watch().first, expected);
    });

    test('keeps autoPlay and autoPlayNext independent and streams updates', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repository = PreferencesRepository(prefs);
      addTearDown(repository.dispose);

      final emissions = <UserPreferences>[];
      final subscription = repository.watch().listen(emissions.add);
      await pumpEventQueue();

      await repository.setAutoPlay(false);
      await repository.setAutoPlayNext(false);
      await repository.setAutoPlay(true);
      await pumpEventQueue();

      await subscription.cancel();
      expect(emissions.length, 4);
      expect(emissions[0].autoPlay, isTrue);
      expect(emissions[0].autoPlayNext, isTrue);
      expect(emissions[1].autoPlay, isFalse);
      expect(emissions[1].autoPlayNext, isTrue);
      expect(emissions[2].autoPlay, isFalse);
      expect(emissions[2].autoPlayNext, isFalse);
      expect(emissions[3].autoPlay, isTrue);
      expect(emissions[3].autoPlayNext, isFalse);
    });

    test('toggles pinnedProgrammeIds in deterministic order and ignores blank IDs', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repository = PreferencesRepository(prefs);
      addTearDown(repository.dispose);

      await repository.togglePin('   ');
      await repository.togglePin('p1');
      await repository.togglePin('p2');
      await repository.togglePin('p3');
      expect(
        repository.current.pinnedProgrammeIds,
        <String>['p1', 'p2', 'p3'],
      );

      // Removing the middle item preserves order of the remaining pins.
      await repository.togglePin('p2');
      expect(repository.current.pinnedProgrammeIds, <String>['p1', 'p3']);

      // Re-pinning appends at the tail rather than restoring the old index.
      await repository.togglePin('p2');
      expect(repository.current.pinnedProgrammeIds, <String>['p1', 'p3', 'p2']);
    });

    test('safely degrades corrupt persisted enum names, blank pins, and invalid speeds', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'sctv.theme_mode': 'sepia',
        'sctv.default_download_quality': '4k',
        'sctv.default_playback_speed': -2.0,
        'sctv.pinned_programme_ids': <String>['', 'p1', '  ', 'p1', 'p2'],
      });
      final prefs = await SharedPreferences.getInstance();
      final repository = PreferencesRepository(prefs);
      addTearDown(repository.dispose);

      expect(repository.current.themeMode, ThemePreference.system);
      expect(repository.current.defaultDownloadQuality, DownloadQuality.original);
      expect(repository.current.defaultPlaybackSpeed, 1.0);
      expect(repository.current.pinnedProgrammeIds, <String>['p1', 'p2']);
    });
  });
}
