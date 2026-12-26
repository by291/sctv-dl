import 'dart:async';

import 'package:sctv_mobile/core/model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../stream_replay.dart';

/// Synchronous-read, async-write key-value backing store for [PreferencesRepository].
abstract interface class PreferencesStore {
  /// Returns the cached value for [key] without throwing on type mismatch.
  Object? get(String key);

  /// Persists a string [value] for [key].
  Future<void> setString(String key, String value);

  /// Persists a boolean [value] for [key].
  Future<void> setBool(String key, bool value);

  /// Persists a double [value] for [key].
  Future<void> setDouble(String key, double value);

  /// Persists a string list [value] for [key].
  Future<void> setStringList(String key, List<String> value);

  /// Removes [key] from persistent storage.
  Future<void> remove(String key);
}

/// Production [PreferencesStore] backed by [SharedPreferencesWithCache].
///
/// Uses clean unprefixed keys with zero legacy `flutter.`-prefix migration shim.
final class SharedPreferencesWithCacheStore implements PreferencesStore {
  final SharedPreferencesWithCache _prefs;

  /// Wraps an already-initialized [SharedPreferencesWithCache].
  const SharedPreferencesWithCacheStore(this._prefs);

  @override
  Object? get(String key) => _prefs.get(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  @override
  Future<void> setDouble(String key, double value) =>
      _prefs.setDouble(key, value);

  @override
  Future<void> setStringList(String key, List<String> value) =>
      _prefs.setStringList(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// Lightweight in-memory [PreferencesStore] for fast deterministic unit tests.
final class InMemoryPreferencesStore implements PreferencesStore {
  final Map<String, Object> _data;

  /// Creates an [InMemoryPreferencesStore] seeded with optional [initialValues].
  InMemoryPreferencesStore([Map<String, Object>? initialValues])
    : _data = Map<String, Object>.of(initialValues ?? const <String, Object>{});

  @override
  Object? get(String key) => _data[key];

  @override
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    _data[key] = value;
  }

  @override
  Future<void> setDouble(String key, double value) async {
    _data[key] = value;
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    _data[key] = List<String>.unmodifiable(value);
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }
}

/// Persisted user preferences repository exposing synchronous [current] reads,
/// a replay-on-subscribe broadcast stream, and serialized async mutators.
///
/// Corrupted values, mismatched primitive types, unknown enum names, blank or
/// duplicate pinned IDs, and invalid speeds degrade safely to
/// [UserPreferences.defaults] so startup can never crash on bad local state.
class PreferencesRepository {
  static const String _themeModeKey = 'sctv.theme_mode';
  static const String _useDynamicColorKey = 'sctv.use_dynamic_color';
  static const String _pinnedProgrammeIdsKey = 'sctv.pinned_programme_ids';
  static const String _defaultPlaybackSpeedKey = 'sctv.default_playback_speed';
  static const String _autoPlayKey = 'sctv.auto_play';
  static const String _autoPlayNextKey = 'sctv.auto_play_next';
  static const String _defaultDownloadQualityKey =
      'sctv.default_download_quality';
  static const String _wifiOnlyDownloadsKey = 'sctv.wifi_only_downloads';

  static const Set<String> _knownKeys = <String>{
    _themeModeKey,
    _useDynamicColorKey,
    _pinnedProgrammeIdsKey,
    _defaultPlaybackSpeedKey,
    _autoPlayKey,
    _autoPlayNextKey,
    _defaultDownloadQualityKey,
    _wifiOnlyDownloadsKey,
  };

  final PreferencesStore _store;
  final ReplayValueStream<UserPreferences> _stream;
  Future<void>? _writeChain;

  /// Creates a [PreferencesRepository] synchronously hydrated from [_store].
  PreferencesRepository(this._store)
    : _stream = ReplayValueStream<UserPreferences>(_readFrom(_store));

  /// Convenience factory wrapping a pre-created [SharedPreferencesWithCache].
  factory PreferencesRepository.fromSharedPreferences(
    SharedPreferencesWithCache prefs,
  ) => PreferencesRepository(SharedPreferencesWithCacheStore(prefs));

  /// Creates and hydrates a production [PreferencesRepository] backed by
  /// [SharedPreferencesWithCache] restricted to SCTV's explicit key allowlist.
  static Future<PreferencesRepository> create() async {
    final prefs = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: _knownKeys,
      ),
    );
    return PreferencesRepository.fromSharedPreferences(prefs);
  }

  /// Latest persisted [UserPreferences] snapshot.
  UserPreferences get current => _stream.current;

  /// Broadcast stream emitting [current] immediately on subscription and after
  /// every preference change.
  Stream<UserPreferences> watch() => _stream.watch();

  /// Persists the selected light/dark/system [mode].
  Future<void> setThemeMode(ThemePreference mode) {
    return _enqueue(() async {
      await _store.setString(_themeModeKey, mode.name);
      _stream.emit(current.copyWith(themeMode: mode));
    });
  }

  /// Persists whether Android dynamic wallpaper theming is enabled.
  Future<void> setUseDynamicColor(bool enabled) {
    return _enqueue(() async {
      await _store.setBool(_useDynamicColorKey, enabled);
      _stream.emit(current.copyWith(useDynamicColor: enabled));
    });
  }

  /// Appends [programmeId] to the end of `pinnedProgrammeIds`, or removes it if
  /// already pinned. Blank identifiers are ignored.
  Future<void> togglePin(String programmeId) {
    final normalizedId = programmeId.trim();
    if (normalizedId.isEmpty) {
      return Future<void>.value();
    }

    return _enqueue(() async {
      final updated = List<String>.of(current.pinnedProgrammeIds);
      if (updated.contains(normalizedId)) {
        updated.remove(normalizedId);
      } else {
        updated.add(normalizedId);
      }

      if (updated.isEmpty) {
        await _store.remove(_pinnedProgrammeIdsKey);
      } else {
        await _store.setStringList(_pinnedProgrammeIdsKey, updated);
      }

      _stream.emit(
        current.copyWith(
          pinnedProgrammeIds: List<String>.unmodifiable(updated),
        ),
      );
    });
  }

  /// Persists the default playback [speed] multiplier.
  ///
  /// Throws an [ArgumentError] when [speed] is not finite and positive.
  Future<void> setDefaultPlaybackSpeed(double speed) {
    if (!speed.isFinite || speed <= 0) {
      throw ArgumentError.value(
        speed,
        'speed',
        'Playback speed must be finite and positive.',
      );
    }

    return _enqueue(() async {
      await _store.setDouble(_defaultPlaybackSpeedKey, speed);
      _stream.emit(current.copyWith(defaultPlaybackSpeed: speed));
    });
  }

  /// Persists whether opening or switching episodes starts playback automatically.
  Future<void> setAutoPlay(bool enabled) {
    return _enqueue(() async {
      await _store.setBool(_autoPlayKey, enabled);
      _stream.emit(current.copyWith(autoPlay: enabled));
    });
  }

  /// Persists whether finishing an episode automatically advances to the next clip.
  Future<void> setAutoPlayNext(bool enabled) {
    return _enqueue(() async {
      await _store.setBool(_autoPlayNextKey, enabled);
      _stream.emit(current.copyWith(autoPlayNext: enabled));
    });
  }

  /// Persists the preferred MP4 [quality] tier for newly queued downloads.
  Future<void> setDefaultDownloadQuality(DownloadQuality quality) {
    return _enqueue(() async {
      await _store.setString(_defaultDownloadQualityKey, quality.name);
      _stream.emit(current.copyWith(defaultDownloadQuality: quality));
    });
  }

  /// Persists whether background downloads should wait for Wi-Fi.
  Future<void> setWifiOnlyDownloads(bool enabled) {
    return _enqueue(() async {
      await _store.setBool(_wifiOnlyDownloadsKey, enabled);
      _stream.emit(current.copyWith(wifiOnlyDownloads: enabled));
    });
  }

  /// Closes the underlying broadcast stream.
  void dispose() {
    unawaited(_stream.close());
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final previous = _writeChain;
    final next = previous == null
        ? Future<void>.sync(action)
        : previous.then((_) => action());
    final tracked = next.catchError((Object _) {});
    _writeChain = tracked;
    unawaited(
      tracked.whenComplete(() {
        if (identical(_writeChain, tracked)) {
          _writeChain = null;
        }
      }),
    );
    return next;
  }

  static UserPreferences _readFrom(PreferencesStore store) {
    const defaults = UserPreferences.defaults;

    final rawTheme = _readString(store, _themeModeKey);
    final themeMode = rawTheme != null
        ? ThemePreference.values.asNameMap()[rawTheme] ?? defaults.themeMode
        : defaults.themeMode;

    final rawQuality = _readString(store, _defaultDownloadQualityKey);
    final downloadQuality = rawQuality != null
        ? DownloadQuality.values.asNameMap()[rawQuality] ??
              defaults.defaultDownloadQuality
        : defaults.defaultDownloadQuality;

    final rawSpeed = _readDouble(store, _defaultPlaybackSpeedKey);
    final playbackSpeed =
        (rawSpeed != null && rawSpeed.isFinite && rawSpeed > 0)
        ? rawSpeed
        : defaults.defaultPlaybackSpeed;

    return UserPreferences(
      themeMode: themeMode,
      useDynamicColor:
          _readBool(store, _useDynamicColorKey) ?? defaults.useDynamicColor,
      pinnedProgrammeIds: _decodePinnedIds(
        _readStringList(store, _pinnedProgrammeIdsKey),
      ),
      defaultPlaybackSpeed: playbackSpeed,
      autoPlay: _readBool(store, _autoPlayKey) ?? defaults.autoPlay,
      autoPlayNext: _readBool(store, _autoPlayNextKey) ?? defaults.autoPlayNext,
      defaultDownloadQuality: downloadQuality,
      wifiOnlyDownloads:
          _readBool(store, _wifiOnlyDownloadsKey) ?? defaults.wifiOnlyDownloads,
    );
  }

  static String? _readString(PreferencesStore store, String key) {
    final raw = store.get(key);
    return raw is String ? raw : null;
  }

  static bool? _readBool(PreferencesStore store, String key) {
    final raw = store.get(key);
    return raw is bool ? raw : null;
  }

  static double? _readDouble(PreferencesStore store, String key) {
    final raw = store.get(key);
    return raw is double ? raw : null;
  }

  static List<String>? _readStringList(PreferencesStore store, String key) {
    final raw = store.get(key);
    if (raw is List<String>) {
      return raw;
    }
    if (raw is List<Object?>) {
      return raw.whereType<String>().toList(growable: false);
    }
    return null;
  }

  static List<String> _decodePinnedIds(List<String>? rawIds) {
    if (rawIds == null || rawIds.isEmpty) {
      return const <String>[];
    }

    final seen = <String>{};
    final result = <String>[];
    for (final raw in rawIds) {
      final normalized = raw.trim();
      if (normalized.isNotEmpty && seen.add(normalized)) {
        result.add(normalized);
      }
    }
    return List<String>.unmodifiable(result);
  }
}
