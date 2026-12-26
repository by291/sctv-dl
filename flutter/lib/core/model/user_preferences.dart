import 'library_models.dart';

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
final class UserPreferences {
  /// Product-approved default preferences used on fresh installs.
  static const UserPreferences defaults = UserPreferences();

  /// Selected light/dark/system theme preference.
  final ThemePreference themeMode;

  /// Whether Android 12+ dynamic wallpaper theming is enabled.
  final bool useDynamicColor;

  /// Ordered list of user-pinned programme identifiers shown first on Home and Search.
  final List<String> pinnedProgrammeIds;

  /// Default playback speed multiplier applied when launching the video player.
  final double defaultPlaybackSpeed;

  /// Whether opening or switching episodes starts playback automatically.
  final bool autoPlay;

  /// Whether completing an episode automatically advances to the next playable item.
  final bool autoPlayNext;

  /// Preferred MP4 quality tier when enqueueing offline downloads.
  final DownloadQuality defaultDownloadQuality;

  /// Whether background downloads should wait for an unmetered Wi-Fi connection.
  final bool wifiOnlyDownloads;

  /// Creates an immutable [UserPreferences] instance.
  const UserPreferences({
    this.themeMode = ThemePreference.system,
    this.useDynamicColor = false,
    this.pinnedProgrammeIds = const <String>[],
    this.defaultPlaybackSpeed = 1.0,
    this.autoPlay = true,
    this.autoPlayNext = true,
    this.defaultDownloadQuality = DownloadQuality.original,
    this.wifiOnlyDownloads = false,
  });

  /// Returns a copy with the specified preference fields replaced.
  UserPreferences copyWith({
    ThemePreference? themeMode,
    bool? useDynamicColor,
    List<String>? pinnedProgrammeIds,
    double? defaultPlaybackSpeed,
    bool? autoPlay,
    bool? autoPlayNext,
    DownloadQuality? defaultDownloadQuality,
    bool? wifiOnlyDownloads,
  }) {
    return UserPreferences(
      themeMode: themeMode ?? this.themeMode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      pinnedProgrammeIds: pinnedProgrammeIds == null
          ? this.pinnedProgrammeIds
          : List<String>.unmodifiable(pinnedProgrammeIds),
      defaultPlaybackSpeed: defaultPlaybackSpeed ?? this.defaultPlaybackSpeed,
      autoPlay: autoPlay ?? this.autoPlay,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      defaultDownloadQuality:
          defaultDownloadQuality ?? this.defaultDownloadQuality,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserPreferences &&
          other.themeMode == themeMode &&
          other.useDynamicColor == useDynamicColor &&
          _stringListEquals(other.pinnedProgrammeIds, pinnedProgrammeIds) &&
          other.defaultPlaybackSpeed == defaultPlaybackSpeed &&
          other.autoPlay == autoPlay &&
          other.autoPlayNext == autoPlayNext &&
          other.defaultDownloadQuality == defaultDownloadQuality &&
          other.wifiOnlyDownloads == wifiOnlyDownloads;

  @override
  int get hashCode => Object.hash(
        themeMode,
        useDynamicColor,
        Object.hashAll(pinnedProgrammeIds),
        defaultPlaybackSpeed,
        autoPlay,
        autoPlayNext,
        defaultDownloadQuality,
        wifiOnlyDownloads,
      );

  @override
  String toString() =>
      'UserPreferences(themeMode: $themeMode, speed: $defaultPlaybackSpeed, autoPlay: $autoPlay, autoPlayNext: $autoPlayNext)';
}

bool _stringListEquals(List<String> first, List<String> second) {
  if (identical(first, second)) {
    return true;
  }

  if (first.length != second.length) {
    return false;
  }

  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) {
      return false;
    }
  }

  return true;
}
