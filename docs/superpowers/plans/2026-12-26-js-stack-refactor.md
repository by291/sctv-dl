# SCTV JS Stack Complete Refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild `@sctv/core`, `@sctv/server`, and `@sctv/web` on `main` into a clean, well-factored, library-backed TypeScript monorepo with zero legacy compatibility hacks, zero test-only production props, unified UI primitives, and `oxlint`/`oxfmt` tooling.

**Architecture:** Keep the three-package pnpm workspace (`packages/core`, `packages/server`, `web/`). `@sctv/core` is the single Zod schema and pure-domain source of truth; `@sctv/server` uses Hono v5 `onError`, Zod validation, `lru-cache`, `content-disposition`, a new `GET /api/v1/spotlight` BFF endpoint, and exports `ApiAppType`; `@sctv/web` uses cohesive `features/` (`home`, `watch`, `library`, `search`), pure `ui/` primitives + CSS Modules, shared `components/` (`MediaThumbnail`, `VideoListItem`, `VideoDrawer`), Zustand `persist` + Zod `.v2` stores, Hono RPC (`hc<ApiAppType>`), Ark UI `Combobox`, `dayjs`, `tinykeys`, and `@formkit/auto-animate`.

**Tech Stack:** TypeScript 7, pnpm 11, Zod 4, Hono 5, `lru-cache`, `content-disposition`, React 19, React Router 8, TanStack Query 5, Zustand 5, `@ark-ui/react` 5, Artplayer 5, Embla Carousel 8, `pinyin-pro`, `dayjs`, `tinykeys`, `@formkit/auto-animate`, CSS Modules, `oxlint`, `oxfmt`, Vitest 5.

**Spec:** `docs/superpowers/specs/2026-12-26-js-stack-refactor-design.md`

## Global Constraints

- Implement directly on `main` in clean, logically grouped commits with semantic commit messages (never `phase1`/`phase2`-style messages).
- Preserve code style conventions: logical blank lines separating phases/blocks and clear, helpful comments/JSDoc.
- No Tailwind CSS — use native CSS Modules + CSS Variables (`tokens.css`) + shared keyframes (`animations.css`).
- No backwards compatibility for `.v1` localStorage keys or legacy `/?programme=` root query links.
- No test-only override props in production components (`entries?`, `pinnedIds?`, `historyEntries?`, `watchContext?`, dual controlled/uncontrolled batch mode, `QueryClientContext` test guards).
- Preserve all `/media/video` security and streaming invariants: trusted-host SSRF allowlist, `redirect: 'manual'`, 15s header-only timeout, allowlisted response headers + `nosniff`, non-buffered streaming, and immediate upstream abort on downstream cancel.
- Preserve `400` (client validation) vs `502` (upstream malformed/http/business/network) vs `504` (timeout) HTTP error semantics.

## Review Focus

1. **Client invalid input vs upstream corruption (`400` vs `502`):** Passing invalid `programmeId`/`dateId`/`limit`/`pinnedIds` must return `400`, while invalid JSON/envelope/records returned by upstream `gw.scgchc.com` must still return `502` — pinned in Task 3 server tests.
2. **Spotlight partial failure & >4 `pinnedIds` truncation:** `GET /api/v1/spotlight?pinnedIds=a,b,c,d,e` with 5+ IDs or one failing/stale programme must truncate cleanly, top up to 4 valid slides, and never fail the entire response — pinned in Task 3 server tests.
3. **Corrupted or quota-bound `localStorage` on `.v2` Zustand stores:** Malformed JSON, invalid field types, or throwing `setItem` must fall back cleanly without crashing rendering — pinned in Task 4 store tests.
4. **System theme live switching & FOUC prevention:** Changing OS `prefers-color-scheme` while `theme === 'system'` updates `document.documentElement.dataset.theme` immediately; pre-paint script in `index.html` parses Zustand's `{ state: { theme } }` envelope — pinned in Task 4 lib tests.
5. **Watch Page Escape & Batch Mode isolation + external preference sync:** Pressing `Escape` while in batch mode exits batch mode without closing overlays or breaking shortcuts; cross-tab preference changes sync `playbackRate`, `autoPlay`, and `autoPlayNext` onto the live player instance — pinned in Task 7 & Task 9 tests.

---

### Task 1: Configure `oxlint`, `oxfmt`, Workspace TSConfigs, and Web Path Alias

**Files:**
- Modify: `package.json`
- Create: `.oxlintrc.json`, `.oxfmtrc.json`
- Modify: `packages/core/tsconfig.json`, `packages/core/package.json`
- Modify: `packages/server/tsconfig.json`
- Modify: `web/tsconfig.json`, `web/vite.config.ts`, `web/vitest.config.ts`

**Interfaces:**
- Produces: root scripts `pnpm lint`, `pnpm format`, `pnpm format:check`, `pnpm dev` (including core watch), `@/*` path alias in `web/`.

- [ ] **Step 1:** Install `oxlint` and `oxfmt` at workspace root (`pnpm add -Dw oxlint oxfmt`).
- [ ] **Step 2:** Create `.oxlintrc.json` and `.oxfmtrc.json` tuned for TypeScript + React 19 + Vitest, ignoring `dist/`, `android/`, `flutter/`, `docs/`.
- [ ] **Step 3:** Update root `package.json` scripts (`lint`, `format`, `format:check`, `dev` including `@sctv/core` build/watch).
- [ ] **Step 4:** Remove `"DOM"` from `packages/core/tsconfig.json` and `packages/server/tsconfig.json` (ensure `packages/core` has `@types/node` or pure ES2023 Web globals via tsconfig check; verify `pnpm -r typecheck` passes cleanly).
- [ ] **Step 5:** Add `@/*` path alias (`path.resolve(__dirname, 'src')`) to `web/tsconfig.json`, `web/vite.config.ts`, and `web/vitest.config.ts`.
- [ ] **Step 6:** Run `pnpm -r typecheck` and `pnpm lint` to verify baseline tooling works, then commit.

---

### Task 2: Refactor `@sctv/core` Domain Schemas, Shared Date Helpers, and Filename Sanitizer

**Files:**
- Modify: `packages/core/src/models.ts`
- Modify: `packages/core/src/failure.ts`
- Create: `packages/core/src/dates.ts`
- Modify: `packages/core/src/parsers.ts`
- Modify: `packages/core/src/filename.ts`
- Modify: `packages/core/src/index.ts`
- Test: `packages/core/test/dates.test.ts`, `packages/core/test/filename.test.ts`, `packages/core/test/parsers.test.ts`, `packages/core/test/validators.test.ts`

**Interfaces:**
- Produces:
  - `programmeSchema`, `broadcastDateSchema`, `programmeContentSchema`, `spotlightSlideSchema`, `apiDataResponseSchema(itemSchema)` + inferred types `Programme`, `BroadcastDate`, `ProgrammeContent`, `SpotlightSlide`.
  - `ProgrammeFailureKind = 'timeout' | 'http' | 'business' | 'malformed' | 'network'` (no `'storage'`).
  - `ISO_DATE_PATTERN`, `isIsoDateString(value)`, `findLatestBroadcastDate(dates)`, `selectLatestBroadcastDates(dates, limit)`.
  - `sanitizeVideoFilename(title, date?)` stripping optional trailing `.mp4` (case-insensitive) internally.

- [ ] **Step 1:** Write/update tests in `packages/core/test/dates.test.ts` and `packages/core/test/filename.test.ts` covering `findLatestBroadcastDate`, `selectLatestBroadcastDates`, `spotlightSlideSchema`, and trailing `.mp4` stripping in `sanitizeVideoFilename`.
- [ ] **Step 2:** Implement `packages/core/src/dates.ts`, update `models.ts`, `failure.ts`, `parsers.ts`, `filename.ts`, and `index.ts`.
- [ ] **Step 3:** Run `pnpm --filter @sctv/core test && pnpm --filter @sctv/core build && pnpm lint`.
- [ ] **Step 4:** Commit `@sctv/core` refactor.

---

### Task 3: Refactor `@sctv/server` with `lru-cache`, Hono Error Handling, Spotlight BFF, and `content-disposition`

**Files:**
- Modify: `packages/server/package.json`
- Delete: `packages/server/src/cache/ttl-cache.ts`
- Create: `packages/server/src/cache/app-cache.ts`
- Create: `packages/server/src/routes/validation.ts`
- Modify: `packages/server/src/routes/api.ts`
- Modify: `packages/server/src/routes/media.ts`
- Modify: `packages/server/src/upstream/stream-utils.ts`
- Modify: `packages/server/src/upstream/programme-client.ts`
- Modify: `packages/server/src/app.ts`
- Modify: `packages/server/src/index.ts`
- Test: `packages/server/test/api.test.ts`, `packages/server/test/media.test.ts`

**Interfaces:**
- Consumes: `@sctv/core` (`SpotlightSlide`, `findLatestBroadcastDate`, `selectLatestBroadcastDates`, `sanitizeVideoFilename`, etc.).
- Produces:
  - `export type ApiAppType` from `packages/server/src/routes/api.ts` (re-exported from `packages/server/src/index.ts` or `packages/server/src/app.ts`, with package export for type-only `import type { ApiAppType } from '@sctv/server'`).
  - `GET /api/v1/spotlight?pinnedIds=...&refresh=1` returning `{ data: SpotlightSlide[] }`.
  - Clean `400` (client validation) vs `502` (upstream malformed/http/business/network) vs `504` (timeout) responses.

- [ ] **Step 1:** Install `lru-cache`, `content-disposition`, `@types/content-disposition` (and `@hono/zod-validator` if compatible with Hono 5 + Zod 4) in `packages/server`.
- [ ] **Step 2:** Implement `src/cache/app-cache.ts` backed by `LRUCache` with `fetchMethod` singleflight coalescing, per-key TTL, `forceRefresh`, and non-caching of rejected loads.
- [ ] **Step 3:** Extract `readBoundedUtf8Body` into `src/upstream/stream-utils.ts` and simplify `UpstreamProgrammeClient`.
- [ ] **Step 4:** Implement `src/routes/validation.ts` (throwing `BadRequestError` mapped to `400` with `ApiErrorPayload`), rewrite `src/routes/api.ts` with chained Hono routes, `GET /api/v1/spotlight`, explicit `/api/*` 404 fallback, and `export type ApiAppType`.
- [ ] **Step 5:** Refactor `src/routes/media.ts` to use `content-disposition` + explicit `/media/*` 404 fallback while preserving all security & streaming invariants.
- [ ] **Step 6:** Update `src/app.ts` (global `app.onError()`, `hono/secure-headers` non-CSP defaults, optional `hono/logger`, clean static fallback without repeated `isReservedRoutePath`) and `src/index.ts` (graceful `SIGINT`/`SIGTERM` shutdown).
- [ ] **Step 7:** Update and expand `packages/server/test/api.test.ts` and `packages/server/test/media.test.ts` (including `400` vs `502`, spotlight parallel top-up, >4 `pinnedIds` truncation, partial failure omission, media proxy security/streaming).
- [ ] **Step 8:** Run `pnpm --filter @sctv/server test && pnpm --filter @sctv/server build && pnpm lint`.
- [ ] **Step 9:** Commit `@sctv/server` refactor.

---

### Task 4: Rebuild `@sctv/web` Infrastructure — API RPC Client, Zod-Persisted Stores, and Utilities

**Files:**
- Modify: `web/package.json`, `web/index.html`, `web/src/main.tsx`
- Create: `web/src/styles/animations.css`
- Create: `web/src/api/client.ts`, `web/src/api/queries.ts`
- Create: `web/src/stores/persist.ts`, `web/src/stores/preferences-store.ts`, `web/src/stores/favorites-store.ts`, `web/src/stores/bookmarks-store.ts`, `web/src/stores/history-store.ts`, `web/src/stores/overlay-store.ts`, `web/src/stores/watch-context-store.ts`
- Create: `web/src/lib/theme.ts`, `web/src/lib/format-time.ts`, `web/src/lib/shortcuts.ts`, `web/src/lib/motion.ts`, `web/src/lib/error.ts`
- Test: `web/test/programme-api.test.ts`, `web/test/stores.test.ts`, `web/test/lib.test.ts`

**Interfaces:**
- Consumes: `@sctv/core`, `import type { ApiAppType } from '@sctv/server'`.
- Produces:
  - `programmeApi` (`getProgrammes`, `getSpotlight`, `getDates`, `getContents`, `buildVideoStreamUrl`, `buildVideoDownloadUrl`) + `programmeKeys` + `queryOptions` factories (`programmesQueryOptions`, `spotlightQueryOptions`, `datesQueryOptions`, `contentsQueryOptions`).
  - Unified `VideoRef`, `SavedVideoEntry`, `WatchHistoryEntry` (without `videoUrl`), Zustand `.v2` stores (`usePreferencesStore`, `useFavoritesStore`, `useBookmarksStore`, `useHistoryStore`, `useOverlayStore`, `useWatchContextStore`) + `subscribeCrossTabSync()`.
  - `initThemeSync()`, `applyThemePreference()`, `resolveTheme()`, `formatPublishTime()`, `formatPlaybackTime()`, `useShortcuts()`.

- [ ] **Step 1:** Install `dayjs`, `tinykeys`, `@formkit/auto-animate`, `zod`, and `hono` (for `hono/client`) + `@sctv/server` workspace type devDep in `web/`.
- [ ] **Step 2:** Create `web/src/styles/animations.css` and import it in `web/src/main.tsx`. Update `web/index.html` pre-paint theme bootstrap script for `sctv.preferences.v2` (`system | light | dark`).
- [ ] **Step 3:** Implement `web/src/api/client.ts` (Hono `hc<ApiAppType>` + `ProgrammeFailure` error parsing + media URL helpers) and `web/src/api/queries.ts`.
- [ ] **Step 4:** Implement `web/src/stores/*` with Zustand `persist` + Zod validation, clean `.v2` keys, `VideoRef`, and cross-tab `storage` rehydrate listener.
- [ ] **Step 5:** Implement `web/src/lib/*` (`theme.ts`, `format-time.ts` via `dayjs`, `shortcuts.ts` via `tinykeys`, `motion.ts`, `error.ts`).
- [ ] **Step 6:** Update `web/test/programme-api.test.ts`, `web/test/stores.test.ts`, and add `web/test/lib.test.ts` (testing Zod corruption recovery, quota failure safety, `system` theme `matchMedia` switching, `dayjs` formatting).
- [ ] **Step 7:** Run `pnpm --filter @sctv/web test test/programme-api.test.ts test/stores.test.ts test/lib.test.ts` and `pnpm lint`, then commit.

---

### Task 5: Extract Shared `ui/` Primitives, `components/` Media Widgets, and Unified `features/library/` Drawers

**Files:**
- Modify: `web/src/ui/Button.tsx` (React 19 native `ref` prop), `web/src/ui/CoverImage.tsx`, `web/src/ui/SectionHeader.tsx`, `web/src/ui/Skeleton.tsx`, `web/src/ui/StateView.tsx`, `web/src/ui/Toaster.tsx`
- Create: `web/src/ui/IconButton.tsx` + `.module.css`, `web/src/ui/Badge.tsx` + `.module.css`, `web/src/ui/Drawer.tsx` + `.module.css`, `web/src/ui/ConfirmButton.tsx` + `.module.css`, `web/src/ui/ErrorBoundary.tsx` + `.module.css`
- Create: `web/src/components/MediaThumbnail.tsx` + `.module.css`, `web/src/components/VideoListItem.tsx` + `.module.css`, `web/src/components/VideoDrawer.tsx` + `.module.css`
- Create: `web/src/features/library/watch-progress.ts`, `web/src/features/library/SavedVideosDrawer.tsx`, `web/src/features/library/WatchHistoryDrawer.tsx`

**Interfaces:**
- Produces: Pure `ui/` primitives, `MediaThumbnail` (cover + hover play + progress + badge), `VideoListItem` (`<Link>`-based row), `VideoDrawer` (shared drawer with `ConfirmButton`), and thin `SavedVideosDrawer` / `WatchHistoryDrawer`.

- [ ] **Step 1:** Update `Button.tsx` to React 19 native `ref` prop and add `IconButton`, `Badge`, `Drawer`, `ConfirmButton`, and `ErrorBoundary` under `web/src/ui/`.
- [ ] **Step 2:** Create `MediaThumbnail`, `VideoListItem` (using React Router `<Link>`), and `VideoDrawer` under `web/src/components/`.
- [ ] **Step 3:** Create `web/src/features/library/watch-progress.ts`, `SavedVideosDrawer.tsx`, and `WatchHistoryDrawer.tsx` (both using `VideoDrawer` + two-step clear confirmation, lazy store subscription while open, zero test override props).
- [ ] **Step 4:** Verify `pnpm --filter @sctv/web typecheck` (for new modules) and `pnpm lint`, then commit.

---

### Task 6: Rebuild `app/` Shell, Routing, Header, and `features/home/`

**Files:**
- Rewrite: `web/src/app/routes.ts`, `web/src/app/AppHeader.tsx` + `.module.css`, `web/src/app/App.tsx`
- Create: `web/src/app/RootLayout.tsx`
- Create/Rewrite: `web/src/features/home/HomePage.tsx` + `.module.css`, `web/src/features/home/SpotlightCarousel.tsx` + `.module.css`, `web/src/features/home/ContinueWatching.tsx` + `.module.css`, `web/src/features/home/ProgrammeGallery.tsx` + `.module.css`

**Interfaces:**
- Produces: `HOME_PATH`, `WATCH_ROUTE_PATTERN`, `buildWatchPath`, `parseWatchSearchParams` (no legacy `/?programme=` redirect), `AppShell` (for tests with `MemoryRouter`) & `App`, `HomePage`, `SpotlightCarousel` (single parallel `/api/v1/spotlight` query), `ProgrammeGallery` (`@formkit/auto-animate` + `<Link>`).

- [ ] **Step 1:** Rewrite `web/src/app/routes.ts` (clean canonical URLs, drop `parseLegacyRootWatchRedirect`).
- [ ] **Step 2:** Rewrite `web/src/app/AppHeader.tsx` using `<Link to={HOME_PATH}>`, `IconButton`, `useOverlayStore`, and 3-state `system → light → dark` theme toggle via `lib/theme.ts`.
- [ ] **Step 3:** Implement `web/src/features/home/SpotlightCarousel.tsx` (single `spotlightQueryOptions(pinnedIds.slice(0, 4))` query, `<Link>` CTAs/rows, `IconButton` nav arrows), `ContinueWatching.tsx` (`MediaThumbnail` + `<Link>`), `ProgrammeGallery.tsx` (`@formkit/auto-animate` + `<Link>` + `IconButton` + `Badge`), and `HomePage.tsx`.
- [ ] **Step 4:** Implement `web/src/app/RootLayout.tsx` and thin `web/src/app/App.tsx` (providers, `ErrorBoundary`, nested routes with `<Outlet />`, lazy `WatchPage` & `QuickJumpDialog`, `useOverlayStore`, cross-tab sync, `tinykeys` global shortcuts).
- [ ] **Step 5:** Commit app shell & Home feature refactor.

---

### Task 7: Consolidate `features/watch/` and Modularize `CinemaPlayer`

**Files:**
- Create: `web/src/features/watch/date-index.ts`, `web/src/features/watch/download-utils.ts`, `web/src/features/watch/DateNavigator.tsx` + `.module.css`, `web/src/features/watch/HistoricalCalendarPopover.tsx` + `.module.css`, `web/src/features/watch/EpisodeRow.tsx`, `web/src/features/watch/EpisodesSection.tsx` + `.module.css`, `web/src/features/watch/artplayer-adapter.ts`, `web/src/features/watch/use-playback-progress.ts`, `web/src/features/watch/use-cinema-player.ts`, `web/src/features/watch/CinemaPlayer.tsx` + `.module.css`, `web/src/features/watch/use-watch-edition.ts`, `web/src/features/watch/WatchPage.tsx` + `.module.css`, `web/src/features/watch/WatchPageSkeleton.tsx`

**Interfaces:**
- Consumes: `@sctv/core` (`findLatestBroadcastDate`, `isIsoDateString`, `sanitizeVideoFilename`), `usePreferencesStore`, `useBookmarksStore`, `useHistoryStore`, `useWatchContextStore`, `MediaThumbnail`, `Button`, `IconButton`, `Badge`.
- Produces: Self-contained `WatchPage` (reads `useParams` + `useSearchParams` directly, registers player handle via lightweight watch-player controller store/context), modular `CinemaPlayer` (React 19 `ref` prop), and self-contained `EpisodesSection` (internal batch selection + `Escape` exit via `tinykeys`, `<Link>` in normal mode).

- [ ] **Step 1:** Create `date-index.ts` (reusing `@sctv/core` `isIsoDateString` / `findLatestBroadcastDate`) and `download-utils.ts`, plus `DateNavigator` and `HistoricalCalendarPopover`.
- [ ] **Step 2:** Create `EpisodeRow.tsx` (using `MediaThumbnail`, `Badge`, and `<Link>` in normal mode vs `<button>` in batch mode) and `EpisodesSection.tsx` (internal batch state + `Escape` shortcut via `lib/shortcuts.ts`, zero controlled/uncontrolled duplication, zero unused `broadcastDate` prop).
- [ ] **Step 3:** Create `artplayer-adapter.ts` (including `setAutoPlaySwitch` / `setAutoPlayNextSwitch` external sync), `use-playback-progress.ts`, `use-cinema-player.ts`, and `CinemaPlayer.tsx` (React 19 `ref` prop, `Button` primitives).
- [ ] **Step 4:** Create `use-watch-edition.ts` (clean URL resolution via `useParams` + `useSearchParams`), `WatchPage.tsx` (uses `IconButton` + `<Link>` back button), and `WatchPageSkeleton.tsx` (clean layout without importing private sibling CSS modules).
- [ ] **Step 5:** Commit Watch feature refactor.

---

### Task 8: Rebuild `features/search/` on Ark UI `Combobox` and Simplified Pinyin/Date Matching

**Files:**
- Rewrite: `web/src/features/search/pinyin-match.ts`, `web/src/features/search/query-parser.ts`, `web/src/features/search/quick-jump-engine.ts`, `web/src/features/search/QuickJumpDialog.tsx` + `.module.css`

**Interfaces:**
- Consumes: `pinyin-pro` (`match`), `dayjs`, `@ark-ui/react/dialog`, `@ark-ui/react/combobox`, `useOverlayStore`, `useFavoritesStore`, `useBookmarksStore`, `useHistoryStore`, `useWatchContextStore`.
- Produces: Lazy-loaded `QuickJumpDialog` searching deterministically over Date Jump, active watch clips, programmes, saved bookmarks, and watch history (no TanStack Query cache scraping).

- [ ] **Step 1:** Rewrite `pinyin-match.ts` (~60 LOC using literal tier scoring + `pinyin-pro` `match()` directly, preserving polyphone accuracy).
- [ ] **Step 2:** Rewrite `query-parser.ts` using `dayjs` (`customParseFormat`) for calendar validation and relative dates (`今天`/`昨天`/`前天`).
- [ ] **Step 3:** Rewrite `quick-jump-engine.ts` removing `CachedSearchClip` / `cached-clips` group and keeping clean deterministic ranking.
- [ ] **Step 4:** Rewrite `QuickJumpDialog.tsx` + CSS using Ark UI `Dialog` + `Combobox` (preserving two-step `Escape` clear-then-close, disabled row skipping, and `lazyMount` + `unmountOnExit`).
- [ ] **Step 5:** Commit Quick Jump search refactor.

---

### Task 9: Remove Obsolete Legacy Files, Rewrite Web Test Suite, and Run Full Verification

**Files:**
- Delete obsolete files: `web/src/services/*`, `web/src/shared/*`, `web/src/features/bookmarks/*`, `web/src/features/history/*`, `web/src/features/contents/*`, `web/src/features/dates/*`, `web/src/features/downloads/*`, `web/src/features/player/*`, `web/src/features/home/HomeView.*`, `web/src/features/home/LatestSpotlightCarousel.*`, `web/src/features/search/watch-context-store.ts`, `web/src/app/WatchView.*`, `web/src/app/WatchRouteSkeleton.tsx`, `web/src/app/use-watch-edition.ts`
- Create: `web/test/test-utils.tsx`
- Rewrite/Update: `web/test/home-navigation.test.tsx`, `web/test/dates-contents.test.tsx`, `web/test/watch-player.test.tsx`, `web/test/quick-jump-search.test.tsx`

- [ ] **Step 1:** Delete all obsolete pre-refactor files in `web/src/` and verify zero dead imports remain.
- [ ] **Step 2:** Create `web/test/test-utils.tsx` (`renderWithProviders`, `resetAllStores`) and rewrite all web UI tests without test-only production props, covering all Review Focus scenarios (3-state theme, two-step clear in both drawers, `<Link>` hrefs, parallel spotlight, Watch Escape batch exit, external player preference sync, Ark UI Combobox Quick Jump).
- [ ] **Step 3:** Run full workspace verification:
  - `pnpm lint`
  - `pnpm format:check`
  - `pnpm typecheck`
  - `pnpm test`
  - `pnpm build`
- [ ] **Step 4:** Fix any warnings/formatting/test issues until every check exits 0 cleanly, then commit test suite & cleanup.
