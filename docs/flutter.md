# Flutter Mobile Architecture (`flutter/`)

The Flutter client is a **direct-to-upstream mobile app built with first-class support for both iOS and Android** (no dependency on `packages/server`). It uses an independent bundle/application ID (`com.sctv.dl.flutter`) so it can coexist with the native Android client (`com.sctv.dl`) on the same device.

---

## 1. Tech Stack & Single-Package Layered Architecture

- **Toolchain baseline**: Flutter `3.47+` / Dart `3.13+` (`sdk: ^3.10.0`); Android `minSdk = 31`, `compileSdk = 37`, `targetSdk = 37`; iOS `15.0+`.
- **Core packages**: Riverpod 3 (`flutter_riverpod`), Drift 2 (SQLite + `drift_flutter`), Freezed 3 (immutable models & state), GoRouter 18, Dio 5, `video_player`, `audio_service` + `audio_session`, `background_downloader`, `cached_network_image`, `shared_preferences` (`SharedPreferencesWithCache`), `lpinyin`, `gal`, `share_plus`, `dynamic_color`.
- **Static analysis**: Single strict [analysis_options.yaml](../flutter/analysis_options.yaml) (`flutter_lints` + `strict-casts` / `strict-inference` / `strict-raw-types` + `unawaited_futures`, `discarded_futures`, `cancel_subscriptions`, `close_sinks`, `directives_ordering`, `prefer_final_locals`, `use_build_context_synchronously`).

### Directory Layout
```text
flutter/
├── pubspec.yaml                  # Single Flutter application (sctv_mobile)
├── analysis_options.yaml         # Strict Dart / Flutter lint configuration
├── android/                      # Android host (MainActivity PiP/MediaStore bridges, monochrome notification icon)
├── ios/                          # iOS host (narrow ATS exception, Files sharing, photo add-only permission)
├── lib/
│   ├── main.dart                 # Bootstrap (SharedPreferencesWithCache + non-blocking AudioService init)
│   ├── app/                      # SctvApp, GoRouter routes & guards, AdaptiveAppShell, DI & canonical DB streams
│   ├── core/
│   │   ├── model/                # @freezed domain models, playback_constants, formatters, sctv_validators, binary-search BroadcastDateIndex
│   │   ├── data/                 # Shared Dio + Referer, SingleflightTtlCache, Drift v1, PreferencesRepository, DownloadManager, LocalFileAvailabilityStore, ReplayValueStream
│   │   ├── media/                # SctvVideoEngine / VideoPlayerEngine, SctvAudioHandler, SctvPlaybackController, decomposed player UI
│   │   └── ui/                   # SctvTheme / SctvExtraColors / SctvMotion, adaptive app bar/segments/dialogs/feedback, MediaEntryTile, StatusPill, NoticeBanner, CinemaSideDrawer, share_utils
│   └── features/
│       ├── home/                 # @freezed HomeState, HomeScreen, SpotlightCarousel, ContinueWatchingShelf, ProgrammeGrid
│       ├── watch/                # @freezed WatchState, WatchSessionLoader, WatchController, WatchScreen, swipeable PageView calendar, BatchDownloadBar
│       ├── library/              # LibraryListScaffold, BookmarksScreen, HistoryScreen
│       ├── downloads/            # DownloadsController, DownloadsScreen, ActiveDownloadCard, CompletedDownloadCard
│       ├── search/               # Rune-safe PinyinMatcher, QuickJumpEngine, declarative searchStateProvider, SearchScreen
│       └── settings/             # SettingsScreen, settings_tiles
└── test/
    ├── fakes/                    # Shared test doubles (FakeRepositories / FakeVideoEngine)
    └── ...                       # 243 tests covering model, data, media, ui, app, and all features
```

---

## 2. Native Platform Bridges & Dual-Platform Adaptation

### 2.1 Android Platform Channels (`MainActivity.kt`)
- **`com.sctv.dl/pip`**: Exposes `isSupported`, `enterPip`, and `setAutoEnterEnabled` (Android 12+ auto-PiP), and emits `onPipModeChanged` and `onPipDismissed` to distinguish dismissing the PiP window (pause playback and flush progress) from expanding back to the app (continue playing).
- **`com.sctv.dl/media_store`**: Exposes `contentUriExists(uri)` using `contentResolver.openAssetFileDescriptor` to accurately verify public `content://` media files and gracefully degrade when externally deleted.
- **Notification icon**: Dedicated monochrome transparent vector drawable `res/drawable/ic_stat_sctv.xml` for `audio_service` foreground notifications.

### 2.2 iOS Host Configuration & Cross-Platform Ergonomics
- **iOS (`Info.plist`)**:
  - `UIFileSharingEnabled = true` and `LSSupportsOpeningDocumentsInPlace = true` expose downloaded MP4s in `Documents/SCTV/` directly inside the system Files app.
  - `NSPhotoLibraryAddOnlyUsageDescription` paired with `gal` supports write-only "Save to Photos".
  - `UIBackgroundModes` includes `audio` and `fetch`.
- **Platform-adaptive UX**: Shares the SCTV crimson visual identity while adapting interaction idioms per OS — iOS uses `CupertinoTabBar`, swipe-back navigation, `BouncingScrollPhysics`, `CupertinoSliverRefreshControl`, `CupertinoSlidingSegmentedControl`, `CupertinoAlertDialog`, and light haptic feedback; Android uses Material 3 `NavigationBar`, Predictive Back, stretch overscroll, `SegmentedButton`, `AlertDialog` / `SnackBar`, and optional Android 12+ dynamic color. Widths `>= 600dp` switch automatically to a `NavigationRail` and two-pane watch layout.

---

## 3. Core Architectural Highlights

- **Single canonical database streams (`app/providers.dart`)**: Each of the 3 Drift tables exposes exactly one shared `StreamProvider` (`watchHistoryListProvider`, `savedVideosListProvider`, `downloadTasksListProvider`). Feature widgets derive fine-grained state via `Provider` and `.select()` keyed by `contentId`, eliminating full-page rebuilds during download progress ticks and 5-second history writes.
- **Cold start & lifecycle safety**: `PreferencesRepository` uses `SharedPreferencesWithCache` for synchronous first-frame theming without flash. `AudioService.init` runs asynchronously off the `runApp()` critical path. `SctvApp` wires `AppLifecycleListener` with `SctvPlaybackFlushHook` to persist playback progress when backgrounded without prematurely initializing the player before the Watch screen is opened.
- **Data & download hardening**:
  - `SingleflightTtlCache` tracks `_highestStartedVersion` so a failed `forceRefresh` cannot be overwritten by an older in-flight request.
  - `SctvDownloadManager` serializes state transitions, tracks `_expectedPauseAckCount` to prevent fast pause-then-resume callback races, and pairs with `LocalFileAvailabilityStore` to bound concurrent file checks while skipping completed-file probes during active byte ticks.
  - `ReplayValueStream` delivers its initial snapshot on a microtask without blocking on cancel, behaving consistently in both production and `FakeAsync` widget tests.
- **Player & PiP resilience**:
  - `VideoPlayerEngine` decouples surface unmount from decoder disposal, retaining a persistent `GlobalKey` across portrait, fullscreen, tablet, and PiP transitions without dropping playback.
  - System notification `stop()` invokes `pauseFromSystemStop()` to pause while keeping the queue resumable; exiting the Watch screen tears down the session cleanly. Exiting fullscreen restores `const <DeviceOrientation>[]` so tablet landscape orientation is never locked out.
  - `WatchScreen` renders a chrome-less full-bleed surface (`SctvVideoPlayerSurface(isPipMode: true)`) while `isPipActive == true`.
- **Swipeable historical calendar (`HistoricalCalendarSheet`)**:
  - Preserves the 3-level day/month/year drill-down and multi-slot dot/chip UX, backed by `PageView.builder` for smooth horizontal month swiping with cached 42-cell month view models. Swiping or switching granularity clears cross-month `_pendingDate`, and sheet geometry scales with `MediaQuery.textScalerOf` so 1.8x accessibility text never overflows.
- **Search & indexing**: Large archives (`>= 250` dates) build `BroadcastDateIndex` in a background isolate (`Isolate.run`). `PinyinMatcher` iterates via `RuneIterator` to stay safe on non-BMP characters with an instance-scoped LRU cache. `searchStateProvider` is purely declarative with zero network calls while typing.

---

## 4. Development, Codegen & Verification Commands

```bash
cd flutter

# Fetch dependencies & generate Drift / Freezed code
flutter pub get
dart run build_runner build

# Run the app
flutter run

# Verification gates
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```
