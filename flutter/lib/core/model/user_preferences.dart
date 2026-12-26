import 'package:freezed_annotation/freezed_annotation.dart';

import 'library_models.dart';

part 'user_preferences.freezed.dart';

/// User-selected appearance mode for adaptive light/dark theming.
enum ThemePreference {
  /// Follow the host operating system brightness setting.
  system,

  /// Always render the light alabaster theme.
  light,

  /// Always render the dark obsidian theme.
  dark,
}

/// Persisted user preferences shared across Home, Watch, Downloads, and Settings.
@freezed
abstract class UserPreferences with _$UserPreferences {
  /// Product-approved default preferences used on fresh installs.
  static const UserPreferences defaults = UserPreferences();

  /// Creates an immutable [UserPreferences] instance.
  const factory UserPreferences({
    /// Selected light/dark/system theme preference.
    @Default(ThemePreference.system) ThemePreference themeMode,

    /// Whether Android 12+ dynamic wallpaper theming is enabled.
    @Default(false) bool useDynamicColor,

    /// Ordered list of user-pinned programme identifiers shown first on Home and Search.
    @Default(<String>[]) List<String> pinnedProgrammeIds,

    /// Default playback speed multiplier applied when launching the video player.
    @Default(1.0) double defaultPlaybackSpeed,

    /// Whether opening or switching episodes starts playback automatically.
    @Default(true) bool autoPlay,

    /// Whether completing an episode automatically advances to the next playable item.
    @Default(true) bool autoPlayNext,

    /// Preferred MP4 quality tier when enqueueing offline downloads.
    @Default(DownloadQuality.original) DownloadQuality defaultDownloadQuality,

    /// Whether background downloads should wait for an unmetered Wi-Fi connection.
    @Default(false) bool wifiOnlyDownloads,
  }) = _UserPreferences;
}
