# Web 端单条视频收藏实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Web 端新增单条视频收藏能力，支持播放页工具栏与剧集列表一键收藏、顶栏纯图标入口打开「我的收藏」抽屉直达播放，以及 `⌘K` 快速跳转搜索联动。

**Architecture:** 沿用现有纯本地 Zustand + `localStorage` 状态模式新增 `saved-videos-store`（键名 `sctv.savedVideos.v1`，不持久化临时直链，点击回看走规范播放路由自动拉取最新地址）；界面层新增与 `WatchHistoryDrawer` 对称的 Ark UI `SavedVideosDrawer`，将顶栏「收藏」与「观看历史」统一收紧为纯图标 + 数量角标按钮，并在 `CinemaPlayer`、`EpisodeRow` 与 `quick-jump-engine` 中完成读写与去重联动。

**Tech Stack:** React 19, TypeScript, Zustand v5, Ark UI (`Dialog`), Lucide React, CSS Modules, Vitest + React Testing Library.

**Spec:** `docs/superpowers/specs/2026-12-26-web-video-bookmarks-design.md`

## Global Constraints

- 存储键固定为 `sctv.savedVideos.v1`，容量上限 `MAX_SAVED_VIDEOS = 500`，按 `contentId` 去重、`savedAt` 降序。
- 不持久化临时 `videoUrl`，点击回看统一跳转 `/programmes/:programmeId?dateId=...&video=:contentId`。
- 视觉图标统一使用 `Bookmark` 与「收藏 / 已收藏」语义，与节目级「置顶（`Pin`）」清晰区隔。
- 顶栏「收藏」与「观看历史」按钮均为纯图标 + 数量角标（无文字标签，带 `aria-label` 与 `title`），且两个抽屉互斥；任一抽屉打开时暂停播放器全局快捷键。
- 首页 `HomeView` 保持三层结构不变，不新增收藏区块。
- 严格遵循现有样式 Token（`web/src/styles/tokens.css`，不使用未定义 token）与代码注释/逻辑空行规范。

## Review Focus

- **损坏或异常 `localStorage` 数据**：无效 JSON、非数组、单条缺必填字段或非法 `savedAt` 时必须安全回退并过滤，不得导致页面白屏（Task 1 覆盖）。
- **无 `dateId` 或不可播放条目**：剧集未加载完或上游标记 `playable === false` 时必须禁用/隐藏收藏入口，不得写入无法跳转的脏记录（Task 3 覆盖）。
- **播放中与抽屉互斥及快捷键冲突**：打开「我的收藏」抽屉时自动关闭「观看历史」抽屉，且空格/方向键/`/` 不误触播放器或搜索（Task 2 覆盖）。
- **`EpisodeRow` 语义与无障碍结构**：不得出现 `<button>` 内嵌套 `<button>`，且批量下载模式下隐藏收藏/下载快捷按钮（Task 3 覆盖）。
- **跨数据源去重**：同一条视频同时出现在当前期次、已收藏、观看历史或缓存片段中时，`⌘K` 搜索结果按 `contentId` 严格去重，不出现重复项（Task 4 覆盖）。

---

### Task 1: 本地收藏状态存储 (`saved-videos-store`)

**Files:**
- Create: `web/src/services/storage/saved-videos-store.ts`
- Test: `web/test/stores.test.ts`

**Interfaces:**
- Consumes: `isNonEmptyString`, `isPlainRecord`, `readStorageJson`, `writeStorageJson`, `StorageLike` from `web/src/services/storage/storage-utils.js`
- Produces: `SAVED_VIDEOS_STORAGE_KEY`, `MAX_SAVED_VIDEOS`, `SavedVideoEntry`, `SavedVideoInput`, `SavedVideosState`, `createSavedVideosStore(storage?)`, `useSavedVideosStore`

- [ ] **Step 1: 在 `web/test/stores.test.ts` 中编写 `useSavedVideosStore` 单元测试**
  覆盖：初始为空、`toggle` 新增/取消并返回布尔状态、按 `savedAt` 降序与 `contentId` 去重、`save` 刷新时间戳、500 条上限裁剪、`remove` / `clear` / `has`、损坏 JSON 与异常字段兜底、抛出异常的 `StorageLike` 容错、React selector 响应性。
- [ ] **Step 2: 运行 `pnpm --filter @sctv/web test web/test/stores.test.ts` 确认测试失败**
- [ ] **Step 3: 实现 `web/src/services/storage/saved-videos-store.ts`**
  参照 `watch-history-store.ts` 风格，提供严格字段校验、不可变去重排序与安全读写。
- [ ] **Step 4: 重新运行 `pnpm --filter @sctv/web test web/test/stores.test.ts` 确认全绿**
- [ ] **Step 5: 提交 `feat(web): add local saved videos store`**

---

### Task 2: 「我的收藏」抽屉与顶栏纯图标入口

**Files:**
- Create: `web/src/features/bookmarks/SavedVideosDrawer.tsx`
- Create: `web/src/features/bookmarks/SavedVideosDrawer.module.css`
- Modify: `web/src/app/AppHeader.tsx`
- Modify: `web/src/app/AppHeader.module.css`
- Modify: `web/src/app/App.tsx`
- Test: `web/test/home-navigation.test.tsx`

**Interfaces:**
- Consumes: `useSavedVideosStore`, `SavedVideoEntry`, `SAVED_VIDEOS_STORAGE_KEY`, `useWatchHistoryStore`, `getWatchProgressSummary`
- Produces: `SavedVideosDrawer`, `AppHeaderProps.onOpenSaved`, `AppHeaderProps.savedCount`

- [ ] **Step 1: 在 `web/test/home-navigation.test.tsx` 中补充 `AppHeader`（纯图标收藏+历史按钮、角标、tooltip）与 `SavedVideosDrawer`（列表渲染、观看进度联动、点击跳转关闭、单条移除、清空、空状态）测试**
- [ ] **Step 2: 运行 `pnpm --filter @sctv/web test web/test/home-navigation.test.tsx` 确认新增用例失败**
- [ ] **Step 3: 实现 `SavedVideosDrawer`、改造 `AppHeader` 为双纯图标角标按钮，并在 `App.tsx` 接入抽屉互斥、跨标签页同步、导航与快捷键屏蔽**
- [ ] **Step 4: 运行 `pnpm --filter @sctv/web test web/test/home-navigation.test.tsx` 确认全绿**
- [ ] **Step 5: 提交 `feat(web): add saved videos drawer and icon-only header triggers`**

---

### Task 3: 播放页工具栏与剧集列表收藏操作

**Files:**
- Modify: `web/src/features/player/CinemaPlayer.tsx`
- Modify: `web/src/features/player/CinemaPlayer.module.css`
- Modify: `web/src/features/contents/EpisodeRow.tsx`
- Modify: `web/src/features/contents/EpisodesSection.tsx`
- Modify: `web/src/features/contents/EpisodesSection.module.css`
- Modify: `web/src/app/WatchView.tsx`
- Test: `web/test/watch-player.test.tsx`
- Test: `web/test/dates-contents.test.tsx`

**Interfaces:**
- Consumes: `useSavedVideosStore`, `SavedVideoInput`, `appToaster`
- Produces: `CinemaPlayer` 工具栏收藏按钮交互、`EpisodesSectionProps.savedContentIds` / `onToggleBookmark`、`EpisodeRow` 悬浮书签按钮与常态书签指示

- [ ] **Step 1: 在 `web/test/watch-player.test.tsx` 与 `web/test/dates-contents.test.tsx` 补充播放器工具栏收藏切换、不可播放禁用、剧集行悬浮收藏按钮、常态书签标记及无嵌套 button 测试**
- [ ] **Step 2: 运行对应测试确认新增用例失败**
- [ ] **Step 3: 实现 `CinemaPlayer` 工具栏收藏按钮、`EpisodeRow`/`EpisodesSection` 快捷操作与标记，并在 `WatchView` 中串联 `useSavedVideosStore` 与 toast 提示**
- [ ] **Step 4: 运行 `pnpm --filter @sctv/web test web/test/watch-player.test.tsx web/test/dates-contents.test.tsx` 确认全绿**
- [ ] **Step 5: 提交 `feat(web): add bookmark controls to player toolbar and episode list`**

---

### Task 4: `⌘K` 快速跳转搜索联动

**Files:**
- Modify: `web/src/features/search/quick-jump-engine.ts`
- Modify: `web/src/features/search/QuickJumpDialog.tsx`
- Test: `web/test/quick-jump-search.test.tsx`

**Interfaces:**
- Consumes: `useSavedVideosStore`, `SavedVideoEntry`
- Produces: `QuickJumpItemKind` (`'saved'`), `QuickJumpGroup['id']` (`'saved'`), `QuickJumpEngineInput.savedVideos?`, `QuickJumpDialogProps.savedVideos?`

- [ ] **Step 1: 在 `web/test/quick-jump-search.test.tsx` 补充零查询展示「我的收藏」并与「最近观看」去重、关键词拼音搜索匹配收藏视频并跨分组去重的测试**
- [ ] **Step 2: 运行 `pnpm --filter @sctv/web test web/test/quick-jump-search.test.tsx` 确认新增用例失败**
- [ ] **Step 3: 更新 `quick-jump-engine.ts` 与 `QuickJumpDialog.tsx` 接入已收藏视频**
- [ ] **Step 4: 运行 `pnpm --filter @sctv/web test web/test/quick-jump-search.test.tsx` 确认全绿**
- [ ] **Step 5: 提交 `feat(web): include saved videos in quick jump search`**

---

### Task 5: 全量构建与回归验证

- [ ] **Step 1: 运行 `pnpm --filter @sctv/web build && pnpm --filter @sctv/web test`**
- [ ] **Step 2: 检查 `git status` 与 `git log -n 6`，确认无遗留无关改动**
