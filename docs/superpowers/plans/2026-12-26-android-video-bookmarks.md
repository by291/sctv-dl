# Android 端单条视频收藏实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Android 端实现与 Web 对齐的单条视频收藏能力，保持精简 3 Tab 底栏（`首页 / 收藏 / 下载`），将观看历史升级为二级详情页，并打通播放页零抖动三按钮、Room `v1 → v2` 显式迁移与 Quick Jump 搜索联动。

**Architecture:** 在纯 JVM `:core:model` 新增 `SavedVideoEntry` 与 `QuickJumpEngine` 收藏排序；在 `:core:database` 新增 `saved_videos` 表与显式 `MIGRATION_1_2`（不破坏现有历史与下载数据）；在 `:core:data` 暴露 `SavedVideoRepository`；新建独立 `:feature:bookmarks` 模块承载收藏页（左滑撤销 + 确认清空 + 进度条联动，顶栏无历史图标）；在 `:feature:watch` 扩展等宽三按钮工具栏；在 `:app` 壳层将底栏调整为 `HomeKey / BookmarksKey / DownloadsKey` 并将 `HistoryKey` 移入 Layer 1 详情覆盖层。

**Tech Stack:** Kotlin 2.5, Jetpack Compose + Material 3, Navigation 3, Room 2.8 (with schema export & explicit migration), Hilt 2.61, Coroutines Flow, JUnit + Turbine.

**Spec:** `docs/superpowers/specs/2026-12-26-android-video-bookmarks-design.md`

## Global Constraints

- 严格遵守零 feature-to-feature 依赖：`:feature:bookmarks` 仅依赖 `:core:model`、`:core:data`、`:core:designsystem`。
- Room 数据库升级至 `version = 2`，必须提供显式 `MIGRATION_1_2`，禁止破坏性迁移，导出 `2.json` schema。
- 底栏维持 3 个 Tab：`首页`、`收藏`、`下载`；完整「观看历史」改为从首页「继续观看 → 查看全部」push 进入的二级页；收藏页顶栏不放历史图标。
- 播放器下方操作栏为等宽三按钮（`weight(1f)`：`下载`、`收藏 / 已收藏`、`分享`），剧集列表不添加任何收藏图标或悬浮按钮。
- 收藏模型不存储易过期的直链，点击回看统一路由至 `WatchKey(programmeId, dateId, videoId)`。

## Review Focus

- **旧版本数据库平滑升级**：已安装 `v1` 数据库包含 `watch_history` 与 `download_tasks` 数据时，升级到 `v2` 后所有老数据必须完整保留且可正常读写 `saved_videos`。
- **旧版 `SctvBackStackState` 快照恢复**：若进程重建反序列化出的 `currentTab` 仍为已降级的 `HistoryKey`，必须安全回退至 `HomeKey`，不得抛出 `Unsupported top-level tab`。
- **离线播放或未解析期次**：处于离线模式或 `activeDateId` 为空 / 片段不可播放时，播放页收藏按钮必须禁用且不写入脏记录。
- **左滑撤销保留原时间戳**：滑动取消收藏后点击 Snackbar「撤销」应以原 `savedAtMs` 插回原顺序，而非强行改写。
- **搜索跨分组去重**：同一条视频同时在收藏、观看历史和缓存片段中出现时，零查询与关键词结果均按 `contentId` 严格去重。

---

### Task 1: `:core:model` 收藏模型与 `QuickJumpEngine` 联动

**Files:**
- Create: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/SavedVideoEntry.kt`
- Modify: `android/core/model/src/main/kotlin/com/sctv/dl/core/model/search/QuickJumpEngine.kt`
- Test: `android/core/model/src/test/kotlin/com/sctv/dl/core/model/search/QuickJumpEngineTest.kt`

- [ ] **Step 1: 在 `QuickJumpEngineTest.kt` 中补充零查询收藏展示、关键词拼音检索、去重排序单元测试**
- [ ] **Step 2: 创建 `SavedVideoEntry` 并扩展 `QuickJumpGroupKind.SAVED` 与 `QuickJumpEngine.search(..., savedVideos = ...)`**
- [ ] **Step 3: 运行 `./gradlew :core:model:test` 确认通过并提交 `feat(android): add saved video model and quick jump bookmark ranking`**

---

### Task 2: `:core:database` Room `v1 → v2` 迁移与 `:core:data` 仓储

**Files:**
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/entity/SavedVideoEntity.kt`
- Create: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/dao/SavedVideoDao.kt`
- Modify: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/SctvDatabase.kt`
- Modify: `android/core/database/src/main/kotlin/com/sctv/dl/core/database/di/DatabaseModule.kt`
- Create: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/repository/SavedVideoRepository.kt`
- Modify: `android/core/data/src/main/kotlin/com/sctv/dl/core/data/di/DataModule.kt`
- Test: `android/core/database/src/test/kotlin/com/sctv/dl/core/database/EntityMappingTest.kt`
- Test: `android/core/data/src/test/kotlin/com/sctv/dl/core/data/repository/SavedVideoRepositoryTest.kt`

- [ ] **Step 1: 实现 `SavedVideoEntity`、`SavedVideoDao`、`SctvDatabase(version = 2)`、`MIGRATION_1_2` 与 `DatabaseModule` 绑定**
- [ ] **Step 2: 实现 `SavedVideoRepository`、`DefaultSavedVideoRepository` 与 `DataModule` 绑定**
- [ ] **Step 3: 编写映射、迁移 SQL 校验与仓储行为单元测试，运行 `./gradlew :core:database:testDebugUnitTest :core:data:testDebugUnitTest`（同时生成 `schemas/.../2.json`）并提交**

---

### Task 3: 新增独立 `:feature:bookmarks` 模块

**Files:**
- Modify: `android/settings.gradle.kts`
- Create: `android/feature/bookmarks/build.gradle.kts`
- Create: `android/feature/bookmarks/src/main/kotlin/com/sctv/dl/feature/bookmarks/BookmarksViewModel.kt`
- Create: `android/feature/bookmarks/src/main/kotlin/com/sctv/dl/feature/bookmarks/BookmarksScreen.kt`
- Test: `android/feature/bookmarks/src/test/kotlin/com/sctv/dl/feature/bookmarks/BookmarksViewModelTest.kt`

- [ ] **Step 1: 在 `settings.gradle.kts` 注册 `:feature:bookmarks` 并创建 `build.gradle.kts`**
- [ ] **Step 2: 实现 `BookmarksViewModel`（合并 `SavedVideoRepository` 与 `WatchHistoryRepository` 进度映射、单条删除+撤销恢复、清空全部）**
- [ ] **Step 3: 实现 `BookmarksScreen`（顶栏仅「我的收藏」与「清空」`AlertDialog` 确认、无历史图标、左滑撤销 Snackbar、16:9 卡片与观看进度联动）**
- [ ] **Step 4: 编写 `BookmarksViewModelTest`，运行 `./gradlew :feature:bookmarks:testDebugUnitTest` 并提交**

---

### Task 4: `:feature:watch` 播放页等宽三按钮与 `:feature:search` 联动

**Files:**
- Modify: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/WatchViewModel.kt`
- Modify: `android/feature/watch/src/main/kotlin/com/sctv/dl/feature/watch/WatchScreen.kt`
- Modify: `android/feature/search/src/main/kotlin/com/sctv/dl/feature/search/SearchViewModel.kt`
- Modify: `android/feature/search/src/main/kotlin/com/sctv/dl/feature/search/QuickJumpSearchView.kt`
- Test: `android/feature/watch/src/test/kotlin/com/sctv/dl/feature/watch/WatchViewModelTest.kt`
- Test: `android/feature/search/src/test/kotlin/com/sctv/dl/feature/search/SearchViewModelTest.kt`

- [ ] **Step 1: 在 `WatchViewModel` 接入 `SavedVideoRepository`（`savedContentIdsFlow`、`isCurrentSaved`、`canBookmarkCurrent`、`toggleBookmarkCurrent`），在 `WatchScreen` 升级为等宽三按钮 `[下载] [收藏 / 已收藏] [分享]` + 触觉反馈**
- [ ] **Step 2: 在 `SearchViewModel` 订阅 `SavedVideoRepository` 并传入 `QuickJumpEngine`，在 `QuickJumpSearchView` 为 `SAVED` 徽标应用主题色高亮**
- [ ] **Step 3: 补充 `WatchViewModelTest` 与 `SearchViewModelTest`，运行 `./gradlew :feature:watch:testDebugUnitTest :feature:search:testDebugUnitTest` 并提交**

---

### Task 5: `:feature:history` 二级返回与 `:app` 三 Tab 壳层重构

**Files:**
- Modify: `android/app/build.gradle.kts`
- Modify: `android/feature/history/src/main/kotlin/com/sctv/dl/feature/history/HistoryScreen.kt`
- Modify: `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvNavKeys.kt`
- Modify: `android/app/src/main/kotlin/com/sctv/dl/navigation/SctvAppShell.kt`
- Test: `android/app/src/test/kotlin/com/sctv/dl/navigation/SctvBackStackTest.kt`

- [ ] **Step 1: 在 `HistoryScreen` 顶栏添加返回箭头回调 `onBack`**
- [ ] **Step 2: 更新 `SctvNavKeys` 与 `SctvAppShell`：底栏改为 `HomeKey / BookmarksKey / DownloadsKey`（兼容旧版 `HistoryKey` 状态恢复），将 `HistoryKey` 移入 Layer 1 详情覆盖层，首页「查看全部」改为 `controller.push(HistoryKey)`**
- [ ] **Step 3: 更新 `SctvBackStackTest`，运行 `./gradlew :app:testDebugUnitTest` 并提交**

---

### Task 6: 全量单测、APK 构建与模拟器实测验证

- [ ] **Step 1: 运行全量单元测试与 Debug APK 构建**
- [ ] **Step 2: 安装到 `emulator-5554` 实测 v1→v2 迁移、3 Tab 底栏、播放页等宽三按钮收藏、收藏页与搜索联动、二级历史页滑入返回，并截图视觉确认**
