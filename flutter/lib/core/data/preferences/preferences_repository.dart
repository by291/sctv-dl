import 'dart:async';

import 'package:sctv_mobile/core/model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences-backed repository exposing reactive [UserPreferences] and
/// ordered async mutators.
///
/// Unknown enum names, blank or duplicate pinned IDs, and non-finite or
/// non-positive playback speeds degrade safely to [UserPreferences.defaults] on
/// load so corrupted preferences never block startup.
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

  final SharedPreferences _prefs;
  final StreamController<UserPreferences> _controller =
      StreamController<UserPreferences>.broadcast();

  UserPreferences _current;
  Future<void> _writeChain = Future<void>.value();

  /// Creates a [PreferencesRepository] synchronously hydrated from [_prefs].
  PreferencesRepository(this._prefs) : _current = _readFrom(_prefs);

  /// Latest persisted [UserPreferences] snapshot.
  UserPreferences get current => _current;

  /// Broadcast stream emitting [current] immediately on subscription and after
  /// every preference change.
  Stream<UserPreferences> watch() {
    return Stream<UserPreferences>.multi(
      (controller) {
        controller.add(_current);
        if (_controller.isClosed) {
          controller.close();
          return;
        }
        final subscription = _controller.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
      },
      isBroadcast: true,
    );
  }

  /// Persists the selected light/dark/system [mode].
  Future<void> setThemeMode(ThemePreference mode) {
    return _enqueue(() async {
      await _prefs.setString(_themeModeKey, mode.name);
      _commit(_current.copyWith(themeMode: mode));
    });
  }

  /// Persists whether Android dynamic wallpaper theming is enabled.
  Future<void> setUseDynamicColor(bool enabled) {
    return _enqueue(() async {
      await _prefs.setBool(_useDynamicColorKey, enabled);
      _commit(_current.copyWith(useDynamicColor: enabled));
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
      final updated = List<String>.of(_current.pinnedProgrammeIds);
      if (updated.contains(normalizedId)) {
        updated.remove(normalizedId);
      } else {
        updated.add(normalizedId);
      }

      if (updated.isEmpty) {
        await _prefs.remove(_pinnedProgrammeIdsKey);
      } else {
        await _prefs.setStringList(_pinnedProgrammeIdsKey, updated);
      }
      _commit(_current.copyWith(pinnedProgrammeIds: updated));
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
      await _prefs.setDouble(_defaultPlaybackSpeedKey, speed);
      _commit(_current.copyWith(defaultPlaybackSpeed: speed));
    });
  }

  /// Persists whether opening or switching episodes starts playback automatically.
  Future<void> setAutoPlay(bool enabled) {
    return _enqueue(() async {
      await _prefs.setBool(_autoPlayKey, enabled);
      _commit(_current.copyWith(autoPlay: enabled));
    });
  }

  /// Persists whether finishing an episode automatically advances to the next clip.
  Future<void> setAutoPlayNext(bool enabled) {
    return _enqueue(() async {
      await _prefs.setBool(_autoPlayNextKey, enabled);
      _commit(_current.copyWith(autoPlayNext: enabled));
    });
  }

  /// Persists the preferred MP4 [quality] tier for newly queued downloads.
  Future<void> setDefaultDownloadQuality(DownloadQuality quality) {
    return _enqueue(() async {
      await _prefs.setString(_defaultDownloadQualityKey, quality.name);
      _commit(_current.copyWith(defaultDownloadQuality: quality));
    });
  }

  /// Persists whether background downloads should wait for Wi-Fi.
  Future<void> setWifiOnlyDownloads(bool enabled) {
    return _enqueue(() async {
      await _prefs.setBool(_wifiOnlyDownloadsKey, enabled);
      _commit(_current.copyWith(wifiOnlyDownloads: enabled));
    });
  }

  /// Closes the underlying broadcast stream controller.
  void dispose() {
    if (!_controller.isClosed) {
      _controller.close();
    }
  }

  /// Serializes writes so unawaited back-to-back mutations (for example, rapid
  /// `togglePin` taps) never overwrite each other, while isolating failures so
  /// a rejected write does not stall later mutations.
  Future<void> _enqueue(Future<void> Function() action) {
    final next = _writeChain.then((_) => action());
    _writeChain = next.catchError((Object _) {});
    return next;
  }

  void _commit(UserPreferences next) {
    if (_current == next) {
      return;
    }
    _current = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  static UserPreferences _readFrom(SharedPreferences prefs) {
    const defaults = UserPreferences.defaults;

    final themeMode = _parseEnumByName(
          ThemePreference.values,
          prefs.getString(_themeModeKey),
        ) ??
        defaults.themeMode;

    final downloadQuality = _parseEnumByName(
          DownloadQuality.values,
          prefs.getString(_defaultDownloadQualityKey),
        ) ??
        defaults.defaultDownloadQuality;

    final rawSpeed = prefs.getDouble(_defaultPlaybackSpeedKey);
    final playbackSpeed = (rawSpeed != null && rawSpeed.isFinite && rawSpeed > 0)
        ? rawSpeed
        : defaults.defaultPlaybackSpeed;

    return UserPreferences(
      themeMode: themeMode,
      useDynamicColor:
          prefs.getBool(_useDynamicColorKey) ?? defaults.useDynamicColor,
      pinnedProgrammeIds:
          _decodePinnedIds(prefs.getStringList(_pinnedProgrammeIdsKey)),
      defaultPlaybackSpeed: playbackSpeed,
      autoPlay: prefs.getBool(_autoPlayKey) ?? defaults.autoPlay,
      autoPlayNext: prefs.getBool(_autoPlayNextKey) ?? defaults.autoPlayNext,
      defaultDownloadQuality: downloadQuality,
      wifiOnlyDownloads:
          prefs.getBool(_wifiOnlyDownloadsKey) ?? defaults.wifiOnlyDownloads,
    );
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

  static T? _parseEnumByName<T extends Enum>(List<T> values, String? rawName) {
    if (rawName == null) {
      return null;
    }
    for (final value in values) {
      if (value.name == rawName) {
        return value;
      }
    }
    return null;
  }
}
