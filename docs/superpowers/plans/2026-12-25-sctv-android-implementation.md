# SCTV Native Android Client Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a standalone, direct-connect native Android application under `android/` that matches all capabilities of the SCTV web client while delivering a native Material 3 Expressive experience, gesture-driven Media3 playback, and a resumable `MediaStore` download manager.

**Architecture:** Official 2026 multi-module Android architecture (`build-logic` Convention Plugins + `core:{model, network, database, datastore, data, download, player, designsystem}` + `feature:{home, watch, search, downloads, history, settings}` + `app`) with strict unidirectional dependencies. Pure domain rules, URL allowlisting, UTF-8 filename sanitization, date indexing, and Quick Jump pinyin/date ranking live in pure-JVM `core:model`; metadata (Ktor Client), images (Coil 3), playback (Media3 `OkHttpDataSource`), and resumable 500 MB+ downloads all share one underlying `OkHttpClient` pool.

**Tech Stack:** Gradle 9, AGP 9.x (built-in Kotlin, no `org.jetbrains.kotlin.android`), Kotlin 2.2+, Jetpack Compose + Material 3 Expressive + Adaptive (`NavigationSuiteScaffold`, `SupportingPaneScaffold`), Jetpack Navigation 3 (`androidx.navigation3`), Jetpack Media3 (`ExoPlayer`, `MediaSessionService`, `media3-ui-compose-material3`, `media3-datasource-okhttp`), Ktor Client (`ktor-client-okhttp`), OkHttp 5, `kotlinx.serialization`, Room + KSP, Preferences DataStore, WorkManager, Hilt + KSP, Coil 3, JUnit 5, Turbine.

**Spec:** `docs/superpowers/specs/2026-12-25-sctv-android-design.md`

---

## Global Constraints

- **Location & Standalone Mode:** All Android project files live under `android/` at repo root; completely direct-connect to `https://gw.scgchc.com` and SCTV CDNs with zero dependency on `packages/server`.
- **SDK & Build Floor:** `minSdk = 31` (Android 12+), `compileSdk = 37`, `targetSdk = 37`; AGP 9.x built-in Kotlin (never apply `org.jetbrains.kotlin.android` on Android modules); KSP ≥ `2.3.6` and Hilt ≥ `2.59.2`.
- **Security Invariants:**
  - `ENTITY_ID_PATTERN = ^[A-Za-z0-9_-]{1,64}$`; all upstream IDs remain `String` (19-digit Snowflake IDs).
  - `isTrustedMediaUrl` allows only `http`/`https`, standard ports, no userinfo (`@`), no backslashes, no IPv4/IPv6 literals, host equal to or subdomain of `scgchc.com` or `sctv-tf.com`.
  - Inject `Referer: https://kscgc.scgchc.com/` **only** when `isTrustedMediaUrl(url)` is true.
  - Disable redirect following (`followRedirects = false`) on metadata, media streaming, and downloads; reject all 3xx responses.
  - Cap buffered upstream metadata responses at **2 MiB** (`2 * 1024 * 1024` bytes) before UTF-8/JSON decoding.
  - `network_security_config.xml`: `base-config cleartextTrafficPermitted="false"`, allowing cleartext **only** for `sctv-tf.com` (`includeSubdomains="true"`) for legacy 2017 archives.
- **Native UX Invariants:**
  - 3-Tab shell (`首页`, `下载` with active badge, `历史`) + top M3 `SearchBar` → `SearchView`.
  - All playback controls (`原画/标清`, `倍速`, `自动连播`, `PiP`, `全屏`, `锁屏`, `选集`) live inside the player; Watch below-player action bar has only `下载视频` and `分享` (no playback controls, no `搜本期`, no `已置顶`).
  - Back from `WatchScreen` pauses playback (no global mini-player); Home swipe enters Android 12+ auto-PiP (closing PiP pauses); screen lock continues audio via `SctvPlaybackService` (`MediaSessionService`); tapping media notification routes via `MainActivity(singleTop)` back to `WatchScreen`.
- **Code Style & Git Hygiene (User Required):**
  - Clean Kotlin formatting with **logical blank lines** separating setup, validation, branching, and return blocks, plus **detailed KDoc and intent-explaining inline comments** on public types, invariants, and non-obvious logic.
  - **Commit per logical module/feature group** using descriptive conventional commit messages (`build(android): ...`, `feat(android/core-model): ...`, etc.) — **never** batch everything into one commit and **never** use meaningless `phase*` commit messages.

## Review Focus

1. **Legacy 2017 `http://h264.sctv-tf.com` archives & 404 degradation:** `network_security_config.xml` allows cleartext strictly on `sctv-tf.com`, `isTrustedMediaUrl` accepts `http://` on `sctv-tf.com`, and 404 covers/videos degrade cleanly (gradient poster + inline retry/next player overlay) — pinned in Tasks 1, 2, 4, and 9.
2. **Duplicate calendar dates (multi-edition days) & missing-date Quick Jump fallback:** `BroadcastDateIndex` preserves duplicate `YYYY-MM-DD` entries as ordered editions (`第 1 档`/`第 2 档`), and `findClosestBroadcastDate` snaps non-broadcast dates to nearest earlier (or earliest available) with snackbar — pinned in Tasks 2, 3, and 11.
3. **500 MB+ resumable download recovery & external Gallery deletion:** `ResumableHttpDownloader` handles `206` append, `200` reset, `416` clean restart, and 3xx rejection; `MediaSourceResolver` and `DownloadsViewModel` detect externally deleted `MediaStore` URIs without crashing — pinned in Tasks 6, 7, and 12.
4. **Hostile/dirty upstream payloads & filename byte bounds:** 2 MiB streaming cap aborts oversize metadata; single dirty `contents/list` row degrades only itself (`playable = false`); filenames with `\u3000`, illegal chars, and unpaired UTF-16 surrogates clamp cleanly to `<= 180` UTF-8 bytes — pinned in Tasks 2 and 4.
5. **Watch playback lifecycle & quality-aware local-first switching:** Back and PiP dismiss pause cleanly; screen lock continues background audio + 5s Room progress persistence via `SctvPlaybackService`; offline mode (`offlineContentId`) issues zero network calls; switching `原画`/`标清` preserves position and overrides local playback when quality differs — pinned in Tasks 6, 9, 11, and 12.

---

### Task 1: Gradle 9 + AGP 9 Multi-Module Workspace & `build-logic` Convention Plugins

**Files:**
- Create: `android/settings.gradle.kts`
- Create: `android/build.gradle.kts`
- Create: `android/gradle.properties`
- Create: `android/gradle/libs.versions.toml`
- Create: `android/gradle/wrapper/gradle-wrapper.properties` (+ `gradlew`, `gradlew.bat`, `gradle-wrapper.jar`)
- Create: `android/build-logic/settings.gradle.kts`
- Create: `android/build-logic/convention/build.gradle.kts`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/JvmLibraryConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidLibraryConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidApplicationConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidComposeConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidHiltConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidRoomConventionPlugin.kt`
- Create: `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/AndroidFeatureConventionPlugin.kt`
- Create: `android/app/src/main/res/xml/network_security_config.xml`
- Create: `android/app/src/main/AndroidManifest.xml`
- Create: Initial module `build.gradle.kts` files for `app`, `core:{model, network, database, datastore, data, download, player, designsystem}`, `feature:{home, watch, search, downloads, history, settings}`

**Interfaces:**
- Produces: Convention plugin IDs `sctv.jvm.library`, `sctv.android.library`, `sctv.android.application`, `sctv.android.compose`, `sctv.android.hilt`, `sctv.android.room`, `sctv.android.feature`, and centralized Version Catalog `libs` targeting `compileSdk = 37`, `targetSdk = 37`, `minSdk = 31`, Java 17 bytecode on JDK 21.

- [ ] **Step 1: Bootstrap Gradle wrapper and verify latest resolvable AGP 9 / Kotlin / KSP / Jetpack versions**

Use `android create empty-activity` in a temporary scratch folder (or query Google Maven / Gradle wrapper) to obtain an authentic Gradle 9 wrapper (`gradlew`, `gradle-wrapper.jar`) and verify exact resolvable patch versions for AGP 9.x, Kotlin 2.2+, KSP ≥ 2.3.6, Compose BOM, Navigation 3, Media3, Hilt ≥ 2.59.2, Ktor 3, OkHttp 5, Room, DataStore, WorkManager, and Coil 3. Ensure `android/local.properties` points to `/Users/by291/Library/Android/sdk` (gitignored via `android/.gitignore`).

- [ ] **Step 2: Author `android/gradle/libs.versions.toml`, `android/settings.gradle.kts`, `android/build.gradle.kts`, and `android/gradle.properties`**

Include `build-logic` via `includeBuild("build-logic")`, declare all 15 workspace modules (`:app`, 8 `:core:*`, 6 `:feature:*`), enable `TYPESAFE_PROJECT_ACCESSORS`, set `org.gradle.configuration-cache=true`, `org.gradle.parallel=true`, `android.useAndroidX=true`, and **do not** declare or apply `org.jetbrains.kotlin.android` in Android modules (AGP 9 built-in Kotlin).

- [ ] **Step 3: Implement the 7 `build-logic` Convention Plugins**

Implement each plugin in `android/build-logic/convention/src/main/kotlin/com/sctv/dl/buildlogic/` with clear KDoc comments:
- `sctv.jvm.library`: applies `org.jetbrains.kotlin.jvm`, configures JVM toolchain 17 + JUnit 5 `useJUnitPlatform()`.
- `sctv.android.library`: applies `com.android.library`, sets `compileSdk = 37`, `minSdk = 31`, `compileOptions` Java 17, JUnit 5/unit-test options.
- `sctv.android.application`: applies `com.android.application`, sets `compileSdk = 37`, `targetSdk = 37`, `minSdk = 31`, `applicationId = "com.sctv.dl"`, version `1.0.0`.
- `sctv.android.compose`: applies `org.jetbrains.kotlin.plugin.compose`, enables `buildFeatures.compose = true`, adds Compose BOM + Material 3 + tooling preview.
- `sctv.android.hilt`: applies `com.google.devtools.ksp` + `com.google.dagger.hilt.android`, adds `hilt-android` and `ksp(hilt-compiler)`.
- `sctv.android.room`: applies `com.google.devtools.ksp` + `androidx.room`, configures schema directory `$projectDir/schemas`, adds Room runtime/ktx/compiler.
- `sctv.android.feature`: applies `sctv.android.library`, `sctv.android.compose`, `sctv.android.hilt`, and wires common `core:model`, `core:data`, `core:designsystem`, lifecycle-runtime-compose, and navigation3 runtime dependencies.

- [ ] **Step 4: Add `network_security_config.xml`, baseline `AndroidManifest.xml`, and module `build.gradle.kts` files**

In `android/app/src/main/res/xml/network_security_config.xml`: set `<base-config cleartextTrafficPermitted="false" />` and `<domain-config cleartextTrafficPermitted="true"><domain includeSubdomains="true">sctv-tf.com</domain></domain-config>`.
In `AndroidManifest.xml`: declare `INTERNET`, `ACCESS_NETWORK_STATE`, `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `android:networkSecurityConfig="@xml/network_security_config"`, and `android:enableOnBackInvokedCallback="true"`.

- [ ] **Step 5: Verify Gradle sync and build graph**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android tasks --group=verification`
Expected: `BUILD SUCCESSFUL` with all 15 modules configured and zero AGP 9 / KSP / Hilt plugin conflicts.

- [ ] **Step 6: Commit**

```bash
git add android/
git commit -m "build(android): scaffold Gradle 9 multi-module workspace and build-logic conventions"
```

---

### Task 2: Pure JVM Domain Layer (`core:model`) — Models, Validators, Filename Sanitizer & Date Index

**Files:**
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/UpstreamConstants.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/ProgrammeModels.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/ProgrammeFailure.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/EntityValidators.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/FilenameSanitizer.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/BroadcastDateIndex.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/EntityValidatorsTest.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/FilenameSanitizerTest.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/BroadcastDateIndexTest.kt`

**Interfaces:**
- Produces:
  - Constants: `UPSTREAM_API_ORIGIN = "https://gw.scgchc.com"`, `DEFAULT_IMAGE_ORIGIN = "https://kscgc.scgchc.com"`, `MEDIA_REFERER = "https://kscgc.scgchc.com/"`, `MAXIMUM_METADATA_BODY_BYTES = 2 * 1024 * 1024`, `DEFAULT_REQUEST_TIMEOUT_MS = 20_000L`, `MAXIMUM_FILENAME_UTF8_BYTES = 180`.
  - Data classes: `Programme(id, name, coverUrl)`, `BroadcastDate(id, date)`, `ProgrammeContent(id, title, coverUrl, videoUrl, standardVideoUrl, pubTime, playable)`, `WatchHistoryEntry`, `DownloadQuality` (`ORIGINAL`, `STANDARD`), `DownloadStatus` (`QUEUED`, `DOWNLOADING`, `PAUSED`, `COMPLETED`, `FAILED`, `CANCELED`), `DownloadTask`, `ThemeMode` (`SYSTEM`, `LIGHT`, `DARK`), `UserPreferences`.
  - Exception: `ProgrammeFailure(kind: ProgrammeFailureKind, message: String, httpStatus: Int? = null, cause: Throwable? = null) : RuntimeException(message, cause)`.
  - Functions: `validateEntityId(raw: String): String`, `isTrustedMediaUrl(raw: String?): Boolean`, `normalizeCoverUrl(raw: String?): String?`, `sanitizeVideoFilename(title: String, date: String? = null): String`.
  - Index: `BroadcastDateIndex.from(dates: List<BroadcastDate>)` with `uniqueDates`, `byDate`, `editionsFor(isoDate)`, `availableDates`, `earliestDate`, `latestDate`, `previousDateId(currentDateId)`, `nextDateId(currentDateId)`, `findClosestBroadcastDate(targetIsoDate: String): BroadcastDate?`.

- [ ] **Step 1: Write failing unit tests for validators, filename sanitization, and date indexing**

Write JUnit 5 tests asserting:
- `validateEntityId` accepts 19-digit Snowflake strings (`"2136054622989758465"`) and rejects `"../etc"`, `""`, spaces, and >64 chars with `ProgrammeFailure(kind = MALFORMED)`.
- `isTrustedMediaUrl` accepts `https://fscgc.scgchc.com/a.mp4`, `https://fscgc.sctv-tf.com/a.mp4`, and legacy `http://h264.sctv-tf.com/a.mp4`; rejects `https://evil.com/a.mp4`, `https://scgchc.com.evil.com/a.mp4`, `https://user@fscgc.scgchc.com/a.mp4`, `https://@fscgc.scgchc.com/a.mp4`, `https://fscgc.scgchc.com:8443/a.mp4`, `http://127.0.0.1/a.mp4`, `http://[::1]/a.mp4`, backslashes, and trailing dots.
- `normalizeCoverUrl` resolves `/sctv/1/cover.jpg` to `https://kscgc.scgchc.com/sctv/1/cover.jpg`, rejects `//evil.com/a.jpg` and `/\evil.com/a.jpg` (`null`), and preserves absolute `http`/`https` URLs.
- `sanitizeVideoFilename` collapses `\u3000`, strips `/\:*?"<>|` and unpaired UTF-16 surrogates (`\uD800`), falls back to `video.mp4` / `2026-12-25_video.mp4`, and clamps 120-character Chinese titles (and emoji surrogate pairs) to `<= 180` UTF-8 bytes without splitting code points.
- `BroadcastDateIndex` preserves duplicate dates (`2021-06-08` with `id = "10790"` and `"10789"`), returns exact match first, snaps missing mid-range date to nearest earlier broadcast date, and snaps pre-archive dates to `earliestDate`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:model:test`
Expected: Compilation FAIL (missing domain classes/functions).

- [ ] **Step 3: Implement domain models, `ProgrammeFailure`, `EntityValidators`, `FilenameSanitizer`, and `BroadcastDateIndex`**

Keep `core:model` 100% pure JVM Kotlin (zero Android imports). Match `packages/core` validation and UTF-8 code-point iteration semantics verbatim, using `java.time.LocalDate` for strict calendar validation and clean KDoc on every public API.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:model:test`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/model/
git commit -m "feat(android/core-model): add domain models, URL allowlist, filename sanitizer, and date index"
```

---

### Task 3: Pure JVM Quick Jump Search Engine (`core:model`) — Date Parser, Pinyin Matcher & Ranking

**Files:**
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/search/QuickJumpQueryParser.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/search/PinyinMatcher.kt`
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/search/QuickJumpEngine.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/search/QuickJumpQueryParserTest.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/search/PinyinMatcherTest.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/search/QuickJumpEngineTest.kt`

**Interfaces:**
- Consumes: `Programme`, `ProgrammeContent`, `WatchHistoryEntry` from Task 2.
- Produces:
  - `ParsedDateIntent(isoDate: String, label: String)` and `ParsedSearchQuery(raw: String, keyword: String, dateIntent: ParsedDateIntent?)` via `parseQuickJumpQuery(rawQuery: String, referenceDate: LocalDate = LocalDate.now()): ParsedSearchQuery`.
  - `PinyinMatcher.scoreMatch(query: String, target: String): Int` (0 = no match, ordered 100..30: exact, raw prefix, raw substring, initials prefix, initials substring, full-pinyin prefix, full-pinyin substring, multi-token AND).
  - `QuickJumpEngine.search(query, programmes, pinnedIds, historyEntries, cachedClips, referenceDate): List<QuickJumpGroup>` returning typed `QuickJumpItem`s (`DateJump`, `ProgrammeItem`, `HistoryItem`, `CachedClipItem`) with `QuickJumpAction`.

- [ ] **Step 1: Write failing unit tests for date parsing, pinyin matching, and Quick Jump ranking**

Tests must assert:
- `parseQuickJumpQuery("xwlb 20251001", LocalDate.of(2026, 12, 25))` → `keyword = "xwlb"`, `dateIntent = ParsedDateIntent("2025-10-01", "2025-10-01")`.
- Relative keywords `今天`, `昨天`, `前天` resolve accurately relative to `referenceDate`.
- Month-day without year (`12-20` on `2026-01-10`) rolls back 1 year to `2025-12-20`; invalid calendar dates (`2025-02-30`, `99999999`) are ignored as ordinary keywords.
- `PinyinMatcher.scoreMatch` matches `scxwlb` / `xwlb` → `四川新闻联播`, `zasc` → `早安四川`, `cq` and `chongqing` → `重庆` (polyphone), and ranks exact/prefix higher than substring.
- `QuickJumpEngine.search` returns pinned programmes + top 3 recent history on empty query; puts `日期直达` first when `dateIntent` is present; deduplicates cached clips already present in `观看历史`; marks `playable = false` clips as disabled (`playable = false`).

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:model:test`
Expected: FAIL.

- [ ] **Step 3: Implement `QuickJumpQueryParser`, `PinyinMatcher`, and `QuickJumpEngine`**

Add a lightweight pure-JVM pinyin library (e.g., `com.belerweb:pinyin4j` or `io.github.biezhi:TinyPinyin` pure-JVM artifact) to `core:model` with explicit polyphone override map for common Sichuan/news characters (`重`, `长`, `乐`, `行`, `朝`, `都`, `藏`, `广`) and bounded per-target memoization cache.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:model:test`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/gradle/libs.versions.toml android/core/model/
git commit -m "feat(android/core-model): add Quick Jump date parser, pinyin matcher, and ranking engine"
```

---

### Task 4: Unified Network Layer (`core:network`) — Shared `OkHttpClient`, Ktor Client & Upstream Parsers

**Files:**
- Create: `android/core/network/src/main/kotlin/com/sctv/dl/core/network/NetworkQualifiers.kt`
- Create: `android/core/network/src/main/kotlin/com/sctv/dl/core/network/TrustedRefererInterceptor.kt`
- Create: `android/core/network/src/main/kotlin/com/sctv/dl/core/network/UpstreamEnvelopeParser.kt`
- Create: `android/core/network/src/main/kotlin/com/sctv/dl/core/network/UpstreamProgrammeDataSource.kt`
- Create: `android/core/network/src/main/kotlin/com/sctv/dl/core/network/di/NetworkModule.kt`
- Test: `android/core/network/src/test/kotlin/com/sctv/dl/core/network/TrustedRefererInterceptorTest.kt`
- Test: `android/core/network/src/test/kotlin/com/sctv/dl/core/network/UpstreamProgrammeDataSourceTest.kt`

**Interfaces:**
- Consumes: `Programme`, `BroadcastDate`, `ProgrammeContent`, `ProgrammeFailure`, `validateEntityId`, `isTrustedMediaUrl`, `normalizeCoverUrl`, `UPSTREAM_API_ORIGIN`, `MEDIA_REFERER`, `MAXIMUM_METADATA_BODY_BYTES`, `DEFAULT_REQUEST_TIMEOUT_MS` from `core:model`.
- Produces:
  - Hilt qualifiers: `@BaseOkHttp`, `@MediaOkHttp` (derived via `baseClient.newBuilder()` sharing `ConnectionPool` and `Dispatcher`).
  - `interface UpstreamProgrammeDataSource` with `suspend fun fetchProgrammes(): List<Programme>`, `suspend fun fetchDates(programmeId: String): List<BroadcastDate>`, `suspend fun fetchContents(programmeId: String, dateId: String): List<ProgrammeContent>`.

- [ ] **Step 1: Write failing unit tests for `TrustedRefererInterceptor` and `UpstreamProgrammeDataSource`**

Write JUnit 5 tests using OkHttp `MockWebServer` and Ktor `MockEngine`:
- `TrustedRefererInterceptor` adds `Referer: https://kscgc.scgchc.com/` to `https://fscgc.scgchc.com/v.mp4` and `http://h264.sctv-tf.com/v.mp4`, and **omits** `Referer` on `https://example.com/v.mp4` and `https://fscgc.scgchc.com:8443/v.mp4`.
- `UpstreamProgrammeDataSource`:
  - Parses real-shaped programme, date (including duplicate dates), and content payloads (including 19-digit string IDs and relative covers).
  - Degrades only a dirty content row (missing or untrusted `video` URL) to `videoUrl = null, playable = false` while keeping sibling items playable.
  - Maps `rs != 200` to `ProgrammeFailure(BUSINESS, error)`, missing `data` on `rs == 200` to `MALFORMED`, HTTP 302 to `HTTP(302)`, HTTP 500 to `HTTP(500)`.
  - Aborts responses exceeding `MAXIMUM_METADATA_BODY_BYTES` (tested with small configurable `maxBodyBytes` cap) with `ProgrammeFailure(MALFORMED)` both via `Content-Length` pre-check and streaming chunk limit.
  - Maps socket/request timeouts to `ProgrammeFailure(TIMEOUT)`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:network:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `TrustedRefererInterceptor`, `UpstreamEnvelopeParser`, `KtorUpstreamProgrammeDataSource`, and `NetworkModule`**

Configure Ktor `HttpClient(OkHttp)` using the shared `@BaseOkHttp` client (`followRedirects = false`, `HttpTimeout` 20s), reading the response `ByteReadChannel` bounded to `maxBodyBytes + 1` bytes before UTF-8/JSON decoding via `kotlinx.serialization.json.Json`. Reject all 3xx statuses explicitly.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:network:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/network/
git commit -m "feat(android/core-network): implement Ktor upstream client and shared OkHttp media stack"
```

---

### Task 5: Local Persistence (`core:database` & `core:datastore`) — Room Schemas & Preferences

**Files:**
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/SctvDatabase.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/entity/WatchHistoryEntity.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/entity/DownloadTaskEntity.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/dao/WatchHistoryDao.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/dao/DownloadTaskDao.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/di/DatabaseModule.kt`
- Create: `android/core/datastore/src/main/kotlin/com/sctv/dl/core/datastore/SctvPreferencesDataSource.kt`
- Create: `android/core/datastore/src/main/kotlin/com/sctv/dl/core/datastore/di/DataStoreModule.kt`
- Test: `android/core/database/src/test/kotlin/com/sctv/dl/core/database/EntityMappingTest.kt`
- Test: `android/core/datastore/src/test/kotlin/com/sctv/dl/core/datastore/SctvPreferencesDataSourceTest.kt`

**Interfaces:**
- Consumes: `WatchHistoryEntry`, `DownloadTask`, `DownloadStatus`, `DownloadQuality`, `ThemeMode`, `UserPreferences` from `core:model`.
- Produces:
  - `WatchHistoryDao`: `observeAll(): Flow<List<WatchHistoryEntity>>`, `getByContentId(contentId: String): WatchHistoryEntity?`, `upsertAndTrim(entry: WatchHistoryEntity, maxEntries: Int = 100)`, `deleteByContentId(contentId: String)`, `clearAll()`.
  - `DownloadTaskDao`: `observeAll(): Flow<List<DownloadTaskEntity>>`, `observeActiveCount(): Flow<Int>`, `observeByContentId(contentId: String): Flow<DownloadTaskEntity?>`, `getByContentId(contentId: String): DownloadTaskEntity?`, `getQueuedTasks(): List<DownloadTaskEntity>`, `upsert(task: DownloadTaskEntity)`, `upsertAll(tasks: List<DownloadTaskEntity>)`, `updateProgress(contentId, downloadedBytes, totalBytes, speedBytesPerSec, updatedAt)`, `updateStatus(contentId, status, errorMessage, updatedAt)`, `markCompleted(contentId, mediaStoreUri, totalBytes, updatedAt)`, `deleteByContentId(contentId: String)`.
  - `SctvPreferencesDataSource`: `preferences: Flow<UserPreferences>` plus suspend mutators `setThemeMode`, `setUseDynamicColor`, `togglePinnedProgramme`, `setDefaultPlaybackSpeed`, `setAutoPlayNext`, `setDefaultDownloadQuality`, `setWifiOnlyDownloads`.

- [ ] **Step 1: Write failing unit tests for DataStore preferences and Room entity mappers**

Verify defaults (`ThemeMode.SYSTEM`, `useDynamicColor = false`, `defaultPlaybackSpeed = 1.0f`, `autoPlayNext = true`, `defaultDownloadQuality = DownloadQuality.ORIGINAL`, `wifiOnlyDownloads = false`), `togglePinnedProgramme` ordering (pin adds/moves cleanly, unpin removes), and corruption recovery (`ReplaceFileCorruptionHandler`). Verify Room entity↔domain mappers preserve all fields including 19-digit string IDs and nullable URIs.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:database:testDebugUnitTest :core:datastore:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement Room database, DAOs (with transactional `upsertAndTrim` 100-entry LRU cap), and DataStore preferences**

Use `@Transaction` in `WatchHistoryDao.upsertAndTrim` to upsert the entry and delete any rows beyond the 100 most recent `watchedAt` entries. Ensure Room KSP exports schema JSON into `android/core/database/schemas/`.

- [ ] **Step 4: Run tests and verify KSP schema generation succeeds**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:database:testDebugUnitTest :core:datastore:testDebugUnitTest`
Expected: All tests PASS and Room KSP compiles cleanly.

- [ ] **Step 5: Commit**

```bash
git add android/core/database/ android/core/datastore/
git commit -m "feat(android/core-storage): add Room watch history/download database and DataStore preferences"
```

---

### Task 6: Repositories, Singleflight TTL Cache & Local-First Resolver (`core:data`)

**Files:**
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/cache/SingleflightTtlCache.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/repository/ProgrammeRepository.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/repository/WatchHistoryRepository.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/repository/PreferencesRepository.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/repository/DownloadRepository.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/media/MediaSourceResolver.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/di/DataModule.kt`
- Test: `android/core/data/src/test/kotlin/com/sctv/dl/core/data/cache/SingleflightTtlCacheTest.kt`
- Test: `android/core/data/src/test/kotlin/com/sctv/dl/core/data/media/MediaSourceResolverTest.kt`
- Test: `android/core/data/src/test/kotlin/com/sctv/dl/core/data/repository/ProgrammeRepositoryTest.kt`

**Interfaces:**
- Consumes: `UpstreamProgrammeDataSource` (`core:network`), `WatchHistoryDao` & `DownloadTaskDao` (`core:database`), `SctvPreferencesDataSource` (`core:datastore`), domain models (`core:model`).
- Produces:
  - `ProgrammeRepository`: `getProgrammes(forceRefresh = false)`, `getDates(programmeId, forceRefresh = false)`, `getContents(programmeId, dateId, forceRefresh = false)`, `cachedSearchClips: StateFlow<List<CachedSearchClip>>`, `clearMetadataCache()`.
  - `WatchHistoryRepository`: `observeHistory()`, `getEntry(contentId)`, `recordProgress(entry)`, `delete(contentId)`, `clearAll()`.
  - `PreferencesRepository`: exposes `preferences: Flow<UserPreferences>` and preference mutators.
  - `DownloadRepository`: observes tasks & active count, checks local readability via `LocalUriAvailabilityChecker`, exposes completed offline queue.
  - `MediaSourceResolver`: `resolvePlaybackSource(content: ProgrammeContent, preferredQuality: DownloadQuality?): ResolvedPlaybackSource` returning local `content://` URI when a readable completed download matches the requested quality (or initial load default) and remote trusted URL otherwise, plus `resolveOfflineOnly(contentId: String): ResolvedPlaybackSource?`.

- [ ] **Step 1: Write failing unit tests for `SingleflightTtlCache`, `ProgrammeRepository`, and `MediaSourceResolver`**

Assert:
- Concurrent calls for the same key coalesce into **1** upstream call; `forceRefresh = true` bypasses cache; expired TTL refetches; `clear()` empties cache and `cachedSearchClips`.
- `ProgrammeRepository` publishes loaded contents into `cachedSearchClips` with programme name & broadcast date for zero-network Quick Jump search.
- `MediaSourceResolver`:
  - Returns local `mediaStoreUri` when `preferredQuality == null` (initial load) and a readable completed download exists, preserving its actual `DownloadQuality`.
  - Switches to online `standardVideoUrl` or `videoUrl` when user explicitly selects a quality different from the downloaded file's quality.
  - Falls back transparently to online URL when `LocalUriAvailabilityChecker.isReadable(uri)` returns `false` (externally deleted from Gallery).

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:data:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `SingleflightTtlCache`, repositories, `MediaSourceResolver`, and Hilt bindings**

Use `Mutex` + in-flight `Deferred` map for coroutine-safe singleflight coalescing (cancelling one caller must not abort an in-flight load shared with another caller, matching `packages/server`).

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:data:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/data/
git commit -m "feat(android/core-data): add repositories, singleflight TTL cache, and local-first resolver"
```

---

### Task 7: Resumable Download Engine & `MediaStore` Publisher (`core:download`)

**Files:**
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/ResumableHttpDownloader.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/MediaStoreVideoPublisher.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/DownloadNotifications.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/DownloadQueueWorker.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/DownloadActionReceiver.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/SctvDownloadManager.kt`
- Create: `android/core/download/src/main/kotlin/com/sctv/dl/core/download/di/DownloadModule.kt`
- Test: `android/core/download/src/test/kotlin/com/sctv/dl/core/download/ResumableHttpDownloaderTest.kt`
- Test: `android/core/download/src/test/kotlin/com/sctv/dl/core/download/SctvDownloadManagerTest.kt`

**Interfaces:**
- Consumes: `@MediaOkHttp OkHttpClient` (`core:network`), `DownloadTaskDao` (`core:database`), `PreferencesRepository` (`core:data`), `sanitizeVideoFilename` & `isTrustedMediaUrl` (`core:model`).
- Produces:
  - `interface SctvDownloadManager`: `enqueueSingle(programmeId, programmeName, dateId, broadcastDate, content)`, `enqueueBatch(programmeId, programmeName, dateId, broadcastDate, contents)`, `pause(contentId)`, `resume(contentId)`, `cancel(contentId)`, `retry(contentId)`, `pauseAll()`, `resumeAll()`, `deleteCompleted(contentId, deleteLocalFile: Boolean)`.
  - `DownloadQueueWorker` (`@HiltWorker CoroutineWorker`) executing up to **2 concurrent** active transfers with `ForegroundInfo(..., FOREGROUND_SERVICE_TYPE_DATA_SYNC)`.

- [ ] **Step 1: Write failing unit tests for `ResumableHttpDownloader` and `SctvDownloadManager`**

Using OkHttp `MockWebServer` and temp staging files, assert:
- Fresh download writes full payload with 64 KiB streaming buffer, captures `ETag`/`Last-Modified`, and emits throttled progress updates.
- Resuming a non-empty `.part` file sends `Range: bytes=<offset>-` and `If-Range: <eTag>`; on `206 Partial Content`, appends remaining bytes so final file matches original byte-for-byte.
- On `200 OK` (server ignored `Range`), truncates `.part` and rewrites cleanly from byte 0.
- On `416 Range Not Satisfiable`, resets `.part` and retries once from byte 0.
- On `302` redirect or untrusted URL, fails immediately without following redirects or corrupting `.part`.
- `SctvDownloadManager.enqueueSingle` / `enqueueBatch` resolves target URL using `UserPreferences.defaultDownloadQuality` (`ORIGINAL` default; `STANDARD` falls back to `ORIGINAL` when `standardVideoUrl == null`), skips unplayable items, avoids duplicating an active/completed `contentId`, and cleans up `.part` files on cancel.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:download:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `ResumableHttpDownloader`, `MediaStoreVideoPublisher`, `DownloadQueueWorker`, and `SctvDownloadManager`**

In `MediaStoreVideoPublisher`: insert into `MediaStore.Video.Media.EXTERNAL_CONTENT_URI` with `RELATIVE_PATH = "Movies/SCTV"`, `MIME_TYPE = "video/mp4"`, `IS_PENDING = 1`, stream copy from `.part` file, flip `IS_PENDING = 0`, and delete `.part` only after successful commit (rolling back/deleting the pending MediaStore row on failure). Handle filename collision cleanly via MediaStore / suffixing. Register `DownloadActionReceiver` for notification Pause/Cancel intents.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:download:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/download/
git commit -m "feat(android/core-download): add resumable Range downloader, WorkManager queue, and MediaStore publisher"
```

---

### Task 8: Material 3 Expressive Design System (`core:designsystem`)

**Files:**
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/theme/SctvColors.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/theme/SctvTheme.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/component/PosterImage.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/component/SectionHeader.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/component/ShimmerBox.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/component/StateMessageView.kt`
- Create: `android/core/designsystem/src/main/kotlin/com/sctv/dl/core/designsystem/util/FormatUtils.kt`
- Test: `android/core/designsystem/src/test/kotlin/com/sctv/dl/core/designsystem/util/FormatUtilsTest.kt`

**Interfaces:**
- Consumes: `ThemeMode` (`core:model`).
- Produces:
  - `@Composable fun SctvTheme(themeMode: ThemeMode, useDynamicColor: Boolean, content: @Composable () -> Unit)` using `MaterialExpressiveTheme` (with SCTV Crimson `#D92D3B` light / `#F04856` dark, `#F6F6F8` alabaster light canvas, `#0D0F14` obsidian dark canvas, and native Android 12+ `dynamicDarkColorScheme`/`dynamicLightColorScheme` when `useDynamicColor == true`).
  - `@Composable fun PosterImage(url: String?, title: String, seedKey: String, modifier: Modifier, cornerRadius: Dp)` using Coil 3 `SubcomposeAsyncImage` with deterministic studio-gradient fallback on null/404.
  - Shared `SectionHeader`, `ShimmerBox`, `StateMessageView`, and time/byte formatting utilities (`formatDurationMs`, `formatBytes`, `formatSpeed`).

- [ ] **Step 1: Write failing unit tests for formatting utilities and deterministic poster palette**

Test `formatDurationMs` (`0` → `"00:00"`, `754_000` → `"12:34"`, `3_661_000` → `"1:01:01"`), `formatBytes` (`538_000_000` → `"513.1 MB"`), and `posterGradientSeed(id)` determinism.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:designsystem:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `SctvTheme`, `PosterImage`, `SectionHeader`, `ShimmerBox`, `StateMessageView`, and `FormatUtils`**

Use Material 3 Expressive (`@OptIn(ExperimentalMaterial3ExpressiveApi::class)`) typography/shapes/motion defaults so every feature module inherits cohesive consumer streaming surfaces.

- [ ] **Step 4: Run tests and verify compilation**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:designsystem:testDebugUnitTest`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/designsystem/
git commit -m "feat(android/core-designsystem): add Material 3 Expressive theme, Coil 3 poster, and shared primitives"
```

---

### Task 9: Media3 Playback Service & Compose Gesture Player (`core:player`)

**Files:**
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/PlaybackModels.kt`
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/PlaybackCoordinator.kt`
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/SctvPlaybackService.kt`
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/ui/PlayerGestureOverlay.kt`
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/ui/SctvVideoPlayer.kt`
- Create: `android/core/player/src/main/kotlin/com/sctv/dl/core/player/di/PlayerModule.kt`
- Test: `android/core/player/src/test/kotlin/com/sctv/dl/core/player/PlaybackCoordinatorTest.kt`

**Interfaces:**
- Consumes: `@MediaOkHttp OkHttpClient` (`core:network`), `WatchHistoryRepository`, `PreferencesRepository`, `MediaSourceResolver` (`core:data`), `SctvTheme` tokens (`core:designsystem`), `ProgrammeContent`, `DownloadQuality` (`core:model`).
- Produces:
  - `SctvPlaybackService : MediaSessionService` (declared in manifest with `foregroundServiceType="mediaPlayback"` and `MediaSessionService` intent filter; builds `sessionActivity` `PendingIntent` targeting `MainActivity` with `EXTRA_OPEN_ACTIVE_WATCH = true`).
  - `PlaybackCoordinator`: singleton/service-coordinated controller exposing `playbackState: StateFlow<ActivePlaybackState>`, `player: Player?`, `loadQueue(items: List<PlaybackQueueItem>, startIndex: Int, resumePositionMs: Long?)`, `switchQuality(quality: DownloadQuality)`, `setSpeed(speed: Float)`, `setAutoPlayNext(enabled: Boolean)`, `seekBy(deltaMs: Long)`, `playNext()`, `pauseAndPersist()`, `retryCurrent()`.
  - `@Composable fun SctvVideoPlayer(player: Player?, state: ActivePlaybackState, isLandscapeFullscreen: Boolean, isInPipMode: Boolean, onBack: () -> Unit, onToggleFullscreen: () -> Unit, onEnterPip: () -> Unit, onOpenPortraitMenu: () -> Unit, onOpenEpisodesDrawer: () -> Unit, onDownloadCurrent: () -> Unit, onSelectQuality: (DownloadQuality) -> Unit, onSelectSpeed: (Float) -> Unit, onToggleAutoPlayNext: () -> Unit, onNext: () -> Unit, onRetry: () -> Unit, modifier: Modifier)`.

- [ ] **Step 1: Write failing unit tests for `PlaybackCoordinator`**

Using a fake/mocked `PlayerEngine` abstraction + fake `WatchHistoryRepository` & `PreferencesRepository`, assert:
- Progress is persisted to `WatchHistoryRepository` every 5 seconds while playing and immediately on `pauseAndPersist()` / episode switch.
- Auto-resume restores `resumePositionMs` when `position > 5_000 ms` and `< 95%` of duration, emitting a `resumedFromMs` banner trigger; skips resume when `>= 95%` (already finished).
- `switchQuality(STANDARD)` preserves exact `currentPositionMs` and `playWhenReady`, replacing the active media source with the requested quality (switching from local `ORIGINAL` file to remote `STANDARD` stream when qualities differ).
- Ending a clip auto-advances to the next playable item when `autoPlayNext == true` and stops when `false`.
- Unplayable/404 player errors expose `errorMessage` and support `retryCurrent()` and `playNext()`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:player:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `PlaybackCoordinator`, `SctvPlaybackService`, `PlayerGestureOverlay`, and `SctvVideoPlayer`**

Wire `DefaultMediaSourceFactory` with `DefaultDataSource.Factory(context, OkHttpDataSource.Factory(mediaOkHttpClient))` so remote URLs get trusted-host `Referer` and local `content://` downloads play offline natively.
Implement `SctvVideoPlayer` with `PlayerSurface` (`SURFACE_TYPE_SURFACE_VIEW`) and the exact user-approved overlay split:
- **PiP mode (`isInPipMode == true`)**: hide all chrome overlays so the PiP window displays pure video.
- **Portrait**: minimal overlay (`返回`, `PiP`, `⋮` menu button, center Play/Pause, bottom SeekBar + time + `全屏`).
- **Landscape Fullscreen**: expanded overlay (`返回竖屏`, title + index, `PiP`, `下载`, `锁屏`; bottom `下一集`, `连播`, `原画/标清`, `倍速`, `选集`, `退出全屏`) + `PlayerGestureOverlay` (left vertical brightness, right vertical volume, horizontal seek preview, double-tap left/right ±10s, long-press 2x speed, all gated when `isLocked == true`).

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :core:player:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/core/player/
git commit -m "feat(android/core-player): implement Media3 playback service, coordinator, and Compose gesture player"
```

---

### Task 10: Home Discovery & Quick Jump Search (`feature:home` & `feature:search`)

**Files:**
- Create: `android/feature/home/src/main/kotlin/com/sctv/dl/feature/home/HomeViewModel.kt`
- Create: `android/feature/home/src/main/kotlin/com/sctv/dl/feature/home/HomeScreen.kt`
- Create: `android/feature/home/src/main/kotlin/com/sctv/dl/feature/home/components/LatestSpotlightCarousel.kt`
- Create: `android/feature/home/src/main/kotlin/com/sctv/dl/feature/home/components/ContinueWatchingRow.kt`
- Create: `android/feature/home/src/main/kotlin/com/sctv/dl/feature/home/components/ProgrammePosterGrid.kt`
- Create: `android/feature/search/src/main/kotlin/com/sctv/dl/feature/search/SearchViewModel.kt`
- Create: `android/feature/search/src/main/kotlin/com/sctv/dl/feature/search/QuickJumpSearchView.kt`
- Test: `android/feature/home/src/test/kotlin/com/sctv/dl/feature/home/HomeViewModelTest.kt`
- Test: `android/feature/search/src/test/kotlin/com/sctv/dl/feature/search/SearchViewModelTest.kt`

**Interfaces:**
- Consumes: `ProgrammeRepository`, `WatchHistoryRepository`, `PreferencesRepository` (`core:data`), `QuickJumpEngine` (`core:model`), `PosterImage`, `SectionHeader`, `ShimmerBox`, `StateMessageView` (`core:designsystem`).
- Produces:
  - `HomeScreen(onOpenProgramme, onPlayClip, onResumeHistory, onOpenAllHistory, onOpenSettings, onOpenDateJump)` (integrating the docked M3 `SearchBar` expanding into `QuickJumpSearchView`).

- [ ] **Step 1: Write failing ViewModel tests for `HomeViewModel` and `SearchViewModel`**

Using Turbine + fake repositories, assert:
- `HomeViewModel` orders pinned programmes before unpinned programmes while preserving catalogue order within each group, loads spotlight latest clips for pinned (or flagship fallback) programmes without blocking programme grid render, and `refresh()` triggers `forceRefresh = true`.
- `SearchViewModel` updates `groups` synchronously from `programmes`, `pinnedIds`, `historyEntries`, and `programmeRepository.cachedSearchClips` on every `onQueryChange` with **zero** network fetches, returning zero-query defaults when blank and `日期直达` first on `"xwlb 20251001"`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:home:testDebugUnitTest :feature:search:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `HomeViewModel`, `HomeScreen` (with adaptive 2–5 col grid & pinning), `SearchViewModel`, and `QuickJumpSearchView`**

Render the top Material 3 `SearchBar` (with trailing Settings gear icon) smoothly expanding into full-screen `QuickJumpSearchView` with quick date chips (`今天`, `昨天`, `前天`) when empty, plus grouped rows for `日期直达`, `节目`, `观看历史`, and `最新播出`.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:home:testDebugUnitTest :feature:search:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/feature/home/ android/feature/search/
git commit -m "feat(android/feature-home-search): add Home discovery wall and Quick Jump SearchView"
```

---

### Task 11: Native Watch Experience (`feature:watch`)

**Files:**
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/WatchViewModel.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/WatchScreen.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/components/DateNavigatorBar.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/components/HistoricalCalendarSheet.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/components/PlaybackSettingsSheet.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/components/EpisodesListSection.kt`
- Create: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/components/LandscapeEpisodesDrawer.kt`
- Test: `android/feature/watch/src/test/kotlin/com/sctv/dl/feature/watch/WatchViewModelTest.kt`

**Interfaces:**
- Consumes: `ProgrammeRepository`, `WatchHistoryRepository`, `PreferencesRepository`, `DownloadRepository`, `MediaSourceResolver` (`core:data`), `SctvDownloadManager` (`core:download`), `PlaybackCoordinator`, `SctvVideoPlayer` (`core:player`), `BroadcastDateIndex` (`core:model`).
- Produces:
  - `WatchRouteArgs(programmeId: String, dateId: String? = null, dateFallback: String? = null, videoId: String? = null, offlineContentId: String? = null)`
  - `WatchScreen(args, isInPipMode, onBack, onSwitchToOnlineProgramme, onRequestFullscreen, onUpdatePipState)`

- [ ] **Step 1: Write failing unit tests for `WatchViewModel`**

Using Turbine + fake repositories/coordinator/downloader, assert:
- Online load resolves `dateFallback` via `BroadcastDateIndex.findClosestBroadcastDate` and emits a one-shot snackbar event (`"<requested> 无播出，已定位至 <resolved>"`) when snapped to a different date.
- Multi-edition calendar date exposes ordered `editionsForActiveDay` (`第 1 档`, `第 2 档`) and switching edition clears batch selection cleanly.
- Dedicated offline mode (`offlineContentId != null`) makes **zero calls** to `ProgrammeRepository.getDates`/`getContents`, loads the completed downloads queue from `DownloadRepository`, and sets `isOfflineMode = true`.
- Resuming a downloaded clip from History (`videoId != null`, online mode) starts playback immediately from local `mediaStoreUri` even if `getDates` fails offline.
- Batch selection excludes `playable == false` items, and confirming batch download calls `SctvDownloadManager.enqueueBatch` and exits batch mode.
- Calling `onNavigateBack()` invokes `PlaybackCoordinator.pauseAndPersist()`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:watch:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `WatchViewModel`, `WatchScreen`, `HistoricalCalendarSheet`, `PlaybackSettingsSheet`, and `EpisodesListSection`**

Enforce all user-approved UX decisions:
- Portrait below-player bar has **only** `下载视频` (showing live download progress/completed badge) and `分享` (no quality/speed chips, no `搜本期`, no `已置顶`).
- `⋮` button inside portrait player opens `PlaybackSettingsSheet` (`画质：原画/标清` when `standardVideoUrl != null`, `倍速`, `自动连播`).
- `HistoricalCalendarSheet` (`ModalBottomSheet`) offers instant year/month dropdowns across the archive, highlights only available broadcast dates, disables empty dates, and renders multi-edition pills inline when a day has >1 edition.
- Long-press on any playable episode row (or tapping `批量下载`) enters contextual multi-select with a floating bottom `加入下载队列 (N)` pill.
- Expanded tablet/foldable width renders a 2-pane layout (`SupportingPaneScaffold` / Row split with player+info left, date+episodes right).
- Landscape fullscreen hides system bars via `WindowInsetsControllerCompat` and supports the side `LandscapeEpisodesDrawer`.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:watch:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/feature/watch/
git commit -m "feat(android/feature-watch): add adaptive Watch screen, 10-year calendar sheet, and offline mode"
```

---

### Task 12: Downloads, History & Settings Features (`feature:downloads`, `feature:history`, `feature:settings`)

**Files:**
- Create: `android/feature/downloads/src/main/kotlin/com/sctv/dl/feature/downloads/DownloadsViewModel.kt`
- Create: `android/feature/downloads/src/main/kotlin/com/sctv/dl/feature/downloads/DownloadsScreen.kt`
- Create: `android/feature/history/src/main/kotlin/com/sctv/dl/feature/history/HistoryViewModel.kt`
- Create: `android/feature/history/src/main/kotlin/com/sctv/dl/feature/history/HistoryScreen.kt`
- Create: `android/feature/settings/src/main/kotlin/com/sctv/dl/feature/settings/SettingsViewModel.kt`
- Create: `android/feature/settings/src/main/kotlin/com/sctv/dl/feature/settings/SettingsScreen.kt`
- Test: `android/feature/downloads/src/test/kotlin/com/sctv/dl/feature/downloads/DownloadsViewModelTest.kt`
- Test: `android/feature/history/src/test/kotlin/com/sctv/dl/feature/history/HistoryViewModelTest.kt`
- Test: `android/feature/settings/src/test/kotlin/com/sctv/dl/feature/settings/SettingsViewModelTest.kt`

**Interfaces:**
- Consumes: `DownloadRepository`, `WatchHistoryRepository`, `PreferencesRepository`, `ProgrammeRepository` (`core:data`), `SctvDownloadManager` (`core:download`), `core:designsystem`.
- Produces:
  - `DownloadsScreen(onOpenOfflineVideo: (DownloadTask) -> Unit)`
  - `HistoryScreen(onResumeEntry: (WatchHistoryEntry) -> Unit)`
  - `SettingsScreen(onBack: () -> Unit)`

- [ ] **Step 1: Write failing ViewModel tests for `DownloadsViewModel`, `HistoryViewModel`, and `SettingsViewModel`**

Assert:
- `DownloadsViewModel` splits tasks into `activeTasks` and `completedTasks`, detects missing external `MediaStore` files (`isFileMissing = true`) and exposes `redownload(task)`, and wires pause/resume/cancel/pauseAll/delete(with `deleteLocalFile` flag).
- `HistoryViewModel` exposes reverse-chronological history, supports delete-with-undo restoration, and `clearAll()`.
- `SettingsViewModel` toggles theme, dynamic color, default speed, auto-play-next, default download quality, Wi-Fi-only downloads, and `clearCache()`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:downloads:testDebugUnitTest :feature:history:testDebugUnitTest :feature:settings:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `feature:downloads`, `feature:history`, and `feature:settings`**

Include `ACTION_SEND` sharing of `mediaStoreUri`, delete confirmation dialog with `同时删除本地视频文件` checkbox, swipe-to-dismiss with `撤销` snackbar in `HistoryScreen`, and clean Material 3 grouped settings rows in `SettingsScreen`.

- [ ] **Step 4: Run tests to verify all pass**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :feature:downloads:testDebugUnitTest :feature:history:testDebugUnitTest :feature:settings:testDebugUnitTest`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add android/feature/downloads/ android/feature/history/ android/feature/settings/
git commit -m "feat(android/features): add Downloads, History, and Settings screens"
```

---

### Task 13: Navigation 3 Adaptive App Shell, `MainActivity` Lifecycle & End-to-End Verification (`app`)

**Files:**
- Create: `android/app/src/main/kotlin/com/sctv/dl/SctvApplication.kt`
- Create: `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvNavKeys.kt`
- Create: `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvAppShell.kt`
- Create: `android/app/src/main/kotlin/com/sctv/dl/MainActivity.kt`
- Create: `android/app/src/main/res/drawable/ic_launcher_foreground.xml` & adaptive launcher icon / splash resources
- Modify: `android/app/src/main/AndroidManifest.xml` (register `MainActivity` with `launchMode="singleTop"`, `supportsPictureInPicture="true"`, `configChanges="screenSize|smallestScreenSize|screenLayout|orientation"`, and `SctvPlaybackService` / `DownloadActionReceiver`)
- Test: `android/app/src/test/kotlin/com/sctv/dl/navigation/SctvBackStackTest.kt`

**Interfaces:**
- Consumes: All 6 `feature:*` modules, `core:data`, `core:download`, `core:player`, `core:designsystem`, and `core:network`.
- Produces:
  - Installable debug Android APK (`com.sctv.dl`) wired end-to-end with Navigation 3 (`NavDisplay`, `@Serializable NavKey`s `HomeKey`, `DownloadsKey`, `HistoryKey`, `WatchKey`, `SettingsKey`), `NavigationSuiteScaffold`, Android 12+ `SplashScreen`, auto-PiP + PiP-close pause handling, and media-notification `onNewIntent` return routing.

- [ ] **Step 1: Write failing unit tests for Navigation 3 back-stack & media-notification routing**

Assert:
- Switching between top-level tabs (`HomeKey`, `DownloadsKey`, `HistoryKey`) preserves per-tab stack state cleanly.
- Pushing `WatchKey` hides bottom navigation; popping `WatchKey` returns to originating tab.
- Handling `onNewIntent` from media notification activates the existing `WatchKey` without pushing a duplicate entry.

- [ ] **Step 2: Run tests to verify they fail**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android :app:testDebugUnitTest`
Expected: FAIL.

- [ ] **Step 3: Implement `SctvApplication`, `SctvNavKeys`, `SctvAppShell`, `MainActivity`, and adaptive launcher icons**

In `MainActivity`:
- Call `installSplashScreen()` + `enableEdgeToEdge()`.
- Configure `PictureInPictureParams` with `setAutoEnterEnabled(isPlayingOnWatch)` and `setSeamlessResizeEnabled(true)`; in `onPictureInPictureModeChanged`, if exiting PiP when `lifecycle.currentState == Lifecycle.State.CREATED` (user clicked `×` to dismiss PiP), call `playbackCoordinator.pauseAndPersist()`.
- In `onNewIntent`, if launched from `SctvPlaybackService` media notification, route the Navigation 3 back stack directly to the active `WatchKey` without duplicating `WatchScreen`.
- Request `POST_NOTIFICATIONS` contextually on Android 13+ when starting the first download.
In `SctvApplication`: implement `Configuration.Provider` (Hilt `HiltWorkerFactory`) and Coil 3 `SingletonImageLoader.Factory` sharing `@BaseOkHttp OkHttpClient`.

- [ ] **Step 4: Run full verification suite across all 15 modules**

Run: `JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home ./android/gradlew -p android testDebugUnitTest assembleDebug`
Expected: `BUILD SUCCESSFUL` — every unit test across all 15 modules passes and `android/app/build/outputs/apk/debug/app-debug.apk` is built cleanly.

- [ ] **Step 5: Commit**

```bash
git add android/app/
git commit -m "feat(android/app): wire Navigation 3 adaptive shell, MainActivity PiP lifecycle, and launcher"
```

- [ ] **Step 6: Live Emulator Smoke Verification**

Verify available AVD via `android emulator list`, boot or connect to an emulator if available, install `app-debug.apk`, launch `com.sctv.dl`, and verify Home loads live SCTV programmes, Quick Jump `xwlb` works, Watch streams a real video with `Referer`, and zero crash/ANR appears in `logcat`.
