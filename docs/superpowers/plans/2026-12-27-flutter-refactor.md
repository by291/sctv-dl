# SCTV Flutter Client Refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Collapse the 4-package Flutter Pub Workspace into a single clean Flutter app rooted at `flutter/`, eliminate hand-rolled boilerplate and duplicated UI/data code, fix all identified media/download/PiP/caching/state bugs, upgrade `HistoricalCalendarSheet` with smooth `PageView` month swiping, and enforce strict Dart/Flutter static analysis and formatting.

**Architecture:** Hoist `flutter/apps/sctv_mobile` to `flutter/` with strict internal layering (`lib/core/{model,data,media,ui}` + `lib/features/{home,watch,library,downloads,search,settings}`), `freezed` + `collection` for immutable models and algorithms, single shared Dio + `ReplayValueStream` + `LocalFileAvailabilityStore` + canonical DB `StreamProvider`s, decoupled `VideoPlayerEngine` with PiP UI & dismissal handling, and a shared `test/fakes/` suite.

**Tech Stack:** Flutter 3.47.6, Dart 3.13.5 (`sdk: ^3.10.0`), Riverpod 3, GoRouter 18, Drift 2.28, Freezed, Dio 5.9, `video_player`, `audio_service`, `audio_session`, `background_downloader`, `shared_preferences` (`SharedPreferencesWithCache`), `collection`, `lpinyin`, `cached_network_image`, `gal`, `share_plus`.

**Spec:** `docs/superpowers/specs/2026-12-27-flutter-refactor-design.md`

---

## Global Constraints

- Single Flutter app directly at `flutter/` (remove `packages/` and `apps/` directories and root `workspace:` config).
- Do NOT touch `packages/`, `web/`, or `android/` at the repository root; never create `.pnpm-store`.
- SDK constraint `sdk: ^3.10.0`; Android `minSdk = 31`, `compileSdk = 37`, `targetSdk = 37`, `applicationId = "com.sctv.dl.flutter"`, `namespace = "com.sctv.dl.sctv_mobile"`.
- Historical local data compatibility is explicitly NOT required (clean Drift v1 schema, clean `SharedPreferencesWithCache` keys, no legacy bare task IDs or legacy status strings).
- Uniform completion threshold `sctvCompletionFraction = 0.95` across Home, Bookmarks, History, Search, and Playback.
- Code style: logical blank lines, clear Dartdoc (`///`) on public symbols, inline comments on non-obvious invariants.
- Strict verification gate before completion:
  `cd flutter && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test`
  plus `flutter build apk --debug` (verifying Android Kotlin & resource changes).
- Grouped semantic commits directly on `main` (never `phase1`/`phase2`-style commit messages).

## Review Focus

1. **Android `content://` MediaStore URI existence & re-download guard:** A completed download exported to Android `MediaStore` (`content://media/external/video/media/42`) must pass `verifyLocalFileExists` via the platform bridge (not return `false`), play offline, and NOT be re-enqueued by `enqueueBatch`; when the bridge reports `false` (externally deleted in Gallery), it must be marked unavailable and allow re-download. *(Pinned in Task 3)*
2. **Download pause → rapid resume & progress-overwrite race:** Progress ticks arriving concurrently with `pause()` must never be overwritten by a pre-await snapshot, and a delayed `TaskStatus.paused` callback arriving after `resume()` must NOT re-pause the resumed download. *(Pinned in Task 3)*
3. **OS notification `stop()` recovery & Android PiP dismiss vs expand:** Receiving `stop()` from `SctvAudioHandler` while `WatchScreen` remains open must allow tapping Play to resume the loaded queue; dismissing PiP (`onPipDismissed`) must pause playback and flush watch progress, while expanding PiP (`onPipModeChanged(false)` without dismiss) must keep playing. *(Pinned in Task 5)*
4. **Calendar `PageView` swipe & stale multi-edition `_pendingDate` clearing:** Swiping horizontally between months in `HistoricalCalendarSheet` must synchronize the header month/year, clear any pending multi-edition tray from the prior month, and respect boundary clamping (`minYearMonth..maxYearMonth`). *(Pinned in Task 7)*
5. **`ProgrammeContent.playable` standard-definition fallback & `SingleflightTtlCache` failed refresh:** An episode whose `video` is null/untrusted but `videoStandard` is valid must parse with `playable == true`, and a slow pre-refresh request completing after a failed `forceRefresh` must NOT overwrite the cache with stale data. *(Pinned in Task 3)*

---

### Task 1: Hoist Workspace to Single `flutter/` Package & Enforce Strict Analysis

**Files:**
- Move: `flutter/apps/sctv_mobile/{android,ios,.metadata,README.md}` → `flutter/`
- Replace: `flutter/pubspec.yaml`, `flutter/analysis_options.yaml`, `flutter/.gitignore`
- Remove: `flutter/packages/**` (moved into `flutter/lib/core/{model,data,ui}`), `flutter/apps/**`
- Modify: `flutter/android/app/build.gradle.kts`, `flutter/android/app/src/main/kotlin/com/sctv/dl/sctv_mobile/MainActivity.kt`
- Create: `flutter/android/app/src/main/res/drawable/ic_stat_sctv.xml`
- Delete: `flutter/android/app/src/main/res/drawable/launch_background.xml`, `flutter/android/app/src/main/res/drawable-v21/launch_background.xml`

**Interfaces:**
- Produces: Single `package:sctv_mobile/...` import root under `flutter/lib/`, unified `flutter/pubspec.yaml` (with `freezed_annotation`, `collection`, dev `freezed`, `build_runner`, `drift_dev`, `flutter_lints`; removing unused direct `sqlite3`), strict `flutter/analysis_options.yaml`, and updated Android `MainActivity.kt` channels:
  - `com.sctv.dl/pip`: `isSupported`, `enterPip({width, height})`, `setAutoEnterEnabled({enabled, width, height})`, outbound `onPipModeChanged(bool)` & `onPipDismissed()`
  - `com.sctv.dl/media_store`: `contentUriExists({uri})`

- [ ] **Step 1: Hoist native hosts & move Dart sources into single-package layout**
  Move `android/`, `ios/`, `.metadata`, `README.md` to `flutter/`; relocate `sctv_domain/lib/src/*` → `lib/core/model/` (and search engine → `lib/features/search/`), `sctv_data/lib/src/*` → `lib/core/data/`, `sctv_ui/lib/src/*` → `lib/core/ui/`, `apps/sctv_mobile/lib/player/*` → `lib/core/media/`, `apps/sctv_mobile/lib/{app,features,main.dart}` → `lib/`, and tests → `flutter/test/`. Rewrite `package:sctv_domain|sctv_data|sctv_ui/...` imports to `package:sctv_mobile/...` and delete empty `flutter/packages/` and `flutter/apps/`.
- [ ] **Step 2: Configure unified `flutter/pubspec.yaml` & strict `flutter/analysis_options.yaml`**
  Remove `workspace:` and `resolution: workspace`, add `collection: ^1.19.1`, `freezed_annotation: ^3.0.0`, dev `freezed: ^3.0.0`, drop unused `sqlite3`. Configure `analysis_options.yaml` with `package:flutter_lints/flutter.yaml`, `strict-casts/inference/raw-types: true`, `exclude: ['**/*.g.dart', '**/*.freezed.dart', 'build/**']`, and async/resource safety rules (`unawaited_futures`, `discarded_futures`, `cancel_subscriptions`, `close_sinks`, `always_declare_return_types`, `directives_ordering`, `prefer_final_locals`, `avoid_dynamic_calls`, `use_build_context_synchronously`).
- [ ] **Step 3: Update Android host (`MainActivity.kt`, `ic_stat_sctv.xml`, `build.gradle.kts`)**
  Add `setAutoEnterEnabled` + `onPipDismissed` (`!isInPictureInPictureMode && lifecycle.currentState == Lifecycle.State.CREATED`) on `com.sctv.dl/pip`, add `com.sctv.dl/media_store` `contentUriExists`, add monochrome vector `ic_stat_sctv.xml`, delete unused `launch_background.xml` files and TODO comments in `build.gradle.kts`.
- [ ] **Step 4: Run `flutter pub get` and baseline build check**
  Run: `cd flutter && flutter pub get && flutter test test/archive test/validation`
  Expected: `pub get` resolves cleanly and moved model/validation tests pass.
- [ ] **Step 5: Commit**
  `git commit -m "refactor(flutter): collapse 4-package workspace into single app and harden Android host bridge"`

---

### Task 2: Migrate Core Models to Freezed, Centralize Constants/Formatters & Optimize Date Index

**Files:**
- Create: `flutter/lib/core/model/playback_constants.dart`, `flutter/lib/core/model/formatters.dart`
- Modify: `flutter/lib/core/model/programme_models.dart`, `flutter/lib/core/model/library_models.dart`, `flutter/lib/core/model/user_preferences.dart`, `flutter/lib/core/model/programme_failure.dart`, `flutter/lib/core/model/broadcast_date_index.dart`, `flutter/lib/core/model/sctv_validators.dart`
- Test: `flutter/test/core/model/domain_models_test.dart`, `flutter/test/core/model/broadcast_date_index_test.dart`, `flutter/test/core/model/sctv_validators_test.dart`, `flutter/test/core/model/formatters_test.dart`

**Interfaces:**
- Produces:
  - `@freezed` models: `Programme`, `BroadcastDate`, `ProgrammeContent`, `CachedSearchClip`, `WatchHistoryEntry`, `SavedVideoEntry`, `DownloadTaskRecord`, `DownloadRequest`, `UserPreferences` (and `DownloadQuality`, `DownloadStatus`, `ThemeModePreference`)
  - `ProgrammeFailure` (single immutable class with `FailureKind` enum: `timeout`, `http`, `business`, `malformed`, `network`, `storage`)
  - `playback_constants.dart`: `sctvPlaybackSpeeds`, `sctvCompletionFraction = 0.95`, `sctvConnectTimeout`, `sctvReceiveTimeout`, `isWatchCompleted({required int positionMs, required int durationMs})`
  - `formatters.dart`: `formatDuration(Duration)`, `formatDurationMs(int)`, `formatBytes(int)`, `formatPlaybackSpeed(double)`, `formatIsoDate(int year, int month, int day)`, `parseStrictIsoDate(String)`
  - `sctv_validators.dart`: removes dead `sctvDefaultRequestTimeoutMs`, exports canonical `clampToUtf8Bytes(String, int maxBytes)`
  - `BroadcastDateIndex`: removes unused `minYear`/`maxYear`? *(Note: `HistoricalCalendarSheet` needs `availableYears` / `minYearMonth` / `maxYearMonth` — expose `minYearMonth`/`maxYearMonth` or keep `availableYears` and use `lowerBound` binary search in `findClosestBroadcastDate`)*

- [ ] **Step 1: Write/update failing unit tests for formatters, uniform 95% completion, binary-search `findClosestBroadcastDate`, and `clampToUtf8Bytes`**
  Assert `isWatchCompleted(positionMs: 9500, durationMs: 10000) == true`, `isWatchCompleted(positionMs: 9499, durationMs: 10000) == false`, `formatBytes`, `formatDurationMs`, `clampToUtf8Bytes` trailing-dot/space stripping, and `findClosestBroadcastDate` across 3,500 dates.
- [ ] **Step 2: Implement Freezed models, `playback_constants.dart`, `formatters.dart`, `sctv_validators.dart`, and binary-search `BroadcastDateIndex`**
  Run `dart run build_runner build --delete-conflicting-outputs` to generate `*.freezed.dart`.
- [ ] **Step 3: Run model tests & analyzer**
  Run: `cd flutter && flutter test test/core/model && flutter analyze lib/core/model`
  Expected: PASS with 0 analyzer issues.
- [ ] **Step 4: Commit**
  `git commit -m "refactor(flutter/model): adopt Freezed models, shared formatters, and binary-search date index"`

---

### Task 3: Harden Network, Caching, Drift v1, Preferences & Download Engine (`lib/core/data/`)

**Files:**
- Create: `flutter/lib/core/data/stream_replay.dart`, `flutter/lib/core/data/cache/singleflight_ttl_cache.dart`, `flutter/lib/core/data/downloads/local_file_availability_store.dart`
- Modify: `flutter/lib/core/data/network/sctv_http_client.dart`, `flutter/lib/core/data/network/upstream_programme_data_source.dart`, `flutter/lib/core/data/database/sctv_database.dart`, `flutter/lib/core/data/preferences/preferences_repository.dart`, `flutter/lib/core/data/downloads/download_engine_adapter.dart`, `flutter/lib/core/data/downloads/sctv_download_manager.dart`, `flutter/lib/core/data/repositories/programme_repository.dart`, `flutter/lib/core/data/repositories/download_repository.dart`, `flutter/lib/core/data/repositories/saved_video_repository.dart`, `flutter/lib/core/data/repositories/watch_history_repository.dart`
- Test: `flutter/test/core/data/**`

**Interfaces:**
- Consumes: Task 2 models, `formatters.dart`, `playback_constants.dart`, `sctv_validators.dart`
- Produces:
  - `createSctvDio({Duration? connectTimeout, Duration? receiveTimeout})` (reused by `SctvImageCacheManager` in Task 4)
  - `ReplayValueStream<T>` (`current`, `stream`, `emit(T)`, `close()`)
  - `SingleflightTtlCache<K, V>` (tracks `_highestStartedVersion` per key)
  - `LocalFileAvailabilityStore` (`availabilityByKey`, `watchAvailability()`, `isReadable(DownloadTaskRecord, {bool forceRecheck})`, `filterReadable(List<DownloadTaskRecord>, {bool forceRecheck})`, `markUnavailable(String key)`, `dispose()`)
  - `PreferencesRepository.create()` backed by `SharedPreferencesWithCache` (sync `.current`, safe type reads, `asNameMap()`)
  - `ProgrammeRepository.dispose()` and TTL-checked `currentCachedClips`
  - `DownloadRepository.getCompletedByContentId(String)` delegating through `SctvDownloadManager`

- [ ] **Step 1: Add failing tests pinning all Review Focus #1, #2, and #5 regressions**
  - `upstream_programme_data_source_test.dart`: episode with null `video` and valid `videoStandard` parses with `playable == true`.
  - `programme_repository_test.dart`: slow pre-refresh request completing after failed `forceRefresh` does NOT overwrite cache; `currentCachedClips` excludes expired entries; `dispose()` closes broadcast stream.
  - `sctv_download_manager_test.dart`: Android `content://` URI returns `true` when `contentUriChecker` reports exists (no re-enqueue) and `false` when externally deleted (allows re-enqueue); concurrent progress tick during `pause()` is preserved; rapid `pause()` → `resume()` ignores stale `TaskStatus.paused`; lazy `enqueue()` reconciles prior-session `downloading` orphans without slot deadlock; `retry()` requests notification permission; post-`dispose()` events are no-ops.
  - `preferences_repository_test.dart`: mismatched primitive type in prefs gracefully falls back to default.
- [ ] **Step 2: Implement `ReplayValueStream`, `SingleflightTtlCache`, `LocalFileAvailabilityStore`, `sctv_http_client.dart`, and `upstream_programme_data_source.dart`**
- [ ] **Step 3: Clean `SctvDatabase` (Drift v1 `textEnum<DownloadStatus>()`, conditional `SavedVideoDao` trim, regenerate `sctv_database.g.dart`) and migrate `PreferencesRepository` to `SharedPreferencesWithCache`**
- [ ] **Step 4: Harden `DownloadEngineAdapter` (`content://` bridge + `_requireDownloader` + `clampToUtf8Bytes`), `SctvDownloadManager` (serialized progress coalescer, resume-generation guard, always-reconcile, dispose guards, map pruning, `validateEntityId`), and `DownloadRepository` single read path**
- [ ] **Step 5: Run data layer tests & analyzer**
  Run: `cd flutter && dart run build_runner build --delete-conflicting-outputs && flutter test test/core/data && flutter analyze lib/core/data`
  Expected: All data tests PASS with 0 analyzer issues.
- [ ] **Step 6: Commit**
  `git commit -m "refactor(flutter/data): harden downloads, cache, Drift v1, and SharedPreferencesWithCache"`

---

### Task 4: Consolidate & Expand Shared UI System (`lib/core/ui/`)

**Files:**
- Create: `flutter/lib/core/ui/theme/sctv_motion.dart`, `flutter/lib/core/ui/adaptive/adaptive_top_bar.dart`, `flutter/lib/core/ui/adaptive/adaptive_segmented_control.dart`, `flutter/lib/core/ui/widgets/media_entry_tile.dart`, `flutter/lib/core/ui/widgets/status_pill.dart`, `flutter/lib/core/ui/widgets/notice_banner.dart`, `flutter/lib/core/ui/widgets/cinema_side_drawer.dart`, `flutter/lib/core/ui/util/share_utils.dart`
- Modify: `flutter/lib/core/ui/theme/sctv_theme.dart`, `flutter/lib/core/ui/theme/sctv_extra_colors.dart`, `flutter/lib/core/ui/adaptive/platform_adaptive.dart`, `flutter/lib/core/ui/adaptive/adaptive_dialogs.dart`, `flutter/lib/core/ui/adaptive/adaptive_feedback.dart`, `flutter/lib/core/ui/widgets/sctv_image_cache_manager.dart`, `flutter/lib/core/ui/widgets/shimmer_skeleton.dart`, `flutter/lib/core/ui/widgets/state_message_view.dart`
- Test: `flutter/test/core/ui/**`

**Interfaces:**
- Consumes: `createSctvDio` from Task 3, `formatters.dart` from Task 2
- Produces:
  - `SctvMotion` duration & radius constants
  - `SctvTheme` with `navigationRailTheme` and harmonized `SctvExtraColors` (without duplicate `statusDanger`/`statusInfo`)
  - `AdaptiveTopBar`, `AdaptiveSegmentedControl<T>`, `MediaEntryTile`, `SwipeToDeleteTile`, `StatusPill`, `NoticeBanner`, `showCinemaSideDrawer`, `showAdaptiveConfirmDialog(..., {String? toggleLabel, bool initialToggleValue})`, `resolveShareOrigin(BuildContext)`, `sctvShareHandlerProvider`, `buildVideoShareText(...)`
  - `SctvImageCacheManager` backed by shared `createSctvDio()` (deleting 120 lines of duplicated Dio/Referer code)

- [ ] **Step 1: Write widget tests for new shared primitives (`AdaptiveTopBar`, `AdaptiveSegmentedControl`, `MediaEntryTile`, `showAdaptiveConfirmDialog` with toggle, `StateMessageView` under 2.0x text scaling)**
- [ ] **Step 2: Implement theme cleanup (`SctvMotion`, `SctvTheme.navigationRailTheme`, deduplicated `SctvExtraColors`), `SctvImageCacheManager` deduplication, `ShimmerSkeleton` cleanup (drop unused `ShimmerScope`), `StateMessageView` responsive layout, animated `adaptive_feedback.dart`, and new shared widgets + `share_utils.dart`**
- [ ] **Step 3: Run UI tests & analyzer**
  Run: `cd flutter && flutter test test/core/ui && flutter analyze lib/core/ui`
  Expected: All UI tests PASS with 0 analyzer issues.
- [ ] **Step 4: Commit**
  `git commit -m "refactor(flutter/ui): share Dio image cache, harmonize theme, and extract common adaptive widgets"`

---

### Task 5: Decompose & Harden Media Playback Stack (`lib/core/media/`)

**Files:**
- Create: `flutter/lib/core/media/ui/player_gesture_layer.dart`, `flutter/lib/core/media/ui/player_controls_overlay.dart`, `flutter/lib/core/media/ui/player_scrubber.dart`
- Modify: `flutter/lib/core/media/sctv_video_engine.dart`, `flutter/lib/core/media/video_player_engine.dart`, `flutter/lib/core/media/sctv_audio_handler.dart`, `flutter/lib/core/media/sctv_playback_state.dart`, `flutter/lib/core/media/sctv_playback_controller.dart`, `flutter/lib/core/media/ui/sctv_video_player_surface.dart`, `flutter/lib/core/media/ui/playback_settings_sheet.dart`
- Test: `flutter/test/core/media/sctv_playback_controller_test.dart`, `flutter/test/core/media/sctv_video_player_surface_test.dart`

**Interfaces:**
- Consumes: `DownloadRepository`, `LocalFileAvailabilityStore`, `WatchHistoryRepository`, `PreferencesRepository`, `SctvMotion`, `showCinemaSideDrawer`, `StatusPill`, `formatters.dart`
- Produces:
  - `@freezed` `SctvPlaybackItem` & `SctvPlaybackState` (removing dead `hasBothOnlineQualities` & unused `isOfflineQueue` param)
  - `SctvPlaybackController`: `loadQueue`, `play`, `pause`, `togglePlayPause`, `seekTo`, `switchQuality`, `setSpeed`, `enterPip`, `setPipAutoEnter(bool)`, `flushWatchProgress()`, `pauseFromSystemStop()`, `stopAndClearSession()`
  - `SctvVideoPlayerSurface(..., {required bool isPipMode, ...})` hiding all overlays/gestures when `isPipMode == true` and restoring `SystemChrome.setPreferredOrientations(const [])` on fullscreen exit

- [ ] **Step 1: Add failing tests pinning Review Focus #3 and player bugs**
  - OS `stop()` pauses & keeps loaded queue resumable on subsequent `play()`.
  - `onPipDismissed` pauses playback & flushes watch progress; `onPipModeChanged(false)` alone keeps playback running.
  - `SctvVideoPlayerSurface(isPipMode: true)` renders raw video texture with zero overlay controls.
  - Exiting fullscreen resets orientations to `const []` (not locked `portraitUp`).
  - Vertical brightness/volume drag does not write stale pre-await values; scrubber displays `bufferedPosition`.
- [ ] **Step 2: Refactor `SctvPlaybackState` (`@freezed`), `VideoPlayerEngine` (decoupled texture unmount vs decoder disposal, shared platform channel dispatcher, `setAutoEnterEnabled` & `onPipDismissed`, remove dead `resolveLocalMediaUri`), and `SctvAudioHandler` (`drawable/ic_stat_sctv`, non-bricking `stop()`, wired `disposeSessionListeners`)**
- [ ] **Step 3: Refactor `SctvPlaybackController` (deduplicate `switchQuality`, sync speed/pip snapshots during loading, explicit `flushWatchProgress()`, recover after OS stop)**
- [ ] **Step 4: Split 1,597L `SctvVideoPlayerSurface` into `sctv_video_player_surface.dart`, `player_gesture_layer.dart`, `player_controls_overlay.dart` (PiP button in both orientations + fade transition), `player_scrubber.dart`, and slim `playback_settings_sheet.dart` onto `showCinemaSideDrawer` + `StatusPill`**
- [ ] **Step 5: Run media tests & analyzer**
  Run: `cd flutter && dart run build_runner build --delete-conflicting-outputs && flutter test test/core/media && flutter analyze lib/core/media`
  Expected: All media tests PASS with 0 analyzer issues.
- [ ] **Step 6: Commit**
  `git commit -m "refactor(flutter/media): decompose player UI, wire PiP lifecycle, and fix audio stop and orientation bugs"`

---

### Task 6: Clean App Bootstrap, Canonical DB Providers, Router Guards & Shared Test Fakes

**Files:**
- Create: `flutter/test/fakes/fake_repositories.dart`, `flutter/test/fakes/fake_video_engine.dart`
- Modify: `flutter/lib/main.dart`, `flutter/lib/app/providers.dart`, `flutter/lib/app/sctv_app.dart`, `flutter/lib/app/routes.dart`, `flutter/lib/app/adaptive_app_shell.dart`
- Test: `flutter/test/app/adaptive_app_shell_test.dart`, `flutter/test/app/routes_test.dart`

**Interfaces:**
- Produces:
  - Canonical single-subscription DB stream providers in `providers.dart`: `watchHistoryListProvider`, `savedVideosListProvider`, `downloadTasksListProvider`, `localFileAvailabilityStoreProvider`, plus synchronous-initial `userPreferencesProvider`
  - Single `WatchRouteArgs` in `routes.dart` (reused directly as `watchControllerProvider` family key)
  - Shared `test/fakes/` library imported by all app, media, and feature tests

- [ ] **Step 1: Add failing tests for router guard (`/watch` without `programmeId`/`offlineContentId` redirects to `/home`, unknown route hits `errorBuilder`), zero-flash initial theme preference, and `AppLifecycleListener` progress flush**
- [ ] **Step 2: Refactor `main.dart` (non-blocking `AudioService.init` + `SharedPreferencesWithCache` bootstrap), `providers.dart` (canonical DB streams + `ProgrammeRepository.dispose` + `LocalFileAvailabilityStore`), `sctv_app.dart` (sync initial prefs + `AppLifecycleListener`), `routes.dart` (`errorBuilder`, `/watch` guard, single `WatchRouteArgs`), and `adaptive_app_shell.dart` (built-in `Badge` on iOS & `SctvTheme.navigationRailTheme`)**
- [ ] **Step 3: Create shared `test/fakes/fake_repositories.dart` & `test/fakes/fake_video_engine.dart`**
- [ ] **Step 4: Run app tests & analyzer**
  Run: `cd flutter && flutter test test/app && flutter analyze lib/app lib/main.dart`
  Expected: PASS with 0 analyzer issues.
- [ ] **Step 5: Commit**
  `git commit -m "refactor(flutter/app): defer AudioService init, unify DB providers, and harden GoRouter and lifecycle"`

---

### Task 7: Decompose Watch Feature & Upgrade `HistoricalCalendarSheet` with `PageView` Month Swipe

**Files:**
- Create: `flutter/lib/features/watch/watch_state.dart`, `flutter/lib/features/watch/watch_session_loader.dart`, `flutter/lib/features/watch/widgets/batch_download_bar.dart`
- Modify: `flutter/lib/features/watch/watch_controller.dart`, `flutter/lib/features/watch/watch_screen.dart`, `flutter/lib/features/watch/widgets/historical_calendar_sheet.dart`, `flutter/lib/features/watch/widgets/episodes_list_section.dart`, `flutter/lib/features/watch/widgets/offline_watch_body.dart`, `flutter/lib/features/watch/widgets/watch_action_bar.dart`
- Test: `flutter/test/features/watch/watch_screen_test.dart`, `flutter/test/features/watch/watch_controller_test.dart`, `flutter/test/features/watch/historical_calendar_sheet_test.dart`

**Interfaces:**
- Consumes: Task 4 shared UI (`showCinemaSideDrawer`, `NoticeBanner`, `StatusPill`, `share_utils`), Task 5 `SctvPlaybackController` & `SctvVideoPlayerSurface(isPipMode:)`, Task 6 canonical providers & `WatchRouteArgs`
- Produces: Focused `WatchController` + `WatchSessionLoader` + `WatchState` (`@freezed`), PiP-aware `WatchScreen`, and swipeable `HistoricalCalendarSheet` (with injectable `DateTime Function() now`)

- [ ] **Step 1: Write failing tests pinning Review Focus #4 and Watch bugs**
  - `historical_calendar_sheet_test.dart`: horizontal swipe changes month & updates header; `<`/`>` animates `PageView`; tapping multi-edition date opens tray, swiping to another month or switching to month/year view clears `_pendingDate`; clamping at `minYearMonth`/`maxYearMonth`; renders cleanly at 1.8x text scale.
  - `watch_controller_test.dart`: offline load uses safe `.first` (no leaked subscription); archive indexing runs off UI isolate; batch download & share use canonical providers.
  - `watch_screen_test.dart`: `isPipActive == true` renders full-bleed player with hidden chrome; `EpisodesListSection` renders `pubTime` cleanly.
- [ ] **Step 2: Split `watch_state.dart` (`@freezed`), `watch_session_loader.dart` (`Isolate.run` for `BroadcastDateIndex.fromDates`, safe `await stream.first`), and slim `watch_controller.dart` (drop duplicate providers/formatters & dead `formatDatePillLabel` / `editionsForSelectedDate`)**
- [ ] **Step 3: Upgrade `HistoricalCalendarSheet` to `PageView.builder` horizontal month swipe + cached month cell view models + `_pendingDate` clearing + platform-adaptive chevrons/cells + text-scale-safe sizing (preserving exact visual look)**
- [ ] **Step 4: Decompose `WatchScreen` (extract `BatchDownloadBar`, reuse `showCinemaSideDrawer` & `NoticeBanner`, unify phone/tablet archive pane, wire `isPipActive` full-bleed mode & `setPipAutoEnter`, scoped `.select()`, `didUpdateWidget` title reset) and clean `EpisodesListSection` / `OfflineWatchBody` / `WatchActionBar`**
- [ ] **Step 5: Run Watch tests & analyzer**
  Run: `cd flutter && dart run build_runner build --delete-conflicting-outputs && flutter test test/features/watch && flutter analyze lib/features/watch`
  Expected: PASS with 0 analyzer issues.
- [ ] **Step 6: Commit**
  `git commit -m "refactor(flutter/watch): decompose Watch screen/controller, wire PiP UI, and add PageView swipe calendar"`

---

### Task 8: Unify Library, Downloads, Home, Search & Settings Features + Final Full Verification

**Files:**
- Create: `flutter/lib/features/library/library_list_scaffold.dart`, `flutter/lib/features/library/bookmarks_screen.dart`, `flutter/lib/features/library/history_screen.dart`, `flutter/lib/features/downloads/downloads_controller.dart`, `flutter/lib/features/downloads/widgets/active_download_card.dart`, `flutter/lib/features/downloads/widgets/completed_download_card.dart`, `flutter/lib/features/settings/widgets/settings_tiles.dart`
- Delete: `flutter/lib/features/bookmarks/**`, `flutter/lib/features/history/**`, `flutter/lib/features/downloads/widgets/download_task_card.dart`
- Modify: `flutter/lib/features/downloads/downloads_screen.dart`, `flutter/lib/features/home/home_controller.dart`, `flutter/lib/features/home/home_screen.dart`, `flutter/lib/features/home/widgets/continue_watching_shelf.dart`, `flutter/lib/features/search/pinyin_matcher.dart`, `flutter/lib/features/search/quick_jump_engine.dart`, `flutter/lib/features/search/search_controller.dart`, `flutter/lib/features/search/search_screen.dart`, `flutter/lib/features/settings/settings_screen.dart`
- Test: `flutter/test/features/{library,downloads,home,search,settings}/**` (migrating all inline fakes to `test/fakes/` + adding `downloads_controller_test.dart`, `home_controller_test.dart`, `search_controller_test.dart`)

**Interfaces:**
- Consumes: Task 2–6 shared models, `LocalFileAvailabilityStore`, canonical DB providers, `AdaptiveTopBar`, `AdaptiveSegmentedControl`, `MediaEntryTile`, `SwipeToDeleteTile`, `StatusPill`, `NoticeBanner`, `showAdaptiveConfirmDialog`, `share_utils`

- [ ] **Step 1: Add failing tests for cross-feature fixes**
  - `continue_watching_shelf` marks 96% progress as `'已看完'` (matching Bookmarks/History).
  - `PinyinMatcher` handles non-BMP emoji/CJK-B without surrogate errors; `QuickJumpEngine` preserves exact `pinnedProgrammeIds` order, scans past an invalid date token (`'1999-01-01 昨天'`), and never emits `'剩 00:00'`.
  - `DownloadsController` skips availability checks on active-download byte ticks and delegates `Gal`/share/delete cleanly.
- [ ] **Step 2: Merge `bookmarks` + `history` into `features/library/` using `LibraryListScaffold` + `MediaEntryTile` + `AdaptiveTopBar` + canonical DB providers**
- [ ] **Step 3: Refactor `features/downloads/` (extract `DownloadsController` onto `LocalFileAvailabilityStore`, split `ActiveDownloadTaskCard` / `CompletedDownloadTaskCard`, reuse `AdaptiveTopBar`, `AdaptiveSegmentedControl`, `showAdaptiveConfirmDialog`, `share_utils`, scope active-card watches by `contentId`)**
- [ ] **Step 4: Refactor `features/home/` (`@freezed` `HomeState` without duplicate sorted/pinned copies, `.select()` in `HomeScreen`, uniform `isWatchCompleted` in `ContinueWatchingShelf`), `features/search/` (rune-safe `PinyinMatcher` with instance LRU, `QuickJumpEngine` fixes, pure declarative `QuickJumpSearchController`, `AdaptiveTopBar`/`NoticeBanner`), and `features/settings/` (`settings_tiles.dart`, `AdaptiveTopBar`, `AdaptiveSegmentedControl`, `sctvPlaybackSpeeds`, `.select()`)**
- [ ] **Step 5: Migrate all test files to `test/fakes/`, run `dart format`, and execute full verification gate**
  Run:
  ```bash
  cd flutter && dart run build_runner build --delete-conflicting-outputs && dart format lib test && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test && flutter build apk --debug
  ```
  Expected: 0 formatting diffs, 0 analyzer issues, 100% tests passing, Debug APK builds cleanly.
- [ ] **Step 6: Commit**
  `git commit -m "refactor(flutter/features): unify library, downloads, home, search, and settings on shared controllers and UI"`

---

## Self-Review Checklist (Completed)

- **Spec coverage:** Every requirement in Sections 3, 5, and 6 of `2026-12-27-flutter-refactor-design.md` maps directly to Tasks 1–8 (workspace hoist, Android bridge + monochrome notification icon, Freezed + `collection`, Download engine races + `content://`, Drift v1 + `SharedPreferencesWithCache`, `SingleflightTtlCache` + `ProgrammeRepository`, shared UI + image cache Dio deduplication, Media player split + PiP UI/dismissal + OS stop + orientation, canonical DB providers + GoRouter guards + `AppLifecycleListener`, Watch split + `PageView` swipe calendar, Library/Downloads/Home/Search/Settings unification + shared `test/fakes/`).
- **Type consistency:** `WatchRouteArgs` is canonical in `routes.dart` (no duplicate `WatchRouteParams`), `createSctvDio`, `ReplayValueStream`, `LocalFileAvailabilityStore`, `sctvCompletionFraction`, `isWatchCompleted`, and `SctvPlaybackController` signatures match across all consuming tasks.
- **Review Focus coverage:** All 5 highest-risk failure modes are pinned by explicit tests in Tasks 3, 5, and 7.
