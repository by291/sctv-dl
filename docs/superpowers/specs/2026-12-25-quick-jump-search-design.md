# Quick Jump Command Palette Design (`@sctv/web`)

## 1. Intent & Why

The current header search bar in `web/src/app/AppHeader.tsx` only performs literal substring matching over ~15–20 programme titles on the Home page, and typing anything while on the Watch page immediately navigates back to `/`, interrupting active video playback. Because all programmes are already visible on a single Home screen, literal title filtering adds almost no value.

At the same time, desktop users have recurring high-frequency navigation needs that currently require multi-step clicking:

- Jumping directly to a specific historical broadcast date (e.g. `2025-10-01` or `xwlb 20251001`) instead of opening a programme and drilling through the calendar popover.
- Finding a specific news segment among 20–30 clips inside the currently playing broadcast edition.
- Resuming a watched clip from history or switching to another programme without interrupting playback until an item is confirmed.
- Typing Chinese programme names rapidly with pinyin or initials (`xwlb`, `zasc`, `cay`).

Upstream (`gw.scgchc.com`) exposes only three read endpoints (programmes, broadcast dates per programme, contents per edition) and has **no server-side full-text video search API**. Rather than inventing a heavy backend crawler, this design elevates the header search into a zero-backend-change, client-side **Quick Jump Command Palette (`⌘K` / `/`)** that unifies date parsing, pinyin matching, cached episode clips, and watch history into one fast keyboard-first modal.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Replace the passive Home-only search input with a centered **Quick Jump Command Palette** built on `@ark-ui/react` `Dialog` and CSS Modules.
- Open from the header search trigger button, `/` (outside editable inputs), or `Cmd+K` / `Ctrl+K` (works everywhere, including inside non-palette controls).
- Never navigate or interrupt active playback while typing; navigation happens only on explicit selection (`Enter` or click).
- Support four unified, context-aware result categories:
  1. **Current Edition Clips (`本期视频`)** — when on `/programmes/:programmeId`, search all clips in the active broadcast edition (with thumbnail, publish time, and play/unavailable state).
  2. **Direct Date Jump (`日期直达`)** — parse explicit and relative date tokens (`YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY.MM.DD`, `YYYYMMDD`, `MM-DD`, `MM.DD`, `M月D日`, `今天`, `昨天`, `前天`) alone or combined with a programme query (e.g. `xwlb 20251001`, `新闻联播 10.1`, `2025-10-01`).
  3. **Programmes (`节目`)** — match Chinese substrings, full pinyin, and pinyin initials (via `pinyin-pro`), ranking pinned programmes and exact/prefix matches first.
  4. **Cached & Recent Videos (`观看历史` / `最新播出`)** — search watch history entries (`useWatchHistoryStore`) plus already-cached broadcast clips in TanStack Query (`['contents', ...]`), deduplicated by `contentId`.
- Provide an immediately useful **zero-query default view** when opened empty: pinned/featured programmes + top 3 recent watch history items + a concise inline syntax hint.
- Handle missing broadcast dates gracefully on `/programmes/:programmeId?date=YYYY-MM-DD`: snap to the closest available broadcast date (preferring the nearest earlier date, falling back to the earliest available date if the requested day precedes the archive) and show an informational toast.

### Non-Goals
- No changes to `@sctv/server` or `@sctv/core` APIs, and no background scraping or server-side full-text indexing of multi-year video archives.
- No separate inline filter input inside `EpisodesSection` (the palette already surfaces current-edition clips first on the Watch page).
- No removal of `?date=YYYY-MM-DD` URL compatibility; this feature builds directly on top of it.

### Anti-Goals
- Must **not** wipe out the Home spotlight carousel or "Continue Watching" shelf when opening or typing in search (remove the old `searchQuery`-driven Home filtering).
- Must **not** trigger playback shortcuts (`Space`, `ArrowLeft/Right/Up/Down`, `m`, `f`) while the Quick Jump dialog is open.
- Must **not** fire eager network requests on every keystroke; all search operates strictly over already-loaded client data (programmes, Zustand watch history, and TanStack Query cache).

---

## 3. Constraints

- **UI stack**: `@ark-ui/react` (`Dialog`) + CSS Modules (`*.module.css`) + `lucide-react` icons, matching existing light/dark CSS tokens in `web/src/styles/tokens.css`.
- **Pinyin library**: Add `pinyin-pro` to `@sctv/web` (`web/package.json`) for reliable Chinese full-pinyin, initial-letter, and polyphone handling (e.g. `重庆` -> `cq` / `chongqing`, `四川新闻联播` -> `scxwlb`).
- **React 19 + Zustand v5 + TanStack Query v5**: Keep Zustand selectors primitive/stable; read cached clip queries synchronously via `queryClient.getQueriesData` when the dialog opens or query changes without creating unstable render loops.
- **Accessibility & keyboard navigation**: Full ARIA combobox/listbox semantics (`role="combobox"`, `aria-expanded`, `aria-controls`, `aria-activedescendant`, `role="listbox"`, `role="option"`), visible focus/active ring, `ArrowUp`/`ArrowDown` wrap-around navigation, `Enter` activation, and `Escape` behavior (first `Escape` clears a non-empty query; second `Escape` or `Escape` on an empty query closes the dialog).
- **Code style**: Logical blank lines, clear comments explaining intent/invariants, strict TypeScript (`tsc --noEmit`), and full Vitest unit + component test coverage.

---

## 4. Approaches Considered

| Approach | Summary | Tradeoffs |
|---|---|---|
| **A. Anchored Header Combobox** | Keep the inline `<input>` in `AppHeader` and attach a floating dropdown below it on focus. | Familiar web search bar feel and leaves most of the viewport uncovered, but cramped width for thumbnails/metadata, trickier responsive positioning under a sticky header, and weaker focus isolation. |
| **B. Centered Command Palette (`⌘K` Dialog)** *(Selected)* | Turn the centered header search pill into a trigger button that opens a centered modal palette (Ark UI `Dialog`) with backdrop blur, roomy grouped rows, and full keyboard navigation. | Strong desktop-tool feel, generous layout for 16:9 clip thumbnails + date badges + grouped headers, unified mobile/desktop layout, and battle-tested focus trapping/dismissal via Ark UI `Dialog`. Slightly stronger visual transition than an inline dropdown, which is desirable for deliberate quick-jumping. |

The user selected **Approach B**.

---

## 5. Architecture & Detailed Design

### 5.1 Module Layout (`web/src/features/search/`)

Create a dedicated, self-contained search feature module:

- `web/src/features/search/query-parser.ts`
  - Pure parser taking `(rawQuery: string, referenceDate?: Date)` and returning:
    ```ts
    export interface ParsedDateIntent {
      /** Normalized ISO date `YYYY-MM-DD`. */
      isoDate: string;
      /** Human-readable source hint when parsed from relative/partial text (e.g. `'昨天'`). */
      label: string;
    }

    export interface ParsedSearchQuery {
      /** Trimmed original input. */
      raw: string;
      /** Remaining non-date keyword tokens joined by single space, normalized for matching. */
      keyword: string;
      /** Extracted calendar date intent, if any valid date token was recognized. */
      dateIntent: ParsedDateIntent | null;
    }
    ```
  - **Recognized date formats** (validated against real calendar dates so `2025-02-30` or `99999999` are rejected as ordinary keywords):
    - Relative Chinese keywords: `今天` (offset `0`), `昨天` (`-1`), `前天` (`-2`).
    - Full 4-digit year: `YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY.MM.DD`, `YYYY年M月D日`, and compact 8-digit `YYYYMMDD` (bounded to reasonable broadcast years `2000–2099`).
    - Month + day without year: `M-D`, `M/D`, `M.D`, `M月D日` — resolves to `referenceDate`'s year; if that date is strictly in the future relative to `referenceDate`, rolls back 1 year (e.g. typing `12-20` in January resolves to the previous December).
  - Extraction strips only the matched date token from the query and keeps remaining text as `keyword` (e.g. `xwlb 20251001` -> `{ keyword: 'xwlb', dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' } }`; `2025-10-01 超安逸` -> `{ keyword: '超安逸', dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' } }`).

- `web/src/features/search/pinyin-match.ts`
  - Thin wrapper around `pinyin-pro` that precomputes and caches a searchable index per text string (small bounded map or `useMemo` per programme/clip list):
    - `normalizedText`: lowercase raw text
    - `fullPinyin`: joined lowercase pinyin without tone marks (`sichuanxinwenlianbo`)
    - `initials`: joined first letters (`scxwlb`)
    - `polyphoneInitials` / `polyphonePinyin`: handled via `pinyin-pro` (`multiple: true` or per-character options if needed for common polyphones like `重` -> `c`/`z`, `长` -> `c`/`z`, `乐` -> `l`/`y`, `行` -> `x`/`h`) — implementation detail left cleanly to the builder, provided common Sichuan terms (`重庆`, `成都`, `新闻联播`, `早安四川`, `超安逸`) match intuitively.
  - Exposes `scoreTextMatch(query: string, target: string): number` returning `0` (no match) or a positive relevance score ordered as:
    1. Exact match (`100`)
    2. Raw text prefix (`90`)
    3. Raw text substring (`80`)
    4. Pinyin initials prefix (`70`)
    5. Pinyin initials substring (`60`)
    6. Full pinyin prefix (`50`)
    7. Full pinyin substring (`40`)
    8. Multi-token AND match (space-separated tokens each matching raw/pinyin/initials, `30`)

- `web/src/features/search/quick-jump-engine.ts`
  - Pure ranking & grouping engine taking:
    - `query: string`
    - `programmes: readonly Programme[]`
    - `pinnedIds: readonly string[]`
    - `historyEntries: readonly WatchHistoryEntry[]`
    - `cachedClips: readonly CachedSearchClip[]` (sourced from TanStack Query cache)
    - `watchContext: ActiveWatchContext | null` (current `programmeId`, `programmeName`, `dateId`, `broadcastDate`, and `contents: readonly ProgrammeContent[]` when on the Watch page)
    - `referenceDate?: Date`
  - Produces an ordered list of non-empty groups (`QuickJumpGroup[]`), where each item has a unique `id`, `kind` (`'date-jump' | 'current-clip' | 'programme' | 'history' | 'cached-clip'`), display metadata, and typed navigation `action`.
  - **Group ordering & caps**:
    - **Empty query (default view)**:
      1. If `watchContext` has loaded clips: omit dumping all 30 clips; show a compact `当前节目` quick group? No — keep empty state scannable:
         - `快速直达` / `节目` (up to 6 programmes: pinned programmes first, then top catalogue programmes)
         - `最近观看` (up to 3 watch history entries, if non-empty)
    - **When `dateIntent` is present**:
      1. `日期直达` (top group, up to 4 items):
         - If `keyword` is non-empty: generate date-jump actions for the top matching programmes (up to 4).
         - If `keyword` is empty and on Watch page (`watchContext` exists): put **current programme + `isoDate`** first (marked `当前节目`), followed by up to 3 pinned/default programmes.
         - If `keyword` is empty and on Home page: generate date-jump actions for up to 4 programmes (pinned first, then catalogue order).
      2. If `keyword` is non-empty, also include matching `节目` (up to 4) below so the user can still jump to the programme's latest edition if desired.
    - **When `keyword` is present without `dateIntent`**:
      1. `本期视频` (only when on Watch page and matches exist; up to 6 playable/unplayable clips in `watchContext.contents`, marking currently playing clip with `播放中` and unplayable clips as disabled/labeled `暂无视频`).
      2. `节目` (up to 6 matching programmes, pinned bonus applied to break ties).
      3. `观看历史` (up to 4 matching `WatchHistoryEntry` items matching title or programme name, excluding clips already shown in `本期视频`).
      4. `最新播出` (up to 5 matching clips from TanStack Query cached `['contents', ...]` entries across other programmes/dates, deduplicated against `本期视频` and `观看历史`).
  - **Unavailable clips**: If an unplayable clip (`playable === false`) appears in `本期视频` or `最新播出`, render it visibly dimmed with a `暂无视频` badge and prevent Enter/click activation (or skip it during keyboard navigation) so the user never lands on a broken player.

- `web/src/features/search/QuickJumpDialog.tsx` & `QuickJumpDialog.module.css`
  - Built on `@ark-ui/react` `Dialog` (`Root`, `Backdrop`, `Positioner`, `Content`, `Title` visually hidden for a11y).
  - Structure:
    - Top input bar: `Search` icon + auto-focused `<input>` (`placeholder="搜索节目、本期视频，或输入日期（如 xwlb 2025-10-01）…"`) + inline clear `X` button when non-empty + `ESC` hint pill.
    - Scrollable results body (`max-height: min(60vh, 460px)`):
      - Sticky/clean uppercase-style section headers (`日期直达`, `本期视频`, `节目`, `观看历史`, `最新播出`).
      - Compact rows with leading visual:
        - `date-jump`: crimson-tinted calendar icon badge + `节目名 · YYYY-MM-DD` + right-side tag (`当前节目` or `跳转至该日`).
        - `programme`: 16:9 mini `<CoverImage radius="xs" />` (56×32) + programme name + `置顶` tag if pinned.
        - `current-clip` / `history` / `cached-clip`: 16:9 mini `<CoverImage radius="xs" />` (64×36) + single-line clamped title + secondary line (`节目名 · YYYY-MM-DD` or publish time + watch progress badge).
      - Active item highlight controlled by `activeIndex` (synchronized on mouse hover via `onPointerMove`, scrolled into view with `scrollIntoView({ block: 'nearest' })` on keyboard navigation).
      - Empty-results state when query has zero matches: concise message + hint (`试试输入节目拼音首字母（如 xwlb）或日期（如 2025-10-01）`).
    - Subtle footer bar:
      - Left: concise syntax tip when query is empty (`试试：xwlb · 2025-10-01 · 昨天`), or result count when searching.
      - Right: keyboard legend (`↑↓ 选择` · `↵ 跳转` · `Esc 关闭`).
  - **Lifecycle**:
    - Resets `query` to `''` and `activeIndex` to `0` each time the dialog opens (clean fresh state, no stale leftover query).
    - Reads cached clips from `useQueryClient()` when open so it picks up any editions already loaded by `LatestSpotlightCarousel` or visited Watch pages with zero extra fetches.
    - Selecting an item invokes the corresponding navigation callback and closes the dialog cleanly.

### 5.2 Header, Routing, Shortcuts & WatchView Integration

1. **`web/src/app/AppHeader.tsx` & `AppHeader.module.css`**:
   - Replace the `<input type="search">` inside `.searchPill` with a semantic `<button type="button" className={styles.searchTrigger}>` preserving the pill visual language (Search icon + muted prompt `搜索节目、视频或日期…` + right-side shortcut badge showing `⌘K` on macOS / `Ctrl K` on non-macOS, or `/`).
   - Remove `searchQuery`, `onSearchChange`, and `forwardRef<HTMLInputElement>` plumbing from `AppHeader`, replacing with `onOpenSearch: () => void`.

2. **`web/src/features/player/use-player-shortcuts.ts`**:
   - Add `Cmd+K` / `Ctrl+K` support alongside `/`!
   - Key nuance: `Cmd+K` / `Ctrl+K` should fire even when focus is inside a regular page button or non-palette element (and toggle/open the palette via `onOpenSearch`), while `/` remains guarded by `isEditableTarget` and `searchEnabled` so typing `/` in an input never hijacks text entry.
   - Ensure `mediaEnabled` is `false` whenever `quickJumpOpen` is `true` (folded into `isOverlayOpen = historyOpen || exportDialogOpen || quickJumpOpen` in `App.tsx`).

3. **`web/src/app/App.tsx`, `HomeView.tsx`, `ProgrammeGallery.tsx`**:
   - Remove the old `searchQuery` state from `App.tsx`, `HomeView.tsx`, and `ProgrammeGallery.tsx` (the Home spotlight carousel and "Continue Watching" shelf are no longer hidden by search).
   - Mount `<QuickJumpDialog />` at the app shell level alongside `WatchHistoryDrawer` and `ExportCommandsDialog`.
   - Pass active watch context (`programmeId`, `dateId`, `broadcastDate`, `contents`) to `QuickJumpDialog` — cleanly sourced from the current route match (`/programmes/:programmeId`) + `useQueryClient()` cache (reading the active `['dates', programmeId, ...]` and `['contents', programmeId, resolvedDateId, ...]` entries or a lightweight callback/store updated by `WatchRouteView` so `AppShell` always knows the exact resolved `dateId` and `broadcastDate` even after refreshNonce increments!).
     - *Recommended call*: Have `WatchView` notify a tiny `activeWatchContext` callback/state lifted in `AppShell` (containing `{ programmeId, programmeName, dateId, broadcastDate, activeVideoId, contents }`, cleared on unmount). This avoids fragile cache-key guessing when `refreshNonce > 0` and stays 100% reactive as dates/episodes load!

4. **Graceful Missing-Date Fallback in `web/src/features/dates/date-index.ts` & `web/src/app/WatchView.tsx`**:
   - Add `findClosestBroadcastDate(index: BroadcastDateIndex, targetIsoDate: string): BroadcastDate | null` to `date-index.ts`:
     - Exact match in `index.byDate` -> first edition of `targetIsoDate`.
     - Otherwise, find the newest broadcast date strictly earlier than `targetIsoDate` (since `uniqueDates` is sorted descending, this is the first entry where `d < targetIsoDate`).
     - If `targetIsoDate` is older than `index.earliestDate`, return the earliest available broadcast edition (`index.earliestDate`).
   - In `WatchView.tsx`:
     - When `dateFallback` is present and `dates.length > 0`, resolve via `findClosestBroadcastDate(dateIndex, dateFallback)`.
     - If the resolved broadcast date differs from `dateFallback`, fire a single `appToaster.create({ type: 'info', title: `${dateFallback} 无播出，已定位至 ${resolvedDate}` })` before `onUpdateWatch` replaces the URL with `?dateId=...` (guarded by a ref keyed on `${programmeId}:${dateFallback}` so React StrictMode double-effects never duplicate the toast).

---

## 6. What Is Left to the Builder

- Exact CSS visual tokens, spacing, row hover/active transitions, and mobile breakpoints for `QuickJumpDialog.module.css` (consistent with `WatchHistoryDrawer.module.css` and `HistoricalCalendarPopover.module.css`).
- Exact `pinyin-pro` call options and memoization/cache strategy for polyphone support.
- Platform detection helper for rendering `⌘K` vs `Ctrl K` in the header trigger button.
- Test fixture setup and test file organization (`web/test/quick-jump-search.test.tsx` + updates to `web/test/home-navigation.test.tsx` where old inline header search tests live).
