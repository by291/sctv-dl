# Android Stack Refactor Design (`android/`)

**Date:** 2026-12-26
**Scope:** Full architectural refactor of `android/` (Gradle build & tooling, `:core:*` modules, and `:app` shell + features). JS (`packages/`, `web/`) and Flutter (`flutter/`) remain untouched.
**Backwards Compatibility:** None required for historical Room/DataStore data, legacy Nav keys, or legacy Room schema migrations.

---

## 1. Goals & Hard Constraints

1. **Collapse over-fragmentation (16 modules → 5 modules)** and reduce KSP/Hilt annotation passes from 14 to 3 (`:core:data`, `:core:media`, `:app`).
2. **Adopt standard quality tooling** compatible with Gradle 9.8.2 + AGP 9.5.3 + Kotlin 2.5.0:
   - **Formatter:** `Spotless 8.12.0` + `ktlint` (formats `.kt` and `.kts` files, official Kotlin style).
   - **Static Analysis:** `Detekt 2.0` (`dev.detekt`, Kotlin Analysis API) + configured Android Lint (`abortOnError = true`, `warningsAsErrors = false`, `checkDependencies = true`) + real `app/proguard-rules.pro`.
3. **Eliminate Ktor & manual JSON tree parsing:** Remove `ktor-client-core`, `ktor-client-okhttp`, `ktor-client-mock`; reuse the existing shared `OkHttpClient` (OkHttp 5.5.1 `executeAsync()`) + `kotlinx.serialization` DTOs for the 3 upstream `GET` endpoints.
4. **Preserve visual identity while replacing hand-rolled plumbing:**
   - Keep `HistoricalCalendarSheet`'s exact visual design (fixed `314dp` body, Day/Month/Year 3-level drill-down, Monday-first grid, dimmed unavailable dates/months/years, 4dp multi-edition dot, inline `第 N 档` chips) while rewriting it cleanly (~320 lines) on Compose Foundation's built-in **`HorizontalPager`** so Day view supports smooth touch-tracking left/right swipe between months with zero new third-party dependency.
   - Replace hand-rolled Media3, Navigation 3, OkHttp, MediaStore, and Material 3 plumbing with official primitives (`ForwardingSimpleBasePlayer`, Media3 Compose state primitives, Nav3 native per-entry transitions & `BackStackAwareLifecycleNavEntryDecorator`, OkHttp 5 `executeAsync()`, M3 `LinearProgressIndicator` / `FilledTonalButton` / `ListItem` / `MaterialTheme.motionScheme`).
5. **Break up God classes & extract shared components:** Decompose `WatchViewModel` (1,551L), `WatchScreen` (1,360L), `SctvVideoPlayer` (1,062L), `DownloadsScreen` (930L), `PlaybackCoordinator` (897L), `SctvPlaybackService` (692L), `SctvAppShell` (696L), `PlayerGestureOverlay` (508L), `HomeViewModel` (491L), and `MainActivity` (399L). Extract shared UI primitives into `:core:ui` and merge `bookmarks` + `history` into `:app`'s `feature/library`.
6. **Fix all audited correctness, concurrency, lifecycle, and performance bugs** (standard-only stream playability, local-first queue lock-in, stale `redownload()` URLs, Service binding leak/deadlock, non-atomic download SQL updates, Android 12+ `setForeground` crash risk, wall-clock TTL/throttle bugs, Coil missing `Referer`, 60–120Hz gesture recomposition storm, Room 500ms download write amplification, double `pauseAndPersist` on Back, and cross-screen completion-status inconsistency).
7. **Code style:** Preserve logical blank lines and detailed KDoc/inline comments explaining invariants and non-obvious decisions.

---

## 2. Target 5-Module Topology

```text
android/
├── build-logic/convention/        # Clean convention plugins (no dead deps; shared Spotless/Detekt/Lint)
├── config/
│   ├── detekt/detekt.yml          # Detekt 2.0 ruleset (Compose-aware naming/complexity rules)
│   └── lint/lint.xml              # Shared Android Lint baseline configuration
├── core/
│   ├── model/                     # Pure JVM: domain models, BroadcastDateIndex, FilenameSanitizer, ProgrammeFailure
│   ├── data/                      # Android + Hilt + Room + DataStore + OkHttp + kotlinx.serialization
│   ├── media/                     # Android + Hilt + Compose + Media3 + WorkManager (Playback + Download)
│   └── ui/                        # Android + Compose: Theme, Motion, PosterImage, shared cards/dialogs/utils
└── app/                           # Android App + Hilt + Compose + Nav3: Shell + all feature packages
    └── src/main/kotlin/com/sctv/dl/
        ├── MainActivity.kt        # Thin host (~120L); PiP/Insets/Orientation extracted to dedicated helpers
        ├── SctvApplication.kt     # Coil ImageLoader (with TrustedRefererInterceptor!) + WorkManager config
        ├── navigation/            # Nav3 keys, back-stack controller, native per-entry transitions, AppShell
        └── feature/
            ├── home/              # HomeViewModel, HomeScreen, SpotlightCarousel, ContinueWatching, ProgrammeGrid
            ├── watch/             # WatchViewModel + OnlineArchiveLoader + OfflineMode + BatchController + modular UI
            ├── library/           # BookmarksScreen, HistoryScreen, shared LibraryListScaffold + ViewModels
            ├── downloads/         # DownloadsViewModel, DownloadsScreen + Active/Completed card files
            ├── search/            # QuickJumpEngine, PinyinMatcher, QuickJumpQueryParser, SearchViewModel, QuickJumpScreen
            └── settings/          # SettingsViewModel, SettingsScreen
```

### Dependency DAG (Strictly Acyclic)

```text
:core:model (pure JVM, zero Android / serialization / pinyin4j deps)
   ↑
   ├── :core:data   (depends on :core:model)
   ├── :core:ui     (depends on :core:model)
   └── :core:media  (depends on :core:model, :core:data, :core:ui)
          ↑
          └── :app  (depends on :core:model, :core:data, :core:media, :core:ui)
```

### Removed Modules & Unused Dependencies
- **Removed Gradle modules (11):** `:core:network`, `:core:database`, `:core:datastore`, `:core:download`, `:core:player`, `:core:designsystem`, `:feature:home`, `:feature:bookmarks`, `:feature:watch`, `:feature:search`, `:feature:downloads`, `:feature:history`, `:feature:settings`.
- **Removed convention plugin:** `sctv.android.feature` (no longer needed once features live in `:app`).
- **Removed unused/replaced dependencies from `libs.versions.toml`:**
  - `ktor-client-core`, `ktor-client-okhttp`, `ktor-client-mock` (replaced by OkHttp 5 + `kotlinx.serialization`)
  - `androidx-compose-material3-adaptive-navigation3`, `androidx-compose-material3-adaptive-layout`
  - `androidx-lifecycle-viewmodel-compose` (features use `hiltViewModel`)
  - `kotlinx-serialization-core` explicit entry (provided transitively by `kotlinx-serialization-json`)
  - Redundant `androidx-hilt-compiler` in `:app` (only `:core:media` has `@HiltWorker`)
  - `kotlin-serialization` plugin removed from `:core:model` (applied only where DTOs/NavKeys actually serialize: `:core:data` and `:app`).
  - Hilt `kotlin-metadata-jvm` alignment moved into `AndroidHiltConventionPlugin` so every Hilt module stays consistent on Kotlin 2.5.0.

---

## 3. Layer-by-Layer Refactor Design

### 3.1 `:core:model` (Pure Shared Domain)
- **Keep:**
  - `ProgrammeModels.kt`: `Programme`, `BroadcastDate`, `ProgrammeContent`, `SavedVideoEntry`, `WatchHistoryEntry`, `DownloadQuality`, `DownloadStatus`, `DownloadTask`, `ThemeMode`, `UserPreferences` — all pure data classes/enums, **no `@Serializable`**.
  - `PlaybackConstants.kt`: single source of truth for `WATCH_COMPLETION_RATIO = 0.95`, `SUPPORTED_PLAYBACK_SPEEDS = listOf(0.75f, 1.0f, 1.25f, 1.5f, 2.0f)`, `formatPlaybackSpeed(speed: Float): String`, `isWatchCompleted(positionMs: Long, durationMs: Long): Boolean`.
  - `BroadcastDateIndex.kt`: pure archive index + `findLatestEdition`.
  - `FilenameSanitizer.kt`: `sanitizeVideoFilename`, `clampToUtf8Bytes`, `utf8ByteLength` (shared by download & MediaStore publisher).
  - `ProgrammeFailure.kt`: remove unused `ProgrammeFailureKind.STORAGE`; retain `TIMEOUT`, `HTTP`, `BUSINESS`, `MALFORMED`, `NETWORK`.
- **Move out of `:core:model`:**
  - `UpstreamConstants.kt` + `EntityValidators.kt` → `:core:data` (`com.sctv.dl.core.data.network`).
  - `search/` (`PinyinMatcher.kt`, `QuickJumpEngine.kt`, `QuickJumpQueryParser.kt`) → `:app` (`com.sctv.dl.feature.search.engine`). `pinyin4j` dependency moves from `:core:model` to `:app` only.

### 3.2 `:core:data` (Network, Room v1, DataStore, Unified Cache & MediaStore Probe)
1. **Unified `@ApplicationScope` & Monotonic Clock:**
   - Provide `@ApplicationScope CoroutineScope` (`SupervisorJob() + Dispatchers.Default`) and `MonotonicClock` (`() -> Long` defaulting to `SystemClock.elapsedRealtime()` / `System.nanoTime() / 1_000_000L` for JVM tests) via Hilt, eliminating all ad-hoc unowned `CoroutineScope`s and wall-clock `System.currentTimeMillis()` TTL/throttle bugs.
2. **OkHttp 5 + `kotlinx.serialization` Upstream Client (replaces Ktor + manual `JsonElement`):**
   - `UpstreamConstants.kt`, `EntityValidators.kt`, `TrustedRefererInterceptor.kt` (`@BaseOkHttp` for metadata, `@MediaOkHttp` with `TrustedRefererInterceptor` for media/download/Coil images — fixing Coil's missing `Referer`!).
   - `UpstreamDtos.kt`: `@Serializable` internal DTOs (`UpstreamEnvelopeDto`, `RawProgrammeDto`, `ProgrammesPageDto`, `RawBroadcastDateDto`, `RawContentDto`).
   - `UpstreamProgrammeDataSource.kt`: uses `@BaseOkHttp` `OkHttpClient` + `call.executeAsync()` (OkHttp 5 coroutine API) + bounded UTF-8 reader (`MAXIMUM_METADATA_BODY_BYTES = 2 MiB`) + `Json { ignoreUnknownKeys = true; isLenient = false }`.
   - **Critical bug fix in `UpstreamEnvelopeParser.kt`:** `playable = (videoUrl != null || standardVideoUrl != null)` so historical items with only `videoStandard` are actually playable and downloadable!
3. **Clean Room v1 Database:**
   - Reset `SctvDatabase` to `version = 1`, `exportSchema = false`; delete `MIGRATION_1_2` and `schemas/1.json`, `2.json`; configure `fallbackToDestructiveMigration(dropAllTables = true)`.
   - Mark internal DAO helper queries (`upsert`, `trimToLimit`, `getByContentId`) `internal` where only invoked inside `@Transaction` methods.
   - Add atomic `@Transaction` methods to `DownloadTaskDao`:
     - `cancelTaskAtomic(contentId, updatedAtMs)` (single SQL `UPDATE` clearing status/progress/resume headers)
     - `retryTaskAtomic(contentId, updatedAtMs)` (single SQL `UPDATE`)
     - `pauseAllActive()` & `resumeAllPaused()` (single bulk SQL `UPDATE`, replacing N-query loops)
     - `enqueueIfEligible(...)` (`@Transaction` eliminating check-then-upsert TOCTOU races).
4. **Trimmed Repositories & Single Source of Truth:**
   - Remove redundant 1:1 `PreferencesRepository` pass-through (inject `PreferencesStore` directly, or keep a single concise interface + implementation in one file without a separate `DataStore` layer).
   - Keep `ProgrammeRepository` (with `SingleflightTtlCache` using monotonic clock, `@ApplicationScope`, and fixing the unstarted-`LAZY`-`Deferred` cancellation race; purge expired cache entries from `cachedSearchClips` on TTL expiry rather than retaining stale snapshots forever).
   - **Single `LocalDownloadAvailabilityStore`** in `:core:data`: centralizes MediaStore URI readability probing with thread-safe `Mutex`/concurrent cache and exposes `completedAvailability: StateFlow<Map<String, Boolean>>` + `recheck(contentIds)` so `WatchViewModel` and `DownloadsViewModel` share one source of truth instead of maintaining two drifting mutable maps.
   - Consolidate read-only download observation + live in-memory transfer progress overlay (`LiveTransferProgressStore`: `StateFlow<Map<String, TransferProgress>>`) in `:core:data` so `DownloadQueueWorker` updates live bytes/speed in memory at 500ms while persisting to Room only on status change or every 3 seconds — eliminating Room write amplification during active downloads.

### 3.3 `:core:media` (Playback & Download Engines)
1. **Modularized Playback Stack (breaking up 897L + 692L + 1,062L + 508L):**
   - `SctvPlaybackService.kt` (~160L): `MediaSessionService` hosting `ExoPlayer` + `MediaSession` + `SctvSessionPlayer`. Break the circular dependency with `PlaybackCoordinator` by having `SctvPlaybackService` expose a clean binder/controller interface and having `PlaybackServiceConnection` manage bounded lifecycle binding cleanly (fixing the `BIND_AUTO_CREATE` leak and 10s timeout `bindRequested` deadlock).
   - `SctvSessionPlayer.kt` (~45L, down from 274L): built on Media3 `1.11.2`'s **`ForwardingSimpleBasePlayer`**, overriding only `getState()` (`COMMAND_SEEK_TO_NEXT` / `COMMAND_SEEK_TO_NEXT_MEDIA_ITEM`) and `handleSeek()` without proxying 35 `Player.Listener` callbacks.
   - `ExoPlayerEngine.kt` (~140L): clean adapter + localized error mapper.
   - Split `PlaybackCoordinator.kt` (897L) into focused collaborators:
     - `PlaybackQueueManager.kt`: queue state, next-playable skipping, seamless queue upgrade (fixing the local-first 1-item queue lock-in bug via `upgradeQueueKeepingCurrent()`).
     - `WatchProgressTracker.kt`: resume threshold (`5s..95%`), periodic persistence (`5s`), immediate persistence on pause/exit — removing UI-specific `persistDelayMs = 300L` from `:core:media`.
     - `PlaybackCoordinator.kt` (~320L): orchestrates queue, `MediaSourceResolver`, `WatchProgressTracker`, preference sync, and guards all callbacks (`onDurationKnown`, `onPlayerError`, `onPlaybackEnded`) with `playbackGeneration` + explicit state-machine transitions (fixing the async `suppressPausePersist` race).
     - Remove stale `positionMs`/`bufferedPositionMs` from `ActivePlaybackState` (progress lives exclusively in `PlaybackProgress` or Media3's `ProgressStateWithTickInterval`).
2. **Modularized Player Compose UI:**
   - Split `SctvVideoPlayer.kt` (1,062L) into:
     - `SctvVideoPlayer.kt` (~180L): hosts `PlayerSurface` (always attached — removing the 340ms `attachVideoSurface` hack), `PlayerGestureOverlay`, and delegates controls. Use Media3 `1.11.2` `rememberPlayPauseButtonState` / `rememberNextButtonState` where appropriate and require explicit callbacks (no raw `player` mutation fallbacks).
     - `PlayerControlsOverlay.kt` (~260L): Portrait & Landscape control bars sharing common chips/menus.
     - `PlayerSeekBar.kt` (~160L): renders actual buffered progress track, updates left `TimeLabel` live while scrubbing, uses `widthIn(min = 42.dp)` (no clipping of `H:MM:SS`), uses `mutableIntStateOf`.
     - `PlayerGestureOverlay.kt` (~240L): single unified `.pointerInput` gesture recognizer (eliminating the concurrent long-press 2x vs drag race), reads brightness/volume asynchronously without main-thread `Settings.System` IPC on drag start, and isolates live drag HUD state in a dedicated sub-composable so dragging does not recompose the parent overlay at 60–120Hz.
3. **Hardened Download Engine:**
   - `ResumableHttpDownloader.kt`: adopt OkHttp 5 `call.executeAsync()`, replace extra `cancelWatcher` coroutine with `currentCoroutineContext().job.invokeOnCompletion { if (it != null) call.cancel() }`, send `Accept-Encoding: identity` on Range requests, remove redundant `followRedirects(false)` client rebuild, use monotonic clock for speed/throttle, and map errors to localized user-friendly Chinese messages instead of leaking raw English exception strings into Room.
   - `MediaStoreVideoPublisher.kt`: reuse `FilenameSanitizer.clampToUtf8Bytes`, check `currentCoroutineContext().ensureActive()` inside the 64KB copy loop so cancel aborts immediately, and rely on Android 12+ `MediaProvider` automatic unique-filename resolution instead of a 50-iteration manual collision query loop.
   - `SctvDownloadManager.kt`: add `cancelAll()` (removing `DownloadActionReceiver`'s direct DAO dependency), use new atomic Room `@Transaction` queries, and route `redownload` through fresh metadata resolution (`ProgrammeRepository.getContents`) with current default quality.
   - `DownloadQueueWorker.kt`: wrap `setForeground(...)` in `try/catch` for `ForegroundServiceStartNotAllowedException` (Android 12+), update `LiveTransferProgressStore` at 500ms while throttling Room progress writes to 3s, add transient IO retry before marking `FAILED`, and fix `WorkManagerDownloadWorkScheduler` so changing Wi-Fi-only re-enqueues waiting work with the updated constraint tag.
   - `DownloadActionReceiver.kt`: use `@ApplicationScope` + `withTimeout(8_000L)` before `pendingResult.finish()` and delegate `ACTION_CANCEL_ALL` to `SctvDownloadManager.cancelAll()`.
   - `DownloadNotifications.kt`: reuse `:core:ui`'s/shared byte & speed formatter (fixing negative-byte formatting bug) and monotonic clock.

### 3.4 `:core:ui` (Expanded Design System & Shared Business Primitives)
- Clean out unused tokens (`elevatedCard`, `subtleSurface`, `EmphasizedAccelerate`, `posterGradientColors`), replace hardcoded `SctvMotion` springs with `MaterialTheme.motionScheme`, cache `ShimmerBox` gradient brushes via `drawWithCache`, and remove duplicate per-request `.crossfade(true)` in `PosterImage`.
- Add shared primitives eliminating all cross-feature copy-paste:
  - `SctvCard`: bordered `surfaceContainer` card.
  - `SctvTopAppBar`: unified top bar.
  - `SctvConfirmDialog`: reusable destructive confirmation dialog.
  - `StatusBadge`: unified rounded status pill + shared `DownloadStatus` presentation mapper.
  - `SwipeToDeleteBox`: `SwipeToDismissBox` wrapper with `rememberUpdatedState` and clean reset.
  - `MediaEntryCard`: horizontal 16:9 poster + M3 `LinearProgressIndicator` overlay + 2-line title + metadata + optional trailing action/badge (used by Bookmarks, History, Completed Downloads, Episodes, and Continue Watching).
  - `EditionChipsRow`: shared `第 N 档` `FilterChip` bar (used by `DateNavigatorBar` and `HistoricalCalendarSheet`).
  - `ShareUtils.kt`: shared `shareVideo(context, ...)` and `Context.findActivity()` (single copy).
  - `FormatUtils.kt`: single formatter for bytes, transfer speed, duration, and playback speed (using `PlaybackConstants`).

### 3.5 `:app` (Thin Shell, Clean Nav3 & Modular Features)
1. **Thin `MainActivity` (~120L) + Extracted Controllers:**
   - Extract `PipController.kt` (single owner of `PictureInPictureParams` signature deduplication, broadcast actions, and dismiss-to-pause — eliminating the 4 competing PiP update triggers and `MainActivity` importing a `feature.watch` type).
   - Extract `SystemBarsController.kt` (single owner of `WindowInsetsControllerCompat` light/dark polarity + immersive hide/show — eliminating the conflict between `MainActivity` and `WatchScreen`, and fixing Exit Fullscreen orientation return).
   - Clean `SctvAppShell.kt` (~280L): use Nav3 native per-entry `transitionSpec`/`popTransitionSpec` metadata (replacing `META_IS_SEARCH_ROUTE` stringly-typed hacks), `BackStackAwareLifecycleNavEntryDecorator` (removing the manual `isVisible` leaks into `HomeViewModel`/`BookmarksViewModel` and automatically gating `DownloadsScreen` too), remove dead `showTopLevelNav` and `HistoryKey` legacy normalization, and enforce single-owner back-pause handling (eliminating the double `pauseAndPersist` call).
2. **Modular `feature/watch/` (breaking 1,551L VM + 1,360L Screen + 781L Calendar):**
   - `WatchViewModel.kt` (~450L): drop unused `watchHistoryRepository` & `preferencesRepository`, drop dead `selectCalendarDate` & `selectAllPlayable`, drop 80L `WatchPlaybackController` test proxy (test against real/fake `PlaybackCoordinator` or thin `PlaybackEngine`), keep pure UI modal flags (`isCalendarOpen`, `isSettingsSheetOpen`, `isEpisodesDrawerOpen`) in `WatchScreen` local state instead of ViewModel, split `WatchUiState` into focused state slices (`editionState`, `batchState`, `downloadsMap` observed locally) so download ticks don't recompose the entire Watch screen, and fix local-first resume to upgrade the full edition queue (`upgradeQueueKeepingCurrent`) once online contents arrive.
   - `WatchScreen.kt` (~320L): share one unified body between Compact and Expanded layouts (using `currentWindowAdaptiveInfo()` instead of raw `BoxWithConstraints`), split sub-composables into focused files (`EpisodeHeaderActions.kt`, `OfflineNoticeBanner.kt`, `BatchSelectionBar.kt`), convert one-shot `resumedFromMs`/`transientMessage` into an event `Channel`.
   - `HistoricalCalendarSheet.kt` (~320L): **exact same visual design** (fixed `314dp` body, 3-level Day/Month/Year drill-down, multi-edition 4dp dot, shared `EditionChipsRow`), upgraded with Compose Foundation **`HorizontalPager`** for smooth touch-tracking swipe between months + `remember(yearMonth, dateIndex)` cell caching.
   - `LandscapeEpisodesDrawer.kt`: use dark theme tokens instead of hardcoded `Color.White` / `Color(0xEB101218)`.
   - `PlaybackSettingsSheet.kt`: reuse `SettingsSwitchRow` with whole-row `Modifier.toggleable` and consistent `"自动连播下一集"` label.
3. **Streamlined `feature/home/`, `feature/library/`, `feature/downloads/`, `feature/search/`, `feature/settings/`:**
   - `HomeViewModel.kt` (~220L): simplify 9 internal flows + 2 `AtomicLong` nonces into clean `StateFlow` pipelines; bound Spotlight concurrency cleanly and avoid redundant reloads when top-4 IDs didn't change; remove dead `ProgrammePosterGrid` wrapper; align `"已看完"` threshold to shared `WATCH_COMPLETION_RATIO = 0.95`.
   - `feature/library/`: `BookmarksScreen.kt` & `HistoryScreen.kt` share `MediaEntryCard`, `SwipeToDeleteBox`, `SctvConfirmDialog`, list `Modifier.animateItem()`, and uniform `>= 95%` `"已看完"` badge.
   - `DownloadsScreen.kt`: split into `DownloadsScreen.kt`, `ActiveDownloadCard.kt`, `CompletedDownloadCard.kt`; use `LiveTransferProgressStore` for smooth progress without Room thrashing; fix `redownload()` to fetch fresh stream URLs via `ProgrammeRepository`.
   - `feature/search/`: host `QuickJumpEngine`, `QuickJumpQueryParser`, `PinyinMatcher` (move `buildEntry` outside `synchronized(cacheLock)`), remove dead `onOverlayOpened()`, and rely on TTL-clean cache snapshots.
   - `feature/settings/`: use M3 `ListItem`, shared `PlaybackConstants.SUPPORTED_PLAYBACK_SPEEDS`, and `MediaStoreVideoPublisher.RELATIVE_DIRECTORY`.
   - Standardize `SharingStarted.WhileSubscribed(5_000L)` and `Channel.BUFFERED` for one-shot UI events across all ViewModels.

---

## 4. Verification Criteria

Every milestone and final state must pass:
- `./gradlew spotlessCheck` (0 formatting violations across `.kt` and `.kts`)
- `./gradlew detekt` (0 static analysis issues)
- `./gradlew testDebugUnitTest` (all JUnit 5 unit tests across `:core:model`, `:core:data`, `:core:media`, `:core:ui`, `:app`)
- `./gradlew lintDebug` (0 Android Lint errors)
- `./gradlew assembleDebug` (clean APK build)
