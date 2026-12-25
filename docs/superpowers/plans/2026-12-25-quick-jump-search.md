# Quick Jump Command Palette Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the passive Home-only header search input with a keyboard-first `⌘K` / `/` Quick Jump Command Palette supporting date jump, Chinese pinyin/initials matching, current-edition clip search, watch history, and cached latest clips without interrupting playback.

**Architecture:** Introduce a dedicated `web/src/features/search/` module split into pure parsing/matching (`query-parser.ts`, `pinyin-match.ts`), context-aware result ranking (`quick-jump-engine.ts`), and an Ark UI `Dialog` UI (`QuickJumpDialog.tsx`). Add `findClosestBroadcastDate` to `date-index.ts` for graceful missing-date landing on `WatchView`, refactor `AppHeader` into a pill trigger button, add `Cmd/Ctrl+K` to `usePlayerShortcuts`, and lift active watch context in `AppShell`.

**Tech Stack:** React 19, TypeScript, `@ark-ui/react` (`Dialog`), CSS Modules, `pinyin-pro`, `@tanstack/react-query`, `zustand`, `react-router`, `lucide-react`, Vitest + Testing Library.

**Spec:** `docs/superpowers/specs/2026-12-25-quick-jump-search-design.md`

## Global Constraints

- `@ark-ui/react` + CSS Modules only (no Tailwind CSS in `web/`).
- Zero backend changes to `@sctv/server` or `@sctv/core`; zero network fetches triggered by keystrokes.
- Never interrupt active playback while typing; navigate only on explicit selection (`Enter` or click).
- Full keyboard accessibility (`role="combobox"`, `role="listbox"`, `role="option"`, `aria-activedescendant`, `ArrowUp`/`ArrowDown` wrap-around skipping disabled items, two-stage `Escape`).
- Logical blank lines, clear comments explaining intent/invariants, and clean grouped conventional commits.

## Review Focus

- Invalid calendar dates (`2025-02-30`, `2025-13-01`, `99999999`) must NOT be treated as date intents; they stay ordinary keywords.
- Month-day queries like `12-28` entered in January must roll back to the previous year (`YYYY-1`) rather than jumping to a future date.
- Polyphones such as `重庆` (`cq` / `chongqing`) and `四川新闻联播` (`scxwlb` / `xwlb`) must match smoothly via initials and full pinyin.
- Unplayable clips (`playable: false`) in `本期视频` or `最新播出` must be visibly dimmed, skipped by keyboard navigation, and non-activatable on click/Enter.
- `Cmd+K` / `Ctrl+K` must open/toggle the palette even from non-editable controls, while `/` must never hijack typing inside `<input>` or `<textarea>` elements, and playback shortcuts (`Space`, arrows, `m`, `f`) must stay disabled while the palette is open.

---

### Task 1: Query Date Parser & Pinyin Matching Utilities

**Files:**
- Modify: `web/package.json` (add `pinyin-pro`)
- Create: `web/src/features/search/query-parser.ts`
- Create: `web/src/features/search/pinyin-match.ts`
- Test: `web/test/quick-jump-search.test.tsx`

**Interfaces:**
- Produces:
  - `parseSearchQuery(rawQuery: string, referenceDate?: Date): ParsedSearchQuery`
  - `scoreTextMatch(query: string, target: string): number`

- [ ] Install `pinyin-pro` in `web/`.
- [ ] Write failing unit tests covering relative dates (`今天`/`昨天`/`前天`), explicit ISO/compact/Chinese dates, future month-day year rollback, invalid date rejection, mixed programme+date queries, and Chinese/pinyin/initials/polyphone scoring.
- [ ] Verify RED via `pnpm --filter @sctv/web test quick-jump-search`.
- [ ] Implement `query-parser.ts` and `pinyin-match.ts`.
- [ ] Verify GREEN and commit: `feat(web): add query date parser and pinyin matching utilities`.

---

### Task 2: Context-Aware Quick Jump Ranking Engine

**Files:**
- Create: `web/src/features/search/quick-jump-engine.ts`
- Test: `web/test/quick-jump-search.test.tsx`

**Interfaces:**
- Consumes: `parseSearchQuery`, `scoreTextMatch`
- Produces:
  - `buildQuickJumpGroups(input: QuickJumpEngineInput): QuickJumpGroup[]`
  - `QuickJumpItem`, `QuickJumpGroup`, `QuickJumpAction`, `ActiveWatchContext`, `CachedSearchClip`

- [ ] Write failing unit tests covering: empty default view (pinned programmes first + top 3 history), Watch-page pure date jump (current programme first), Home-page mixed `xwlb 20251001` date jump, Watch-page keyword prioritizing `本期视频` with unplayable items marked disabled, and cross-source deduplication between `本期视频`, `观看历史`, and `最新播出`.
- [ ] Verify RED.
- [ ] Implement `quick-jump-engine.ts`.
- [ ] Verify GREEN and commit: `feat(web): add context-aware quick jump search ranking engine`.

---

### Task 3: Closest Broadcast Date Fallback & WatchView Integration

**Files:**
- Modify: `web/src/features/dates/date-index.ts`
- Modify: `web/src/app/WatchView.tsx`
- Test: `web/test/dates-contents.test.tsx`

**Interfaces:**
- Produces:
  - `findClosestBroadcastDate(index: BroadcastDateIndex, targetIsoDate: string): BroadcastDate | null`
  - Optional `onActiveWatchContextChange?: (context: ActiveWatchContext | null) => void` prop on `WatchView`

- [ ] Write failing unit tests for `findClosestBroadcastDate` (exact match, gap snapping to nearest earlier broadcast, date older than archive snapping to earliest broadcast, empty archive).
- [ ] Verify RED.
- [ ] Implement `findClosestBroadcastDate` in `date-index.ts`, wire fallback + StrictMode-safe one-shot toast (`${dateFallback} 无播出，已定位至 ${resolvedDate}`) and `onActiveWatchContextChange` into `WatchView.tsx`.
- [ ] Verify GREEN and commit: `feat(web): snap missing date links to closest broadcast with notice`.

---

### Task 4: Ark UI `QuickJumpDialog` Command Palette

**Files:**
- Create: `web/src/features/search/QuickJumpDialog.tsx`
- Create: `web/src/features/search/QuickJumpDialog.module.css`
- Test: `web/test/quick-jump-search.test.tsx`

**Interfaces:**
- Consumes: `buildQuickJumpGroups`, `CoverImage`, `useQueryClient`, `useFavoritesStore`, `useWatchHistoryStore`
- Produces: `QuickJumpDialog(props: QuickJumpDialogProps)`

- [ ] Write failing component tests covering: empty default state, live typing filtering & pinyin/date results, `ArrowDown`/`ArrowUp` skipping unplayable items, `Enter` activation closing the dialog, two-stage `Escape` (clear non-empty query first, close on empty), and reading cached `['contents', ...]` from TanStack Query.
- [ ] Verify RED.
- [ ] Implement `QuickJumpDialog.tsx` and `QuickJumpDialog.module.css`.
- [ ] Verify GREEN and commit: `feat(web): add QuickJumpDialog command palette component`.

---

### Task 5: Header Trigger, Global Shortcuts (`⌘K` / `/`), and AppShell Wiring

**Files:**
- Modify: `web/src/features/player/use-player-shortcuts.ts`
- Modify: `web/src/app/AppHeader.tsx`
- Modify: `web/src/app/AppHeader.module.css`
- Modify: `web/src/app/App.tsx`
- Modify: `web/src/features/home/HomeView.tsx`
- Modify: `web/src/features/home/ProgrammeGallery.tsx`
- Test: `web/test/home-navigation.test.tsx`
- Test: `web/test/quick-jump-search.test.tsx`

**Interfaces:**
- Consumes: `QuickJumpDialog`, `ActiveWatchContext`
- Updates: `AppHeader` (`onOpenSearch`), `usePlayerShortcuts` (`Cmd+K` / `Ctrl+K`), `HomeView` / `ProgrammeGallery` (remove legacy `searchQuery` filtering)

- [ ] Write/update failing tests for `AppHeader` trigger button, `Cmd+K`/`Ctrl+K` & `/` opening the palette without interrupting Watch playback, disabling media shortcuts while open, and full navigation from Watch/Home via `QuickJumpDialog`.
- [ ] Verify RED.
- [ ] Implement updates across `use-player-shortcuts.ts`, `AppHeader`, `App.tsx`, `HomeView.tsx`, and `ProgrammeGallery.tsx`.
- [ ] Run full verification: `pnpm typecheck && pnpm test && pnpm build`.
- [ ] Commit: `feat(web): wire quick jump palette into header and global shortcuts`.
