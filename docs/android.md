# Native Android Architecture (`android/`)

The native Android client is a **standalone, direct-to-upstream application** (no dependency on `packages/server`) connecting directly to `https://gw.scgchc.com` and SCTV media CDNs. It targets Android 12+ (`minSdk = 31`) using Jetpack Compose, Material 3 Expressive, Navigation 3, and Media3.

---

## 1. Tech Stack & 5-Module Topology

- **Build & Language**: Gradle 9 + Version Catalog (`gradle/libs.versions.toml`) + `build-logic` convention plugins, AGP `9.5.3` (built-in Kotlin; no `kotlin-android` plugin), Kotlin `2.5.0`, KSP `2.3.16`.
- **SDK Targets**: `minSdk = 31` (Android 12+), `compileSdk = 37`, `targetSdk = 37`, application ID `com.sctv.dl`.
- **Core Libraries**: Jetpack Compose (Material 3 Expressive + Adaptive), Navigation 3 `1.2.2`, Media3 `1.11.2`, OkHttp `5.5.1`, `kotlinx.serialization` `1.13.0`, Room `2.8.5`, DataStore `1.3.0`, WorkManager `2.12.0`, Hilt `2.61`, Coil `3.7.0`, `pinyin4j`.
- **Quality Gates**: Spotless `8.12.0` (ktlint official code style), Detekt `2.0` (`config/detekt/detekt.yml`), Android Lint (`config/lint/lint.xml`, `abortOnError = true`), JUnit 5 + Turbine.

### Module Layout & Acyclic Dependency Graph (DAG)
```text
android/
├── build-logic/convention/        # Shared plugins (app / library / compose / hilt / room / jvm / spotless / detekt)
├── config/                        # detekt/detekt.yml and lint/lint.xml
├── core/
│   ├── model/                     # Pure JVM domain models, PlaybackConstants, BroadcastDateIndex, FilenameSanitizer, ProgrammeFailure
│   ├── data/                      # Hilt + Room v1 + DataStore + OkHttp 5 + kotlinx.serialization + TTL cache & local availability store
│   ├── media/                     # Hilt + Compose + Media3 playback engine/service + WorkManager resumable downloader & MediaStore publisher
│   └── ui/                        # Material 3 theme, MotionScheme, Coil PosterImage, shared cross-feature UI components
└── app/                           # MainActivity, SctvApplication, Navigation 3 shell, and all feature/ packages
    └── src/main/kotlin/com/sctv/dl/
        ├── MainActivity.kt
        ├── SctvApplication.kt
        ├── navigation/            # SctvNavKeys, SctvAppShell (Nav3 native transitions & lifecycle decorators)
        ├── system/                # PipController, SystemBarsController
        └── feature/               # home / watch / library / downloads / search / settings
```

```text
:core:model (pure JVM; zero Android / serialization / pinyin4j dependencies)
   ↑
   ├── :core:data   (:core:model)
   ├── :core:ui     (:core:model)
   └── :core:media  (:core:model, :core:data, :core:ui)
          ↑
          └── :app  (:core:model, :core:data, :core:media, :core:ui)
```

---

## 2. Data & Networking Layer (`:core:data`)

- **Unified OkHttp backbone**: Single shared connection pool across the entire app, split into two Hilt qualifiers:
  - `@BaseOkHttp`: Used for metadata `GET` calls via OkHttp 5 native coroutines (`call.executeAsync()`) with a bounded 2 MiB UTF-8 reader and internal `kotlinx.serialization` DTO parsing.
  - `@MediaOkHttp`: Attaches `TrustedRefererInterceptor` and is shared across **Media3 ExoPlayer**, **Coil 3 cover image loading**, and the **resumable HTTP downloader**, injecting `Referer: https://kscgc.scgchc.com/` strictly for allowlisted hosts.
- **Monotonic clock & concurrency-safe cache**: Hilt provides `@ApplicationScope` and `MonotonicClock` (`SystemClock.elapsedRealtime()`). `SingleflightTtlCache` tracks TTL against the monotonic clock (immune to wall-clock adjustments) and prunes expired `cachedSearchClips`.
- **Atomic Room v1 transactions**: `SctvDatabase` maintains a clean v1 schema. `DownloadTaskDao` exposes single-item and batch `@Transaction` queries (`enqueueIfEligible`, `cancelTaskAtomic`, `retryTaskAtomic`, `pauseAllActive`, `resumeAllPaused`) to eliminate check-then-upsert races and N-query loops.
- **Decoupled local state stores**:
  - `LocalDownloadAvailabilityStore`: Thread-safe verification and caching of `MediaStore` URI readability shared by Watch and Downloads.
  - `LiveTransferProgressStore`: Publishes live downloaded bytes and transfer speed in memory every 500ms while Room persists only on state transitions or every 3 seconds, avoiding high-frequency SQLite write amplification.

---

## 3. Playback & Download Engine (`:core:media`)

### 3.1 Media3 Playback Architecture
- **`SctvPlaybackService` + `PlaybackServiceConnection`**: Background audio and system media session service with bounded lifecycle binding to prevent `BIND_AUTO_CREATE` leaks and startup deadlocks.
- **`SctvSessionPlayer`**: Built on Media3 `1.11.2` `ForwardingSimpleBasePlayer` to cleanly override next-item and seek commands.
- **Clear responsibility split**:
  - `PlaybackCoordinator`: Guards async callbacks with a monotonic `playbackGeneration` counter and coordinates source resolution, queue upgrades, quality selection (original vs. standard), playback speed, and auto-advance.
  - `PlaybackQueueManager`: Manages queue state and playable-item skipping, including seamless queue upgrade after local-first startup (`upgradeQueueKeepingCurrent`).
  - `WatchProgressTracker`: Enforces the `5s..95%` resume window, 5-second throttled persistence, and immediate flush on pause/exit.
- **Decomposed Compose player UI**: Split into `SctvVideoPlayer`, `PlayerControlsOverlay`, `PlayerSeekBar` (buffered range, non-wrapping `H:MM:SS` timestamps, live scrub preview), and `PlayerGestureOverlay` (single `.pointerInput` preventing 2x long-press vs. drag races, async brightness/volume reads, and isolated HUD recomposition).

### 3.2 Background Resumable Downloads & MediaStore Publishing
- **`ResumableHttpDownloader`**: Uses OkHttp 5 `executeAsync()` with `Accept-Encoding: identity` and HTTP `Range`/`If-Range` resumption, cancels underlying calls immediately via `Job.invokeOnCompletion`, and maps failures to user-facing messages.
- **`DownloadQueueWorker`**: `FOREGROUND_SERVICE_DATA_SYNC` coroutine worker guarding against Android 12+ `ForegroundServiceStartNotAllowedException`, supporting transient I/O retries and live "Wi-Fi only" constraint updates.
- **`MediaStoreVideoPublisher`**: Cooperative cancellation inside its 64 KB copy loop, publishing completed MP4s atomically to `Movies/SCTV/` (zero storage permission prompts on Android 12+, immediately visible in Gallery and Files).

---

## 4. App Shell & Features (`:app` + `:core:ui`)

- **Thin `MainActivity` + dedicated system controllers**:
  - `PipController`: Single owner for Android 12+ auto-PiP (`setAutoEnterEnabled` / `setSeamlessResizeEnabled`), PiP broadcast action controls, and pause-on-dismiss handling.
  - `SystemBarsController`: Manages edge-to-edge bar icon contrast, fullscreen immersive mode, and orientation restoration on fullscreen exit.
- **Navigation 3 shell (`SctvAppShell`)**: Bottom `NavigationBar` on phones and `NavigationRail` on tablets/foldables, wired with Nav3 per-route transition metadata and `BackStackAwareLifecycleNavEntryDecorator`.
- **Feature screens**:
  - **Home**: Material 3 search bar, latest-broadcast spotlight carousel (pinned programmes first with automatic backfill), horizontal continue-watching shelf (linking to full history), and adaptive-column programme grid.
  - **Watch**: Sticky 16:9 video player (controls contained inside the player surface; three equal-width download/bookmark/share actions below), batch download mode, automatic two-pane tablet layout, and **`HistoricalCalendarSheet`** — a fixed-height 3-level drill-down picker (day / month / year) using Compose Foundation **`HorizontalPager`** for smooth horizontal month swiping in day view.
  - **Library**: `BookmarksScreen` and `HistoryScreen` sharing `:core:ui`'s `MediaEntryCard`, `SwipeToDeleteBox`, and `SctvConfirmDialog`.
  - **Downloads**: Split into `DownloadsScreen`, `ActiveDownloadCard`, and `CompletedDownloadCard` with pause/resume all, local-first playback, system share, re-download with fresh URL resolution, and external-deletion fallback notices.
  - **Search / Settings**: Client-side Quick Jump (`pinyin4j` + date parser) and grouped preferences (theme, Android 12+ Material You dynamic color, default speed, autoplay/auto-advance, default download quality, Wi-Fi-only downloads, cache clearing).

---

## 5. Build & Verification Commands

```bash
cd android

# Formatting & static analysis
./gradlew spotlessApply      # Format .kt / .kts files
./gradlew spotlessCheck      # Verify formatting
./gradlew detekt             # Detekt static analysis
./gradlew lintDebug          # Android Lint

# Unit tests & APK build
./gradlew testDebugUnitTest  # JUnit 5 tests across all modules
./gradlew assembleDebug      # Build Debug APK
```
