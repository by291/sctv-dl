# Android 端单条视频收藏功能设计

- **日期**：2026-12-26
- **范围**：Android 客户端（`android/`），与 Web 端单条视频收藏能力对齐并遵循原生 Android / Material 3 交互习惯
- **工作量评估**：中型跨模块增量功能（Room `v1 → v2` 显式迁移 + 新增 `:feature:bookmarks` 模块 + Nav3 顶栏/底栏与二级历史页调整 + 播放页与搜索联动 + 单元测试与模拟器实测）

## 1. 背景与目标

### 意图
用户希望在 Android 端同样具备「收藏单条视频以便后续回看」的能力，且不照搬 Web 端的抽屉形态，而是结合移动端单手操作、Material 3 规范与本应用轻量克制的定位，重构底栏与观看历史的层级关系。

### 目标
1. **极简 3 Tab 底栏**：底栏保持 `[首页] [收藏] [下载]` 三个一级入口，「收藏」占第二位一步直达，不堆叠成 4 个 Tab。
2. **观看历史降级为二级详情页**：首页「继续观看」已覆盖最高频的续播需求，完整「观看历史」改为从首页「继续观看 → 查看全部」进入的全屏二级页（与设置页一致的实底右滑进出动效 + 系统预测性返回），收藏页顶栏不加额外的历史图标入口。
3. **播放页零抖动一键收藏**：播放器下方操作栏扩展为等宽三按钮 `[下载] [收藏 / 已收藏] [分享]`，状态切换无宽度位移、带触觉反馈；剧集列表保持纯净，不添加多余图标或悬浮操作按钮。
4. **原生列表交互与安全迁移**：收藏列表支持左滑取消收藏 + Snackbar「撤销」、顶部清空 `AlertDialog` 二次确认、观看进度条联动；Room 数据库通过显式 `Migration(1, 2)` 升级，完整保留老用户已有观看历史与离线下载记录。
5. **搜索零延迟联动**：Quick Jump 搜索页接入本地收藏流，支持零输入展示最近收藏与中文/拼音搜索，并按 `contentId` 自动与历史/缓存片段去重。

### 非目标
- 不做收藏夹分组、自定义标签、排序或云端同步。
- 不在首页新增独立的「我的收藏」区块。
- 不在收藏页顶栏添加历史入口图标。
- 不在观看后自动取消收藏（保持手动管理）。
- 不持久化临时签名 `videoUrl`，点击收藏条目通过 `WatchKey(programmeId, dateId, videoId)` 实时解析最新播放地址。

## 2. 方案对比与选型

| 方案 | 描述 | 权衡 |
| --- | --- | --- |
| 方案 1（4 Tab） | 底栏扩为 `[首页] [收藏] [下载] [历史]` 四个一级入口。 | 每个入口一步直达，但首页已有「继续观看」，历史与收藏同占底栏略显厚重。 |
| **方案 2（已选 · 3 Tab 收藏上位）** | 底栏维持 `[首页] [收藏] [下载]` 三个核心入口；完整「观看历史」退为二级详情页，仅从首页「继续观看 → 查看全部」进入。 | 最契合轻量工具型 App 的信息重要度（收藏 > 历史），底栏最干练，且二级历史页天然复用现有 Navigation 3 实底滑入与预测性返回体验。 |
| 方案 3（3 Tab 分段合并） | 底栏保持 `[首页] [下载] [记录]`，页内用分段按钮切换 `收藏 | 历史`。 | 底栏也是 3 个，但「记录」语义不如「收藏」直觉，且每次切换需多点一次。 |

## 3. 交互与界面设计

### 3.1 导航与底栏（`SctvNavKeys.kt` / `SctvAppShell.kt`）
- **一级 Tab（`SCTV_TOP_LEVEL_KEYS`）**：`HomeKey`（首页）、`BookmarksKey`（收藏，`Icons.Outlined.BookmarkBorder` / `Icons.Rounded.Bookmark`）、`DownloadsKey`（下载）。
- **状态恢复兼容**：`SctvBackStackState` 保留 `homeStack`、`bookmarksStack`、`downloadsStack`；若进程重建时从旧版快照恢复出不再属于顶层 Tab 的 `currentTab`（如 `HistoryKey`），安全回退到 `HomeKey`。
- **二级历史页（`HistoryKey`）**：
  - 入口：仅在首页 `ContinueWatchingRow` 的「查看全部」点击触发 `controller.push(HistoryKey)`。
  - 动效与返回：走 Layer 1 详情覆盖层 `NavDisplay`（与 `SettingsKey`、`WatchKey` 一致的 `360ms/340ms` 实底右滑 + Layer 0 视差与遮罩 + 原生 Predictive Back）。
  - `HistoryScreen` 顶栏新增左侧返回箭头（`Icons.AutoMirrored.Rounded.ArrowBack`），点击某条历史记录继续 `push(WatchKey)`，返回栈清晰：`Home → History → Watch`。

### 3.2 收藏列表页（新增独立模块 `:feature:bookmarks`）
- **顶栏**：标题 `我的收藏`；列表非空时右侧展示 `清空` 文本按钮，点击弹出 Material 3 `AlertDialog` 二次确认（`清空我的收藏` / 取消 / 红色确认按钮）。**不放历史图标。**
- **列表项**：与现有卡片语言一致的 16:9 `PosterImage` + 节目名 · 播出日期 + 两行标题；若 `WatchHistoryRepository` 中存在同 `contentId` 记录，封面底部显示观看进度条，下方展示进度文案（如 `12:30 / 30:00` 或 `已看完`）。
- **单条移除**：`SwipeToDismissBox`（仅允许 `EndToStart` 左滑），滑出后删除并弹出带 `撤销` 按钮的 `Snackbar`，点「撤销」原样插回。
- **空状态**：`StateMessageView`（书签图标 + `暂无收藏视频` + `在播放页点击收藏按钮，即可保存视频方便随时回看。`）。
- **点击回看**：直接 `push(WatchKey(programmeId, dateId, videoId = contentId))`。

### 3.3 播放页（`:feature:watch`）
- **播放器下方操作栏（`OnlineEpisodeHeaderAndActions`）**：
  - 由 2 按钮改为等宽 3 按钮（各 `Modifier.weight(1f)`，间距 `8.dp`）：`[下载]`、`[收藏 / 已收藏]`、`[分享]`。
  - 收藏按钮未收藏为 `surfaceContainerHigh` 底色 + 空心书签 + `收藏`；已收藏为 `SctvTheme.extraColors.accentSoft` 底色 + 主题红实心书签 + `已收藏`，点击附带触觉反馈与轻提示（`已收藏视频` / `已取消收藏`）。
  - 在线不可播放或 `dateId` 未就绪时禁用按钮；离线播放模式保持现有离线元信息栏不显示收藏按钮。
  - 等宽分配确保切换文案时零水平抖动；剧集列表 `EpisodesListSection` 不新增任何收藏图标或按钮。

### 3.4 全局搜索联动（`:core:model` + `:feature:search`）
- `QuickJumpGroupKind` 新增 `SAVED`。
- 零输入默认态：按 `节目（最多 6 条） → 我的收藏（最多 3 条） → 最近观看（最多 3 条，剔除已在收藏中的 contentId）` 排序。
- 关键词检索态：按 `节目 → 我的收藏（最多 4 条，标题与节目名拼音/中文匹配，带「已收藏」徽标） → 观看历史 → 最新播出` 排序，跨分组按 `contentId` 严格去重。

## 4. 数据与模块架构

### 4.1 `:core:model`
- 新增纯 Kotlin 模型 `SavedVideoEntry`：
  ```kotlin
  data class SavedVideoEntry(
      val programmeId: String,
      val programmeName: String,
      val dateId: String,
      val broadcastDate: String?,
      val contentId: String,
      val title: String,
      val coverUrl: String?,
      val savedAtMs: Long,
  )
  ```

### 4.2 `:core:database`（Room `version = 1 → 2`）
- 新增 `SavedVideoEntity`（`@Entity(tableName = "saved_videos", indices = [Index(value = ["savedAtMs"])])`，`@PrimaryKey val contentId: String`）。
- 新增 `SavedVideoDao`：
  - `observeAll(): Flow<List<SavedVideoEntity>>`（按 `savedAtMs DESC`）
  - `observeIsSaved(contentId: String): Flow<Boolean>`
  - `exists(contentId: String): Boolean`
  - `upsert(entity: SavedVideoEntity)`
  - `trimToMax(maxEntries: Int = 500)`
  - `@Transaction upsertAndTrim(entity: SavedVideoEntity, maxEntries: Int = 500)`
  - `deleteByContentId(contentId: String)`
  - `clearAll()`
- `SctvDatabase` 升至 `version = 2`，提供显式 `MIGRATION_1_2` 并在 `DatabaseModule` 中调用 `.addMigrations(SctvDatabase.MIGRATION_1_2)`，同时导出 `schemas/com.sctv.dl.core.database.SctvDatabase/2.json`。

### 4.3 `:core:data`
- 新增 `SavedVideoRepository` 与 `DefaultSavedVideoRepository`（在 `DataModule` 绑定为 `@Singleton`）：
  - `observeSavedVideos(): Flow<List<SavedVideoEntry>>`
  - `observeIsSaved(contentId: String): Flow<Boolean>`
  - `toggle(entry: SavedVideoEntry): Boolean`（返回切换后的收藏状态，供 ViewModel 提示）
  - `save(entry: SavedVideoEntry)`（用于 Snackbar 撤销恢复，保留原 `savedAtMs`）
  - `remove(contentId: String)`
  - `clearAll()`

### 4.4 模块依赖约束
- 在 `android/settings.gradle.kts` 注册 `:feature:bookmarks`，在 `android/app/build.gradle.kts` 引入依赖。
- 严格维持 **zero feature-to-feature dependencies**：`:feature:bookmarks` 仅依赖 `:core:model`、`:core:data`、`:core:designsystem`。

## 5. 验证计划

1. **JVM 单元测试**：覆盖 `SavedVideoEntity` 映射、`SctvDatabase.MIGRATION_1_2` SQL 迁移、`DefaultSavedVideoRepository`（切换/去重/500 上限/撤销恢复）、`QuickJumpEngine` 收藏排序与去重、`BookmarksViewModel`、`WatchViewModel` 收藏联动、`SctvBackStackController` 3 Tab 与二级 `HistoryKey` 导航栈。
2. **真机/模拟器实测**：编译安装到 `Pixel_10_Pro`（`emulator-5554`），验证底栏 3 Tab、播放页三按钮收藏切换（零抖动）、收藏页展示/进度联动/左滑撤销/清空确认、首页「继续观看 → 查看全部」右滑进出历史页、搜索页搜到收藏视频，并截图留证。
