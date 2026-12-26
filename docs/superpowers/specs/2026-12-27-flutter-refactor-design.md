# SCTV Flutter Client Refactor Design Spec

**Date:** 2026-12-27
**Target Scope:** `flutter/` (do NOT touch `packages/`, `web/`, or `android/`)
**Toolchain:** Flutter 3.47.6 / Dart 3.13.5 (`sdk: ^3.10.0`), Android `minSdk = 31` / `compileSdk = 37` / `targetSdk = 37`, iOS `Runner`

---

## 1. Intent & Why

Over successive feature iterations, the standalone SCTV Flutter mobile client accumulated severe structural rot across its 4-package Dart Pub Workspace (`sctv_domain`, `sctv_data`, `sctv_ui`, `apps/sctv_mobile`):

1. **Artificial multi-package friction:** Splitting a single private (`publish_to: none`) app into 4 workspace packages forced `sctv_ui` to verbatim duplicate `sctv_data`'s Dio client, timeouts, and `TrustedRefererInterceptor`, while `sctv_data.dart` leaked Drift internal tables, DAOs, and companions into the app.
2. **Concrete production bugs in media, downloads, and state:**
   - Android `MediaStore` `content://` existence checks unconditionally return `false` (`download_engine_adapter.dart:635`), breaking offline verification and causing endless re-downloads.
   - `SctvDownloadManager` has out-of-lock `_tasks` mutations during progress ticks, a pause→resume race that re-pauses resumed tasks, a lazy-init concurrency deadlock, missing `_disposed` guards, and unbounded map growth.
   - Android PiP wires `isPipActive` from `MainActivity.kt` through `SctvPlaybackController`, yet **zero UI widgets consume it** (shrinking the entire portrait `Scaffold` into the PiP window) and `setAutoEnterEnabled(true)` is missing.
   - Exiting fullscreen hard-locks `DeviceOrientation.portraitUp`, breaking tablet/iPad landscape permanently.
   - Stopping playback via OS notification sets `_sessionStopped = true`, permanently bricking playback on an open `WatchScreen`.
   - `ProgrammeContent.playable` ignores `standardVideoUrl`, `ProgrammeRepository` leaks its broadcast controller and serves expired cached clips indefinitely, completion thresholds diverge (`>=95%` vs `<1s`), and 9 duplicate `StreamProvider`s subscribe independently to the same 3 Drift tables.
3. **Oversized God files & hand-rolled boilerplate:** ~1,250+ lines of manual `_unset` / `copyWith` / `==` / `hashCode`, 1,000–1,600 line screen/player/controller files, duplicated formatters/top-bars/dialogs/cards/segmented controls across features, and 20+ copy-pasted fake repositories across test files.
4. **Weak static analysis & missing swipeable calendar:** Root `analysis_options.yaml` is 6 lines (`lints/recommended.yaml`), `sctv_ui` lacks `flutter_lints`, and `HistoricalCalendarSheet` only supports button taps with no swipe gesture and a stale `_pendingDate` bug.

Historical local data compatibility (Drift DB migrations, legacy `SharedPreferences` `flutter.`-prefixed keys, legacy download status strings, legacy bare task IDs) is **explicitly NOT required**.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Collapse the 4-package Pub Workspace into a **single Flutter package** rooted at `flutter/` with clean internal layering (`lib/core/{model,data,media,ui}` + `lib/features/{home,watch,library,downloads,search,settings}`).
- Adopt `freezed` + `collection` (alongside existing `build_runner`) to eliminate ~1,250+ lines of hand-rolled immutable model boilerplate, list equality, and linear search.
- Fix every identified high- and medium-severity bug across downloads, playback, PiP, fullscreen orientation, caching, search, and state management.
- Decompose oversized God files (`sctv_video_player_surface.dart`, `sctv_playback_controller.dart`, `video_player_engine.dart`, `sctv_download_manager.dart`, `watch_screen.dart`, `watch_controller.dart`, `downloads_screen.dart`, `settings_screen.dart`) into focused single-responsibility units.
- Extract shared adaptive UI primitives and merge `bookmarks` + `history` into `features/library`.
- Upgrade `HistoricalCalendarSheet` with smooth Flutter-native `PageView` horizontal month swiping while preserving its exact 3-level drill-down visual design.
- Enforce strict Dart/Flutter static analysis (`analysis_options.yaml`) and `dart format --output=none --set-exit-if-changed` across the entire codebase, plus shared test fakes and dedicated unit/widget tests for controllers and calendar.

### Non-Goals
- Preserving existing local SQLite schema migrations or legacy task-ID / legacy status string compatibility.
- Introducing iOS Picture-in-Picture (impossible directly on `video_player`'s Flutter `Texture` without replacing the player plugin with a native `AVPlayerLayer` PlatformView).
- Changing SCTV upstream HTTP API contracts, domain allowlists (`sctv-tf.com` HTTP allowance for 2017 archive URLs stays intact because it reflects upstream data reality), or visual brand identity.
- Modifying `packages/`, `web/`, or `android/` (the native Kotlin app).

### Anti-Goals
- Leaving `packages/sctv_*` or `apps/sctv_mobile` shims behind after hoisting to `flutter/`.
- Changing `HistoricalCalendarSheet`'s visual style (layout, 3-level drill-down, multi-edition dot & tray).
- Suppressing analyzer/lint errors with blanket `// ignore_for_file:` instead of fixing the underlying code.
- Adding `.pnpm-store` or unrelated build artifacts to the repository.

---

## 3. Global Constraints

- **Workspace location:** Single Flutter app directly at `flutter/` (no Pub Workspace, no `packages/` or `apps/` subdirectories).
- **Dart/Flutter SDK floor:** `sdk: ^3.10.0` (verified on Flutter 3.47.6 / Dart 3.13.5).
- **Android host:** `minSdk = 31`, `compileSdk = 37`, `targetSdk = 37`, `applicationId = "com.sctv.dl.flutter"`, `namespace = "com.sctv.dl.sctv_mobile"`.
- **Completion threshold:** Uniform `>= 95%` (`sctvCompletionFraction = 0.95`) across Home Continue Watching, Bookmarks, History, Quick Jump Search, and Playback resume reset.
- **Code style:** Logical blank lines separating distinct steps, detailed Dartdoc (`///`) on public classes/methods and clear inline comments for non-obvious invariants.
- **Verification gate (all must pass with 0 errors):**
  ```bash
  cd flutter && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test
  ```
  Plus `flutter build apk --debug` (or Android debug compile check) to verify native Kotlin & Android resource changes (`MainActivity.kt`, notification icon, manifest).
- **Git workflow:** Grouped semantic commits directly on `main` (no `phase1`/`phase2`-style messages).

---

## 4. Approaches Considered

### 4.1 Package Topology
- **Approach A (Selected):** Collapse all 4 workspace packages into a single Flutter package hoisted to `flutter/` (`lib/core/{model,data,media,ui}` + `lib/features/{home,watch,library,downloads,search,settings}`).
  - *Pros:* Eliminates cross-package Dio/interceptor/timeout duplication, single `pubspec.yaml`, single `analysis_options.yaml`, single `flutter analyze` / `flutter test`, instant `cd flutter && flutter run`.
  - *Trade-off:* Package boundaries are enforced by directory conventions and clean imports rather than separate `pubspec.yaml` files.
- **Approach B (Rejected):** Keep a 2-package workspace (`packages/sctv_domain` + `apps/sctv_mobile`). Still forces workspace ceremony and extra `pubspec.yaml`/test invocations for a single private app.

### 4.2 Immutable Models
- **Approach A (Selected):** Adopt `freezed` + `freezed_annotation` (reusing existing `build_runner` already required by Drift) plus `collection` (`ListEquality`, `lowerBound`).
  - *Pros:* Deletes ~1,250 lines of hand-written `_unset` / `copyWith` / `==` / `hashCode` / `toString` boilerplate; consistent immutable value semantics everywhere.
  - *Trade-off:* Adds `*.freezed.dart` generated files (committed or generated via `dart run build_runner build --delete-conflicting-outputs`, consistent with `sctv_database.g.dart`).
- **Approach B (Rejected):** `equatable` only — still requires manual `copyWith` with nullable sentinels for models that need updates (`UserPreferences`, `DownloadTaskRecord`, `HomeState`, `WatchState`, `SctvPlaybackState`).

### 4.3 Historical Calendar
- **Selected:** Keep the exact existing 3-level drill-down (`day` / `month` / `year`) visual style of `HistoricalCalendarSheet`, upgrade day-view month switching to Flutter's built-in `PageView.builder` for smooth finger-tracking horizontal swipe, cache per-month cell view models, clear `_pendingDate` on month/mode changes, and replace fixed pixel heights with text-scale-aware sizing.

### 4.4 Lint & Formatting
- **Selected:** Single strict `flutter/analysis_options.yaml` built on `package:flutter_lints/flutter.yaml` with `strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`, `exclude: ['**/*.g.dart', '**/*.freezed.dart', 'build/**']`, explicit async/resource safety rules (`unawaited_futures`, `discarded_futures`, `cancel_subscriptions`, `close_sinks`, `always_declare_return_types`, `directives_ordering`, `prefer_final_locals`, `avoid_dynamic_calls`, `use_build_context_synchronously`), and `dart format` check in the verification gate.

---

## 5. Target Architecture & Directory Structure

```text
flutter/
├── pubspec.yaml                  # Single Flutter app (sctv_mobile)
├── analysis_options.yaml         # Strict Dart + Flutter lint & analyzer rules
├── android/                      # Hoisted from apps/sctv_mobile/android
├── ios/                          # Hoisted from apps/sctv_mobile/ios
├── lib/
│   ├── main.dart                 # Non-blocking AudioService init + sync initial prefs
│   ├── app/
│   │   ├── sctv_app.dart         # MaterialApp.router + DynamicColor + AppLifecycleObserver
│   │   ├── routes.dart           # GoRouter + errorBuilder + /watch guard + WatchRouteArgs
│   │   ├── adaptive_app_shell.dart # NavigationRail/NavigationBar/CupertinoTabBar using Badge & theme
│   │   └── providers.dart        # Single canonical DI + 1 shared StreamProvider per DB table
│   ├── core/
│   │   ├── model/
│   │   │   ├── programme_models.dart      # @freezed Programme, BroadcastDate, ProgrammeContent, CachedSearchClip
│   │   │   ├── library_models.dart        # @freezed WatchHistoryEntry, SavedVideoEntry, DownloadTaskRecord, DownloadRequest, enums
│   │   │   ├── user_preferences.dart      # @freezed UserPreferences, ThemeModePreference
│   │   │   ├── programme_failure.dart     # Slim ProgrammeFailure + FailureKind enum
│   │   │   ├── playback_constants.dart    # sctvPlaybackSpeeds, sctvCompletionFraction, timeouts
│   │   │   ├── broadcast_date_index.dart  # Binary-search closest date, clean ISO date helpers
│   │   │   ├── sctv_validators.dart       # Entity IDs, trusted URLs, single UTF-8 filename sanitizer
│   │   │   └── formatters.dart            # Single formatDuration, formatBytes, formatPlaybackSpeed, formatIsoDate
│   │   ├── data/
│   │   │   ├── network/
│   │   │   │   ├── sctv_http_client.dart           # Single shared Dio factory + TrustedRefererInterceptor
│   │   │   │   └── upstream_programme_data_source.dart # Fixes playable check (videoUrl || standardVideoUrl)
│   │   │   ├── cache/
│   │   │   │   └── singleflight_ttl_cache.dart     # Fixes highestStartedVersion stale-overwrite bug
│   │   │   ├── database/
│   │   │   │   └── sctv_database.dart              # Clean Drift v1, textEnum<DownloadStatus>(), conditional SavedVideo trim
│   │   │   ├── preferences/
│   │   │   │   └── preferences_repository.dart     # SharedPreferencesWithCache + safe type-checked reads + ReplayValueStream
│   │   │   ├── downloads/
│   │   │   │   ├── download_engine_adapter.dart    # Android content:// MediaStore existence via platform bridge
│   │   │   │   ├── sctv_download_manager.dart      # Serialized progress/status, pause→resume epoch fix, dispose guards, bounded maps
│   │   │   │   └── local_file_availability_store.dart # Shared verified local-file availability cache (like Android)
│   │   │   ├── repositories/
│   │   │   │   ├── programme_repository.dart       # dispose(), expiry-aware currentCachedClips, clears stale programmeNames
│   │   │   │   ├── watch_history_repository.dart
│   │   │   │   ├── saved_video_repository.dart
│   │   │   │   └── download_repository.dart        # Single source of truth through SctvDownloadManager
│   │   │   └── stream_replay.dart                  # Shared ReplayValueStream<T> (replaces 3 Stream.multi copies)
│   │   ├── media/
│   │   │   ├── sctv_video_engine.dart
│   │   │   ├── video_player_engine.dart            # Decoupled lifecycle, clean PiP/platform bridge, auto-enter PiP
│   │   │   ├── sctv_audio_handler.dart             # Monochrome notification icon, clean dispose, non-bricking stop
│   │   │   ├── sctv_playback_state.dart            # @freezed SctvPlaybackItem, SctvPlaybackState
│   │   │   ├── sctv_playback_controller.dart       # Unified load pipeline, recover after OS stop, flush on background
│   │   │   └── ui/
│   │   │       ├── sctv_video_player_surface.dart  # Orchestrator + PiP chrome-less mode + fixed orientation restore
│   │   │       ├── player_gesture_layer.dart       # Race-free brightness/volume drag + tap/double-tap/long-press
│   │   │       ├── player_controls_overlay.dart    # AnimatedSwitcher fade + portrait/landscape overlays + PiP button in both
│   │   │       ├── player_scrubber.dart            # Renders bufferedPosition + smooth scrub isolation
│   │   │       └── playback_settings_sheet.dart    # Reuses CinemaSideDrawer + StatusPill + formatPlaybackSpeed
│   │   └── ui/
│   │       ├── theme/
│   │       │   ├── sctv_theme.dart                 # Adds navigationRailTheme, dynamic-color harmonized extras
│   │       │   ├── sctv_extra_colors.dart          # Removes duplicates of ColorScheme.error/tertiary
│   │       │   └── sctv_motion.dart                # Centralized animation durations & radii tokens
│   │       ├── adaptive/
│   │       │   ├── platform_adaptive.dart          # Removes redundant AdaptiveSwitch, simplifies AdaptivePressCard
│   │       │   ├── adaptive_dialogs.dart           # Adds optional toggle slot to showAdaptiveConfirmDialog
│   │       │   ├── adaptive_feedback.dart          # Animated overlay banner without fragile global mutable state
│   │       │   ├── adaptive_scroll.dart
│   │       │   ├── adaptive_top_bar.dart           # Shared adaptive screen top bar & back/action buttons
│   │       │   └── adaptive_segmented_control.dart # Shared CupertinoSlidingSegmentedControl / SegmentedButton
│   │       ├── widgets/
│   │       │   ├── sctv_image_cache_manager.dart   # Uses shared createSctvDio() from core/data/network
│   │       │   ├── sctv_poster_image.dart
│   │       │   ├── sctv_section_header.dart
│   │       │   ├── shimmer_skeleton.dart           # Removes unused ShimmerScope
│   │       │   ├── state_message_view.dart         # Replaces fragile hardcoded-height RenderShiftedBox with LayoutBuilder
│   │       │   ├── progress_overlay_bar.dart
│   │       │   ├── media_entry_tile.dart           # Shared 16:9 horizontal media card + SwipeToDelete wrapper
│   │       │   ├── status_pill.dart                # Shared status/quality/option pill
│   │       │   ├── notice_banner.dart              # Shared inline info/offline notice banner
│   │       │   └── cinema_side_drawer.dart         # Shared dark fullscreen right-side drawer
│   │       └── util/
│   │           └── share_utils.dart                # Single resolveShareOrigin + shareHandlerProvider + share text builder
│   └── features/
│       ├── home/
│       │   ├── home_controller.dart                # Clean @freezed HomeState, no duplicate sorted/pinned state
│       │   ├── home_screen.dart                    # Scoped .select() watches
│       │   └── widgets/
│       │       ├── spotlight_carousel.dart
│       │       ├── continue_watching_shelf.dart    # Uniform >=95% completion via shared helper
│       │       └── programme_grid.dart
│       ├── watch/
│       │   ├── watch_state.dart                    # @freezed WatchState (reuses single WatchRouteArgs from routes.dart)
│       │   ├── watch_controller.dart               # Slim orchestrator; delegates archive/offline loading & batch/share actions
│       │   ├── watch_session_loader.dart           # Archive index in Isolate.run, safe Future/stream read, offline fallback
│       │   ├── watch_screen.dart                   # PiP-aware full-bleed player, unified phone/tablet pane, scoped .select()
│       │   └── widgets/
│       │       ├── historical_calendar_sheet.dart  # PageView swipeable calendar + cached month cells + text-scale safe
│       │       ├── date_navigator_strip.dart
│       │       ├── episodes_list_section.dart      # Uses SctvExtraColors + StatusPill, fixes dead pubTime branch
│       │       ├── offline_watch_body.dart         # Uses SctvSectionHeader + share_utils
│       │       ├── watch_action_bar.dart           # Uses share_utils
│       │       ├── batch_download_bar.dart         # Extracted from watch_screen.dart
│       │       └── expandable_watch_title.dart
│       ├── library/
│       │   ├── library_list_scaffold.dart          # Shared Bookmarks/History scaffold + swipe-to-delete list
│       │   ├── bookmarks_screen.dart
│       │   └── history_screen.dart
│       ├── downloads/
│       │   ├── downloads_controller.dart           # Extracted from DownloadsScreen State (lifecycle, availability, share, Gal)
│       │   ├── downloads_screen.dart               # Pure declarative view using AdaptiveTopBar + AdaptiveSegmentedControl + .select()
│       │   └── widgets/
│       │       ├── active_download_card.dart       # Split from 736L download_task_card.dart
│       │       └── completed_download_card.dart
│       ├── search/
│       │   ├── pinyin_matcher.dart                 # Fixes UTF-16 surrogate splitting via runes, removes static global cache
│       │   ├── quick_jump_engine.dart              # Respects pin order, scans all regex date matches, fixes '剩 00:00'
│       │   ├── search_controller.dart              # Pure declarative Riverpod derivation (no mirrored mutable fields)
│       │   └── search_screen.dart                  # Uses AdaptiveTopBar, NoticeBanner, StatusPill
│       └── settings/
│           ├── settings_screen.dart                # Scoped .select(), AdaptiveTopBar, AdaptiveSegmentedControl, sctvPlaybackSpeeds
│           └── widgets/
│               └── settings_tiles.dart             # Extracted section/tile primitives
└── test/
    ├── fakes/                                      # Single shared fake repos & fake video engine
    └── ...                                         # Existing tests updated + new controller & calendar tests
```

---

## 6. Key Technical Designs & Bug Fixes

### 6.1 Native Android Bridge & PiP + `content://` Verification (`MainActivity.kt`)
- Extend `MainActivity.kt` cleanly:
  1. `com.sctv.dl/pip` supports `isSupported`, `enterPip(width, height)`, `setAutoEnterEnabled(enabled, width, height)` (calling `setPictureInPictureParams` with `.setAutoEnterEnabled(enabled)` — safe unconditionally because `minSdk = 31`), and pushes `onPipModeChanged(bool)` plus `onPipDismissed()` when `!isInPictureInPictureMode && lifecycle.currentState == Lifecycle.State.CREATED` (distinguishing user closing PiP to `X` from expanding PiP back into the app).
     - *Builder call (aligned with sibling native Android app):* Explicitly closing the PiP floating window pauses playback and flushes watch progress; expanding PiP back to full app continues uninterrupted.
  2. `com.sctv.dl/media_store` supports `contentUriExists(uri: String): Boolean`, opening `contentResolver.openAssetFileDescriptor(Uri.parse(uri), "r")?.use { true } ?: false` (catching `SecurityException`/`FileNotFoundException`/`IllegalArgumentException` → `false`).
- Add a clean monochrome transparent vector drawable `android/app/src/main/res/drawable/ic_stat_sctv.xml` and point `AudioServiceConfig.androidNotificationIcon` to `'drawable/ic_stat_sctv'`. Delete unused `launch_background.xml` files and template TODO comments in `android/app/build.gradle.kts`.

### 6.2 Download Engine Hardening (`core/data/downloads/`)
- **Android `content://` existence fix:** `BackgroundDownloaderAdapter.verifyLocalFileExists` calls the `com.sctv.dl/media_store` channel for `content://` URIs (with an injectable `ContentUriChecker` callback for pure unit tests) and checks `File.exists()` for regular file paths. `_deleteSinglePath` always calls `_requireDownloader()` so pre-init deletes work.
- **Single-writer serialized state:** Route `_onProgressEvent` state updates through a non-blocking latest-progress coalescer that merges into `_tasks` safely and **never** lets `_pauseOneLocked` or `cancel()` overwrite fresh `downloadedBytes`/`totalBytes` with a pre-await snapshot (always re-read `_tasks[contentId]` after `await`).
- **Pause → Resume race fix:** Track a monotonic per-content `attemptGeneration` + `pausedByUser` flag (or ignore `TaskStatus.paused` when current record is already `downloading` with a newer resume generation, and short-circuit duplicate `paused` events when `record.status == DownloadStatus.paused`).
- **Lifecycle & memory hygiene:** Always run orphan reconciliation on first hydration (whether via `initialize()` or lazy entry), guard every serialized closure with `if (_disposed) return;`, cancel orphaned paused engine tasks when resume falls back to fresh start, call `_ensureNotificationPermissionOnceLocked()` in `retry()`, validate `contentId` with `validateEntityId`, and prune `_contentIdByEngineTaskId` / `_supersededEngineTaskIds` when attempts terminate. Remove legacy bare-`contentId` task-ID matching.
- **Shared `LocalFileAvailabilityStore`:** Mirror the Android app's verified-availability store so `DownloadsController` and `WatchController` share cached MediaStore/filesystem verification results and never run O(N) file probes on every active download progress tick.
- **Single read path:** `DownloadRepository.getCompletedByContentId` reads through `SctvDownloadManager` instead of bypassing it to query Drift directly.

### 6.3 Data Layer, Caching & Search Fixes
- **Drift v1 clean schema:** Replace manual `_parseDownloadStatus` with Drift's built-in `textEnum<DownloadStatus>()`, drop empty `onUpgrade` stub, and add the `COUNT(*) > safeLimit` guard to `SavedVideoDao.upsertAndTrim` / `toggle` (plus `entry.contentId.present` guard).
- **`SingleflightTtlCache`:** Track per-key `_highestStartedVersion` so a pre-refresh request that completes after a failed `forceRefresh` can never commit stale data.
- **`ProgrammeRepository`:** Add `dispose()` (wired to `ref.onDispose` in `providers.dart`), check TTL expiry in `currentCachedClips` (not just `_cachedClipsDirty`), clear stale `_programmeNames` on catalogue refresh, and parse `playable: videoUrl != null || standardVideoUrl != null` in `UpstreamProgrammeDataSource`.
- **`PreferencesRepository`:** Migrate cleanly to `SharedPreferencesWithCache` with **no** legacy `flutter.`-prefix migration shim (clean slate per non-compatibility decision; using `PreferencesRepository.current` synchronously as the initial value in `SctvApp` eliminates the 1-frame theme flash), wrap reads against type mismatches, and use Dart's `EnumByName.asNameMap()`.
- **Shared `ReplayValueStream<T>`:** Replace the 3 duplicated `Stream.multi` broadcast wrappers with one tested helper that checks `isClosed` cleanly.
- **`BroadcastDateIndex` & Search:** Use `package:collection`'s `lowerBound` binary search in `findClosestBroadcastDate`, build `BroadcastDateIndex.fromDates` via `Isolate.run` in `WatchSessionLoader`, fix `PinyinMatcher` to iterate `simplified.runes` instead of `codeUnitAt` and hold an instance-scoped LRU cache (instead of hidden static global state), fix `QuickJumpEngine._extractDateSpan` to scan `allMatches` instead of bailing on the first invalid match, preserve exact `pinnedProgrammeIds` order, and fix `'剩 00:00'` when remaining duration is `< 1s` (aligning to `sctvCompletionFraction = 0.95`).

### 6.4 Media Playback, PiP & Lifecycle Fixes (`core/media/`)
- **Startup & Lifecycle:** Defer `AudioService.init` off the pre-`runApp()` critical path (start non-blocking right after `ProviderContainer` creation and bind handler asynchronously when ready). Add an `AppLifecycleListener` in `SctvApp` that calls `playbackController.flushWatchProgress()` on `inactive` / `paused` / `detached`.
- **Non-bricking OS stop:** When `SctvAudioHandler.stop()` fires while a queue is still loaded on an active `WatchScreen`, pause playback, clear OS media-session active state, and keep the queue resumable when the user taps Play (reserve permanent session teardown for `WatchScreen.dispose()`).
- **Decoupled engine lifecycle:** `VideoPlayerEngine` owns the `VideoPlayerController` lifecycle explicitly rather than letting `_VideoPlayerViewHostState.dispose()` destroy the decoder silently; host unmount only detaches the texture view, while `stopAndClearSession()` / `engine.dispose()` tears down the decoder. Also replace static channel handler clobbering with a single shared platform bridge.
- **PiP UI wiring:** When `playbackState.isPipActive == true`, `WatchScreen` renders a full-bleed `SctvVideoPlayerSurface` with **all overlays, SafeArea, headers, and bottom sections hidden** (`isPipMode: true`). Expose the PiP button in both portrait and landscape overlays when `isPipSupported`, and sync `setAutoEnterEnabled(isPlaying && isOnWatchScreen)` with `MainActivity.kt`.
- **Orientation & Gesture fixes:**
  - `_exitImmersiveMode()` restores `SystemChrome.setPreferredOrientations(const <DeviceOrientation>[])` (never locking tablets/iPads to portraitUp).
  - Vertical brightness/volume drag awaits initial value with a gesture token before mutating brightness/volume; double-tap center wraps `_controlsVisible = true` inside `setState`; scrubber sits cleanly outside the outer horizontal-drag gesture arena and renders `bufferedPosition`.
  - Remove dead migration leftovers (`resolveLocalMediaUri`, `hasBothOnlineQualities`, unused `isOfflineQueue` param, stale PlatformView comments) and deduplicate `switchQuality`'s load pipeline.

### 6.5 Shared UI, Features & Swipeable Calendar
- **Canonical DB streams (`providers.dart`):** Define exactly **one** shared `StreamProvider` per Drift table (`watchHistoryListProvider`, `savedVideosListProvider`, `downloadTasksListProvider`) and derive scoped maps/selectors via `Provider` / `.select()`, eliminating 6 redundant Drift stream subscriptions.
- **Shared UI (`core/ui/`):**
  - `AdaptiveTopBar`, `AdaptiveSegmentedControl<T>`, `MediaEntryTile` + `SwipeToDeleteTile`, `StatusPill`, `NoticeBanner`, `CinemaSideDrawer`, `showAdaptiveConfirmDialog` (with optional toggle), `share_utils.dart`.
  - Replace all 5 manual spinner checks with `CircularProgressIndicator.adaptive()`, delete redundant `AdaptiveSwitch` (use `Switch.adaptive`), replace `_CupertinoFeedbackBanner` global mutable `OverlayEntry` with an animated overlay controller, replace `StateMessageView`'s hardcoded-height `RenderShiftedBox` with responsive `LayoutBuilder` centering, and harmonize `SctvExtraColors` with dynamic color while adding `navigationRailTheme` and `SctvMotion` tokens.
  - Use Flutter's built-in `Badge` in both Material and Cupertino tabs inside `AdaptiveAppShell`.
- **Feature Decomposition:**
  - `features/library/`: merge `bookmarks_screen.dart` + `history_screen.dart` on a shared `LibraryListScaffold` + `MediaEntryTile` (consistent `>=95%` completion, typography, and destructive styling).
  - `features/downloads/`: extract `DownloadsController` (scoped `Provider` / `Notifier` owning lifecycle refresh, `LocalFileAvailabilityStore` verification, share, `Gal` save, and delete) and split `download_task_card.dart` into `active_download_card.dart` + `completed_download_card.dart`. Subscribe only completed tasks to availability checks so 500ms progress ticks never run file checks or rebuild unrelated cards.
  - `features/watch/`: eliminate duplicate `WatchRouteParams` (reuse single `WatchRouteArgs` from `routes.dart`), extract `WatchSessionLoader` + `BatchDownloadBar`, unify phone/tablet archive pane rendering, use `.select()` so batch checkbox toggles don't rebuild the player, and fix the dead `formatEpisodeTimestamp` branch + raw hex colors in `EpisodesListSection`.
  - `features/watch/widgets/historical_calendar_sheet.dart`: preserve the exact 3-level drill-down (`day`/`month`/`year`) design and multi-edition dot + chip tray, replace static `<`/`>` month grid with a horizontal `PageView.builder` spanning `minYearMonth..maxYearMonth` (synchronized smoothly with `<`/`>` buttons and `'最新一期'`), cache computed month cell models, clear `_pendingDate` on month/mode transitions, respect `isCupertinoPlatform` for chevrons/cells, inject clock for deterministic tests, and replace rigid pixel heights with text-scale-safe layout.
  - `features/search/`: convert `QuickJumpSearchController` to declarative `ref.watch` derivation (zero mirrored mutable fields / `ref.listen` sync hacks), read cached programmes strictly without triggering network fetches during typing.
  - `features/settings/`: extract `settings_tiles.dart`, reuse `AdaptiveTopBar`, `AdaptiveSegmentedControl`, `sctvPlaybackSpeeds`, `formatPlaybackSpeed`, and `.select()` watches.
- **Router hardening (`app/routes.dart`):** Add `errorBuilder` fallback and redirect `/watch` without valid `programmeId`/`offlineContentId` back to `/home`.

---

## 7. Left to Builder (Reasonable Engineering Calls)

- Exact Freezed union / class layout for internal state classes (`HomeState`, `WatchState`, `DownloadsState`, `SctvPlaybackState`) as long as all fields are immutable and `copyWith` / value equality work cleanly.
- Exact `PageView` page index math (`(year - minYear) * 12 + (month - 1)`) and curve/duration (`SctvMotion.medium`) for `<`/`>` animated jumps in `HistoricalCalendarSheet`.
- Exact organization of `test/fakes/` helper classes and mock builders.
- Whether `sctv_validators.dart` & `formatters.dart` use top-level functions or namespaces, provided there is a single canonical copy of each helper.
