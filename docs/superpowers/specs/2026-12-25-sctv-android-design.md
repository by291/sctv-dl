# SCTV Programme Browser, Player & Downloader — Native Android App Design

- **Date:** 2026-12-25
- **Status:** Approved
- **Scope:** Full project (standalone, direct-connect native Android application under `android/` using modern multi-module Jetpack Compose architecture)

---

## 1. Intent & Why

Build a professional, cutting-edge native Android client for Sichuan Radio and Television (SCTV) programmes under `android/` (parallel to `web/` and `packages/` in the `sctv-dl` repository).

Unlike the web client—which requires `packages/server` strictly to bypass browser CORS and inject the CDN `Referer` header—the Android client connects **directly to SCTV's upstream metadata API and video CDNs** with zero backend dependency. Capability-wise it aligns with the current web client (programme gallery, latest spotlight carousel, 10-year historical archive navigation with multi-edition support, smooth playback with resume, single & batch downloads, Quick Jump pinyin/date search, watch history, and light/dark theming), while **rethinking every screen and interaction around native Android ergonomics and Material 3 Expressive patterns** rather than porting desktop web layouts.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Standalone direct-connect architecture:** Talk directly to `https://gw.scgchc.com` and SCTV media CDNs (`scgchc.com` / `sctv-tf.com`), injecting `Referer: https://kscgc.scgchc.com/` strictly for trusted hosts and preserving all safety invariants verified on Web.
2. **Native Android consumer media experience (Phone-first + Tablet/Foldable adaptive):**
   - Adaptive 3-tab shell (`首页`, `下载`, `历史`) morphing automatically from bottom `NavigationBar` on phones to `NavigationRail` on tablets/foldables, paired with a top Material 3 `SearchBar` → full-screen `SearchView`.
   - Sticky 16:9 Edge-to-Edge video playback with all playback controls kept **inside the player** (minimal overlay in portrait; full direct controls + brightness/volume/seek/double-tap/2x-hold gestures in landscape fullscreen), leaving the area below the player uncluttered.
   - Native `ModalBottomSheet` for 10-year historical date selection + multi-edition switching, and long-press / toolbar contextual multi-select for batch downloads.
   - Smooth Android 12+ auto-PiP (`PictureInPictureParams`), background audio playback via `MediaSessionService`, and Predictive Back navigation.
3. **First-class download manager & offline playback (Scheme A):**
   - Resumable foreground downloads (HTTP `Range` + `If-Range`) supporting 500 MB+ full episodes, pause/resume/cancel/retry, batch queueing, and live progress notifications.
   - Atomic export to public `Movies/SCTV/` via `MediaStore` (visible immediately in system Gallery/Files with zero storage permission prompts on Android 12+) plus direct in-app offline playback and system sharing.
4. **Modern 2026 Android engineering standard:**
   - Multi-module architecture (`build-logic` Convention Plugins + `core:*` + `feature:*` + `app`) with compile-time boundary enforcement, pure-JVM domain logic (`core:model`) for millisecond unit tests, and cutting-edge official Jetpack libraries (AGP 9.x, Kotlin 2.2+, Compose + Material 3 Expressive + Adaptive, Navigation 3, Media3 Compose, Ktor Client sharing a single `OkHttpClient`, Room + KSP, DataStore, WorkManager, Hilt + KSP, Coil 3).

### Non-Goals
- No dependency on `packages/server`, no user accounts, no cloud sync across devices, and no server-side search indexing.
- No Android TV / Wear OS / Automotive UI targets in this phase (phone + tablet/foldable only).
- No video transcoding, format remuxing, or command-line script export (`aria2c`/`curl` exporters are desktop-web artifacts and unnecessary when the app has a native download manager).
- No comments, danmaku, or social features (upstream `allowComment` is ignored).

### Anti-Goals
- **No Web-layout porting:** Do not put desktop `⌘K` dialogs, hover-only controls, persistent sidebars on phones, or playback controls (`原画`/`倍速`) / `搜本期` / `已置顶` clutter below the mobile video player.
- **No open/unsafe networking:** Never inject `Referer` to untrusted hosts, never follow 3xx redirects on metadata or media fetches, never enable global cleartext HTTP traffic, and never buffer unbounded metadata or 500 MB+ videos in memory.
- **No duplicated HTTP stacks:** Do not maintain separate disconnected network pools for metadata, images, video streaming, and downloads—share one configured `OkHttpClient` foundation.
- **No silent corruption:** Expired legacy 2017 resources (404), malformed rows, and externally deleted downloaded files must surface clear, recoverable UI states.

---

## 3. Verified Upstream & Android Platform Constraints

### 3.1 Upstream API & Media Constraints (Inherited from Live Verification)
1. **Metadata API (`https://gw.scgchc.com`, HTTPS, no auth):**
   - `GET /app/v1/programs?page=0&size=100` → `{ rs, error?, data: { records: [{ id, name, cover?, allowComment? }], total, size, current, pages } }` (~40 programmes, ~5.5 KB).
   - `GET /app/v1/programs/{programmeId}/dates/list` → `{ rs, error?, data: [{ id, date }] }` (descending, up to 3,500+ entries, ~133 KB). **Duplicate calendar dates exist** (e.g. `2021-06-08` has distinct `id`s `"10790"` and `"10789"` representing multiple editions).
   - `GET /app/v1/programs/{programmeId}/dates/{dateId}/contents/list` → `{ rs, error?, data: [{ id, title, cover?, video?, videoStandard?, pubTime? }] }` (~11–13 items, ~4.7 KB; `pubTime` formatted `"YYYY-MM-DD HH:mm:ss"`; optional `videoStandard` SD MP4 URL).
   - All `id` fields (including 19-digit Snowflake IDs) are JSON strings and must remain `String` across all models, Room schemas, and Nav3 keys.
   - Envelope rule: `rs == 200` with present `data` is success; `rs != 200` is a business error; invalid shapes throw malformed error.
2. **Media CDN & Legacy Cleartext Handling:**
   - Trusted root domains: `scgchc.com` (and `*.scgchc.com`) and `sctv-tf.com` (and `*.sctv-tf.com`), standard ports only (80/443), no embedded credentials, no IP literals.
   - `fscgc.scgchc.com` rejects requests without `Referer: https://kscgc.scgchc.com/` (`HTTP 403`) and supports `Accept-Ranges: bytes` when the header is present.
   - Legacy 2017 archive URLs use `http://h264.sctv-tf.com/...`. Android `network_security_config.xml` must keep `base-config cleartextTrafficPermitted="false"` globally and allowlist cleartext **strictly** for `sctv-tf.com` (`includeSubdomains="true"`).
   - Relative cover paths (e.g. `/sctv/...`) resolve against `https://kscgc.scgchc.com`. Legacy 404 covers fall back to deterministic studio-gradient posters.
   - Full episodes regularly exceed **500 MB**; titles often exceed 100 Chinese characters with full-width spaces (`\u3000`), requiring UTF-8 180-byte code-point-safe filename sanitization.

### 3.2 Android Platform & Environment Constraints
- **SDK Baseline (User Decided):**
  - `minSdk = 31` (Android 12+): grants native `MediaStore` scoped storage (`Movies/SCTV` with zero storage permissions), native `SplashScreen`, native Material You `dynamicColorScheme`, and native `PictureInPictureParams.Builder.setAutoEnterEnabled(true)` / `setSeamlessResizeEnabled(true)`.
  - `compileSdk = 37`, `targetSdk = 37` (local machine verified with `platforms/android-37.1`, `build-tools/37.0.0`, Temurin JDK 17/21/25, and `android` CLI installed).
- **Manifest Permissions & Foreground Services:**
  - `INTERNET`, `ACCESS_NETWORK_STATE`
  - `POST_NOTIFICATIONS` (requested contextually on Android 13+ when starting the first download, degrading gracefully if denied)
  - `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC` (WorkManager resumable download worker)
  - `FOREGROUND_SERVICE_MEDIA_PLAYBACK` (Media3 `MediaSessionService`)
- **Edge-to-Edge & Predictive Back:**
  - `enableEdgeToEdge()` enabled unconditionally; `android:enableOnBackInvokedCallback="true"` configured for smooth Predictive Back gestures with Navigation 3.

---

## 4. Approaches Considered & Selected

Three architectural approaches were evaluated:

| Approach | Shape | Strengths | Trade-offs |
|---|---|---|---|
| **Approach 1 (Selected)** | **Official 2026 Multi-Module Standard (Now in Android paradigm):** `build-logic` Convention Plugins + `core:*` + `feature:*` + `app`; AGP 9.x, Compose + Material 3 Expressive + Adaptive, Navigation 3, Media3 Compose, Ktor Client (shared `OkHttpClient`), Room (KSP), DataStore, WorkManager, Hilt (KSP), Coil 3 | Compile-time isolation mirroring the TypeScript repo's clean boundaries; pure-JVM `core:model` enables instant unit tests; first-class alignment with Jetpack 2026 libraries and Android Studio tooling | Slightly more initial Gradle / `build-logic` scaffolding than a 3-module app |
| Approach 2 | Bleeding-Edge Compiler-Plugin Stack: Zac Sweers' Metro DI + KMP-ready `core` modules + Nav3 / Circuit | Fastest DI compilation (no KSP DI round) and future iOS/Desktop sharing potential | Less turnkey integration with Jetpack WorkManager / Media3 / Android Studio; higher toolchain churn risk under AGP 9 |
| Approach 3 | Lean 3-Module App (`core-domain`, `core-data`, `app`) with the same Jetpack 2026 libraries | Fastest initial setup and minimal Gradle boilerplate | Relies on package discipline rather than compile-time feature isolation |

**User decisions locked in:**
- **Approach 1** (multi-module Now in Android 2026 paradigm) placed under `android/` at the repository root.
- **Ktor Client (`ktor-client-okhttp`)** sharing one unified `OkHttpClient` with Media3, Coil 3, and the resumable download engine.
- **`minSdk = 31` (Android 12+)**, completely standalone direct connection (no `packages/server`).
- **Scheme A downloads:** In-app resumable download manager + `MediaStore` export to `Movies/SCTV/` + in-app offline playback.
- **Native Android UX:** 3-Tab shell (`首页`, `下载`, `历史`) + top M3 `SearchBar`; all playback controls inside the player (minimal portrait overlay, full landscape overlay + gestures); below-player action bar stripped down to content actions (`下载视频`, `分享` — no `搜本期`, no `已置顶`).

---

## 5. Repository & Multi-Module Layout (`android/`)

```text
android/
├── build.gradle.kts                      # Root plugin declarations (apply false)
├── settings.gradle.kts                   # Module includes + pluginManagement + dependencyResolutionManagement
├── gradle/
│   ├── libs.versions.toml                # Centralized Version Catalog
│   └── wrapper/                          # Gradle 9 wrapper
├── build-logic/
│   └── convention/                       # Convention plugins: android.application, android.library,
│                                         # android.feature, android.compose, android.hilt, android.room, jvm.library
├── app/                                  # Application entry, MainActivity (Edge-to-Edge, PiP), NavigationSuiteScaffold,
│                                         # Navigation 3 NavDisplay assembly, Hilt root, network_security_config.xml
├── core/
│   ├── model/                            # Pure JVM Kotlin: domain models, ProgrammeFailure, validators,
│   │                                     # UTF-8 180B filename sanitizer, date index, Quick Jump query/pinyin engine
│   ├── network/                          # Shared OkHttpClient, Ktor Client (OkHttp engine), DTOs, UpstreamProgrammeDataSource
│   ├── database/                         # Room + KSP: watch_history, download_tasks DAOs & entities
│   ├── datastore/                        # Preferences DataStore: theme, dynamic color, pinned IDs, playback & download prefs
│   ├── data/                             # Repositories, singleflight TTL memory cache, local/remote playback resolver
│   ├── download/                         # WorkManager foreground DATA_SYNC Range downloader + MediaStore exporter
│   ├── player/                           # Media3 ExoPlayer, MediaSessionService, Referer OkHttpDataSource, Compose gesture player
│   └── designsystem/                     # Material 3 Expressive theme (SCTV Crimson + Dynamic Color), Coil 3 PosterImage, tokens
└── feature/
    ├── home/                             # Latest spotlight carousel, Continue Watching shelf, Programme poster grid + pinning
    ├── watch/                            # Portrait/Landscape/Tablet watch workspace, DateNavigator, 10-year calendar sheet, batch select
    ├── search/                           # Full-screen M3 SearchView powered by core:model Quick Jump engine
    ├── downloads/                        # Active queue + Completed offline library + offline playback / share / delete
    ├── history/                          # Watch history list (100 max), swipe-to-delete + undo, clear all
    └── settings/                         # Bottom sheet / screen for theme, dynamic color, playback & download preferences
```

### Strict Unidirectional Dependency Rules
- `core:model` → **pure JVM Kotlin library** (stdlib + `kotlinx-serialization-core` / pure-JVM pinyin helper only; **zero Android SDK imports**).
- `core:network`, `core:database`, `core:datastore` → depend only on `core:model`.
- `core:data` → orchestrates `core:model`, `core:network`, `core:database`, `core:datastore`.
- `core:download` → depends on `core:model`, `core:network` (shared `OkHttpClient`), `core:database`, `core:datastore`.
- `core:player` → depends on `core:model`, `core:network` (shared `OkHttpClient`), `core:data` (for watch-progress recording, playback preferences, and local-first URI resolution inside `SctvPlaybackService`), and `core:designsystem`.
- `feature:*` → depend on `core:model`, `core:data`, `core:designsystem` (plus `core:download` / `core:player` only where needed, e.g. `feature:watch` and `feature:downloads`). **Features never depend on other features**; cross-feature navigation is wired exclusively in `app` via Nav3 `NavKey`s.

---

## 6. Core Domain, Network & Caching Layer

### 6.1 Domain Models & Invariants (`core:model`)
- `Programme(id: String, name: String, coverUrl: String?)`
- `BroadcastDate(id: String, date: String)` (`YYYY-MM-DD`, upstream descending order; duplicate dates preserved)
- `ProgrammeContent(id: String, title: String, coverUrl: String?, videoUrl: String?, standardVideoUrl: String?, pubTime: String?, playable: Boolean)`
- `ProgrammeFailure`: sealed hierarchy / typed `kind` (`Timeout`, `Http(status)`, `Business`, `Malformed`, `Network`, `Storage`) carrying localized user-facing messages.
- **Validators & Sanitizers (exact parity with `packages/core`):**
  - `validateEntityId`: `^[A-Za-z0-9_-]{1,64}$`.
  - `isTrustedMediaUrl`: `http`/`https` only, no userinfo (`@`), no backslashes, no non-default ports, no IPv4/IPv6 literals, host equals or is subdomain of `scgchc.com` or `sctv-tf.com`.
  - `normalizeCoverUrl`: root-relative `/...` (excluding `//` and `/\`) resolves against `https://kscgc.scgchc.com`; invalid/empty returns `null`.
  - `sanitizeVideoFilename(title, date)`: collapses `\u3000` & spaces, strips illegal/control chars & unpaired surrogates, trims edge dots/spaces, falls back to `video`, clamps total filename (including `<date>_` and `.mp4`) to **≤ 180 UTF-8 bytes** on Unicode code-point boundaries.
  - Per-item degradation in `contents/list`: invalid/untrusted `video` degrades only that clip to `videoUrl = null, playable = false` rather than failing the whole day.
- **Date Index & Closest-Date Fallback (`BroadcastDateIndex`):**
  - Groups duplicate `date` entries into ordered editions (`第 1 档`, `第 2 档`, ...), tracks `availableDates: Set<LocalDate>`, `minDate`, `maxDate`, prev/next broadcast day navigation, and `findClosestBroadcastDate(targetDate)` (exact match → nearest earlier broadcast date → earliest available date).

### 6.2 Unified Network Stack (`core:network`)
- **Single Shared `OkHttpClient`:**
  - Base client with `connectTimeout = 15s`, `readTimeout = 20s`, `followRedirects = false`, `followSslRedirects = false`.
  - Derived lightweight `.newBuilder()` variants sharing the exact same `ConnectionPool` & `Dispatcher`:
    1. **Metadata Ktor Client (`ktor-client-okhttp`)**: `Accept: application/json`, `followRedirects = false`, strict **2 MiB streaming body cap** (checks `Content-Length` upfront and reads `ByteReadChannel` chunk-by-chunk up to `2 * 1024 * 1024 + 1` bytes, aborting immediately with `Malformed` if exceeded before UTF-8/JSON decoding).
    2. **Media / Download OkHttpClient**: `readTimeout = 30s`, `followRedirects = false`, and an application `Interceptor` that injects `Referer: https://kscgc.scgchc.com/` **if and only if** `isTrustedMediaUrl(request.url.toString())` is true.
    3. **Coil 3 ImageLoader**: shares the base `OkHttpClient` with disk & memory caches for 16:9 covers.

### 6.3 Caching & Repositories (`core:data`)
- Bounded in-memory **TTL + Singleflight coalescing cache** inside `ProgrammeRepository`:
  - `programmes`: 5 min TTL
  - `dates(programmeId)`: 2 min TTL
  - `contents(programmeId, dateId)`: 1 min TTL
  - Pull-to-refresh / explicit reload passes `forceRefresh = true` to bypass cache.
- Also exposes a reactive snapshot of already-loaded `contents` from the in-memory cache so Quick Jump search can index `最新播出` clips with **zero extra network calls**.
- `PreferencesRepository` (`core:datastore`): stores `themeMode` (`SYSTEM` / `LIGHT` / `DARK`), `useDynamicColor` (`false` by default to preserve SCTV Crimson), `pinnedProgrammeIds` (ordered list), `defaultPlaybackSpeed` (`1.0f`), `autoPlayNext` (`true`), `defaultDownloadQuality` (`ORIGINAL` / `STANDARD`, defaulting to `ORIGINAL`), `wifiOnlyDownloads` (`false`).

---

## 7. Download Engine & Offline Playback (`core:download` + `core:database`)

### 7.1 Room Persistence (`download_tasks` table)
Each download task tracks:
- `contentId` (PK, Snowflake String ID — prevents duplicate active/completed downloads of the same clip)
- `programmeId`, `programmeName`, `dateId`, `broadcastDate`, `title`, `coverUrl`
- `sourceUrl` (validated trusted MP4 URL), `qualityLabel` (`原画` / `标清`), `sanitizedFilename`
- `status`: `QUEUED`, `DOWNLOADING`, `PAUSED`, `COMPLETED`, `FAILED`, `CANCELED`
- `downloadedBytes`, `totalBytes` (`-1L` if unknown), `speedBytesPerSec` (transient/in-memory or smoothed)
- `eTag`, `lastModified` (for safe `If-Range` validation during resume)
- `stagingPath` (app-private `filesDir/downloads/<contentId>.part`)
- `mediaStoreUri` (`content://media/external/video/media/...` populated once committed)
- `errorMessage`, `createdAt`, `updatedAt`

### 7.2 Resumable Transfer & Atomic `MediaStore` Export
1. **Queue orchestration & quality selection:**
   - `download_tasks` keeps `contentId` as a single primary key (one managed offline file per clip).
   - Tapping `下载视频` or batch `加入下载队列 (N)` starts immediately without blocking dialogs, resolving the target URL from `PreferencesRepository.defaultDownloadQuality` (`原画优先` default, or `标清优先` falling back to `原画` when `standardVideoUrl == null`).
   - Enqueueing inserts/updates `QUEUED` rows in Room and triggers a unique `WorkManager` `DownloadQueueWorker` enforcing **max 2 concurrent downloads** while observing `wifiOnlyDownloads` via `NetworkType.UNMETERED` when enabled.
   - To replace a completed clip with the other quality, the user can delete the task in `下载` and re-download under the updated preference.
2. **Foreground execution:** Runs as a `CoroutineWorker` with `ForegroundInfo` (`FOREGROUND_SERVICE_TYPE_DATA_SYNC`), posting an ongoing notification with aggregate/active progress, transfer speed, and quick `暂停` / `取消` actions.
3. **HTTP `Range` resumable download:**
   - Streams bytes directly to `filesDir/downloads/<contentId>.part` using a 64 KiB buffer (zero whole-file memory buffering).
   - When resuming a non-empty `.part` file, sends `Range: bytes=<existingLength>-` (plus `If-Range` if `eTag`/`lastModified` is recorded):
     - `206 Partial Content` → appends from offset.
     - `200 OK` (server ignored range or file changed) → truncates `.part` and writes from byte 0.
     - `416 Range Not Satisfiable` → resets `.part` and retries once cleanly from 0.
     - `3xx` redirect → rejected immediately as untrusted.
   - Progress updates to Room/Flow are throttled (~500 ms) to keep UI and DB smooth.
4. **Atomic publish to `Movies/SCTV/`:**
   - Upon transfer completion, inserts a `MediaStore.Video.Media` row with `DISPLAY_NAME = sanitizedFilename`, `MIME_TYPE = "video/mp4"`, `RELATIVE_PATH = "Movies/SCTV"`, `IS_PENDING = 1`.
   - Copies the `.part` file into the `ContentResolver` output stream, then flips `IS_PENDING = 0` so the file appears atomically in system Gallery & Files, persists `mediaStoreUri` + `COMPLETED` in Room, and deletes the `.part` staging file.
   - If the user cancels or deletes an incomplete task, deletes the `.part` staging file cleanly.
5. **Offline playback & external deletion resilience:**
   - **Dedicated Offline Watch Mode (`WatchKey.offlineContentId`):** Tapping a completed download in `feature:downloads` launches `WatchScreen` in offline-only mode, playing `mediaStoreUri` immediately via `ContentDataSource` with **zero network requests**. Below the player, the online Date Navigator and `本期节目` list are replaced by clip metadata (`标题`, `节目名 · 播出日期`, `已离线 · 文件大小`, `分享`) and an **`已下载视频`** queue backed by `DownloadDao`, so `下一集` / `自动连播` advance cleanly across completed offline files even in airplane mode. A quiet `在线查看该节目 ›` link lets the user jump to the online archive when connected.
   - **History offline-first resume:** Offline playback still records and resumes `watch_history` under the same `contentId`. When tapping a history entry in `feature:history`, `WatchViewModel` checks `DownloadDao` + `ContentResolver` readability immediately: if a valid local `mediaStoreUri` exists, playback begins immediately without waiting for `dates/list` or `contents/list` API calls (online archive metadata loads lazily below, showing a calm offline notice instead of blocking playback when offline).
   - **Quality-aware local-first playback (online Watch):** When loading an online clip that already has a verified `COMPLETED` download, the player defaults to local playback and displays the downloaded file's quality label (e.g. `原画 · 已离线` or `标清 · 已离线`). If the user explicitly switches quality in the player menu to the *other* stream (`原画` ↔ `标清`), the player switches to online streaming for that requested quality instead of forcing the mismatched local file.
   - In `feature:downloads`, verifying missing `mediaStoreUri` entries (e.g. deleted externally from Gallery) marks them cleanly with a `文件已移除 · 重新下载` action instead of crashing.

---

## 8. Media3 Player & Native Watch Experience (`core:player` + `feature:watch`)

### 8.1 Media3 Playback Architecture & Lifecycle Contract
- **`SctvPlaybackService` (`MediaSessionService`) + Service-Scoped `PlaybackCoordinator`:**
  - Hosts the `ExoPlayer` instance configured with `DefaultMediaSourceFactory` using `OkHttpDataSource.Factory` (backed by the shared media `OkHttpClient` with trusted-host `Referer` injection) for remote URLs and `DefaultDataSource.Factory` for local `content://` offline playback.
  - Configures `AudioAttributes` (`USAGE_MEDIA`, `CONTENT_TYPE_MOVIE`, `handleAudioFocus = true`, `setHandleAudioBecomingNoisy(true)` so unplugging headphones pauses playback).
  - Owns watch-progress persistence (throttled every 5s while playing + on pause/switch/stop, capped at 100 entries via `core:data`) and `autoPlayNext` / playlist queue progression (`MediaItem` queue for both online editions and offline downloads), ensuring lock-screen and Bluetooth `Next` / `Play/Pause` work reliably even when `WatchScreen` UI is not visible.
  - Exposes a `sessionActivity` `PendingIntent` targeting `MainActivity` (`android:launchMode="singleTop"`) with an extra identifying the active playback session; `MainActivity.onNewIntent` routes directly back to the active `WatchKey` on the Navigation 3 back stack without duplicating `WatchScreen`.
- **Navigation, PiP & Background Audio Rules (User Decided):**
  - **Pressing Back out of `WatchScreen`** to any top-level tab (`首页`, `下载`, `历史`) pauses playback cleanly — the 3-tab shell stays uncluttered with **no global mini-player bar**.
  - **Swiping Home while playing on `WatchScreen`** triggers Android 12+ auto-PiP (`PictureInPictureParams.Builder` with `16:9` aspect ratio, `sourceRectHint`, `setAutoEnterEnabled(true)`, `setSeamlessResizeEnabled(true)`, and Play/Pause + Next `RemoteAction`s).
  - **Dismissing (closing `×`) the PiP window** (detected when exiting PiP straight into `Lifecycle.State.CREATED` / `onStop`) pauses playback cleanly.
  - **Locking the screen while on `WatchScreen`** keeps audio playing in the background via `SctvPlaybackService`, controllable from lock screen, media notification, and Bluetooth headsets.
- **Compose Player UI (`media3-ui-compose` / `media3-ui-compose-material3`):**
  - Uses `PlayerSurface` (`SURFACE_TYPE_SURFACE_VIEW`) with custom Material 3 Expressive overlay slots and a dedicated gesture detector layer.
  - Supports seamless **Original / Standard (`videoStandard`) quality switching** while preserving exact `currentPosition` and `playWhenReady` state.
  - Supports playback speeds `0.75x`, `1.0x`, `1.25x`, `1.5x`, `2.0x` (synced with persisted preference).
  - Automatically resumes if `position > 5s` and `< 95%` of duration with a brief snackbar (`已从 MM:SS 继续播放` + `从头看` action). If a video fails (e.g. legacy 2017 `404`), displays an inline recovery overlay (`重试` + `播放下一集`).

### 8.2 Watch Screen Layout & Interactions (User-Approved Native Ergonomics)
- **Portrait (Phone):**
  - **Sticky top 16:9 player** with Edge-to-Edge status bar scrim.
  - **In-player overlay (restrained):** Top-left `返回`; top-right `PiP` + `⋮` (opens a Material 3 `ModalBottomSheet` containing `画质：原画/标清` when available, `倍速`, and `自动连播` toggle); center Play/Pause; bottom `ProgressSlider` + elapsed/total time + `全屏` button.
  - **Below player (scrolling content, uncluttered):**
    1. Video title (2-line expandable) + programme name & `pubTime`.
    2. Compact 2-action strip: **`下载视频`** (reflects live state: `下载` / `下载中 42%` / `已下载`) and **`分享`** (shares local file URI if downloaded, otherwise episode title & info). *(Per user decision: no playback controls, no `搜本期`, and no `已置顶` button here.)*
    3. **Date Navigator strip:** Horizontal scrollable recent broadcast date chips + trailing **`历史日历`** pill button. If the active calendar date has multiple editions, compact `第 1 档 / 第 2 档` chips appear cleanly below/inline.
    4. **10-Year Historical Calendar (`ModalBottomSheet`):** Month grid with instant Year/Month dropdown jump across the full archive (e.g. 2017–2026), highlighting only dates present in `BroadcastDateIndex.availableDates` and disabling empty days; selecting a multi-edition day displays edition chips directly inside the sheet.
    5. **Episodes list (`本期节目`):** Clean rows with 16:9 thumbnail (`Coil 3`), active playing crimson indicator, publish time + watch progress bar, and trailing download icon/progress ring.
       - **Batch download mode:** Triggered either by **long-pressing any episode row** (with haptic feedback) or tapping `批量下载` in the section header. Smoothly reveals checkboxes, header `全选 / 取消`, and a floating bottom Material 3 bar (`加入下载队列 (N)`). Unplayable rows (`playable == false`) render dimmed with `暂无视频` and are excluded from selection.
- **Landscape Fullscreen (Phone):**
  - Immersive full-screen (`WindowInsetsControllerCompat` hiding status & navigation bars, `BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`).
  - **Expanded in-player overlay:** Top bar (`返回竖屏`, episode title & index, `PiP`, `下载当前`, `锁屏防误触`); bottom bar (`下一集`, `自动连播`, `原画/标清`, `倍速`, `选集` right-side overlay drawer, `退出全屏`).
  - **Full mobile gesture suite** (disabled while `锁屏` is active): left-half vertical drag = window brightness, right-half vertical drag = media volume, horizontal drag = seek preview tooltip, double-tap left/right = `-10s` / `+10s` ripple, press-and-hold = temporary `2.0x` speed with top indicator pill.
- **Tablet / Foldable (`WindowWidthSizeClass.Expanded`):**
  - Automatically renders a 2-pane adaptive layout (`SupportingPaneScaffold` / Nav3 adaptive scene): left pane holds the 16:9 player + title/actions; right pane holds the Date Navigator + Episodes list simultaneously.

---

## 9. App Shell, Home, Search, Downloads, History & Settings

### 9.1 Adaptive 3-Tab Shell & Navigation 3 (`app`)
- **Top-level destinations** rendered via Material 3 Adaptive `NavigationSuiteScaffold` (`NavigationBar` on compact phones → `NavigationRail` on medium/expanded tablets & foldables):
  1. **`首页` (`HomeKey`)**
  2. **`下载` (`DownloadsKey`)** — displays a live M3 `Badge` with the count of active (`QUEUED` + `DOWNLOADING`) tasks.
  3. **`历史` (`HistoryKey`)**
- **Detail / modal destinations (Navigation 3 `NavDisplay`):**
  - `WatchKey(programmeId, dateId?, dateFallback?, videoId?, offlineContentId?)` — hides top-level bottom navigation bar cleanly, supports Predictive Back to the originating tab.
  - `SettingsKey` — opened from the trailing Settings icon inside the Home top `SearchBar`.
- Each top-level tab preserves its own scroll state and back stack cleanly; switching tabs does not wipe active Home data.

### 9.2 Home Screen (`feature:home`)
- **Top docked Material 3 `SearchBar`** (placeholder `搜索节目、拼音或日期 (xwlb)…`, trailing Settings gear icon) that smoothly expands into full-screen `SearchView` (`feature:search`).
- Wrapped in `PullToRefreshBox` to refresh programmes and spotlight editions on demand.
- Three cohesive streaming sections:
  1. **`最新播出` Spotlight Carousel:** Horizontal Material 3 carousel highlighting the latest edition of pinned programmes (falling back to flagship programmes when nothing is pinned), tapping jumps directly to that latest clip.
  2. **`继续观看` Horizontal Shelf:** Shown when watch history is non-empty (up to 6 recent cards with 16:9 thumbnails, crimson progress bars, and `全部 ›` jumping to the `历史` tab).
  3. **`节目广场` Poster Grid:** 2-column (phone) / 3–5-column (tablet) 16:9 poster cards with `Coil 3` images + deterministic gradient fallback. Pinned programmes sort to the top with a subtle pin indicator; pinning/unpinning is available via a discreet card pin button or long-press haptic menu (with snackbar feedback).

### 9.3 Quick Jump Search (`feature:search` + `core:model`)
- Native Material 3 full-screen `SearchView` (auto-focused keyboard, back arrow, clear button, instant local filtering with **zero network requests on keystroke**).
- Reuses the exact parsing & ranking semantics validated in the Web Quick Jump spec inside pure-JVM `core:model`:
  - **Date intent parser:** Recognizes `今天`, `昨天`, `前天`, `YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY.MM.DD`, `YYYY年M月D日`, `YYYYMMDD`, `M-D`, `M/D`, `M.D`, `M月D日` (validating real calendar dates and rolling future month-day pairs back 1 year), combined freely with programme tokens (e.g. `xwlb 20251001`, `新闻联播 昨天`).
  - **Pinyin matcher:** Pure-JVM Chinese full-pinyin + initial-letter + common Sichuan polyphone matcher (`重庆` → `cq`/`chongqing`, `四川新闻联播` → `scxwlb`, `早安四川` → `zasc`).
  - **Zero-query view:** Quick date chips (`今天`, `昨天`, `前天`), pinned/featured programmes, and top 3 recent watch history items.
  - **Grouped results:** `日期直达` (navigates with `dateFallback`, snapping to the closest available broadcast date with an informational snackbar if that date had no broadcast), `节目`, `观看历史`, and `最新播出` (from already-cached editions).

### 9.4 Downloads (`feature:downloads`), History (`feature:history`) & Settings (`feature:settings`)
- **Downloads:** Segmented into `正在下载` (with `全部暂停` / `全部继续`, per-item progress bar, MB progress, live speed, pause/resume/cancel/retry) and `已完成` (16:9 thumbnail, sanitized filename, file size, `Movies/SCTV` badge, tap to play offline, share button, delete dialog with option `同时删除本地视频文件`).
- **History:** Reverse-chronological list (max 100 entries in Room) with 16:9 thumbnails, progress bars, swipe-to-dismiss with `撤销` snackbar, and `清空历史` confirmation dialog.
- **Settings:**
  - 外观主题：`跟随系统` / `浅色` / `深色`
  - 主题配色：`川台绯红（默认）` / `跟随壁纸动态取色（Material You）`
  - 播放偏好：默认倍速、自动连播下一集
  - 下载偏好：默认下载画质（`原画优先` / `标清优先`）、仅 Wi-Fi 下载开关、查看存储路径（`Movies/SCTV`）
  - 缓存管理：清除图片与元数据缓存

---

## 10. Visual Design Language (`core:designsystem`)

Carries over SCTV's consumer streaming identity directly into **Material 3 Expressive**:
- **Brand Palette (Default):**
  - Light mode: warm alabaster background (`#F6F6F8`), elevated white surfaces (`#FFFFFF`), broadcast-crimson primary (`#D92D3B`).
  - Dark mode: deep cinema obsidian canvas (`#0D0F14`), elevated dark cards (`#151821` / `#1C202C`), vivid crimson primary (`#F04856`), pure theater stage (`#050608`).
- **Optional Material You Dynamic Color:** Native Android 12+ `dynamicDarkColorScheme` / `dynamicLightColorScheme` available as an opt-in toggle in Settings.
- **Expressive Motion & Surfaces:** Spring-based transitions, generous rounded card geometry, shimmer skeletons during loading, and deterministic studio-gradient poster covers when legacy 404 cover images fail.

---

## 11. Testing & Verification Strategy

- **`core:model` (Pure JVM JUnit 5):** Real upstream JSON payload fixtures, 19-digit Snowflake IDs, duplicate calendar dates, dirty-item degradation, SSRF allowlist rejection, UTF-8 180-byte filename truncation (including surrogate pairs & `\u3000`), `BroadcastDateIndex` closest-date fallback, Quick Jump date parser & pinyin scorer.
- **`core:network` (JUnit 5 + Ktor `MockEngine` + OkHttp `MockWebServer`):** Envelope error mapping (`rs != 200`, invalid JSON), 3xx redirect rejection, 2 MiB oversize body abort, timeout classification, and verified `Referer` injection (present on trusted hosts, absent on untrusted hosts).
- **`core:database` & `core:download`:** Room DAO tests (100-item history cap & eviction, download state transitions), resumable HTTP `Range` / `206` / `200` / `416` tests against `MockWebServer`, atomic `MediaStore` publisher fakes, and external-deletion fallback tests.
- **`feature:*` (ViewModel + Compose UI tests):** `StateFlow` tests using Turbine + fake repositories, plus Compose semantics tests for portrait/landscape Watch action visibility, 10-year calendar date availability, batch selection mode, and Quick Jump search grouping.
- **Build & Live Verification:** `./gradlew testDebugUnitTest lintDebug assembleDebug` plus installing and smoke-testing the debug APK on an Android Emulator via `android` CLI.

---

## 12. Decision Ownership

### Decided by User
- **Connectivity:** Completely standalone direct connection to SCTV upstream APIs & CDNs (no `packages/server`).
- **Location:** Under `android/` at the root of `sctv-dl`.
- **Architecture & Stack:** Approach 1 — official 2026 multi-module architecture (`build-logic` + `core:*` + `feature:*` + `app`), **Ktor Client (`ktor-client-okhttp`)** sharing `OkHttpClient`, **`minSdk = 31` (Android 12+)**, Jetpack Compose + Material 3 Expressive + Adaptive + Navigation 3 + Media3 Compose + Hilt (KSP) + Room + DataStore + WorkManager + Coil 3.
- **Downloads (Scheme A):** In-app resumable download queue + foreground notifications + `MediaStore` export to `Movies/SCTV/` + in-app offline playback.
- **Native Android UX:** 3-Tab shell (`首页`, `下载`, `历史`) + top M3 `SearchBar`; all playback controls inside the player (minimal portrait overlay, expanded landscape overlay + gestures); Watch screen below-player action strip contains no playback controls, no `搜本期`, and no `已置顶`.

- **Playback Lifecycle:** Swiping Home enters Android 12+ auto-PiP (closing PiP pauses playback); locking the screen continues background audio via `MediaSessionService` (tapping notification returns to `WatchScreen`); pressing Back out of `WatchScreen` pauses cleanly with no global mini-player bar.

### Designer Calls (Open to Override During Review)
- **Device targets:** Phone-first with automatic Tablet/Foldable adaptive layouts (`NavigationSuiteScaffold` + `SupportingPaneScaffold`), deferring Android TV.
- **Target SDK:** `compileSdk = 37`, `targetSdk = 37` matching the locally installed SDK 37.1 toolchain.
- **Download concurrency & quality:** Max 2 concurrent active downloads, staging in `filesDir/downloads/<contentId>.part` before atomic `MediaStore` `IS_PENDING` publish; single `contentId` PK with a `默认下载画质` preference (`原画优先` default, one-tap download with no interrupting dialog) and quality-aware local-first playback (honors explicit player quality switches).
- **Offline playback mode & History resume:** Opening a completed download enters a zero-network offline Watch mode with a `DownloadDao`-backed `已下载视频` queue for `下一集` / `自动连播`; offline playback updates `watch_history`, and resuming a downloaded item from `历史` starts local playback immediately without blocking on network metadata calls.
- **Brand vs Dynamic Color:** Default to SCTV Broadcast Crimson with an opt-in Material You dynamic color toggle in Settings.
- **Pinyin implementation:** Pure-JVM lightweight pinyin matcher in `core:model` so domain logic stays 100% Android-free.

### Left to the Builder
- Exact Maven patch version pins in `android/gradle/libs.versions.toml` compatible with AGP 9.x and Kotlin 2.2+ at scaffold time (verifying latest compatible Room 2.8.x vs Room 3.x and Navigation 3 1.2.x artifacts).
- Exact Gradle `build-logic` convention plugin breakdown and ProGuard/R8 release keep rules.
- Exact Material 3 Expressive spring stiffness/damping specs, skeleton layouts, notification channel IDs, and MediaStore filename collision suffixing (e.g. `(1)` when `Movies/SCTV/<name>.mp4` already exists).
- Exact pure-JVM pinyin library or compact bundled dictionary implementation inside `core:model`.
