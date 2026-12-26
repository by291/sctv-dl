# SCTV Programme Browser, Player & Downloader — Flutter Mobile App Design

- **Date:** 2026-12-26
- **Status:** Approved
- **Scope:** Full project — standalone, direct-connect Flutter mobile application (iOS & Android) under `flutter/` at the repository root, parallel to `web/` and `android/`.

---

## 1. Intent & Why

Build a professional, production-grade **Flutter mobile client (iOS + Android)** for Sichuan Radio and Television (SCTV) programmes under `flutter/`. It sits alongside `web/` and `android/` as a **parallel first-class client**, not a replacement for either.

The usage scenario matches the native Android app: daily consumer browsing, resuming, bookmarking, searching 10-year archives, streaming, and offline downloading of SCTV programmes directly from upstream servers with **zero backend dependency** (`packages/server` is not used). Both **Android and iOS are treated as equal first-class targets**: visual identity stays cohesive with SCTV's clean editorial streaming language (SCTV Crimson + 16:9 cards), while navigation, gestures, dialogs, scrolling physics, and file storage strictly respect each platform's native conventions.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Complete capability parity with the native Android client:**
   - Direct-connect to `https://gw.scgchc.com` and SCTV media CDNs (`scgchc.com` / `sctv-tf.com`) with strict trusted-host `Referer` injection and safety invariants.
   - Clean 3-tab mobile shell (`首页`, `收藏`, `下载`) + full `观看历史` as a Level-2 detail route reached solely via Home's `继续观看 → 全部 ›`.
   - Full-screen Quick Jump search (Chinese, full pinyin, initials, Sichuan polyphones, natural & numeric date intent, zero-query recent bookmarks/history, cross-group `contentId` deduplication).
   - 10-year historical archive calendar with multi-edition switching (`第 1 档 / 第 2 档`) and closest-broadcast-date fallback.
   - Sticky 16:9 player with all playback controls kept **inside the player** (restrained portrait overlay + full landscape fullscreen overlay and mobile gesture suite), `自动播放` & `自动连播` independent toggles, `原画 / 标清` switching, speed control, resume playback, and zero-network offline playback mode.
   - Single-video bookmarks (`我的收藏`, max 500, swipe-to-unbookmark with Undo, confirmed Clear, linked watch progress, zero-shift Watch toolbar).
   - Background resumable download manager (HTTP `Range`, pause/resume/cancel/retry, batch selection, Wi-Fi-only preference, native notifications) with platform-idiomatic public storage (`Movies/SCTV/` on Android, `Documents/SCTV/` exposed to Apple's Files app + optional Save to Photos on iOS).
2. **Adaptive Dual-Platform UX (Approach A — Unified Brand + Platform-Native Interactions):**
   - One SCTV visual design system across light/dark modes, while platform-sensitive mechanics adapt automatically: iOS Cupertino edge-swipe back, `CupertinoTabBar`, `BouncingScrollPhysics`, `CupertinoSliverRefreshControl`, `CupertinoAlertDialog` / action sheets, adaptive switches, and subtle press feedback vs Android Material 3 `NavigationBar`, Predictive Back, stretching overscroll, M3 `ModalBottomSheet` / `AlertDialog` / `SnackBar`, and optional Material You dynamic color.
   - Responsive tablet adaptation (`≥ 600dp` width): `NavigationRail` + 2-pane Watch workspace on iPad and Android tablets.
3. **Side-by-Side Coexistence with Native Android App:**
   - Uses distinct mobile identifiers (`com.sctv.dl.flutter` for Android `applicationId` and iOS `PRODUCT_BUNDLE_IDENTIFIER`) so it installs cleanly alongside `com.sctv.dl` without overwriting or signature conflicts.
4. **Modern 2026 Flutter Engineering Standard (Dart 3.13 / Flutter 3.47):**
   - Native **Dart Pub Workspaces** multi-package layering (`sctv_domain`, `sctv_data`, `sctv_ui`, `sctv_mobile`) enforcing compile-time boundaries, pure-Dart domain unit tests, Riverpod 3 state management, Drift type-safe SQLite, GoRouter declarative navigation, and strict static analysis.

### Non-Goals
- No Flutter Web, macOS, Windows, Linux, Android TV, or Apple TV targets.
- No dependency on `packages/server`, no user accounts, no cross-device cloud sync, no server-side search indexing.
- No `aria2c` / `curl` script exporters, no video transcoding/remuxing, no comments/danmaku.
- No bookmark folders/tags, no separate Home bookmarks shelf, no history shortcut icon in the Bookmarks top bar.

### Anti-Goals
- **No "Android app pasted onto iOS":** Do not force Material ink ripples, Material alert dialogs, Android clamping scroll, or Material-only back transitions onto iOS users.
- **No bloated or unsafe networking:** Do not bundle 30–50 MB libmpv binaries for standard MP4 streams; never send `Referer` to untrusted hosts; never follow 3xx redirects on Dio metadata or image requests, and strictly pre-validate `isTrustedMediaUrl` before dispatching URLs to OS-native media playback or background downloaders; never enable global cleartext HTTP; never buffer full 500 MB+ videos or unbounded metadata in memory.
- **No below-player clutter:** Never place playback controls (`原画`/`倍速`), `搜本期`, or `已置顶` below the mobile player, and never add hover/inline bookmark or download clutter onto episode rows.
- **No cross-feature coupling:** Features under `apps/sctv_mobile/lib/features/` never import each other directly; cross-feature navigation goes exclusively through typed `GoRouter` routes.

---

## 3. Verified Upstream & Dual-Platform Constraints

### 3.1 Upstream API & Media Invariants (Parity with Web & Android)
1. **Metadata API (`https://gw.scgchc.com`, HTTPS, unauthenticated):**
   - `GET /app/v1/programs?page=0&size=100` → `{ rs, error?, data: { records: [{ id, name, cover?, allowComment? }], total, size, current, pages } }`.
   - `GET /app/v1/programs/{programmeId}/dates/list` → `{ rs, error?, data: [{ id, date }] }` (descending, up to 3,500+ items; duplicate calendar `date` values with distinct `id`s represent multiple broadcast editions and MUST be preserved).
   - `GET /app/v1/programs/{programmeId}/dates/{dateId}/contents/list` → `{ rs, error?, data: [{ id, title, cover?, video?, videoStandard?, pubTime? }] }` (`pubTime`: `"YYYY-MM-DD HH:mm:ss"`, optional `videoStandard` SD MP4).
   - All `id` fields (including 19-digit Snowflake IDs) MUST remain `String` across JSON parsing, Dart models, Drift tables, and route parameters.
   - Envelope rule: `rs == 200` with valid `data` is success; `rs != 200` maps to `ProgrammeFailure.business`; malformed structures map to `ProgrammeFailure.malformed`.
   - Metadata responses enforce a hard **2 MiB streaming byte cap** before UTF-8/JSON decoding.
2. **Media CDN & Legacy Cleartext Safety:**
   - Trusted hosts: `scgchc.com` / `*.scgchc.com` and `sctv-tf.com` / `*.sctv-tf.com`, `http`/`https` only, standard ports only (80/443), no embedded userinfo (`@`), no backslashes, no IPv4/IPv6 literals.
   - `fscgc.scgchc.com` requires `Referer: https://kscgc.scgchc.com/` (`HTTP 403` without it) and supports `Accept-Ranges: bytes`.
   - Legacy 2017 archive videos use `http://h264.sctv-tf.com/...`, requiring narrow host-scoped cleartext exceptions on both platforms.
   - Relative cover URLs (`/sctv/...`, excluding `//` and `/\`) resolve against `https://kscgc.scgchc.com`; invalid or 404 covers fall back to deterministic studio-gradient posters.
   - Long Chinese titles with full-width spaces (`\u3000`) require code-point-safe UTF-8 **≤ 180 byte** filename sanitization (`<date>_<title>.mp4`).
   - Dirty items in `contents/list` degrade individually to `videoUrl = null, playable = false` without failing the whole edition.

### 3.2 Platform & Toolchain Baselines
- **Local Toolchain Verified:** Flutter `3.47.6` (stable), Dart `3.13.5`, Xcode `27.3`, CocoaPods `1.17.0`, Android SDK 37.1, `Pixel_10_Pro` (`emulator-5554`). *(Note: iOS Simulator Runtime is not currently installed locally; live emulator smoke-testing runs on Android `Pixel_10_Pro`, while iOS platform logic is verified via unit/widget `TargetPlatform.iOS` tests, static analysis, and Xcode/Pod configuration checks.)*
- **Android Target (`apps/sctv_mobile/android/`):**
  - `applicationId = "com.sctv.dl.flutter"`, `minSdk = 31` (Android 12+), `compileSdk = 37`, `targetSdk = 37`.
  - `res/xml/network_security_config.xml`: `base-config cleartextTrafficPermitted="false"`, domain exception strictly for `sctv-tf.com` (`includeSubdomains="true"`).
  - `AndroidManifest.xml`: `INTERNET`, `ACCESS_NETWORK_STATE`, `POST_NOTIFICATIONS` (requested contextually on first download), `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`, `audio_service` `AudioService` + `MediaButtonReceiver` declarations, `android:enableOnBackInvokedCallback="true"`, `android:supportsPictureInPicture="true"`, `android:configChanges` covering orientation/screenSize/smallestScreenSize/screenLayout for seamless fullscreen & PiP transitions.
- **iOS Target (`apps/sctv_mobile/ios/`):**
  - `PRODUCT_BUNDLE_IDENTIFIER = com.sctv.dl.flutter`, Deployment Target **iOS 15.0+**.
  - `Info.plist`:
    - `NSAppTransportSecurity`: `NSAllowsArbitraryLoads = false`, `NSExceptionDomains` allowlisting **strictly** `sctv-tf.com` (`NSIncludesSubdomains = true`, `NSExceptionAllowsInsecureHTTPLoads = true`).
    - `UIFileSharingEnabled = true` and `LSSupportsOpeningDocumentsInPlace = true` (exposes `Documents/SCTV/` directly in the iOS Files app).
    - `NSPhotoLibraryAddOnlyUsageDescription` (clear Chinese copy explaining optional save-to-Photos for downloaded videos).
    - `UIBackgroundModes`: `audio` (lock-screen background audio) and `fetch` (background URLSession downloads).

---

## 4. Approaches Considered & Selected

### 4.1 Architecture Approaches

| Approach | Shape | Strengths | Trade-offs |
| --- | --- | --- | --- |
| **Approach 1 (Selected)** | **Dart Pub Workspace Multi-Package + Riverpod 3 + Drift + GoRouter + `better_native_video_player` (behind `SctvVideoEngine`) + `background_downloader` + Dio** (`sctv_domain`, `sctv_data`, `sctv_ui`, `sctv_mobile`) | Compile-time layer isolation mirroring `android/` & `web/`; pure-Dart `sctv_domain` (with `lpinyin`) enables instant `dart test`; native Pub Workspace needs zero Melos boilerplate; Riverpod 3 handles multi-source reactive state cleanly; native `AVPlayerViewController` (iOS) + `Media3 ExoPlayer` (Android) unlocks dual-platform PiP & background playback without `libmpv` bloat | Slightly more initial `pubspec.yaml` workspace scaffolding; `better_native_video_player` is a newer community package so we isolate it behind `SctvVideoEngine` for clean testability and fallback safety |
| Approach 2 | Single-package official Flutter MVVM (`ChangeNotifier` + `Provider` + Drift + GoRouter) | Fastest initial setup and minimal folder nesting | No compile-time dependency boundary; more manual subscription/rebuild boilerplate across tightly linked player/bookmark/download states |
| Approach 3 | Enterprise `BLoC` + `get_it` + `media_kit` (`libmpv`) | Strict event-state auditability and broad exotic codec support (MKV/FLV) | Heavy BLoC boilerplate for a lean team; `libmpv` adds 30–50 MB native binary size and complicates iOS audio/PiP integration for standard MP4 streams |

### 4.2 Dual-Platform Interaction Adaptation Approaches

| Approach | Shape | Trade-offs |
| --- | --- | --- |
| **Approach A (Selected)** | **Unified SCTV brand language + Adaptive platform-native interactions** (iOS Cupertino tab bar / edge-swipe pop / bounce scroll / adaptive dialogs & action sheets / subtle press feedback vs Android M3 nav bar / predictive back / stretch scroll / M3 sheets & snackbar) | Native feel on both iOS and Android without maintaining two divergent UI codebases |
| Approach B | Completely separate Material 3 (Android) & Cupertino (iOS) UI implementations | Highest HIG literalism, ~2x UI code and regression cost, weakened brand cohesion |
| Approach C | Material 3 everywhere with only default scroll/back physics | Fastest build, visibly "Android-flavored" on iPhone |

---

## 5. Dart Pub Workspace & Multi-Package Layout (`flutter/`)

```text
flutter/
├── pubspec.yaml                          # Dart Pub Workspace root (resolution: workspace)
├── analysis_options.yaml                 # Shared strict lint rules (strict-casts, strict-raw-types, flutter_lints)
├── packages/
│   ├── sctv_domain/                      # Pure Dart (ZERO Flutter imports)
│   │   ├── lib/
│   │   │   ├── models/                   # Programme, BroadcastDate, ProgrammeContent, WatchHistoryEntry,
│   │   │   │                             # SavedVideoEntry, DownloadTaskRecord, UserPreferences, ProgrammeFailure
│   │   │   ├── validation/               # validateEntityId, isTrustedMediaUrl, normalizeCoverUrl, sanitizeVideoFilename
│   │   │   ├── archive/                  # BroadcastDateIndex, multi-edition grouping, closest-date fallback
│   │   │   └── search/                   # QuickJumpEngine (date parser, pinyin + Sichuan polyphones, ranking & dedup)
│   │   └── test/                         # Pure Dart unit tests (dart test)
│   ├── sctv_data/                        # Network, Drift SQLite, Preferences, Repositories, Download Engine
│   │   ├── lib/
│   │   │   ├── network/                  # SctvHttpClient (Dio), TrustedRefererInterceptor, 2 MiB byte limiter, UpstreamProgrammeDataSource
│   │   │   ├── database/                 # SctvDatabase (Drift), watch_history, saved_videos, download_tasks tables & DAOs
│   │   │   ├── preferences/              # SharedPreferences-backed UserPreferences store
│   │   │   ├── repositories/             # ProgrammeRepository (TTL + singleflight), WatchHistoryRepository,
│   │   │   │                             # SavedVideoRepository, DownloadRepository, PreferencesRepository
│   │   │   └── downloads/                # SctvDownloadManager (background_downloader wrapper, MediaStore/iOS Files export)
│   │   └── test/                         # Dio mock, in-memory Drift DAO, cache & download state tests
│   └── sctv_ui/                          # Brand Design System + Adaptive iOS/Android UI Primitives
│       ├── lib/
│       │   ├── theme/                    # SCTV Crimson palette, typography, spacing, SctvExtraColors, Android Dynamic Color
│       │   ├── adaptive/                 # AdaptiveDialog, AdaptiveActionSheet, AdaptiveSwitch, AdaptiveScrollPhysics,
│       │   │                             # AdaptiveRefresh, AdaptiveFeedbackBanner, AdaptivePage, AdaptivePressCard
│       │   └── widgets/                  # SctvPosterImage (CachedNetworkImage + Referer + gradient fallback),
│       │                                 # ShimmerSkeleton, StateMessageView, ProgressOverlayBar
│       └── test/                         # Widget tests under both TargetPlatform.android and TargetPlatform.iOS
└── apps/
    └── sctv_mobile/                      # Flutter Mobile Application (Android + iOS)
        ├── android/                      # minSdk 31, com.sctv.dl.flutter, network_security_config, PiP manifest config
        ├── ios/                          # iOS 15+, com.sctv.dl.flutter, Info.plist (ATS sctv-tf.com, Files app, audio/PiP bg)
        ├── lib/
        │   ├── main.dart                 # Bootstrap, Drift/Downloader init, ProviderScope overrides
        │   ├── app/                      # SctvApp, SctvRouter (GoRouter), AdaptiveAppShell, DI providers
        │   ├── player/                   # SctvPlaybackController, SctvVideoPlayerSurface, Portrait/Landscape overlays & gestures
        │   └── features/                 # Strictly sibling-isolated features (ZERO feature-to-feature imports)
        │       ├── home/
        │       ├── bookmarks/
        │       ├── downloads/
        │       ├── watch/
        │       ├── history/
        │       ├── search/
        │       └── settings/
        └── test/                         # Provider/controller tests + screen widget tests (Android & iOS platform modes)
```

### Strict Unidirectional Dependency Graph
- `sctv_domain` → pure Dart stdlib + `lpinyin` (zero Flutter SDK, `dio`, `drift`, or platform plugin imports).
- `sctv_data` → depends on `sctv_domain` (and `dio`, `drift`, `shared_preferences`, `background_downloader`, `path_provider`).
- `sctv_ui` → depends on `sctv_domain` + Flutter SDK + `cached_network_image` (+ `flutter_cache_manager` with a custom `Dio`-backed `FileService` enforcing `followRedirects: false` and trusted-host `Referer` injection + `dynamic_color` for Android 12+ opt-in). Zero `sctv_data` or `flutter_riverpod` imports.
- `sctv_mobile` → wires `sctv_domain`, `sctv_data`, `sctv_ui`, `flutter_riverpod`, `go_router`, `better_native_video_player`, `audio_service`, `audio_session`, and platform utility plugins. Features inside `apps/sctv_mobile/lib/features/` **never import other feature folders**; all inter-screen navigation goes through `lib/app/routes.dart`.

---

## 6. Core Domain, Data & Caching Layer

### 6.1 Domain Models & Pure Logic (`sctv_domain`)
- Exact model parity with Android (`core:model`):
  - `Programme(id, name, coverUrl)`
  - `BroadcastDate(id, date)`
  - `ProgrammeContent(id, title, coverUrl, videoUrl, standardVideoUrl, pubTime, playable)`
  - `WatchHistoryEntry(programmeId, programmeName, dateId, broadcastDate, contentId, title, coverUrl, positionMs, durationMs, updatedAtEpochMs)`
  - `SavedVideoEntry(programmeId, programmeName, dateId, broadcastDate, contentId, title, coverUrl, savedAtEpochMs)`
  - `DownloadTaskRecord(contentId, programmeId, programmeName, dateId, broadcastDate, title, coverUrl, sourceUrl, qualityLabel, sanitizedFilename, status, downloadedBytes, totalBytes, speedBytesPerSec, localFilePath, sharedStoragePath, errorMessage, createdAtEpochMs, updatedAtEpochMs)`
  - `UserPreferences(themeMode, useDynamicColor, pinnedProgrammeIds, defaultPlaybackSpeed, autoPlay, autoPlayNext, defaultDownloadQuality, wifiOnlyDownloads)` — defaults: `themeMode = system`, `useDynamicColor = false`, `defaultPlaybackSpeed = 1.0`, `autoPlay = true`, `autoPlayNext = true`, `defaultDownloadQuality = original`, `wifiOnlyDownloads = false`.
  - `ProgrammeFailure`: sealed class (`Timeout`, `Http`, `Business`, `Malformed`, `Network`, `Storage`) with localized Chinese messages.
- Exact parity for `validateEntityId`, `isTrustedMediaUrl`, `normalizeCoverUrl`, `sanitizeVideoFilename` (UTF-8 ≤ 180 bytes on rune boundaries, `\u3000` collapse, illegal/control stripping), `BroadcastDateIndex`, and `QuickJumpEngine`:
  - Zero-query groups: `节目` (up to 6, pinned first) → `我的收藏` (up to 3) → `最近观看` (up to 3, excluding `contentId`s already in `我的收藏`).
  - Keyword groups: `日期直达` (if date token present) → `节目` → `我的收藏` (up to 4) → `观看历史` → `最新播出` (from cached editions), deduplicated across clip groups by `contentId`.

### 6.2 Network Layer & Singleflight Cache (`sctv_data`)
- **Single `Dio` client** configured with `connectTimeout: 15s`, `receiveTimeout: 20s`, `followRedirects: false`, `maxRedirects: 0`, and `validateStatus: (code) => code != null && code >= 200 && code < 300` so any `3xx` redirect fails immediately as untrusted.
- **2 MiB Metadata Guard:** Upstream JSON requests use `ResponseType.stream` and read chunks via a bounded byte accumulator aborting with `ProgrammeFailure.malformed` if `Content-Length > 2 MiB` or streamed bytes exceed `2 * 1024 * 1024` bytes.
- **Redirect & Trusted-Host Boundary (User Decided):**
  - **Metadata (`Dio`) and Cover Images (`CachedNetworkImage` via custom `Dio` `FileService`):** Strictly enforce `followRedirects: false` (3xx rejected as untrusted) and attach `Referer: https://kscgc.scgchc.com/` **if and only if** `isTrustedMediaUrl(uri)` returns `true`.
  - **Video Streaming (`better_native_video_player`) and Background Downloads (`background_downloader`):** Strictly pre-validate every URL with `isTrustedMediaUrl` and attach `Referer: https://kscgc.scgchc.com/` before handing off to OS-native stacks (`AVPlayer` / `Media3` / `URLSession` / `HttpURLConnection`), accepting OS-native transport behavior during transfer without custom native HTTP proxies.
- **Bounded In-Memory TTL + Singleflight Cache (`ProgrammeRepository`):**
  - `programmes`: 5 min TTL
  - `dates(programmeId)`: 2 min TTL (LRU cap 64 programmes)
  - `contents(programmeId, dateId)`: 1 min TTL (LRU cap 64 editions)
  - Concurrent callers requesting the same key coalesce onto one in-flight `Future`; pull-to-refresh passes `forceRefresh: true`.
  - Publishes a reactive `Stream<List<CachedEditionClip>>` of already-fetched latest editions for zero-network Quick Jump search.

### 6.3 Drift SQLite Schema (`sctv_data`)
`SctvDatabase` (`schemaVersion = 1`) defines three tables with explicit column names and indexes matching Android's v2 schema:
- `watch_history` (`content_id` PK, indexed `updated_at_epoch_ms`, capped at **100** rows on upsert transaction).
- `saved_videos` (`content_id` PK, indexed `saved_at_epoch_ms`, capped at **500** rows on upsert transaction; never stores ephemeral `videoUrl`).
- `download_tasks` (`content_id` PK, indexed `updated_at_epoch_ms`).

---

## 7. Download Engine & Dual-Platform Offline Storage (`sctv_data`)

### 7.1 Queue & Resumable Transfer (`SctvDownloadManager`)
- Backed by `background_downloader` (`FileDownloader`), running on native **WorkManager** (Android foreground `DATA_SYNC` service) and native **`URLSession` background sessions** (iOS).
- **Concurrency & Queue Rules:** Max **2 concurrent active downloads**; tapping `下载` or batch `加入下载队列 (N)` starts immediately using `defaultDownloadQuality` (`原画优先` default, or `标清优先` falling back to `原画` when `standardVideoUrl == null`). Respects `wifiOnlyDownloads` (`requiresWiFi: true`).
- **Headers & Safety:** Validates `sourceUrl` via `isTrustedMediaUrl` before enqueueing; attaches `Referer: https://kscgc.scgchc.com/` only for trusted hosts; enables `allowPause: true` for native HTTP `Range` pause/resume across 500 MB+ files; displays native OS download notifications with progress & pause/cancel actions.
- **Progress Persistence:** Streams live progress/speed in memory (throttled ~400–500 ms) and persists durable status transitions (`queued`, `downloading`, `paused`, `completed`, `failed`, `canceled`) into Drift's `download_tasks` table so UI survives process death cleanly.

### 7.2 Dual-Platform Storage & Export (User Approved)
- **Android (`minSdk = 31`):**
  1. Downloads into app-private staging (`BaseDirectory.applicationSupport`, directory `downloads_staging`).
  2. On completion, atomically exports via `FileDownloader().moveToSharedStorage(task, SharedStorage.video, directory: 'SCTV')` into public `Movies/SCTV/<sanitizedFilename>` (`MediaStore`), persists the returned shared URI/path, and cleans up staging.
  3. On user delete with `同时删除本地视频文件`, deletes both the Drift row and the public file (if still present).
- **iOS (`iOS 15.0+`):**
  1. Downloads into staging (`BaseDirectory.applicationSupport`, directory `downloads_staging`), then atomically moves on completion into `BaseDirectory.applicationDocuments` subfolder `SCTV/<sanitizedFilename>`.
  2. Because `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are enabled in `Info.plist`, completed files are immediately visible in Apple's **Files** app (`我的 iPhone → 四川观察 → SCTV`) while remaining directly readable by `video_player` for zero-network offline playback.
  3. Each completed download item offers **一键分享** (`share_plus` native `UIActivityViewController`) and **保存到相册** (via `gal` / Photos add-only permission, requesting `NSPhotoLibraryAddOnlyUsageDescription` only when tapped).
  4. On user delete with `同时删除本地视频文件`, removes the `Documents/SCTV/<sanitizedFilename>` file cleanly.
- **Offline Playback & External Deletion Resilience (Both Platforms):**
  - Tapping a completed download opens `/watch?offlineContentId=<id>` in **zero-network Offline Watch Mode** backed by the `已下载视频` queue from Drift (`下一集` / `自动连播` work offline, with a quiet `在线查看该节目 ›` link when online).
  - Resuming a downloaded video from `观看历史` or `我的收藏` starts local playback immediately if the local file exists (quality-aware local-first: if the user explicitly switches quality `原画 ↔ 标清` in the player menu to the non-downloaded stream, it switches to online streaming).
  - If a downloaded file was removed externally (from Gallery or Files app), the Downloads card degrades gracefully to `文件已移除 · 重新下载`.

---

## 8. Video Player & Watch Experience (`apps/sctv_mobile`)

### 8.1 Playback Engine & Lifecycle Contract (`lib/player/`)
- **Engine Abstraction & System Media Session (`SctvVideoEngine` + `better_native_video_player` + `audio_service` + `audio_session`):**
  - `SctvPlaybackController` (Riverpod `Notifier`) talks exclusively to a thin `SctvVideoEngine` interface rather than directly to plugin internals, keeping unit tests fast and allowing clean fallback if an upstream plugin quirk ever arises.
  - Default production implementation (`NativeVideoPlayerEngine`) wraps **`better_native_video_player`** (`AVPlayerViewController` / `AVPlayer` on iOS, `Media3 ExoPlayer` on Android), enabling custom HTTP `headers` (`Referer`), local file/URI offline playback, native fullscreen/PiP, and custom Flutter `overlayBuilder`.
  - Remote playback pre-validates `isTrustedMediaUrl` before calling `loadUrl(url, headers: trustedRefererHeaders)`; offline playback resolves verified local files/URIs directly with zero network calls.
  - `SctvAudioHandler` (`BaseAudioHandler` from `audio_service`) publishes live `MediaItem` metadata (title, programme name, cover artwork, duration) and `PlaybackState` (play/pause, position, speed, skip next/previous) to Android's `MediaSession` (backed by `FOREGROUND_SERVICE_MEDIA_PLAYBACK` foreground service) and iOS's `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` (Lock Screen, Control Center, Dynamic Island, and Bluetooth/headset media keys).
- **Audio Session (`audio_session`):** Configures media playback category (`AVAudioSessionCategory.playback` on iOS, `USAGE_MEDIA` / `CONTENT_TYPE_MOVIE` on Android), automatically pausing when headphones disconnect (`becomingNoisyEventStream`) or another app takes audio focus.
- **Playback Behavior Parity:**
  - Independent **`autoPlay`** (`自动播放`, default `true`) and **`autoPlayNext`** (`自动连播`, default `true`): opening or switching videos honors `autoPlay`; finishing a clip with `autoPlayNext` enabled advances and plays automatically; switching quality (`原画 ↔ 标清`) or retrying after error preserves playback intent and exact seek position.
  - Auto-resume when saved position is `> 5s` and `< 95%` of duration, showing a dismissible feedback banner (`已从 MM:SS 继续播放` + `从头看`).
  - Watch progress saves every 5s while playing plus immediately on pause/switch/dispose.
  - Speeds: `0.75x`, `1.0x`, `1.25x`, `1.5x`, `2.0x` synced to `PreferencesRepository`.
  - Inline error overlay (`重试` + `播放下一集`) for expired legacy 2017 `404` clips or network drops.
- **Navigation, Background Audio & Dual-Platform PiP:**
  - Navigating back out of `WatchScreen` pauses playback cleanly and clears the active media notification (no global mini-player bar).
  - Locking the screen keeps audio playing reliably in the background via `SctvAudioHandler` (`FOREGROUND_SERVICE_MEDIA_PLAYBACK` on Android, `UIBackgroundModes: audio` on iOS), with full lock-screen & Bluetooth play/pause/next controls; tapping the Android media notification returns directly to the active `WatchScreen`.
  - **Dual-Platform Native PiP (Android 12+ & iOS 15+):** Exposed through `SctvVideoEngine.enablePictureInPicture()` powered by `better_native_video_player` (`AVPictureInPictureController` on iOS with `UIBackgroundModes: audio` and Media3/Android PiP on Android with `android:supportsPictureInPicture="true"`). An explicit PiP button is shown in the player overlay whenever `isPictureInPictureSupported()` is true, and auto-PiP on Home swipe is configured when playing on Watch. *(Note: iOS PiP requires a physical iPhone/iPad for live runtime testing; Apple's iOS Simulator does not render system PiP windows.)*

### 8.2 Watch Screen Layout & Mobile Gestures (`lib/features/watch/`)
- **Portrait (Phone):**
  - Sticky top 16:9 video player with top safe-area scrim.
  - **In-player overlay (minimal):** Top-left back button (iOS chevron / Android arrow); top-right PiP button (shown whenever `isPictureInPictureSupported()` is true on Android or iOS) + `⋮` (opens adaptive playback settings sheet: `自动播放`, `自动连播`, `画质`, `倍速`); center Play/Pause; bottom thin progress scrubber (compact height and tight side padding matching Android's refined look) + time + `全屏` button.
  - **Below player (uncluttered scrolling area):**
    1. Expandable 2-line video title + programme name & `pubTime`.
    2. **Equal-width 3-button bar** (`Expanded` × 3, `8px` gap — zero horizontal width shift): **`下载`** (live progress/state), **`收藏 / 已收藏`** (subtle tinted active container + haptic feedback), **`分享`**. *(No playback controls, no `搜本期`, no `已置顶`.)*
    3. **Date Navigator:** Horizontal scrollable recent date pills + trailing `历史日历` button; compact `第 1 档 / 第 2 档` chips when the selected day has multiple editions.
    4. **10-Year Historical Calendar Sheet:** Adaptive modal sheet with instant Year/Month selector (e.g. 2017–2026), highlighting only dates present in `BroadcastDateIndex.availableDates`, disabling empty dates, and showing edition chips inline for multi-edition days.
    5. **`本期节目` List:** Clean rows (16:9 thumbnail, crimson playing indicator, `pubTime` + watch progress bar, trailing download state icon — no hover buttons, no bookmark icons). Long-pressing any playable row (with haptic feedback) or tapping `批量下载` enters contextual multi-select with `全选 / 取消` and bottom `加入下载队列 (N)` action bar.
- **Landscape Fullscreen (Phone):**
  - Immersive mode (`SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)` + landscape orientation lock).
  - **Expanded in-player overlay:** Top bar (return to portrait, title & episode index, download current, screen lock); bottom bar (next episode, `自动连播`, quality, speed, `选集` right drawer, exit fullscreen).
  - **Gesture Suite** (disabled when screen-locked): left-half vertical drag = brightness (`screen_brightness`), right-half vertical drag = volume, horizontal drag = seek preview, double-tap left/right = `-10s` / `+10s` & center double-tap = play/pause, press-and-hold = temporary `2.0x` speed pill with haptic click.
- **Tablet (`≥ 600dp`):** Automatic 2-pane adaptive layout (left: sticky 16:9 player + title + 3-button action strip; right: Date Navigator + `本期节目`).

---

## 9. Adaptive Shell, Navigation & Feature Screens

### 9.1 3-Tab Shell & GoRouter Architecture (`lib/app/`)
- **`StatefulShellRoute.indexedStack`** preserving independent scroll state across 3 top-level branches:
  1. **`首页`** (`/home`)
  2. **`收藏`** (`/bookmarks`)
  3. **`下载`** (`/downloads` — live badge showing active `queued + downloading` count)
- **Adaptive Shell Chrome:**
  - **iOS Phone:** Translucent `CupertinoTabBar` (top hairline divider, SF-style crisp icons / Cupertino icons, SCTV Crimson active tint).
  - **Android Phone:** Material 3 `NavigationBar` (pill indicator, standard compact height).
  - **Tablet (`≥ 600dp`):** `NavigationRail` on both iOS (iPad) and Android.
- **Root-Navigator Full-Screen Routes** (`parentNavigatorKey: rootNavigatorKey`, hiding tab chrome, using `CupertinoPage` on iOS for interactive swipe-from-left-edge pop and Material 3 slide transition on Android):
  - `/watch` (query params: `programmeId`, `dateId?`, `dateFallback?`, `videoId?`, `offlineContentId?`)
  - `/history` (pushed **solely** from Home's `继续观看 → 全部 ›`)
  - `/search` (pushed from Home's top search bar)
  - `/settings` (pushed from Home's top-right Settings gear icon)

### 9.2 Feature Screens Summary
- **`Home`:** Top docked search pill (`搜索节目、拼音或日期 (xwlb)…`) + trailing Settings gear; adaptive pull-to-refresh; **`最新播出` infinite-loop spotlight carousel** (pinned programmes first, falling back to flagship programmes, never collapsing to 1 item when only 1 programme is pinned); **`继续观看` horizontal shelf** (up to 6 items + `全部 ›` pushing `/history`); **`节目广场` poster grid** (2-col phone / 3–5-col tablet, pinned programmes sorted first, pin/unpin via discreet button or long-press menu).
- **`Bookmarks`:** Top bar with title `我的收藏` and confirmed `清空` button when non-empty (**no history icon**); reverse-chronological cards with 16:9 thumbnail, programme · date, 2-line title, linked watch progress bar/label; `Dismissible` swipe-to-unbookmark + Undo banner/snackbar; calm empty state.
- **`Downloads`:** Clean segmented switch (`正在下载` / `已完成`) — `CupertinoSlidingSegmentedControl` on iOS, M3 `SegmentedButton` on Android; uncluttered cards matching Android's refined layout (16:9 thumbnail with play badge, title, sanitized filename, file size + `Movies/SCTV` or `文件 · SCTV` pill, quiet `点击离线播放`, share / iOS save-to-Photos, delete confirmation with `同时删除本地视频文件`).
- **`History`:** Level-2 screen with platform back button, reverse-chronological list (max 100), swipe-to-delete + Undo, confirmed `清空`.
- **`Search`:** Auto-focused search input, zero-network instant filtering via `QuickJumpEngine`, zero-query quick date chips (`今天`, `昨天`, `前天`) + pinned programmes + recent bookmarks/history, grouped keyword results with `日期直达` closest-date fallback banner.
- **`Settings`:** Platform-adapted grouped layout (iOS inset-grouped sections / Android M3 clean cards):
  - 外观：`主题模式` (`跟随系统` / `浅色` / `深色`)、`跟随壁纸动态取色` (Android 12+ only)
  - 播放偏好：`自动播放`、`自动连播`、`默认倍速`
  - 下载偏好：`默认下载画质` (`原画优先` / `标清优先`)、`仅 Wi-Fi 下载`、存储位置说明 (`Movies/SCTV` on Android / `文件 App → 四川观察 → SCTV` on iOS)
  - 缓存：`清除图片与元数据缓存`

---

## 10. Visual Design System & Motion (`packages/sctv_ui`)

- **Palette:** Light alabaster canvas (`#F6F6F8`), elevated white cards (`#FFFFFF`), SCTV Crimson primary (`#D92D3B`); Dark obsidian canvas (`#0D0F14`), elevated dark cards (`#151821` / `#1C202C`), vivid crimson (`#F04856`), pure theater black (`#050608`).
- **Motion Restraint:** Following our refined Android motion taste, keep transitions crisp, non-flamboyant, and platform-native: iOS standard Cupertino horizontal slide + interactive edge-swipe pop; Android restrained standard Material 3 transitions without exaggerated zoom/bounce; tab switches use clean instant/subtle crossfade without disorienting directional slide wraparound.

---

## 11. Verification & Testing Strategy

1. **`sctv_domain` (`dart test`):** Upstream fixture parsing, 19-digit Snowflake IDs, dirty-item degradation, SSRF host/port/userinfo/IP rejection, UTF-8 180-byte filename truncation (`\u3000`, surrogate pairs), `BroadcastDateIndex` multi-edition & closest-date fallback, `QuickJumpEngine` Chinese/pinyin/polyphone/date intent & cross-group `contentId` deduplication.
2. **`sctv_data` (`flutter test`):** Dio interceptor tests (3xx redirect blocked, 2 MiB oversize aborted, `Referer` injected strictly on trusted hosts), `ProgrammeRepository` TTL + singleflight coalescing, in-memory Drift SQLite DAO tests (history 100-cap, bookmarks 500-cap, download state persistence), `PreferencesRepository` round-trip including `autoPlay`.
3. **`sctv_ui` & `sctv_mobile` (`flutter test`):** Riverpod controller tests (`Watch`, `Bookmarks`, `Downloads`, `Home`, `Search`, `Settings`), Widget tests exercising both `TargetPlatform.android` and `TargetPlatform.iOS` (verifying `CupertinoTabBar` vs `NavigationBar`, `CupertinoAlertDialog` vs `AlertDialog`, Watch 3-button layout, offline Watch mode, 10-year calendar, batch selection, `autoPlay` vs `autoPlayNext`).
4. **Static Analysis & Live Emulator Smoke Test:** `dart analyze` / `flutter analyze` across all workspace packages with zero warnings/errors; `flutter build apk --debug`; install `com.sctv.dl.flutter` side-by-side on `Pixel_10_Pro` (`emulator-5554`) and verify Home, Bookmarks, History detail, Watch portrait/landscape, Search, Downloads, and Settings via live screenshots.

---

## 12. Decision Ownership

### Decided by User
- **Scope & Positioning:** Parallel standalone Flutter mobile client (iOS + Android equally first-class, mobile-only, not replacing `web/` or `android/`).
- **Capability Alignment:** Full feature parity with the native Android client (direct-connect, 3-tab shell `首页 / 收藏 / 下载`, Level-2 History via Home `继续观看 → 全部 ›`, single-video bookmarks, `autoPlay` & `autoPlayNext`, 10-year archive calendar, Quick Jump search, in-player controls & gestures, resumable downloads + offline playback).
- **Platform UX Adaptation:** Approach A — unified SCTV brand visual language with adaptive iOS/Android platform-native interactions.
- **Offline Download Storage:** Android exports atomically to public `Movies/SCTV/`; iOS saves to `Documents/SCTV/` (visible in Apple Files app) + in-app offline playback + share & optional save to Photos.
- **Architecture:** Approach 1 — Dart Pub Workspace multi-package architecture under `flutter/` with Riverpod 3, Drift, GoRouter, Dio, `better_native_video_player` (behind `SctvVideoEngine`), `lpinyin`, `audio_service`, `audio_session`, and `background_downloader`.
- **Background Audio & Lock-Screen Controls:** Full dual-platform lock-screen/control-center metadata & transport controls via `audio_service` (`FOREGROUND_SERVICE_MEDIA_PLAYBACK` on Android, `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` on iOS).
- **Network Redirect Security Boundary:** Strict `followRedirects: false` on Dio metadata and Dio-backed `CachedNetworkImage` `FileService`; strict pre-request `isTrustedMediaUrl` + `Referer` validation for OS-native `better_native_video_player` and `background_downloader`.
- **Dual-Platform PiP & Pure-Dart Pinyin:** User chose to adopt `better_native_video_player` (for native iOS + Android PiP behind a swappable `SctvVideoEngine` abstraction) and `lpinyin` (inside pure-Dart `sctv_domain`).

### Designer Calls (Approved with Design)
- **Side-by-Side Identifiers:** `com.sctv.dl.flutter` for both Android `applicationId` and iOS `PRODUCT_BUNDLE_IDENTIFIER` so native Android (`com.sctv.dl`) and Flutter can coexist on the same device.
- **Minimum OS Targets:** Android API 31+ (Android 12+, matching `android/`) and iOS 15.0+.
- **Tablet Support:** Automatic `NavigationRail` + 2-pane Watch layout at `≥ 600dp` width on iPad and Android tablets.

### Left to the Builder
- Exact pub.dev version pins compatible with Flutter `3.47.6` / Dart `3.13.5` at scaffold time (verifying `flutter_riverpod` 3.x, `drift` 2.x, `go_router`, `dio`, `lpinyin`, `better_native_video_player`, `audio_service`, `audio_session`, `background_downloader`, `cached_network_image`, `flutter_cache_manager`, `share_plus`, `gal`, `screen_brightness`, `flutter_volume_controller`).
- Whether Drift/Riverpod use codegen (`build_runner` for Drift tables) vs manual Riverpod `NotifierProvider` definitions (Drift codegen is standard and clean; keeping Riverpod providers manual avoids unnecessary `riverpod_generator` build churn unless desired).
- Exact `CachedNetworkImage` disk cache budget, shimmer timings, Android notification channel IDs, and iOS `Documents/SCTV` filename collision suffixing (`(1)`, `(2)`).
