# SCTV Flutter Mobile App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a standalone, direct-connect Flutter mobile application (iOS & Android) under `flutter/` with full capability parity to the native Android client and adaptive iOS/Android platform ergonomics.

**Architecture:** Native Dart Pub Workspace (`flutter/pubspec.yaml`) isolating four unidirectional packages: pure-Dart `packages/sctv_domain` (models, validators, 10-year date index, Quick Jump search with `lpinyin`), `packages/sctv_data` (Dio metadata client, Drift SQLite, SharedPreferences, singleflight TTL cache, `background_downloader` manager), `packages/sctv_ui` (SCTV Crimson design system + adaptive iOS/Android primitives + Dio-backed image cache), and `apps/sctv_mobile` (Riverpod 3, GoRouter 3-tab shell + Level-2 routes, `SctvVideoEngine` wrapping `better_native_video_player` + `audio_service`, and strictly isolated features).

**Tech Stack:** Flutter 3.47.6, Dart 3.13.5 (Pub Workspaces), `flutter_riverpod` 3.x, `go_router`, `dio`, `drift` + `drift_flutter`, `shared_preferences`, `lpinyin`, `background_downloader`, `better_native_video_player`, `audio_service`, `audio_session`, `cached_network_image`, `flutter_cache_manager`, `dynamic_color`, `share_plus`, `gal`, `screen_brightness`, `flutter_volume_controller`.

**Spec:** [2026-12-26-sctv-flutter-design.md](file:///Users/by291/devel/js/sctv-dl/docs/superpowers/specs/2026-12-26-sctv-flutter-design.md)

## Global Constraints

- Workspace root is `flutter/` (parallel to `web/` and `android/`); never modify or revert `android/gradle.properties` or `android/gradle/gradle-daemon-jvm.properties`.
- Side-by-side identifiers: Android `applicationId = "com.sctv.dl.flutter"`, iOS `PRODUCT_BUNDLE_IDENTIFIER = com.sctv.dl.flutter`.
- Minimum OS floors: Android `minSdk = 31` (`compileSdk = 37`, `targetSdk = 37`), iOS `15.0`.
- Upstream API base is `https://gw.scgchc.com`; trusted media root domains are strictly `scgchc.com` / `*.scgchc.com` and `sctv-tf.com` / `*.sctv-tf.com` (standard ports 80/443 only, no userinfo, no IP literals, no backslashes); `Referer: https://kscgc.scgchc.com/` is injected strictly for trusted hosts.
- Metadata (`Dio`) and cover images (`CachedNetworkImage` via custom `Dio` `FileService`) enforce `followRedirects: false` (3xx rejected) and metadata enforces a hard **2 MiB** streaming byte cap; `better_native_video_player` and `background_downloader` pre-validate `isTrustedMediaUrl` before dispatch.
- Cleartext HTTP is disabled globally on both platforms and allowlisted strictly for `sctv-tf.com` (`includeSubdomains = true`) in `network_security_config.xml` and iOS `Info.plist` ATS.
- All upstream entity IDs (including 19-digit Snowflake IDs) remain `String` everywhere.
- `packages/sctv_domain` has **zero** Flutter SDK, Dio, Drift, or platform plugin imports; features in `apps/sctv_mobile/lib/features/` **never** import sibling features directly.
- Navigation structure: 3 top-level tabs (`首页`, `收藏`, `下载`); `观看历史` is a Level-2 root-navigator route reachable solely via Home's `继续观看 → 全部 ›`; Bookmarks top bar has title + confirmed `清空` only (no history icon); Watch below-player bar has equal-width `下载 / 收藏 / 分享` only (no playback controls, no `搜本期`, no `已置顶`); episode rows have no hover/bookmark clutter.
- Code style: clear logical blank lines and detailed Dartdoc (`///`) / intent-explaining comments; small semantic conventional commits on `main` (never `phase*`).

## Review Focus

1. **Duplicate calendar dates & closest-date fallback:** Multiple editions sharing a single `YYYY-MM-DD` date (distinct `dateId`s) must stay grouped as `第 1 档 / 第 2 档`, and searching a non-broadcast date must snap to the nearest earlier available broadcast day (pinned in Task 2).
2. **Oversized (> 2 MiB) chunked responses & 3xx redirects:** Streaming metadata without `Content-Length` that exceeds 2 MiB and any `302` redirect on metadata or cover image fetches must fail immediately without leaking `Referer` (pinned in Task 3 & Task 6).
3. **Quality-aware local-first playback vs explicit quality switch:** Playing a clip that has a completed `标清` download must start offline from local storage, while explicitly choosing `原画` in the player menu must switch to online streaming rather than reusing the mismatched local file (pinned in Task 8).
4. **Independent `autoPlay` vs `autoPlayNext` semantics:** With `autoPlay: false` and `autoPlayNext: true`, opening or tapping an episode must load paused, whereas finishing a clip or tapping `重试` after an error must still start playback automatically (pinned in Task 8).
5. **External file deletion & dual-platform adaptive chrome:** Externally deleted offline videos must surface `文件已移除 · 重新下载` without throwing, and switching `TargetPlatform.iOS` vs `TargetPlatform.android` must adapt tab bar, dialogs, segmented controls, and back/scroll ergonomics cleanly (pinned in Task 5, Task 6 & Task 11).

---

### Task 1: Dart Pub Workspace Root & Pure-Dart `sctv_domain` Models & Validators

**Files:**
- Create: `flutter/pubspec.yaml`
- Create: `flutter/analysis_options.yaml`
- Create: `flutter/packages/sctv_domain/pubspec.yaml`
- Create: `flutter/packages/sctv_domain/lib/sctv_domain.dart`
- Create: `flutter/packages/sctv_domain/lib/src/models/programme_models.dart`
- Create: `flutter/packages/sctv_domain/lib/src/models/library_models.dart`
- Create: `flutter/packages/sctv_domain/lib/src/models/user_preferences.dart`
- Create: `flutter/packages/sctv_domain/lib/src/models/programme_failure.dart`
- Create: `flutter/packages/sctv_domain/lib/src/validation/sctv_validators.dart`
- Test: `flutter/packages/sctv_domain/test/validation/sctv_validators_test.dart`
- Test: `flutter/packages/sctv_domain/test/models/domain_models_test.dart`

**Interfaces:**
- Consumes: Dart 3.13 stdlib, `lpinyin` (declared in `sctv_domain/pubspec.yaml` for Task 2).
- Produces:
  - `const String sctvApiOrigin = 'https://gw.scgchc.com';`
  - `const String sctvRefererOrigin = 'https://kscgc.scgchc.com/';`
  - `const int sctvMaxMetadataBytes = 2 * 1024 * 1024;`
  - Immutable value classes with `copyWith`, `==`, `hashCode`: `Programme`, `BroadcastDate`, `ProgrammeContent`, `WatchHistoryEntry`, `SavedVideoEntry`, `DownloadStatus`, `DownloadQuality`, `DownloadTaskRecord`, `ThemePreference`, `UserPreferences`, sealed `ProgrammeFailure` (`TimeoutFailure`, `HttpFailure`, `BusinessFailure`, `MalformedFailure`, `NetworkFailure`, `StorageFailure`).
  - `bool validateEntityId(String id)`
  - `bool isTrustedMediaUrl(String? rawUrl)`
  - `String? normalizeCoverUrl(String? rawUrl)`
  - `String sanitizeVideoFilename({required String title, String? date})`

- [ ] **Step 1: Initialize Dart Pub Workspace root & `sctv_domain` package manifests**

Create `flutter/pubspec.yaml` with `environment: sdk: ^3.10.0` and `workspace: [packages/sctv_domain]` (expanded as later packages are added), `flutter/analysis_options.yaml` enabling `strict-casts: true`, `strict-raw-types: true`, and `flutter/packages/sctv_domain/pubspec.yaml` (`resolution: workspace`, dependencies: `lpinyin`, dev_dependencies: `test`, `lints`).

- [ ] **Step 2: Write failing domain model & validator tests**

Write `sctv_validators_test.dart` and `domain_models_test.dart` verifying:
- `validateEntityId`: accepts `"1916834567890123456"` (19-digit Snowflake), rejects empty, `../`, spaces, and length `> 64`.
- `isTrustedMediaUrl`: accepts `https://fscgc.scgchc.com/a.mp4` and `http://h264.sctv-tf.com/old.mp4`; rejects `evil.scgchc.com.attacker.com`, non-default ports `:8443`, userinfo `user@scgchc.com`, IPv4 `127.0.0.1`, IPv6 `[::1]`, backslashes, and `file://`.
- `normalizeCoverUrl`: resolves `/sctv/img.jpg` to `https://kscgc.scgchc.com/sctv/img.jpg`; rejects `//evil.com/a.jpg`, `/\evil.com/a.jpg`, untrusted domains, and empty strings.
- `sanitizeVideoFilename`: collapses `\u3000` & repeated spaces, strips illegal path/control chars, falls back to `video`, and clamps `<date>_<title>.mp4` to **≤ 180 UTF-8 bytes** without splitting multi-byte Chinese characters or surrogate pairs.
- `UserPreferences.defaults`: `themeMode == ThemePreference.system`, `useDynamicColor == false`, `defaultPlaybackSpeed == 1.0`, `autoPlay == true`, `autoPlayNext == true`, `defaultDownloadQuality == DownloadQuality.original`, `wifiOnlyDownloads == false`.

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd flutter/packages/sctv_domain && dart pub get && dart test`
Expected: FAIL (missing source files).

- [ ] **Step 4: Implement models, sealed `ProgrammeFailure`, and validators**

Implement all model classes, `ProgrammeFailure` sealed hierarchy with localized Chinese messages, `sctv_validators.dart`, and barrel export `lib/sctv_domain.dart`.

- [ ] **Step 5: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_domain && dart analyze && dart test`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add flutter/pubspec.yaml flutter/analysis_options.yaml flutter/packages/sctv_domain
git commit -m "feat(flutter): scaffold Pub Workspace and pure-Dart sctv_domain models and validators"
```

---

### Task 2: `sctv_domain` Archive Date Index & Quick Jump Search Engine (`lpinyin`)

**Files:**
- Create: `flutter/packages/sctv_domain/lib/src/archive/broadcast_date_index.dart`
- Create: `flutter/packages/sctv_domain/lib/src/search/pinyin_matcher.dart`
- Create: `flutter/packages/sctv_domain/lib/src/search/quick_jump_engine.dart`
- Modify: `flutter/packages/sctv_domain/lib/sctv_domain.dart`
- Test: `flutter/packages/sctv_domain/test/archive/broadcast_date_index_test.dart`
- Test: `flutter/packages/sctv_domain/test/search/quick_jump_engine_test.dart`

**Interfaces:**
- Consumes: `Programme`, `BroadcastDate`, `ProgrammeContent`, `WatchHistoryEntry`, `SavedVideoEntry` from Task 1; `lpinyin`.
- Produces:
  - `class BroadcastDateIndex` with `factory BroadcastDateIndex.fromDates(List<BroadcastDate> dates)`, `List<String> get orderedUniqueDates`, `Set<String> get availableDates`, `List<BroadcastDate> editionsForDate(String date)`, `String? findClosestBroadcastDate(String targetDate)`, `String? previousDateOf(String date)`, `String? nextDateOf(String date)`, `int? get minYear`, `int? get maxYear`.
  - `class PinyinMatcher` wrapping `lpinyin` + Sichuan polyphone overrides (`重庆` → `chongqing`/`cq`, `都江堰` → `dujiangyan`/`djy`, `乐山` → `leshan`/`ls`, `阆中` → `langzhong`/`lz`) exposing `int? scoreMatch(String candidate, String query)`.
  - `enum QuickJumpGroupKind { dateJump, programme, saved, history, latestClip }`
  - `class CachedEditionClip` (programmeId, programmeName, dateId, broadcastDate, content)
  - `class QuickJumpEngine` with `QuickJumpResult search({required String rawQuery, required List<Programme> programmes, required List<String> pinnedProgrammeIds, required List<SavedVideoEntry> savedVideos, required List<WatchHistoryEntry> watchHistory, required List<CachedEditionClip> cachedClips, DateTime? now})`.

- [ ] **Step 1: Write failing tests for `BroadcastDateIndex` and `QuickJumpEngine`**

Cover:
- Duplicate calendar dates (`2021-06-08` with IDs `"10790"` and `"10789"`) preserved as ordered editions (`第 1 档`, `第 2 档`).
- `findClosestBroadcastDate`: exact match, missing mid-range date snapping to nearest earlier broadcast date, and date older than archive snapping to earliest available date.
- Date intent parsing: `今天`, `昨天`, `前天`, `2025-10-01`, `2025/10/1`, `2025.10.01`, `2025年10月1日`, `20251001`, `10-1`, `10月1日` (rolling future month-day back 1 year), rejecting impossible dates like `2025-02-30`, combined with programme query `xwlb 20251001`.
- Pinyin & Sichuan polyphone matching: `scxwlb` → `四川新闻联播`, `cq` / `chongqing` → `重庆` headline.
- Zero-query ranking: `节目` (max 6, pinned first) → `我的收藏` (max 3) → `最近观看` (max 3, excluding `contentId`s already present in `我的收藏`).
- Keyword ranking & dedup: `日期直达` → `节目` → `我的收藏` (max 4) → `观看历史` → `最新播出`, strictly deduplicated by `contentId` across clip groups.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/packages/sctv_domain && dart test`
Expected: FAIL.

- [ ] **Step 3: Implement `BroadcastDateIndex`, `PinyinMatcher`, and `QuickJumpEngine`**

Implement all three files with clean Dartdoc comments and export them from `lib/sctv_domain.dart`.

- [ ] **Step 4: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_domain && dart analyze && dart test`
Expected: 0 issues, all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add flutter/packages/sctv_domain
git commit -m "feat(flutter): add BroadcastDateIndex and lpinyin-backed QuickJumpEngine in sctv_domain"
```

---

### Task 3: `sctv_data` Network Layer (`Dio`) & Bounded Singleflight TTL `ProgrammeRepository`

**Files:**
- Modify: `flutter/pubspec.yaml` (add `packages/sctv_data` to `workspace`)
- Create: `flutter/packages/sctv_data/pubspec.yaml`
- Create: `flutter/packages/sctv_data/lib/sctv_data.dart`
- Create: `flutter/packages/sctv_data/lib/src/network/sctv_http_client.dart`
- Create: `flutter/packages/sctv_data/lib/src/network/upstream_programme_data_source.dart`
- Create: `flutter/packages/sctv_data/lib/src/repositories/programme_repository.dart`
- Test: `flutter/packages/sctv_data/test/network/upstream_programme_data_source_test.dart`
- Test: `flutter/packages/sctv_data/test/repositories/programme_repository_test.dart`

**Interfaces:**
- Consumes: `sctv_domain` models, validators, `CachedEditionClip`, `ProgrammeFailure`.
- Produces:
  - `Map<String, String> buildTrustedRefererHeaders(String url)` (returns `{'Referer': sctvRefererOrigin}` iff `isTrustedMediaUrl(url)` is true, else `{}`).
  - `Dio createSctvMetadataDio({HttpClientAdapter? adapter})` (`connectTimeout: 15s`, `receiveTimeout: 20s`, `followRedirects: false`, `maxRedirects: 0`, `validateStatus: 200..299`, trusted-host `Referer` interceptor).
  - `class UpstreamProgrammeDataSource` with `Future<List<Programme>> fetchProgrammes()`, `Future<List<BroadcastDate>> fetchDates(String programmeId)`, `Future<List<ProgrammeContent>> fetchContents(String programmeId, String dateId)`.
  - `class ProgrammeRepository` with `Future<List<Programme>> getProgrammes({bool forceRefresh = false})`, `Future<List<BroadcastDate>> getDates(String programmeId, {bool forceRefresh = false})`, `Future<List<ProgrammeContent>> getContents(String programmeId, String dateId, {bool forceRefresh = false})`, `Stream<List<CachedEditionClip>> watchCachedClips()`, `List<CachedEditionClip> get currentCachedClips`, `void clearCache()`.

- [ ] **Step 1: Create `packages/sctv_data/pubspec.yaml` and register in workspace**

Include dependencies: `sctv_domain`, `dio`, `drift`, `drift_flutter`, `sqlite3`, `shared_preferences`, `path_provider`, `background_downloader`, `path`; dev_dependencies: `flutter_test` (or `test`), `drift_dev`, `build_runner`, `lints`.

- [ ] **Step 2: Write failing network & repository tests**

Write tests using a custom fake `HttpClientAdapter` covering:
- Envelope `rs == 200` parsing of realistic upstream JSON fixtures (including 19-digit Snowflake IDs and duplicate calendar dates).
- Dirty item degradation in `contents/list`: one item with untrusted `video` degrades to `videoUrl == null, playable == false` without failing the rest of the day.
- `rs != 200` throws `BusinessFailure`; invalid JSON throws `MalformedFailure`; timeout throws `TimeoutFailure`.
- **Review Focus #2:** `302` redirect response is rejected (never followed); chunked stream without `Content-Length` exceeding `2 * 1024 * 1024` bytes aborts with `MalformedFailure`; `Referer` header is attached for `fscgc.scgchc.com` and omitted for `example.com`.
- `ProgrammeRepository`: TTL cache hits (5m/2m/1m), `forceRefresh: true` bypass, concurrent singleflight coalescing (2 simultaneous calls invoke datasource once), LRU eviction at 64 entries, and `watchCachedClips()` emission.

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd flutter && flutter pub get && cd packages/sctv_data && flutter test test/network test/repositories/programme_repository_test.dart`
Expected: FAIL.

- [ ] **Step 4: Implement `SctvHttpClient`, `UpstreamProgrammeDataSource`, and `ProgrammeRepository`**

Implement streaming byte-capped JSON reading (`ResponseType.stream`), `TrustedRefererInterceptor`, per-item degradation, and TTL + LRU + singleflight coalescing cache.

- [ ] **Step 5: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_data && dart analyze && flutter test test/network test/repositories/programme_repository_test.dart`
Expected: 0 issues, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add flutter/pubspec.yaml flutter/packages/sctv_data
git commit -m "feat(flutter): implement Dio upstream datasource and singleflight TTL cache in sctv_data"
```

---

### Task 4: `sctv_data` Drift SQLite Database, Preferences & Repositories

**Files:**
- Create: `flutter/packages/sctv_data/lib/src/database/sctv_database.dart`
- Create: `flutter/packages/sctv_data/lib/src/database/sctv_database.g.dart` (generated via `build_runner`)
- Create: `flutter/packages/sctv_data/lib/src/preferences/preferences_repository.dart`
- Create: `flutter/packages/sctv_data/lib/src/repositories/watch_history_repository.dart`
- Create: `flutter/packages/sctv_data/lib/src/repositories/saved_video_repository.dart`
- Modify: `flutter/packages/sctv_data/lib/sctv_data.dart`
- Test: `flutter/packages/sctv_data/test/database/sctv_database_test.dart`
- Test: `flutter/packages/sctv_data/test/preferences/preferences_repository_test.dart`

**Interfaces:**
- Consumes: `sctv_domain` models (`WatchHistoryEntry`, `SavedVideoEntry`, `DownloadTaskRecord`, `UserPreferences`).
- Produces:
  - `SctvDatabase` (Drift `schemaVersion = 1`, tables `watch_history`, `saved_videos`, `download_tasks`, constructor accepting `QueryExecutor` for in-memory testing and `SctvDatabase.open()` using `driftDatabase(name: 'sctv_mobile')`).
  - `WatchHistoryRepository`: `Stream<List<WatchHistoryEntry>> watchAll()`, `Future<WatchHistoryEntry?> getByContentId(String contentId)`, `Future<void> upsert(WatchHistoryEntry entry)` (atomic upsert + trim to 100), `Future<void> remove(String contentId)`, `Future<void> clearAll()`.
  - `SavedVideoRepository`: `Stream<List<SavedVideoEntry>> watchAll()`, `Stream<bool> watchIsSaved(String contentId)`, `Future<bool> toggle(SavedVideoEntry entry)` (returns new saved state; upsert trims to 500), `Future<void> save(SavedVideoEntry entry)` (for Undo restoring original `savedAtEpochMs`), `Future<void> remove(String contentId)`, `Future<void> clearAll()`.
  - `PreferencesRepository`: `Stream<UserPreferences> watch()`, `UserPreferences get current`, setters for `themeMode`, `useDynamicColor`, `togglePin(String programmeId)`, `defaultPlaybackSpeed`, `autoPlay`, `autoPlayNext`, `defaultDownloadQuality`, `wifiOnlyDownloads`.

- [ ] **Step 1: Define Drift tables & generate `sctv_database.g.dart`**

Author `sctv_database.dart` with `WatchHistoryTable`, `SavedVideosTable`, `DownloadTasksTable`, explicit snake_case SQL columns & indexes (`updated_at_epoch_ms`, `saved_at_epoch_ms`), and run `dart run build_runner build --delete-conflicting-outputs` inside `flutter/packages/sctv_data`.

- [ ] **Step 2: Write failing DAO, repository, and preferences tests**

Test with `NativeDatabase.memory()` and `SharedPreferences.setMockInitialValues({})`:
- `WatchHistoryRepository`: upsert ordering (`updatedAtEpochMs DESC`), 100-entry eviction cap, remove, clearAll.
- `SavedVideoRepository`: `toggle` inserts and returns `true`, second `toggle` deletes and returns `false`, `save` preserves original `savedAtEpochMs` for Undo, 500-entry cap eviction, `watchIsSaved` reactivity.
- `PreferencesRepository`: round-trip persistence for every field including independent `autoPlay` and `autoPlayNext`, and ordered `pinnedProgrammeIds` toggle.

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd flutter/packages/sctv_data && flutter test test/database test/preferences`
Expected: FAIL.

- [ ] **Step 4: Implement repositories and `PreferencesRepository`**

Implement `watch_history_repository.dart`, `saved_video_repository.dart`, `preferences_repository.dart`, and export them from `lib/sctv_data.dart`.

- [ ] **Step 5: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_data && dart analyze && flutter test`
Expected: 0 issues, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add flutter/packages/sctv_data
git commit -m "feat(flutter): add Drift SQLite database, history, bookmarks, and preferences repositories"
```

---

### Task 5: `sctv_data` Background Download Manager & Dual-Platform Export

**Files:**
- Create: `flutter/packages/sctv_data/lib/src/downloads/download_engine_adapter.dart`
- Create: `flutter/packages/sctv_data/lib/src/downloads/sctv_download_manager.dart`
- Create: `flutter/packages/sctv_data/lib/src/repositories/download_repository.dart`
- Modify: `flutter/packages/sctv_data/lib/sctv_data.dart`
- Test: `flutter/packages/sctv_data/test/downloads/sctv_download_manager_test.dart`

**Interfaces:**
- Consumes: `SctvDatabase`, `PreferencesRepository`, `isTrustedMediaUrl`, `buildTrustedRefererHeaders`, `sanitizeVideoFilename`, `DownloadTaskRecord`, `DownloadStatus`, `DownloadQuality`.
- Produces:
  - `abstract interface class DownloadEngineAdapter` (abstracting `background_downloader` + file existence/deletion so all queue/export/recovery logic is 100% unit-testable without OS services).
  - `class BackgroundDownloaderAdapter implements DownloadEngineAdapter` (production wrapper around `FileDownloader()`: Android `moveToSharedStorage(..., SharedStorage.video, directory: 'SCTV')`, iOS move into `Documents/SCTV/<filename>`, `allowPause: true`, `requiresWiFi`, native notifications).
  - `class DownloadRepository`: `Stream<List<DownloadTaskRecord>> watchAll()`, `Stream<int> watchActiveCount()`, `Future<DownloadTaskRecord?> getCompletedByContentId(String contentId)`, `Future<bool> verifyLocalFileExists(DownloadTaskRecord task)`, `Future<void> enqueue(DownloadRequest request)`, `Future<void> enqueueBatch(List<DownloadRequest> requests)`, `Future<void> pause(String contentId)`, `Future<void> resume(String contentId)`, `Future<void> pauseAll()`, `Future<void> resumeAll()`, `Future<void> retry(String contentId)`, `Future<void> cancel(String contentId)`, `Future<void> delete(String contentId, {required bool deleteLocalFile})`.

- [ ] **Step 1: Write failing tests for download queue, export, and external deletion**

Test using a `FakeDownloadEngineAdapter`:
- Untrusted URL rejected immediately with `ProgrammeFailure.malformed`; trusted URL passes `Referer: https://kscgc.scgchc.com/`.
- Quality selection respects `PreferencesRepository.defaultDownloadQuality` (`标清优先` falls back to `原画` when `standardVideoUrl == null`).
- Max **2 concurrent active downloads** enforced: enqueueing 4 items starts 2 immediately and queues 2; completing 1 automatically starts the next queued item.
- Pause/resume, `pauseAll`/`resumeAll`, and cancel transitions persist accurately to Drift.
- Completion triggers platform export (Android `Movies/SCTV` shared storage path; iOS `Documents/SCTV` path).
- **Review Focus #5:** `verifyLocalFileExists` detects externally deleted files cleanly without throwing, allowing `retry` to re-download cleanly.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/packages/sctv_data && flutter test test/downloads`
Expected: FAIL.

- [ ] **Step 3: Implement `DownloadEngineAdapter`, `SctvDownloadManager`, and `DownloadRepository`**

Implement the production `BackgroundDownloaderAdapter` (with throttled ~400 ms progress notifications and `initialize()` hook for app startup), concurrency queue manager, and `DownloadRepository`.

- [ ] **Step 4: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_data && dart analyze && flutter test`
Expected: 0 issues, all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add flutter/packages/sctv_data
git commit -m "feat(flutter): add background_downloader manager and dual-platform offline storage repository"
```

---

### Task 6: `sctv_ui` Brand Design System & Dual-Platform Adaptive Primitives

**Files:**
- Modify: `flutter/pubspec.yaml` (add `packages/sctv_ui` to `workspace`)
- Create: `flutter/packages/sctv_ui/pubspec.yaml`
- Create: `flutter/packages/sctv_ui/lib/sctv_ui.dart`
- Create: `flutter/packages/sctv_ui/lib/src/theme/sctv_theme.dart`
- Create: `flutter/packages/sctv_ui/lib/src/theme/sctv_extra_colors.dart`
- Create: `flutter/packages/sctv_ui/lib/src/adaptive/platform_adaptive.dart`
- Create: `flutter/packages/sctv_ui/lib/src/adaptive/adaptive_dialogs.dart`
- Create: `flutter/packages/sctv_ui/lib/src/adaptive/adaptive_scroll.dart`
- Create: `flutter/packages/sctv_ui/lib/src/adaptive/adaptive_feedback.dart`
- Create: `flutter/packages/sctv_ui/lib/src/widgets/sctv_image_cache_manager.dart`
- Create: `flutter/packages/sctv_ui/lib/src/widgets/sctv_poster_image.dart`
- Create: `flutter/packages/sctv_ui/lib/src/widgets/state_message_view.dart`
- Create: `flutter/packages/sctv_ui/lib/src/widgets/shimmer_skeleton.dart`
- Create: `flutter/packages/sctv_ui/lib/src/widgets/progress_overlay_bar.dart`
- Test: `flutter/packages/sctv_ui/test/adaptive/platform_adaptive_test.dart`
- Test: `flutter/packages/sctv_ui/test/widgets/sctv_poster_image_test.dart`

**Interfaces:**
- Consumes: `sctv_domain` (`isTrustedMediaUrl`, `sctvRefererOrigin`).
- Produces:
  - `SctvTheme.light({ColorScheme? dynamicScheme})` and `SctvTheme.dark({ColorScheme? dynamicScheme})` with `SctvExtraColors` `ThemeExtension` (`cinemaSurface`, `subtleSurface`, `dividerHairline`, `progressTrack`).
  - `bool isCupertinoPlatform(BuildContext context)`
  - `Future<bool> showAdaptiveConfirmDialog(BuildContext context, {required String title, required String message, required String confirmLabel, String cancelLabel = '取消', bool destructive = false})`
  - `Future<T?> showAdaptiveModalSheet<T>(BuildContext context, {required WidgetBuilder builder, String? title})`
  - `Widget AdaptiveSwitch({required bool value, required ValueChanged<bool>? onChanged})`
  - `ScrollPhysics adaptiveScrollPhysics(BuildContext context)`
  - `Page<T> buildAdaptivePage<T>({required BuildContext context, required LocalKey key, required Widget child})` (`CupertinoPage` on iOS, `MaterialPage` on Android)
  - `void showAdaptiveFeedback(BuildContext context, {required String message, String? actionLabel, VoidCallback? onAction})`
  - `class SctvDioImageFileService extends FileService` (enforcing `followRedirects: false` + trusted-host `Referer`) and `SctvImageCacheManager` (with `emptyCache()`).
  - `SctvPosterImage`, `StateMessageView`, `ShimmerSkeleton`, `ProgressOverlayBar`, `AdaptivePressCard`.

- [ ] **Step 1: Create `packages/sctv_ui/pubspec.yaml` and register in workspace**

Dependencies: `flutter`, `cupertino_icons`, `sctv_domain`, `dio`, `cached_network_image`, `flutter_cache_manager`, `dynamic_color`.

- [ ] **Step 2: Write failing dual-platform widget & image-service tests**

Verify:
- **Review Focus #5:** `showAdaptiveConfirmDialog` renders `CupertinoAlertDialog` under `TargetPlatform.iOS` and Material `AlertDialog` under `TargetPlatform.android`; `adaptiveScrollPhysics` returns `BouncingScrollPhysics` on iOS and `ClampingScrollPhysics` / M3 stretch on Android; `AdaptivePressCard` disables Material ink splash on iOS.
- **Review Focus #2:** `SctvDioImageFileService` rejects a `302` redirect and attaches `Referer` only for trusted hosts (`scgchc.com` / `sctv-tf.com`).
- `SctvPosterImage` renders deterministic studio-gradient fallback when `imageUrl` is null or invalid.

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd flutter && flutter pub get && cd packages/sctv_ui && flutter test`
Expected: FAIL.

- [ ] **Step 4: Implement theme, adaptive primitives, image cache manager, and shared widgets**

Implement all files cleanly with `#D92D3B` light / `#F04856` dark brand tokens, `#F6F6F8` / `#0D0F14` / `#050608` surfaces, and export via `lib/sctv_ui.dart`.

- [ ] **Step 5: Run tests and static analysis to verify pass**

Run: `cd flutter/packages/sctv_ui && flutter analyze && flutter test`
Expected: 0 issues, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add flutter/pubspec.yaml flutter/packages/sctv_ui
git commit -m "feat(flutter): add sctv_ui design system, Dio image cache, and iOS/Android adaptive primitives"
```

---

### Task 7: `sctv_mobile` App Scaffold, Native Android/iOS Config, DI Providers & Adaptive 3-Tab GoRouter Shell

**Files:**
- Modify: `flutter/pubspec.yaml` (add `apps/sctv_mobile` to `workspace`)
- Create: `flutter/apps/sctv_mobile/` via `flutter create --platforms=android,ios --org com.sctv.dl --project-name sctv_mobile` (then configure `applicationId = "com.sctv.dl.flutter"` and `PRODUCT_BUNDLE_IDENTIFIER = com.sctv.dl.flutter`)
- Modify: `flutter/apps/sctv_mobile/pubspec.yaml` (`resolution: workspace`)
- Modify: `flutter/apps/sctv_mobile/android/app/build.gradle.kts` (`minSdk = 31`, `compileSdk = 37`, `targetSdk = 37`, `applicationId = "com.sctv.dl.flutter"`)
- Create: `flutter/apps/sctv_mobile/android/app/src/main/res/xml/network_security_config.xml`
- Modify: `flutter/apps/sctv_mobile/android/app/src/main/AndroidManifest.xml`
- Modify: `flutter/apps/sctv_mobile/ios/Podfile` (`platform :ios, '15.0'`)
- Modify: `flutter/apps/sctv_mobile/ios/Runner/Info.plist` (ATS `sctv-tf.com`, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`, `NSPhotoLibraryAddOnlyUsageDescription`, `UIBackgroundModes`: `audio`, `fetch`)
- Create: `flutter/apps/sctv_mobile/lib/main.dart`
- Create: `flutter/apps/sctv_mobile/lib/app/providers.dart`
- Create: `flutter/apps/sctv_mobile/lib/app/routes.dart`
- Create: `flutter/apps/sctv_mobile/lib/app/adaptive_app_shell.dart`
- Create: `flutter/apps/sctv_mobile/lib/app/sctv_app.dart`
- Test: `flutter/apps/sctv_mobile/test/app/adaptive_app_shell_test.dart`

**Interfaces:**
- Consumes: `sctv_domain`, `sctv_data`, `sctv_ui`.
- Produces:
  - Riverpod providers in `lib/app/providers.dart`: `sctvDatabaseProvider`, `programmeRepositoryProvider`, `watchHistoryRepositoryProvider`, `savedVideoRepositoryProvider`, `downloadRepositoryProvider`, `preferencesRepositoryProvider`, `userPreferencesProvider`, `activeDownloadCountProvider`, `imageCacheManagerProvider`.
  - Typed route helpers in `lib/app/routes.dart`: `SctvRoutes.home`, `SctvRoutes.bookmarks`, `SctvRoutes.downloads`, `SctvRoutes.watch(...)`, `SctvRoutes.history`, `SctvRoutes.search`, `SctvRoutes.settings`.
  - `AdaptiveAppShell` (3 tabs: `首页`, `收藏`, `下载` with live active badge; `CupertinoTabBar` on iOS phone, M3 `NavigationBar` on Android phone, `NavigationRail` at width `≥ 600`).

- [ ] **Step 1: Scaffold `apps/sctv_mobile` and configure native Android & iOS files**

Run `flutter create --platforms=android,ios --org com.sctv.dl --project-name sctv_mobile flutter/apps/sctv_mobile`, update `pubspec.yaml` to `resolution: workspace` with all app dependencies, and apply the exact Android (`com.sctv.dl.flutter`, `minSdk = 31`, `network_security_config.xml`, foreground service permissions & `audio_service` declarations, `supportsPictureInPicture`, `enableOnBackInvokedCallback`) and iOS (`com.sctv.dl.flutter`, iOS `15.0`, `Info.plist` ATS + Files app + Photos description + `UIBackgroundModes`) configs from Section 3.2 of the spec.

- [ ] **Step 2: Write failing shell & routing widget tests**

Test `AdaptiveAppShell` and `SctvRouter` under:
- `TargetPlatform.iOS` (390×844): renders `CupertinoTabBar` with `首页 / 收藏 / 下载`, switches tabs preserving branch state, pushes `/history` hiding bottom bar.
- `TargetPlatform.android` (412×915): renders M3 `NavigationBar` with live download badge count.
- Tablet width (840×1180): renders `NavigationRail` on both platforms.

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd flutter && flutter pub get && cd apps/sctv_mobile && flutter test test/app/adaptive_app_shell_test.dart`
Expected: FAIL.

- [ ] **Step 4: Implement `providers.dart`, `routes.dart`, `adaptive_app_shell.dart`, `sctv_app.dart`, and `main.dart`**

Wire placeholder destinations for feature screens (replaced in Tasks 9–11) so the app shell compiles and routes cleanly end-to-end.

- [ ] **Step 5: Run tests and static analysis to verify pass**

Run: `cd flutter/apps/sctv_mobile && flutter analyze && flutter test test/app/adaptive_app_shell_test.dart`
Expected: 0 issues, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add flutter/pubspec.yaml flutter/apps/sctv_mobile
git commit -m "feat(flutter): scaffold sctv_mobile with native Android/iOS config and adaptive 3-tab GoRouter shell"
```

---

### Task 8: `sctv_mobile` Playback Engine (`SctvVideoEngine` + `better_native_video_player` + `audio_service`) & Gesture Surface

**Files:**
- Create: `flutter/apps/sctv_mobile/lib/player/sctv_video_engine.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/native_video_player_engine.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/sctv_audio_handler.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/sctv_playback_state.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/sctv_playback_controller.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/sctv_video_player_surface.dart`
- Create: `flutter/apps/sctv_mobile/lib/player/playback_settings_sheet.dart`
- Modify: `flutter/apps/sctv_mobile/lib/app/providers.dart`
- Modify: `flutter/apps/sctv_mobile/lib/main.dart` (init `SctvAudioHandler`)
- Test: `flutter/apps/sctv_mobile/test/player/sctv_playback_controller_test.dart`
- Test: `flutter/apps/sctv_mobile/test/player/sctv_video_player_surface_test.dart`

**Interfaces:**
- Consumes: `sctv_domain`, `WatchHistoryRepository`, `DownloadRepository`, `PreferencesRepository`, `buildTrustedRefererHeaders`.
- Produces:
  - `abstract interface class SctvVideoEngine` (`loadNetwork`, `loadFile`, `play`, `pause`, `seekTo`, `setSpeed`, `isPictureInPictureSupported`, `enablePictureInPicture`, `buildView`, `stateStream`, `dispose`).
  - `class NativeVideoPlayerEngine implements SctvVideoEngine` wrapping `better_native_video_player`.
  - `class SctvAudioHandler extends BaseAudioHandler` bridging Android `MediaSession` (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`) and iOS `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` + `audio_session` focus & becoming-noisy pause.
  - `sctvPlaybackControllerProvider` (`NotifierProvider<SctvPlaybackController, SctvPlaybackState>`): `loadQueue(...)`, `playIndex(int index)`, `togglePlayPause()`, `seekTo(Duration)`, `seekRelative(Duration)`, `switchQuality(DownloadQuality)`, `setSpeed(double)`, `setAutoPlay(bool)`, `setAutoPlayNext(bool)`, `retryCurrent()`, `playNext()`, `enterPictureInPicture()`, `stopAndClearSession()`.
  - `SctvVideoPlayerSurface` (portrait minimal overlay with compact scrubber + `⋮` `PlaybackSettingsSheet` + PiP trigger; landscape immersive fullscreen overlay + left-brightness / right-volume / horizontal-seek / double-tap ±10s & toggle / long-press 2x speed / screen lock gestures).

- [ ] **Step 1: Write failing tests for `SctvPlaybackController` and `SctvVideoPlayerSurface`**

Using a `FakeSctvVideoEngine`:
- **Review Focus #3:** Clip with verified local `标清` download starts locally with `标清 · 已离线` and zero network URL load; calling `switchQuality(DownloadQuality.original)` loads the online `videoUrl` with trusted `Referer` and preserves exact seek position and play state.
- **Review Focus #4:** With `autoPlay: false` and `autoPlayNext: true`, `loadQueue` / `playIndex` loads paused (`play()` not invoked), while natural clip completion advances to next playable clip and invokes `play()`, and `retryCurrent()` after an error invokes `play()`.
- Auto-resume seeks to saved `positionMs` when `> 5s` and `< 95%` of duration, surfacing `resumeHint` (`已从 MM:SS 继续播放` + `restartFromBeginning()`).
- Throttled 5s watch history save + immediate save on pause/stop; `stopAndClearSession()` pauses cleanly on Watch back exit.
- Portrait overlay shows `⋮` settings (`自动播放`, `自动连播`, `画质`, `倍速`) and PiP button when supported; landscape screen-lock disables seek/brightness/volume gestures.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/apps/sctv_mobile && flutter test test/player`
Expected: FAIL.

- [ ] **Step 3: Implement `SctvVideoEngine`, `NativeVideoPlayerEngine`, `SctvAudioHandler`, `SctvPlaybackController`, and `SctvVideoPlayerSurface`**

Verify `better_native_video_player` API signatures in the resolved pub cache before writing `native_video_player_engine.dart` so there are zero API mismatches, and keep all plugin calls encapsulated inside `native_video_player_engine.dart`.

- [ ] **Step 4: Run tests and static analysis to verify pass**

Run: `cd flutter/apps/sctv_mobile && flutter analyze && flutter test test/player`
Expected: 0 issues, all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add flutter/apps/sctv_mobile
git commit -m "feat(flutter): implement SctvVideoEngine, audio_service handler, and gesture player surface"
```

---

### Task 9: `sctv_mobile` Home & Quick Jump Search Features

**Files:**
- Create: `flutter/apps/sctv_mobile/lib/features/home/home_controller.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/home/home_screen.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/home/widgets/spotlight_carousel.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/home/widgets/continue_watching_shelf.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/home/widgets/programme_grid.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/search/search_controller.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/search/search_screen.dart`
- Modify: `flutter/apps/sctv_mobile/lib/app/routes.dart` (wire `HomeScreen` & `SearchScreen`)
- Test: `flutter/apps/sctv_mobile/test/features/home/home_screen_test.dart`
- Test: `flutter/apps/sctv_mobile/test/features/search/search_screen_test.dart`

**Interfaces:**
- Consumes: `ProgrammeRepository`, `WatchHistoryRepository`, `SavedVideoRepository`, `PreferencesRepository`, `QuickJumpEngine`, `SctvRoutes`, `sctv_ui`.
- Produces: `HomeScreen`, `SearchScreen` (zero imports from any other feature folder).

- [ ] **Step 1: Write failing Home and Search tests**

Verify:
- Home loads programmes + latest spotlight editions (preserving multi-item carousel even when only 1 programme is pinned — never collapsing to 1 card), shows `继续观看` shelf when history is non-empty with `全部 ›` triggering `SctvRoutes.history`, sorts pinned programmes first in `节目广场`, and supports pin/unpin toggle.
- Search filters locally with zero extra network calls, shows zero-query date chips (`今天`, `昨天`, `前天`) + pinned programmes + recent bookmarks/history, and displays grouped results (`日期直达`, `节目`, `我的收藏`, `观看历史`, `最新播出`).

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/apps/sctv_mobile && flutter test test/features/home test/features/search`
Expected: FAIL.

- [ ] **Step 3: Implement Home & Search controllers and screens**

Implement infinite-loop `SpotlightCarousel`, `ContinueWatchingShelf`, responsive `ProgrammeGrid` (2-col phone / 3–5-col tablet), top search pill + Settings gear button, and full-screen `SearchScreen` with adaptive back/scroll behavior.

- [ ] **Step 4: Run tests and static analysis to verify pass**

Run: `cd flutter/apps/sctv_mobile && flutter analyze && flutter test test/features/home test/features/search`
Expected: 0 issues, all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add flutter/apps/sctv_mobile/lib/features/home flutter/apps/sctv_mobile/lib/features/search flutter/apps/sctv_mobile/lib/app/routes.dart flutter/apps/sctv_mobile/test/features/home flutter/apps/sctv_mobile/test/features/search
git commit -m "feat(flutter): implement Home screen and Quick Jump Search feature"
```

---

### Task 10: `sctv_mobile` Watch Feature (Online Archive, 10-Year Calendar, Batch Download & Offline Mode)

**Files:**
- Create: `flutter/apps/sctv_mobile/lib/features/watch/watch_controller.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/watch_screen.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/widgets/watch_action_bar.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/widgets/date_navigator_strip.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/widgets/historical_calendar_sheet.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/widgets/episodes_list_section.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/watch/widgets/offline_watch_body.dart`
- Modify: `flutter/apps/sctv_mobile/lib/app/routes.dart` (wire `WatchScreen`)
- Test: `flutter/apps/sctv_mobile/test/features/watch/watch_screen_test.dart`

**Interfaces:**
- Consumes: `ProgrammeRepository`, `SavedVideoRepository`, `WatchHistoryRepository`, `DownloadRepository`, `sctvPlaybackControllerProvider`, `SctvVideoPlayerSurface`, `BroadcastDateIndex`, `SctvRoutes`, `sctv_ui`.
- Produces: `WatchScreen({required String programmeId, String? dateId, String? dateFallback, String? videoId, String? offlineContentId})`.

- [ ] **Step 1: Write failing Watch screen & controller tests**

Verify:
- Portrait online mode shows sticky 16:9 player, title/meta, equal-width 3-button bar (`下载`, `收藏 / 已收藏`, `分享`) with zero `搜本期` / `已置顶` / playback buttons below the player, and clean episode rows with no bookmark icon.
- Tapping `收藏` toggles to `已收藏` via `SavedVideoRepository` with haptic feedback and feedback banner.
- `dateFallback` snaps to closest available broadcast date and shows fallback notice banner; multi-edition day displays `第 1 档 / 第 2 档` chips; 10-year calendar sheet disables unavailable dates.
- Long-pressing a playable episode row (or tapping `批量下载`) enters contextual multi-select, skips unplayable (`暂无视频`) rows, and enqueues selected items via `DownloadRepository.enqueueBatch`.
- Offline Watch Mode (`offlineContentId` set) starts local playback with **zero** `ProgrammeRepository` calls, displays `已下载视频` queue, and offers `在线查看该节目 ›`.
- Tablet width (`≥ 600`) renders 2-pane side-by-side layout.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/apps/sctv_mobile && flutter test test/features/watch`
Expected: FAIL.

- [ ] **Step 3: Implement Watch controller, portrait/tablet layouts, 10-year calendar sheet, batch select, and offline mode**

Ensure navigating back out of `WatchScreen` invokes `stopAndClearSession()` cleanly and sharing uses `share_plus` (sharing local video file if downloaded, otherwise episode title & broadcast info).

- [ ] **Step 4: Run tests and static analysis to verify pass**

Run: `cd flutter/apps/sctv_mobile && flutter analyze && flutter test test/features/watch`
Expected: 0 issues, all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add flutter/apps/sctv_mobile/lib/features/watch flutter/apps/sctv_mobile/lib/app/routes.dart flutter/apps/sctv_mobile/test/features/watch
git commit -m "feat(flutter): implement Watch screen with 10-year calendar, batch downloads, and offline mode"
```

---

### Task 11: `sctv_mobile` Bookmarks, Downloads, History & Settings Features + Live Emulator Verification

**Files:**
- Create: `flutter/apps/sctv_mobile/lib/features/bookmarks/bookmarks_screen.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/downloads/downloads_screen.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/downloads/widgets/download_task_card.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/history/history_screen.dart`
- Create: `flutter/apps/sctv_mobile/lib/features/settings/settings_screen.dart`
- Modify: `flutter/apps/sctv_mobile/lib/app/routes.dart` (wire all 4 screens)
- Test: `flutter/apps/sctv_mobile/test/features/bookmarks/bookmarks_screen_test.dart`
- Test: `flutter/apps/sctv_mobile/test/features/downloads/downloads_screen_test.dart`
- Test: `flutter/apps/sctv_mobile/test/features/history/history_screen_test.dart`
- Test: `flutter/apps/sctv_mobile/test/features/settings/settings_screen_test.dart`

**Interfaces:**
- Consumes: `SavedVideoRepository`, `WatchHistoryRepository`, `DownloadRepository`, `PreferencesRepository`, `ProgrammeRepository`, `imageCacheManagerProvider`, `SctvRoutes`, `sctv_ui`, `share_plus`, `gal`.
- Produces: `BookmarksScreen`, `DownloadsScreen`, `HistoryScreen`, `SettingsScreen`.

- [ ] **Step 1: Write failing tests for Bookmarks, Downloads, History, and Settings**

Verify:
- `BookmarksScreen`: top bar has `我的收藏` + confirmed `清空` when non-empty and **zero** history icon; displays linked watch progress bar; `Dismissible` swipe removes entry and Undo restores it with original `savedAtEpochMs`.
- `DownloadsScreen`: renders `CupertinoSlidingSegmentedControl` on `TargetPlatform.iOS` and M3 `SegmentedButton` on `TargetPlatform.android`; active queue supports pause/resume/cancel/retry & pause-all/resume-all; completed card shows clean layout (`Movies/SCTV` on Android / `文件 · SCTV` + `保存到相册` on iOS), offline tap opens `/watch?offlineContentId=...`, delete dialog offers `同时删除本地视频文件`, and **Review Focus #5** missing file shows `文件已移除 · 重新下载`.
- `HistoryScreen`: Level-2 route with back button, swipe-to-delete + Undo, confirmed `清空`.
- `SettingsScreen`: exposes theme mode, Android-only dynamic color toggle (hidden on iOS), `自动播放`, `自动连播`, `默认倍速`, `默认下载画质`, `仅 Wi-Fi 下载`, platform storage location description, and `清除图片与元数据缓存`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd flutter/apps/sctv_mobile && flutter test test/features/bookmarks test/features/downloads test/features/history test/features/settings`
Expected: FAIL.

- [ ] **Step 3: Implement Bookmarks, Downloads, History, and Settings screens and wire routes**

Implement all four feature screens cleanly and replace remaining route placeholders in `lib/app/routes.dart`.

- [ ] **Step 4: Run full workspace tests and static analysis**

Run:
```bash
cd flutter/packages/sctv_domain && dart analyze && dart test
cd ../sctv_data && dart analyze && flutter test
cd ../sctv_ui && flutter analyze && flutter test
cd ../../apps/sctv_mobile && flutter analyze && flutter test
```
Expected: 0 analyzer warnings/errors, 100% unit & widget tests PASS.

- [ ] **Step 5: Build debug APK and live-verify on `Pixel_10_Pro` (`emulator-5554`)**

Run `cd flutter/apps/sctv_mobile && flutter build apk --debug`, install `build/app/outputs/flutter-apk/app-debug.apk` onto `emulator-5554` (verifying coexistence with `com.sctv.dl`), launch `com.sctv.dl.flutter`, and capture live screenshots verifying Home, Bookmarks, Downloads, History detail, Watch (portrait/landscape/settings sheet), Search, and Settings.

- [ ] **Step 6: Commit**

```bash
git add flutter/apps/sctv_mobile
git commit -m "feat(flutter): implement Bookmarks, Downloads, History, and Settings screens"
```
