# Android Stack Refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refactor `android/` from 16 fragmented modules and oversized God classes into a clean 5-module architecture (`:core:model`, `:core:data`, `:core:media`, `:core:ui`, `:app`) with Spotless (ktlint) + Detekt 2.0 + Android Lint, OkHttp 5 + `kotlinx.serialization`, hardened Media3/Download engines, shared UI primitives, and a swipeable `HorizontalPager` calendar preserving the existing visual style.

**Architecture:** Consolidate all non-UI data access into `:core:data` (OkHttp 5 + Room v1 + DataStore + single MediaStore availability store + live transfer progress store), consolidate Media3 playback + WorkManager downloads into `:core:media`, expand `:core:ui` with shared business cards/dialogs/badges, and host the Nav3 app shell and all 6 cohesive feature packages inside `:app`.

**Tech Stack:** Gradle 9.8.2, AGP 9.5.3, Kotlin 2.5.0, Jetpack Compose BOM 2026.12.00 (Material 3 1.5.0), Navigation 3 1.2.2, Media3 1.11.2, Room 2.8.5, DataStore 1.3.0, WorkManager 2.12.0, Hilt 2.61, OkHttp 5.5.1, Coil 3.7.0, kotlinx.serialization 1.13.0, Spotless 8.12.0 + ktlint, Detekt 2.0, JUnit 5 + Turbine.

**Spec:** [docs/superpowers/specs/2026-12-26-android-refactor-design.md](../specs/2026-12-26-android-refactor-design.md)

## Global Constraints

- Minimum SDK `31`, compile/target SDK `37`, Java/Kotlin bytecode target `17` (AGP 9 built-in Kotlin; never apply `org.jetbrains.kotlin.android`).
- Preserve logical blank lines and detailed KDoc/inline comments across all Kotlin files.
- Never keep backwards-compatibility migrations for Room (`version = 1`, no `MIGRATION_1_2`, no schema JSONs), legacy Nav keys (`HistoryKey` top-level shim), or dead dependencies (Ktor, unused Adaptive/Nav3 artifacts).
- Keep `HistoricalCalendarSheet`'s visual style unchanged (fixed `314dp` height, Day/Month/Year 3-level drill-down, 4dp multi-edition dot, Monday-first grid) while adding `HorizontalPager` swipe between months.
- Group commits semantically by completed architectural milestone; never use `phase1`/`phase2`-style commit messages.
- Do not touch `packages/`, `web/`, or `flutter/`.

## Review Focus

1. **Standard-only upstream clip (`video = null`, `videoStandard = valid URL`):** Must parse as `playable = true` and resolve cleanly in both `MediaSourceResolver` and `SctvDownloadManager` (pinned in Task 3).
2. **Local-first resume in online Watch mode:** Starting playback from a downloaded clip and then receiving the full online edition must upgrade the coordinator queue so `hasNext`, auto-play-next, and quality switching work without restarting playback (pinned in Task 5 & Task 8).
3. **Concurrent cancel/retry and MediaStore cancel mid-copy:** Cancelling a task must atomically clear DB state in one transaction and interrupt an in-flight MediaStore copy loop before publishing `IS_PENDING = 0` (pinned in Task 6).
4. **Service binding timeout & `onTaskRemoved`:** Timed-out binding must reset `bindRequested` so subsequent playback succeeds, and service lifecycle must not leak a permanent `BIND_AUTO_CREATE` connection that blocks `stopSelf()` (pinned in Task 5).
5. **Gesture drag vs long-press 2x race & `HorizontalPager` calendar month bounds:** A slow drag must cancel the 450ms 2x hold timer rather than activating both simultaneously, and swiping at the earliest/latest archive month must stay bounded without out-of-range crashes (pinned in Task 5 & Task 8).

---

### Task 1: Configure Spotless (ktlint), Detekt 2.0, Android Lint, ProGuard & Clean Convention Plugins

**Files:**
- Modify: `android/gradle/libs.versions.toml`
- Modify: `android/build.gradle.kts`
- Modify: `android/build-logic/convention/build.gradle.kts`
- Modify: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidApplicationConventionPlugin.kt`
- Modify: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidLibraryConventionPlugin.kt`
- Modify: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidHiltConventionPlugin.kt`
- Create: `android/config/detekt/detekt.yml`
- Create: `android/config/lint/lint.xml`
- Create: `android/app/proguard-rules.pro`
- Delete: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidFeatureConventionPlugin.kt` (once `:feature:*` modules are folded in Task 7, or update cleanly)

**Interfaces:**
- Produces: Gradle tasks `./gradlew spotlessCheck`, `./gradlew spotlessApply`, `./gradlew detekt`, `./gradlew lintDebug`; centralized Hilt `kotlin-metadata-jvm` version alignment inside `AndroidHiltConventionPlugin`.

- [ ] **Step 1: Add Spotless (`8.12.0`) and Detekt (`dev.detekt` `2.0.0-alpha.8`) to `libs.versions.toml` and root `build.gradle.kts`, and remove unused Ktor / adaptive-layout / adaptive-navigation3 / redundant serialization-core entries**

  Configure Spotless for both `kotlin` (`**/*.kt`, excluding `**/build/**`) and `kotlinGradle` (`**/*.kts`, excluding `**/build/**`) using `ktlint()`, plus `dev.detekt` referencing `config/detekt/detekt.yml` with `buildUponDefaultConfig = true`.

- [ ] **Step 2: Create `android/config/detekt/detekt.yml`, `android/config/lint/lint.xml`, and `android/app/proguard-rules.pro`**

  Configure Compose-friendly Detekt rules (allow PascalCase `@Composable` function names, ignore `MagicNumber` in UI/Color/Test files, enable complexity/potential-bugs/coroutines rules), Android Lint config (`lintConfig = rootProject.file("config/lint/lint.xml")`, `abortOnError = true`), and valid ProGuard keep rules for `kotlinx.serialization`, Room, Hilt, OkHttp, and Media3.

- [ ] **Step 3: Move the Hilt `kotlin-metadata-jvm` resolution strategy into `AndroidHiltConventionPlugin.kt` and wire Android Lint in `AndroidApplicationConventionPlugin.kt` & `AndroidLibraryConventionPlugin.kt`**

- [ ] **Step 4: Verify Gradle configuration & toolchain**

  Run: `cd android && ./gradlew tasks --group=verification`
  Expected: `spotlessCheck`, `detekt`, `lintDebug` appear cleanly with Gradle configuration cache intact.

- [ ] **Step 5: Commit**

  ```bash
  git add android/gradle/libs.versions.toml android/build.gradle.kts android/build-logic android/config android/app/proguard-rules.pro
  git commit -m "chore(android): configure Spotless ktlint, Detekt 2.0, Android Lint, and ProGuard rules"
  ```

---

### Task 2: Purify `:core:model` (Remove Search Engine, Network Constants, `@Serializable`, and `STORAGE` Kind)

**Files:**
- Modify: `android/core/model/build.gradle.kts`
- Modify: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/ProgrammeModels.kt`
- Modify: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/ProgrammeFailure.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/PlaybackConstants.kt`
- Create: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/PlaybackConstantsTest.kt`
- Move (in Tasks 3 & 9): `UpstreamConstants.kt`, `EntityValidators.kt` → `:core:data`; `search/*` → `:app` (`feature/search/engine`)

**Interfaces:**
- Produces: Pure JVM `:core:model` exporting `Programme`, `BroadcastDate`, `ProgrammeContent`, `SavedVideoEntry`, `WatchHistoryEntry`, `DownloadQuality`, `DownloadStatus`, `DownloadTask`, `ThemeMode`, `UserPreferences`, `ProgrammeFailure` (5 kinds: `TIMEOUT`, `HTTP`, `BUSINESS`, `MALFORMED`, `NETWORK`), `BroadcastDateIndex`, `FilenameSanitizer`, and `PlaybackConstants` (`WATCH_COMPLETION_RATIO = 0.95`, `SUPPORTED_PLAYBACK_SPEEDS`, `formatPlaybackSpeed`, `isWatchCompleted`).

- [ ] **Step 1: Write unit tests in `PlaybackConstantsTest.kt`**

  Assert `isWatchCompleted(95_000L, 100_000L) == true`, `isWatchCompleted(94_999L, 100_000L) == false`, `isWatchCompleted(10_000L, 0L) == false`, and `formatPlaybackSpeed` outputs `"0.75x"`, `"1x"`, `"1.25x"`, `"1.5x"`, `"2x"`.

- [ ] **Step 2: Implement `PlaybackConstants.kt`, strip `@Serializable` from `ProgrammeModels.kt`, remove `ProgrammeFailureKind.STORAGE`, and remove `kotlin.serialization`, `kotlinx-serialization-core`, and `pinyin4j` from `core/model/build.gradle.kts`**

  **Note on green-at-every-commit order:** `UpstreamConstants`/`EntityValidators` move out in Task 3 and `search/*` (`pinyin4j`) moves out in Task 7/9 when `:feature:search` is folded into `:app`, so every commit stays compilable.

- [ ] **Step 3: Run `:core:model` tests & checks**

  Run: `cd android && ./gradlew :core:model:test :core:model:spotlessCheck :core:model:detekt`
  Expected: All `:core:model` unit tests, Spotless, and Detekt pass.

- [ ] **Step 4: Commit**

  ```bash
  git commit -m "refactor(android/model): purify core:model and centralize playback constants"
  ```

---

### Task 3: Consolidate `:core:data` (OkHttp 5 + `kotlinx.serialization`, Room v1, DataStore, Single MediaStore Availability & Live Transfer Progress)

**Files:**
- Modify: `android/settings.gradle.kts` (fold `:core:network`, `:core:database`, `:core:datastore` into `:core:data`)
- Modify: `android/core/data/build.gradle.kts`
- Create/Move into `android/core/data/src/main/kotlin/com/sctv/dl/core/data/`:
  - `di/DataModule.kt` (provides `@ApplicationScope`, `MonotonicClock`, `@BaseOkHttp`, `@MediaOkHttp`, Room v1 DB, DataStore, repositories)
  - `network/UpstreamConstants.kt`
  - `network/EntityValidators.kt`
  - `network/TrustedRefererInterceptor.kt`
  - `network/UpstreamDtos.kt` (`@Serializable` DTOs)
  - `network/UpstreamProgrammeDataSource.kt` (OkHttp 5 `executeAsync()` + bounded UTF-8 reader + `Json` decoding + `playable = videoUrl != null || standardVideoUrl != null`)
  - `database/SctvDatabase.kt` (`version = 1`, `exportSchema = false`, no `MIGRATION_1_2`)
  - `database/entity/{DownloadTaskEntity,SavedVideoEntity,WatchHistoryEntity}.kt`
  - `database/dao/{DownloadTaskDao,SavedVideoDao,WatchHistoryDao}.kt` (atomic `@Transaction` `cancelTaskAtomic`, `retryTaskAtomic`, `pauseAllActive`, `resumeAllPaused`, `enqueueIfEligible`)
  - `datastore/PreferencesStore.kt` (replaces redundant `SctvPreferencesDataSource` + `PreferencesRepository` 2-layer pass-through)
  - `cache/SingleflightTtlCache.kt` (uses `MonotonicClock`, `@ApplicationScope`, fixes unstarted-`LAZY`-`Deferred` cancellation race)
  - `media/MediaSourceResolver.kt`
  - `media/LocalDownloadAvailabilityStore.kt` (single shared MediaStore URI readability probe + `StateFlow<Map<String, Boolean>>`)
  - `media/LiveTransferProgressStore.kt` (in-memory `StateFlow<Map<String, TransferProgress>>` eliminating 500ms Room write amplification)
  - `repository/{ProgrammeRepository,DownloadRepository,SavedVideoRepository,WatchHistoryRepository}.kt`
- Delete: `android/core/network/`, `android/core/database/`, `android/core/datastore/` (including `schemas/1.json`, `2.json`)
- Tests in `android/core/data/src/test/`:
  - `network/UpstreamProgrammeDataSourceTest.kt` (MockWebServer + standard-only `videoStandard` `playable = true` test!)
  - `network/EntityValidatorsTest.kt`, `network/TrustedRefererInterceptorTest.kt`
  - `database/EntityMappingTest.kt` (no `MIGRATION_1_2` assertions)
  - `datastore/PreferencesStoreTest.kt`
  - `cache/SingleflightTtlCacheTest.kt` (monotonic clock + cancelled-initiator test)
  - `media/MediaSourceResolverTest.kt` (verifies `videoUrl = null` + `standardVideoUrl != null` resolves cleanly)
  - `media/LocalDownloadAvailabilityStoreTest.kt`
  - `repository/{ProgrammeRepositoryTest,SavedVideoRepositoryTest}.kt` (verifies expired TTL cache entries are dropped from `cachedSearchClips`)

**Interfaces:**
- Consumes: `:core:model`
- Produces: `@ApplicationScope`, `MonotonicClock`, `@BaseOkHttp`, `@MediaOkHttp`, `ProgrammeRepository`, `DownloadRepository`, `SavedVideoRepository`, `WatchHistoryRepository`, `PreferencesStore`, `MediaSourceResolver`, `LocalDownloadAvailabilityStore`, `LiveTransferProgressStore`, `DownloadTaskDao`, `UpstreamConstants`, `EntityValidators`.

- [ ] **Step 1: Move network, database, and datastore sources into `:core:data` and rewrite `UpstreamProgrammeDataSource` on OkHttp 5 `executeAsync()` + `kotlinx.serialization` DTOs**

  Ensure `UpstreamDtos` parses `{ rs, error?, data? }` strictly, preserves 19-digit string IDs, and sets `playable = videoUrl != null || standardVideoUrl != null`.

- [ ] **Step 2: Reset `SctvDatabase` to `version = 1`, delete `MIGRATION_1_2` & schema JSONs, add atomic `@Transaction` queries on `DownloadTaskDao`, and collapse `SctvPreferencesDataSource` + `PreferencesRepository` into `PreferencesStore`**

- [ ] **Step 3: Harden `SingleflightTtlCache` (monotonic clock + cancelled-initiator fix + TTL-aware `cachedSearchClips`) and implement `LocalDownloadAvailabilityStore` & `LiveTransferProgressStore`**

- [ ] **Step 4: Update remaining module `build.gradle.kts` imports referencing old `:core:{network,database,datastore}` to `:core:data` and delete the 3 absorbed module directories**

- [ ] **Step 5: Run `:core:data` unit tests, Spotless, and Detekt**

  Run: `cd android && ./gradlew :core:data:testDebugUnitTest :core:data:spotlessCheck :core:data:detekt`
  Expected: All unit tests (including standard-only playability, monotonic TTL, cancelled singleflight, and atomic DAO/availability store tests) pass with 0 formatting/Detekt issues.

- [ ] **Step 6: Commit**

  ```bash
  git commit -m "refactor(android/data): consolidate data layer on OkHttp 5, Room v1, and shared availability/progress stores"
  ```

---

### Task 4: Expand `:core:ui` (Clean Design System + Shared Business Components & Utilities)

**Files:**
- Rename/Consolidate `android/core/designsystem/` → `android/core/ui/`
- Modify: `android/settings.gradle.kts`, `android/core/ui/build.gradle.kts` (drop unused `coil-network-okhttp` & `kotlinx-coroutines-test`)
- Clean existing files:
  - `theme/SctvColors.kt` (remove unused `posterGradientColors`), `theme/SctvTheme.kt` (remove unused `elevatedCard`, `subtleSurface`)
  - `motion/SctvMotion.kt` (delegate to `MaterialTheme.motionScheme`)
  - `component/ShimmerBox.kt` (cache gradient brush via `drawWithCache`)
  - `component/PosterImage.kt` (remove duplicate per-request `.crossfade(true)`, remember shape)
- Create shared UI primitives & utils in `android/core/ui/src/main/kotlin/com/sctv/dl/core/ui/`:
  - `component/SctvCard.kt`
  - `component/SctvTopAppBar.kt`
  - `component/SctvConfirmDialog.kt`
  - `component/StatusBadge.kt` (including shared `DownloadStatus` presentation mapper)
  - `component/SwipeToDeleteBox.kt` (uses `rememberUpdatedState` + clean state reset)
  - `component/MediaEntryCard.kt` (16:9 `PosterImage` + M3 `LinearProgressIndicator` + 2-line title + metadata + badge/trailing slot)
  - `component/EditionChipsRow.kt` (`第 N 档` `FilterChip` bar)
  - `util/FormatUtils.kt` (bytes, speed, duration, delegating playback speed to `PlaybackConstants`)
  - `util/ShareUtils.kt` (`shareVideo`, `Context.findActivity()`)
- Tests: `android/core/ui/src/test/kotlin/com/sctv/dl/core/ui/util/FormatUtilsTest.kt`

**Interfaces:**
- Produces: All theme/motion tokens + `PosterImage`, `SectionHeader`, `ShimmerBox`, `StateMessageView`, `SctvCard`, `SctvTopAppBar`, `SctvConfirmDialog`, `StatusBadge`, `SwipeToDeleteBox`, `MediaEntryCard`, `EditionChipsRow`, `FormatUtils`, `ShareUtils`.

- [ ] **Step 1: Rename `:core:designsystem` to `:core:ui` in `settings.gradle.kts`, update references, clean dead tokens/dependencies, and optimize `ShimmerBox` & `PosterImage`**

- [ ] **Step 2: Implement `SctvCard`, `SctvTopAppBar`, `SctvConfirmDialog`, `StatusBadge`, `SwipeToDeleteBox`, `MediaEntryCard`, `EditionChipsRow`, `FormatUtils`, and `ShareUtils`**

- [ ] **Step 3: Run `:core:ui` tests, Spotless, and Detekt**

  Run: `cd android && ./gradlew :core:ui:testDebugUnitTest :core:ui:spotlessCheck :core:ui:detekt`
  Expected: All tests and checks pass.

- [ ] **Step 4: Commit**

  ```bash
  git commit -m "refactor(android/ui): expand core:ui with shared media cards, dialogs, badges, and share utils"
  ```

---

### Task 5: Consolidate `:core:media` — Part A (Modular Playback Stack, `ForwardingSimpleBasePlayer` & Split Player UI)

**Files:**
- Modify: `android/settings.gradle.kts` (create `:core:media` absorbing `:core:player` and `:core:download`)
- Create: `android/core/media/build.gradle.kts` + `android/core/media/src/main/AndroidManifest.xml`
- Create/Refactor in `android/core/media/src/main/kotlin/com/sctv/dl/core/media/player/`:
  - `PlaybackModels.kt` (remove stale `positionMs`/`bufferedPositionMs` from `ActivePlaybackState`)
  - `SctvSessionPlayer.kt` (~45L built on Media3 `ForwardingSimpleBasePlayer`, replacing 274L manual `Player.Listener` proxy)
  - `ExoPlayerEngine.kt` (isolated adapter + localized Chinese error mapper)
  - `PlaybackServiceConnection.kt` (fixes `BIND_AUTO_CREATE` leak on `onTaskRemoved` and resets `bindRequested` on bind timeout)
  - `SctvPlaybackService.kt` (~160L, breaks circular Hilt dependency with `PlaybackCoordinator`)
  - `PlaybackQueueManager.kt` (queue navigation + `upgradeQueueKeepingCurrent()` fixing local-first 1-item queue lock-in)
  - `WatchProgressTracker.kt` (auto-resume thresholding + periodic/pause persistence using `MonotonicClock`, no UI `persistDelayMs` leak)
  - `PlaybackCoordinator.kt` (~320L, generation-guarded callbacks + explicit quality-switch state transition fixing async `suppressPausePersist` race)
  - `ui/SctvVideoPlayer.kt` (~180L, always-attached `PlayerSurface`, explicit callbacks, Media3 Compose state primitives)
  - `ui/PlayerControlsOverlay.kt` (Portrait & Landscape controls)
  - `ui/PlayerSeekBar.kt` (live scrub time preview, real buffered progress bar, `widthIn(min = 42.dp)`, `mutableIntStateOf`)
  - `ui/PlayerGestureOverlay.kt` (single unified `pointerInput` cancelling hold-2x on drag, async brightness/volume reads, isolated HUD sub-composable avoiding 60–120Hz parent recomposition)
- Tests in `android/core/media/src/test/kotlin/com/sctv/dl/core/media/player/`:
  - `PlaybackCoordinatorTest.kt` (covers `upgradeQueueKeepingCurrent()`, stale generation guards on `onDurationKnown`/`onPlayerError`, quality switch without unintended pause persist)
  - `SctvSessionPlayerTest.kt` (verifies `ForwardingSimpleBasePlayer` next command + seek interception)
  - `PlaybackServiceConnectionTest.kt` (verifies timeout resets `bindRequested` and clean unbind)

**Interfaces:**
- Consumes: `:core:model`, `:core:data`, `:core:ui`
- Produces: `PlaybackCoordinator`, `ActivePlaybackState`, `PlaybackProgress`, `PlaybackQueueItem`, `SctvVideoPlayer`, `PlaybackEvents` (`Channel.BUFFERED` for one-shot `ResumedFrom` and `TransientMessage`).

- [ ] **Step 1: Write/update failing tests covering `upgradeQueueKeepingCurrent`, generation-guarded error/duration callbacks, `ForwardingSimpleBasePlayer`, and bind-timeout reset**

- [ ] **Step 2: Implement `SctvSessionPlayer`, `ExoPlayerEngine`, `PlaybackServiceConnection`, `SctvPlaybackService`, `PlaybackQueueManager`, `WatchProgressTracker`, and `PlaybackCoordinator`**

- [ ] **Step 3: Split `SctvVideoPlayer` into `SctvVideoPlayer.kt`, `PlayerControlsOverlay.kt`, `PlayerSeekBar.kt`, and single-gesture `PlayerGestureOverlay.kt`**

- [ ] **Step 4: Run playback unit tests, Spotless, and Detekt**

  Run: `cd android && ./gradlew :core:media:testDebugUnitTest :core:media:spotlessCheck :core:media:detekt`
  Expected: All playback tests pass.

- [ ] **Step 5: Commit**

  ```bash
  git commit -m "refactor(android/media): modularize Media3 playback stack and split player UI components"
  ```

---

### Task 6: Consolidate `:core:media` — Part B (Hardened Download Engine, OkHttp 5 `executeAsync`, Atomic State Transitions)

**Files:**
- Move/Refactor into `android/core/media/src/main/kotlin/com/sctv/dl/core/media/download/`:
  - `ResumableHttpDownloader.kt` (OkHttp 5 `executeAsync()`, `job.invokeOnCompletion` cancellation, `Accept-Encoding: identity` on Range, monotonic clock, localized Chinese errors, no redundant client rebuild)
  - `MediaStoreVideoPublisher.kt` (reuses `FilenameSanitizer.clampToUtf8Bytes`, `ensureActive()` inside copy loop, relies on Android 12+ `MediaProvider` auto-deduplication)
  - `SctvDownloadManager.kt` (uses atomic `@Transaction` DAO methods, adds `cancelAll()`, routes `redownload` via fresh `ProgrammeRepository.getContents()`)
  - `DownloadQueueWorker.kt` (guards `setForeground` against `ForegroundServiceStartNotAllowedException`, updates `LiveTransferProgressStore` at 500ms + persists Room every 3s, retries transient IO failures, fixes Wi-Fi constraint re-enqueue on waiting work)
  - `DownloadActionReceiver.kt` (`@ApplicationScope` + `withTimeout(8_000L)`, delegates `ACTION_CANCEL_ALL` to `SctvDownloadManager.cancelAll()`)
  - `DownloadNotifications.kt` (reuses shared byte/speed formatter, monotonic clock)
  - `di/MediaModule.kt`
- Delete: `android/core/player/`, `android/core/download/`
- Tests in `android/core/media/src/test/kotlin/com/sctv/dl/core/media/download/`:
  - `ResumableHttpDownloaderTest.kt`
  - `SctvDownloadManagerTest.kt` (covers `cancelAll()`, atomic transitions, fresh-URL `redownload()`, mid-copy cancellation)
  - `DownloadActionReceiverTest.kt`

**Interfaces:**
- Produces: `SctvDownloadManager` (including `cancelAll()`, `redownload(contentId)`), `DownloadQueueWorker`, `MediaStoreVideoPublisher.RELATIVE_DIRECTORY`.

- [ ] **Step 1: Add unit tests for `cancelAll()`, fresh-URL `redownload()`, localized download error messages, and cancellable copy loop**

- [ ] **Step 2: Refactor `ResumableHttpDownloader`, `MediaStoreVideoPublisher`, `SctvDownloadManager`, `DownloadQueueWorker`, `DownloadActionReceiver`, and `DownloadNotifications` inside `:core:media`**

- [ ] **Step 3: Delete old `:core:player` and `:core:download` directories and run `:core:media` test suite**

  Run: `cd android && ./gradlew :core:media:testDebugUnitTest :core:media:spotlessCheck :core:media:detekt`
  Expected: All playback + download unit tests pass with 0 Spotless/Detekt issues.

- [ ] **Step 4: Commit**

  ```bash
  git commit -m "refactor(android/media): harden download engine with OkHttp 5 executeAsync and atomic transactions"
  ```

---

### Task 7: Slim `MainActivity`, Rebuild Nav3 `SctvAppShell`, and Fold Features into `:app`

**Files:**
- Modify: `android/settings.gradle.kts` (final 5 modules: `:app`, `:core:model`, `:core:data`, `:core:media`, `:core:ui`)
- Delete: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidFeatureConventionPlugin.kt` and all 7 old `android/feature/*` module directories after moving their sources into `:app`
- Modify: `android/app/build.gradle.kts` (add `pinyin4j`, remove unused `adaptive-navigation3`, `kotlinx-serialization-core`, `androidx-hilt-compiler`)
- Modify: `android/app/src/main/kotlin/com/sctv/dl/SctvApplication.kt` (wire Coil to `@MediaOkHttp` so images receive `TrustedRefererInterceptor`!)
- Create:
  - `android/app/src/main/kotlin/com/sctv/dl/system/PipController.kt` (single owner of PiP params, signature deduplication, broadcast receiver, dismiss-to-pause — zero feature-type imports)
  - `android/app/src/main/kotlin/com/sctv/dl/system/SystemBarsController.kt` (single owner of `WindowInsetsControllerCompat` polarity, immersive fullscreen hide/show, and portrait-return orientation unlock)
- Refactor:
  - `android/app/src/main/kotlin/com/sctv/dl/MainActivity.kt` (~120L, delegates to `PipController` & `SystemBarsController`)
  - `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvNavKeys.kt` (drop dead `showTopLevelNav` and legacy `HistoryKey` top-level shim)
  - `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvAppShell.kt` (~280L, native Nav3 per-entry `transitionSpec`/`popTransitionSpec`, `BackStackAwareLifecycleNavEntryDecorator` eliminating `isVisible` ViewModel leaks, single-owner back-pause handling, no composition-body state mutation)
- Test: `android/app/src/test/kotlin/com/sctv/dl/navigation/SctvBackStackTest.kt`

**Interfaces:**
- Produces: Clean 5-module Gradle build; `PipController`, `SystemBarsController`, Nav3 shell hosting `feature/{home,watch,library,downloads,search,settings}`.

- [ ] **Step 1: Update `SctvApplication.kt` to wire Coil to `@MediaOkHttp` and implement `PipController.kt` & `SystemBarsController.kt`**

- [ ] **Step 2: Slim `MainActivity.kt`, clean `SctvNavKeys.kt`, and refactor `SctvAppShell.kt` onto Nav3 native transition metadata and lifecycle gating**

- [ ] **Step 3: Move the 7 feature packages into `:app/src/main/kotlin/com/sctv/dl/feature/` (with tests in `:app/src/test/`), remove old `:feature:*` Gradle modules and `AndroidFeatureConventionPlugin`**

- [ ] **Step 4: Run `:app` unit tests, Spotless, Detekt, and `assembleDebug`**

  Run: `cd android && ./gradlew :app:testDebugUnitTest :app:assembleDebug spotlessCheck detekt`
  Expected: 5-module build compiles cleanly and all existing tests pass.

- [ ] **Step 5: Commit**

  ```bash
  git commit -m "refactor(android/app): consolidate features into 5-module layout, extract PiP/insets controllers, and clean Nav3 shell"
  ```

---

### Task 8: Decompose `feature/watch` (Modular `WatchViewModel`, Split `WatchScreen`, Swipeable `HorizontalPager` Calendar)

**Files:**
- Refactor in `android/app/src/main/kotlin/com/sctv/dl/feature/watch/`:
  - `WatchViewModel.kt` (~420L: remove unused `watchHistoryRepository`/`preferencesRepository`, remove dead `selectCalendarDate`/`selectAllPlayable`, remove 80L `WatchPlaybackController` proxy, split `WatchUiState` so download progress updates don't recompose the whole screen, use `LocalDownloadAvailabilityStore` from `:core:data`, fix local-first resume via `upgradeQueueKeepingCurrent()`, move sheet/drawer booleans to screen-local state, use `SharingStarted.WhileSubscribed(5_000L)` and `Channel.BUFFERED`)
  - `WatchScreen.kt` (~300L: unify Compact & Expanded body via `currentWindowAdaptiveInfo()`, delegate immersive bars/PiP to `SystemBarsController`/`PipController`, remove 340ms `attachVideoSurface` delay, remove dead `isChangingConfigurations` guards, use shared `shareVideo`)
  - `components/EpisodeHeaderActions.kt`, `components/OfflineNoticeBanner.kt`, `components/BatchSelectionBar.kt` (extracted from `WatchScreen.kt`, using M3 `FilledTonalButton`/`AssistChip` and `:core:ui` `StatusBadge`)
  - `components/HistoricalCalendarSheet.kt` (~320L: keep exact visual design + 4dp multi-edition dot + fixed `314dp` height + shared `EditionChipsRow`, upgrade Day view with Compose Foundation **`HorizontalPager`** for smooth touch-tracking month swipe + `remember(yearMonth, dateIndex)` caching)
  - `components/DateNavigatorBar.kt` (reuse `EditionChipsRow`)
  - `components/EpisodesListSection.kt` (reuse `MediaEntryCard` & `StatusBadge`)
  - `components/LandscapeEpisodesDrawer.kt` (use dark theme surface tokens instead of hardcoded `Color.White` / `Color(0xEB101218)`)
  - `components/PlaybackSettingsSheet.kt` (reuse `PlaybackConstants.SUPPORTED_PLAYBACK_SPEEDS`, consistent `"自动连播下一集"` label, whole-row `Modifier.toggleable`)
- Test: `android/app/src/test/kotlin/com/sctv/dl/feature/watch/WatchViewModelTest.kt` (rewritten cleanly without dead `selectAllPlayable` or 17-method test proxy; pins local-first queue upgrade and `LocalDownloadAvailabilityStore` integration)

**Interfaces:**
- Consumes: `:core:ui` primitives, `LocalDownloadAvailabilityStore`, `PlaybackCoordinator`, `PipController`, `SystemBarsController`.

- [ ] **Step 1: Refactor `WatchViewModel.kt` and update `WatchViewModelTest.kt` (adding test proving local-first resume upgrades to full online queue)**

- [ ] **Step 2: Split `WatchScreen.kt` into focused sub-composables and unify Compact/Expanded layouts**

- [ ] **Step 3: Rewrite `HistoricalCalendarSheet.kt` with `HorizontalPager` swipeable months + `remember(yearMonth, dateIndex)` caching while preserving exact visual style, and update `DateNavigatorBar`, `EpisodesListSection`, `LandscapeEpisodesDrawer`, and `PlaybackSettingsSheet`**

- [ ] **Step 4: Run Watch tests, Spotless, Detekt, and `assembleDebug`**

  Run: `cd android && ./gradlew :app:testDebugUnitTest --tests "com.sctv.dl.feature.watch.*" spotlessCheck detekt :app:assembleDebug`
  Expected: All Watch tests and checks pass.

- [ ] **Step 5: Commit**

  ```bash
  git commit -m "refactor(android/watch): decompose WatchViewModel/WatchScreen and add HorizontalPager swipe calendar"
  ```

---

### Task 9: Refactor `feature/home`, `feature/library`, `feature/downloads`, `feature/search`, and `feature/settings` + Final Verification

**Files:**
- Refactor in `android/app/src/main/kotlin/com/sctv/dl/feature/`:
  - `home/HomeViewModel.kt` (simplify 9 flows + 2 `AtomicLong` nonces, drop `isVisible` hack, dedupe `orderProgrammesWithPins` with search, standardize `WhileSubscribed(5_000L)`)
  - `home/HomeScreen.kt`, `home/components/ContinueWatchingRow.kt` (use M3 `LinearProgressIndicator` + shared `isWatchCompleted(>=95%)`), `home/components/LatestSpotlightCarousel.kt`, `home/components/ProgrammePosterGrid.kt` (remove dead `ProgrammePosterGrid` composable)
  - `library/BookmarksViewModel.kt`, `library/BookmarksScreen.kt`, `library/HistoryViewModel.kt`, `library/HistoryScreen.kt`, `library/LibraryListScaffold.kt` (shared scaffold using `MediaEntryCard`, `SwipeToDeleteBox`, `SctvConfirmDialog`, `Modifier.animateItem()`, uniform `>= 95%` `"已看完"` badge, `Channel.BUFFERED` undo events)
  - `downloads/DownloadsViewModel.kt` (use shared `LocalDownloadAvailabilityStore` & `LiveTransferProgressStore`, fix `redownload()` to fetch fresh stream URLs via `ProgrammeRepository.getContents()`, `Channel.BUFFERED` events)
  - `downloads/DownloadsScreen.kt`, `downloads/components/ActiveDownloadCard.kt`, `downloads/components/CompletedDownloadCard.kt` (split 930L monolith, reuse `SctvCard`, `StatusBadge`, `SctvConfirmDialog`, `MediaEntryCard`, `shareVideo`)
  - `search/engine/{PinyinMatcher,QuickJumpEngine,QuickJumpQueryParser}.kt` (moved from `:core:model`; fix `PinyinMatcher.getOrBuildEntry` so `buildEntry` runs outside `synchronized(cacheLock)`; reuse `FormatUtils.formatDurationMs`)
  - `search/SearchViewModel.kt` (drop dead `onOverlayOpened()`, `WhileSubscribed(5_000L)`), `search/QuickJumpSearchView.kt`
  - `settings/SettingsViewModel.kt` (remove static `storageDirectoryLabel` field, reference `MediaStoreVideoPublisher.RELATIVE_DIRECTORY` & `PlaybackConstants.SUPPORTED_PLAYBACK_SPEEDS`), `settings/SettingsScreen.kt` (use M3 `ListItem` & `SctvTopAppBar`)
- Tests: update `HomeViewModelTest.kt`, `BookmarksViewModelTest.kt`, `HistoryViewModelTest.kt`, `DownloadsViewModelTest.kt`, `SearchViewModelTest.kt`, `SettingsViewModelTest.kt`, `PinyinMatcherTest.kt`, `QuickJumpEngineTest.kt`, `QuickJumpQueryParserTest.kt`.

- [ ] **Step 1: Refactor `feature/home` (simplified `HomeViewModel` + uniform `isWatchCompleted` + M3 `LinearProgressIndicator`)**

- [ ] **Step 2: Merge `bookmarks` & `history` under `feature/library` with shared `LibraryListScaffold` and `MediaEntryCard`**

- [ ] **Step 3: Split `DownloadsScreen` into modular card files and wire `DownloadsViewModel` to `LocalDownloadAvailabilityStore`, `LiveTransferProgressStore`, and fresh-URL `redownload()`**

- [ ] **Step 4: Move search engine into `feature/search/engine`, fix `PinyinMatcher` lock contention, remove dead `onOverlayOpened()`, and streamline `feature/settings` on M3 `ListItem`**

- [ ] **Step 5: Run complete Android verification suite**

  Run: `cd android && ./gradlew spotlessCheck detekt testDebugUnitTest lintDebug assembleDebug`
  Expected: 0 formatting errors, 0 Detekt issues, 0 Lint errors, 100% unit tests passing across all 5 modules, and `assembleDebug` succeeding cleanly.

- [ ] **Step 6: Commit**

  ```bash
  git commit -m "refactor(android/features): unify library/downloads/home/search/settings on shared UI and stores"
  ```
