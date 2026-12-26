# SCTV JS Stack Complete Refactor — Design Specification

- **Date:** 2026-12-26
- **Status:** Approved
- **Scope:** Full JS monorepo refactor (`packages/core`, `packages/server`, `web/`, and root JS workspace tooling)

---

## 1. Intent & Why

After multiple rapid feature and performance iterations, the JavaScript stack—especially `web/` (~14,100 LOC, including ~4,300 LOC of CSS Modules)—has accumulated significant structural rot:
- Legacy route and query-string compatibility code (`/?programme=...`, `dateFallback`) leaks across routing, view, and hook boundaries.
- Production components carry extensive test-only override props (`entries?`, `pinnedIds?`, `historyEntries?`, `watchContext?`, duplicated controlled/uncontrolled batch selection state, and `QueryClientContext` guards).
- Large subsystems were hand-rolled despite mature, lightweight libraries existing (760+ LOC of localStorage persistence/validation/sync, 185 LOC server LRU+singleflight cache, 356 LOC pinyin bitmask/DFS/LRU matcher, 238 LOC keyboard shortcut router, 200+ LOC manual combobox ARIA/keyboard loop, 65 LOC WAAPI FLIP animation, manual RFC 5987 header encoding).
- Nearly identical UI structures are copy-pasted across features (`SavedVideosDrawer` vs `WatchHistoryDrawer` total ~1,120 LOC of mirrored JSX/CSS; thumbnail play overlay + progress bar is repeated 5 times; raw `<button>` elements bypass the `Button` primitive and replace `<Link>` navigation).
- The Home spotlight carousel issues a 3-stage, 9-request client waterfall (`1 + 4 + 4`), while Quick Jump scrapes TanStack Query internal cache keys (`queryKey[1]`/`queryKey[2]`).
- No linter or formatter is configured at the workspace root.

Because backwards compatibility with old client localStorage data or legacy URLs is **not** required, this refactor rebuilds the JS stack around clean architecture, shared primitives, mature libraries, and strict tooling while preserving the existing consumer desktop-first streaming UX and fixing accumulated product rough edges.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Clean, high-cohesion architecture:** Reorganize `web/` into cohesive vertical `features/` (`home`, `watch`, `library`, `search`) backed by real `ui/` primitives, shared `components/`, `stores/`, `api/`, and `lib/`.
2. **Eliminate hand-rolled infrastructure:** Replace custom persistence, caching, keyboard routing, combobox state, date math, list reorder animations, and RFC 5987 encoding with small, well-maintained libraries.
3. **End-to-end type safety & BFF consolidation:** Make `@sctv/core` the single source of truth for Zod schemas and shared date/filename domain helpers; use Hono `onError` + Zod validation + `hc<AppType>` RPC; collapse the Home 9-request waterfall into a single `GET /api/v1/spotlight` BFF endpoint.
4. **Native Web semantics & UX rough-edge cleanup:**
   - Convert pure navigation actions from `<button onClick={navigate}>` to React Router `<Link>` (enabling Cmd/Ctrl+click and right-click copy).
   - Unify `SavedVideosDrawer` and `WatchHistoryDrawer` onto a shared `VideoDrawer`, both with two-step "清空全部" confirmation.
   - Remove unpredictable React Query cache scraping from Quick Jump; search deterministically over Date Jump, active watch edition clips, programmes, bookmarks, and watch history.
   - Support `system | light | dark` theme with single-owner DOM sync and zero FOUC.
5. **Strict, fast workspace tooling:** Configure `oxlint` and `oxfmt` at root, add `@/` path aliases for `web/`, remove redundant `.js` import suffixes in `web/`, remove `DOM` lib from `core`/`server` tsconfigs, and add a React `ErrorBoundary`.

### Non-Goals
- `android/` and `flutter/` packages are completely out of scope.
- No visual redesign: preserve the existing warm-alabaster light / obsidian dark crimson-accent streaming aesthetic and desktop-first two-column Watch layout.
- No backwards compatibility with `.v1` localStorage keys or legacy `/?programme=` root query links.
- No user accounts, server-side database, server authentication, or server-side MP4 disk caching.

### Anti-Goals
- **No Tailwind CSS:** Keep native CSS Modules + CSS custom properties (`tokens.css`), eliminating CSS bloat via shared `ui/` primitives, `components/`, and shared keyframes (`styles/animations.css`).
- **No test-only props in production components:** Tests configure stores/providers via a shared test helper rather than injecting override props into views and drawers.
- **No security or streaming regressions:** `/media/video` must retain strict SSRF host allowlisting, `redirect: 'manual'`, 15s header-only timeout, response header allowlist, non-buffered streaming, and immediate upstream abort on downstream cancellation.

---

## 3. Approaches Considered & Selected

| Approach | Summary | Trade-offs |
| :--- | :--- | :--- |
| **Approach A (Selected): Targeted Libraries + Full Structural Rebuild** | Keep core stack (`React 19`, `React Router`, `TanStack Query v5`, `Zustand v5`, `@ark-ui/react`, `Artplayer`, `Embla`, `CSS Modules`), add small targeted libraries (`lru-cache`, `content-disposition`, `@hono/zod-validator`, `dayjs`, `tinykeys`, `@formkit/auto-animate`, `oxlint`, `oxfmt`), leverage already-installed `zustand/middleware` (`persist`) + `@ark-ui/react` `Combobox` + simplified `pinyin-pro`, add `/api/v1/spotlight` BFF + Hono RPC. | Largest reduction in hand-rolled code and CSS (~40–50% less `web/src` code); adds ~6 small, stable dependencies; zero framework churn or visual breakage. |
| Approach B: Strict Zero-New-Frontend-Deps | Same architectural cleanup, BFF, `oxlint`/`oxfmt`, and server `lru-cache`, but avoids adding `dayjs`, `tinykeys`, and `@formkit/auto-animate` on the frontend. | Minimal dependency tree, but still requires maintaining custom keyboard filtering, calendar offset math, and FLIP DOM animation code. |
| Approach C: Heavy Stack Swap (Rejected) | Migrate UI to Mantine/Antd or routing to TanStack Router. | Breaks existing visual design system, adds heavy migration churn, and conflicts with keeping lightweight CSS Modules + Ark UI. |

**Why Approach A:** It directly fulfills "don't hand-roll what libraries solve cleanly" while respecting React 19 / Vite 8 / Hono 5 / Zod 4 compatibility and keeping the existing Ark UI + CSS Modules design system intact.

---

## 4. Workspace Tooling & Monorepo Configuration

- **Lint & Format (`oxc` toolchain):**
  - Install `oxlint` and `oxfmt` as root devDependencies.
  - Root `package.json` scripts:
    - `lint`: `oxlint`
    - `format`: `oxfmt --write .`
    - `format:check`: `oxfmt --check .`
    - `dev`: run `@sctv/core` watch (or source exports), `@sctv/server`, and `@sctv/web` cleanly so edits in `packages/core` immediately reflect during `pnpm dev`.
    - `build`, `test`, `typecheck` remain working across all JS packages (`packages/*` and `web`).
  - Delete all stale `eslint-disable` comments.
- **TypeScript Configuration:**
  - `packages/core/tsconfig.json` and `packages/server/tsconfig.json`: remove `"DOM"` from `lib` (keep `["ES2023"]` + `@types/node` where needed) so browser globals cannot leak into core/server.
  - `web/tsconfig.json`, `web/vite.config.ts`, `web/vitest.config.ts`: add `@/*` → `./src/*` path alias. Drop redundant `.js` extensions on relative/alias imports inside `web/` (keep `.js` extensions in `packages/core` and `packages/server` since they emit ESM directly via `tsc` for Node).

---

## 5. `@sctv/core` Design

Pure domain & contract package with runtime dependency on `zod` only.

### Modules
1. **`models.ts` (Single Source of Truth via Zod):**
   - Constants: `UPSTREAM_API_ORIGIN`, `DEFAULT_IMAGE_ORIGIN`, `MEDIA_REFERER`, `MAXIMUM_METADATA_BODY_BYTES`, `DEFAULT_REQUEST_TIMEOUT_MS`.
   - Normalized Zod schemas & inferred types:
     - `programmeSchema` / `Programme`
     - `broadcastDateSchema` / `BroadcastDate`
     - `programmeContentSchema` / `ProgrammeContent`
     - `spotlightSlideSchema` / `SpotlightSlide`:
       ```ts
       {
         programme: Programme;
         dateId: string;
         broadcastDate: string;
         totalCount: number;
         lead: ProgrammeContent;
         sideClips: ProgrammeContent[];
       }
       ```
   - API response envelope schemas (`apiDataResponseSchema(itemSchema)` helper) so both `server` and `web` share identical contracts.
2. **`failure.ts`:**
   - `ProgrammeFailureKind = 'timeout' | 'http' | 'business' | 'malformed' | 'network'` (remove dead `'storage'` kind).
   - `ProgrammeFailure`, `ApiErrorPayload`, `toApiErrorPayload`, `fromApiErrorPayload`.
3. **`dates.ts` (New shared domain module):**
   - `ISO_DATE_PATTERN` (`/^\d{4}-\d{2}-\d{2}$/`), `isIsoDateString(value)`.
   - `findLatestBroadcastDate(dates)`: single O(N) pass preserving first edition on tied newest date.
   - `selectLatestBroadcastDates(dates, limit)`: shared projection used by `@sctv/server` (eliminating duplicate logic between `server` and `web`).
4. **`validators.ts`:**
   - Keep `ENTITY_ID_PATTERN`, `validateEntityId`, `isTrustedMediaUrl`, `normalizeCoverUrl` with all existing security invariants intact.
5. **`parsers.ts`:**
   - Keep `parseEnvelope`, `parseProgrammes`, `parseDates`, `parseContents` (tighten `envelopeSchema` with Zod instead of redundant manual `Object.hasOwn` checks where practical while preserving exact `{ rs: 200 }` missing-data rejection).
6. **`filename.ts`:**
   - Update `sanitizeVideoFilename(title, date?)` to trim and strip one optional trailing `.mp4` (case-insensitive) from `title` internally so neither `server` nor `web` duplicates `.mp4` stripping logic.
   - Keep UTF-8 180-byte code-point-safe clamping (`MAXIMUM_FILENAME_UTF8_BYTES`) and `toAsciiFallbackFilename`.

---

## 6. `@sctv/server` Design

Lightweight Hono v5 gateway & streaming media proxy on Node.

### Key Architectural Changes
1. **Cache (`src/cache/app-cache.ts`):**
   - Replace hand-rolled `TtlSingleflightCache` with **`lru-cache`** (`LRUCache<string, CachedValue, FetchContext>`).
   - Configured with `max: 512`, per-resource TTLs (`programmes`: 5m, `dates`: 2m, `contents`: 1m), built-in singleflight coalescing via `fetchMethod`, `forceRefresh` mapped from `?refresh=1`, and no caching of rejected loads.
2. **Unified Error Handling & Zod Validation (`src/app.ts`, `src/routes/api.ts`):**
   - Distinguish client validation errors (`400`) from upstream corruption (`502`) cleanly:
     - Route/query Zod validation middleware (using `@hono/zod-validator` or a thin Hono validator wrapper over Zod 4 `safeParse`, verified at install time) responds directly with HTTP `400` and `toApiErrorPayload(new ProgrammeFailure('malformed', ...))` (or throws a server-internal `BadRequestFailure` mapped to `400` in `app.onError()`).
     - Global `app.onError()` maps upstream `ProgrammeFailure` cleanly:
       - `'timeout'` → HTTP `504`
       - `'malformed' | 'http' | 'business' | 'network'` → HTTP `502`
       - Unknown errors → `ProgrammeFailure('network', '上游服务暂时不可用')` with HTTP `502` (never leaks stack traces).
     - This preserves exact HTTP semantics (`400` for invalid client params/query vs `502` for malformed/corrupted upstream payloads) without bloating `@sctv/core`'s `ProgrammeFailureKind`.
3. **API Routes (`/api`) & `AppType` Export:**
   - Chain Hono route definitions (`const apiRoutes = new Hono().get(...).get(...)`) and export `export type ApiAppType = typeof apiRoutes` (or `AppType` rooted at `/api`) so `web` can consume it via `import type` + `hono/client` (`hc`).
   - Endpoints:
     - `GET /api/health` → `{ status: 'ok' }`
     - `GET /api/v1/programmes` (`?refresh=1`) → `{ data: Programme[] }`
     - `GET /api/v1/programmes/:programmeId/dates` (`?refresh=1&limit=<pos-int>`) → `{ data: BroadcastDate[] }`
     - `GET /api/v1/programmes/:programmeId/dates/:dateId/contents` (`?refresh=1`) → `{ data: ProgrammeContent[] }`
     - **`GET /api/v1/spotlight`** (`?pinnedIds=id1,id2,...&refresh=1`):
       - Accepts optional `pinnedIds` (comma-separated entity IDs; each non-empty token is validated against `ENTITY_ID_PATTERN`—malformed tokens return `400`; if more than 4 valid IDs are provided, the server truncates to the first 4 rather than rejecting).
       - Loads `programmes` via cache. Builds a 4-item target list by taking valid `pinnedIds` that exist in the catalogue first (in requested order, ignoring stale/unknown IDs) and **always topping up to 4** from remaining catalogue programmes in catalogue order.
       - This allows `HomePage` to fire `GET /api/v1/programmes` and `GET /api/v1/spotlight?pinnedIds=...` **in parallel on mount** (zero waterfall — single network round trip!).
       - Concurrently loads each target programme's `dates` (cached full list → `findLatestBroadcastDate`) and latest `contents` via `Promise.allSettled`.
       - For each fulfilled programme with at least one playable clip: picks `lead` (first playable clip with `coverUrl`, else first playable) and up to 3 `sideClips` (next playable clips excluding `lead`). Failed or empty programmes are omitted rather than failing the whole spotlight response.
       - Returns `{ data: SpotlightSlide[] }` with standard `Cache-Control` headers.
   - Explicit `apiRoutes.all('*', ...)` returning `404` JSON `ApiErrorPayload`.
4. **Media Proxy (`/media/video`):**
   - Keep `GET` and `HEAD` support and all security/streaming invariants (`isTrustedMediaUrl`, `redirect: 'manual'`, `Referer: MEDIA_REFERER`, `Range`/`If-Range` forwarding, 15s headers-only timeout, response header allowlist + `nosniff`, upstream error status mapping `403`/`404`/`416`/`502`/`504`, `wrapUpstreamBody` cancel→abort propagation).
   - Replace hand-rolled RFC 5987 header formatting with **`content-disposition`** (`contentDisposition(sanitizedFilename, { type: 'attachment', fallback: asciiFallback })`).
   - Add explicit `/media/*` `404` JSON fallback so `app.ts` no longer repeats `isReservedRoutePath` guards across 3 middleware registrations (static hosting simply mounts after `/api` and `/media` fallback routes, with `compress()` applied cleanly to `/api/*` and static routes only, never `/media/*`).
5. **Upstream Client & Production Entry (`src/upstream/`, `src/index.ts`):**
   - Extract bounded UTF-8 stream reading (`readBoundedUtf8Body`) into `src/upstream/stream-utils.ts`.
   - Mount `hono/secure-headers` with standard non-CSP security headers only (no custom `Content-Security-Policy`, and keep `crossOriginEmbedderPolicy`/`crossOriginResourcePolicy` permissive so external upstream cover images and inline theme bootstrap script work without breakage), plus optional `hono/logger` (enabled in `index.ts`, off by default in `createApp` tests unless opted in).
   - Handle `SIGINT` and `SIGTERM` in `src/index.ts` for graceful `server.close()`.

---

## 7. `@sctv/web` Design

### 7.1 Directory Structure

```text
web/src/
├── main.tsx
├── styles/
│   ├── tokens.css                  # Light + dark design tokens
│   ├── reset.css                   # Base reset, typography, view-transition rules
│   └── animations.css              # Shared keyframes (fade, slide, pop, spin, shimmer)
├── app/
│   ├── App.tsx                     # QueryClientProvider, BrowserRouter, ErrorBoundary, AppToaster
│   ├── RootLayout.tsx              # AppHeader + <Outlet /> + lazy QuickJump + Drawers + global shortcuts
│   ├── AppHeader.tsx / .module.css
│   └── routes.ts                   # Canonical path builders (`HOME_PATH`, `WATCH_ROUTE_PATTERN`, `buildWatchPath`)
├── api/
│   ├── client.ts                   # Hono RPC (`hc<ApiAppType>`) + ProgrammeFailure mapping + `/media/video` URL builders
│   └── queries.ts                  # TanStack Query v5 `queryOptions()` factories (`programmes`, `spotlight`, `dates`, `contents`)
├── stores/
│   ├── persist.ts                  # Zod-validated Zustand JSON storage + shared cross-tab `storage` rehydrate listener
│   ├── preferences-store.ts        # `sctv.preferences.v2`: theme ('system'|'light'|'dark'), playbackRate, autoPlay, autoPlayNext
│   ├── favorites-store.ts          # `sctv.favorites.v2`: pinned programme IDs
│   ├── bookmarks-store.ts          # `sctv.bookmarks.v2`: SavedVideoEntry[] (VideoRef + savedAt)
│   ├── history-store.ts            # `sctv.history.v2`: WatchHistoryEntry[] (VideoRef + position/duration/completed/watchedAt; NO videoUrl)
│   ├── overlay-store.ts            # Ephemeral UI overlay state: activeOverlay ('search'|'saved'|'history'|null)
│   └── watch-context-store.ts      # Ephemeral live watch context for QuickJump (programme, edition, clips, activeVideoId)
├── lib/
│   ├── theme.ts                    # Single owner of resolved theme + `data-theme` DOM sync + OS `matchMedia` listener + View Transition
│   ├── format-time.ts              # `dayjs`-based publish time & playback duration formatting
│   ├── shortcuts.ts                # `tinykeys`-based hook with editable-target guard & modal suppression
│   ├── motion.ts                   # `prefersReducedMotion()`
│   └── error.ts                    # `getErrorMessage()`
├── ui/                             # Pure design-system primitives (React 19 native `ref` prop, zero business imports)
│   ├── Button.tsx / .module.css
│   ├── IconButton.tsx / .module.css
│   ├── Badge.tsx / .module.css
│   ├── CoverImage.tsx / .module.css
│   ├── Drawer.tsx / .module.css
│   ├── ConfirmButton.tsx / .module.css
│   ├── SectionHeader.tsx / .module.css
│   ├── Skeleton.tsx / .module.css
│   ├── StateView.tsx / .module.css
│   ├── Toaster.tsx / .module.css
│   └── ErrorBoundary.tsx / .module.css
├── components/                     # Reusable media-domain components
│   ├── MediaThumbnail.tsx / .module.css   # CoverImage + hover play circle + hairline progress bar + optional badge
│   ├── VideoListItem.tsx / .module.css    # Horizontal 16:9 MediaThumbnail + eyebrow/title/progress + remove IconButton (Link-based)
│   └── VideoDrawer.tsx / .module.css      # Shared right drawer built on ui/Drawer + ConfirmButton + VideoListItem list
└── features/
    ├── home/
    │   ├── HomePage.tsx / .module.css
    │   ├── SpotlightCarousel.tsx / .module.css   # Single `spotlightQueryOptions` query + Embla carousel
    │   ├── ContinueWatching.tsx / .module.css    # Uses MediaThumbnail + <Link>
    │   └── ProgrammeGallery.tsx / .module.css    # Uses `@formkit/auto-animate` + <Link> + IconButton
    ├── watch/
    │   ├── WatchPage.tsx / .module.css
    │   ├── WatchPageSkeleton.tsx
    │   ├── use-watch-edition.ts                  # Direct `useParams`/`useSearchParams` edition & clip resolution
    │   ├── CinemaPlayer.tsx / .module.css        # React 19 `ref` prop, uses Button + Badge
    │   ├── use-cinema-player.ts                  # Thin player lifecycle hook
    │   ├── use-playback-progress.ts              # Throttled 4s history recording + one-shot auto-resume toast
    │   ├── artplayer-adapter.ts                  # Pure Artplayer wrapper + click disambiguator + external setting sync
    │   ├── EpisodesSection.tsx / .module.css     # Self-contained batch selection + Escape exit
    │   ├── EpisodeRow.tsx                        # React.memo row using MediaThumbnail + Badge + <Link> (normal mode)
    │   ├── DateNavigator.tsx / .module.css
    │   ├── HistoricalCalendarPopover.tsx / .module.css
    │   ├── date-index.ts                         # BroadcastDateIndex built on `@sctv/core` date helpers
    │   └── download-utils.ts                     # Single + paced batch browser download
    ├── library/
    │   ├── SavedVideosDrawer.tsx                 # Thin composition of VideoDrawer + bookmarks/history stores
    │   ├── WatchHistoryDrawer.tsx                # Thin composition of VideoDrawer + history store
    │   └── watch-progress.ts                     # `getWatchProgressSummary`
    └── search/
        ├── QuickJumpDialog.tsx / .module.css     # Ark UI `Dialog` + `Combobox` (lazy chunk)
        ├── quick-jump-engine.ts                  # Deterministic scoring: Date Jump, Current Clips, Programmes, Bookmarks, History
        ├── query-parser.ts                       # `dayjs`-backed calendar & relative date intent parser
        └── pinyin-match.ts                       # Simplified (~50-80 LOC) literal + `pinyin-pro` `match()` scorer
```

### 7.2 Key Frontend Decisions

1. **Unified `VideoRef` Model & Zustand `persist` + Zod (No Legacy Compat):**
   - Shared `VideoRef`: `{ programmeId, programmeName, dateId, date, contentId, title, coverUrl }`.
   - `SavedVideoEntry = VideoRef & { savedAt: number }` (max 500, newest first, deduped by `contentId`).
   - `WatchHistoryEntry = VideoRef & { positionSeconds: number; durationSeconds: number; completed: boolean; watchedAt: number }` (max 100, newest first, deduped by `contentId`, completion threshold `0.95`, same-second no-op guard on 4s playback ticks). `videoUrl` is removed from watch history so bookmarks and history share identical navigation semantics (`programmeId + dateId + contentId`).
   - All 4 persisted stores use Zustand `persist` with a shared Zod-validating `createJSONStorage` helper (falls back cleanly on quota/private-mode/corrupted JSON) and register with a single `window` `storage` event listener that calls `store.persist.rehydrate()`.
2. **Theme Management (`system | light | dark`):**
   - Default preference: `'system'`.
   - `lib/theme.ts` is the sole owner of `document.documentElement.dataset.theme`, resolving `'system'` via `window.matchMedia('(prefers-color-scheme: dark)')`, updating live when OS theme changes, and applying `document.startViewTransition` when toggling manually (respecting `prefersReducedMotion()`).
   - Header button cycles `system → light → dark → system` with `Monitor` / `Sun` / `Moon` icons and clear Chinese tooltip/aria-label (`跟随系统` / `浅色模式` / `深色模式`).
   - Inline `<script>` in `web/index.html` reads `sctv.preferences.v2` (`JSON.parse(raw).state.theme`) and applies the resolved `'light' | 'dark'` attribute before first paint.
3. **Routing & Native `<Link>` Semantics:**
   - Canonical routes: `/` (`HomePage`) and `/programmes/:programmeId` (`WatchPage`).
   - Watch query params:
     - `?dateId=<id>`: exact broadcast edition ID.
     - `?date=YYYY-MM-DD`: explicit calendar-date jump target (used by Quick Jump date-jump; resolved to exact or closest earlier edition, then silently replaced with `?dateId=<resolvedId>` + info toast if snapped).
     - `?video=<contentId>`: selected clip ID.
     - `?refresh=1`: one-shot server cache bypass consumed on initial load.
   - Legacy `/?programme=...` redirect is removed.
   - All pure navigation surfaces (header logo, Watch back button, Spotlight lead/all/side clips, Continue Watching cards, Programme Gallery cards, Episode rows in normal mode, Saved/History drawer items) render React Router `<Link>` so new-tab clicks and link copying work natively.
   - `WatchPage` owns its route params via `useParams` + `useSearchParams` directly (no `WatchRouteView` adapter or `latestRouteRef`).
4. **Overlay State & Global Shortcuts (`tinykeys`):**
   - `useOverlayStore` manages `activeOverlay: 'search' | 'saved' | 'history' | null` (mutually exclusive by design—opening one closes any other).
   - `RootLayout` binds global shortcuts via `tinykeys`:
     - `$mod+k` toggles Quick Jump (`search`).
     - `/` opens Quick Jump when no overlay is open and focus is not in an editable element.
     - On Watch route (when no overlay is open): `Space`, `ArrowLeft`/`ArrowRight` (±10s), `ArrowUp`/`ArrowDown` (±10% volume), `m`, `f` control the active player via a lightweight player command bridge or ref registered by `WatchPage`.
   - `EpisodesSection` owns its own `batchMode` and `selectedIds` internally and listens for `Escape` to exit batch mode—eliminating `cancelBatchModeRef` and dual controlled/uncontrolled props.
5. **Spotlight Carousel & Home Page:**
   - `SpotlightCarousel` subscribes to `pinnedIds` (first 4) and runs `useQuery(spotlightQueryOptions(pinnedIds.slice(0, 4)))` immediately on mount **in parallel** with `GET /api/v1/programmes` (since `/api/v1/spotlight` always tops up to 4 slides from catalogue defaults). Zero client-side waterfall.
   - `ProgrammeGallery` uses `@formkit/auto-animate` for smooth pin/unpin reordering (disabled automatically when `prefersReducedMotion()` is true).
6. **Quick Jump Command Palette:**
   - Built on `@ark-ui/react` `Dialog` + `Combobox` (lazy-loaded chunk, prefetched on hover/focus/idle).
   - `Combobox` handles `aria-activedescendant`, keyboard Arrow navigation skipping disabled rows, `Enter` activation, and scroll-into-view. Two-step `Escape` (clear query first, close on second press) is preserved cleanly.
   - Search groups (in priority order):
     - Empty query: Programmes (top 6, pinned first) → Saved Bookmarks (top 3) → Recent History (top 3, deduped against bookmarks).
     - Date intent query (parsed via `dayjs` + concise pattern extraction for `YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY.MM.DD`, `YYYY年M月D日`, `YYYYMMDD`, `M-D`/`M月D日`, `今天`/`昨天`/`前天`): Date Jump targets (anchored on active watch programme if any) → matching Programmes (when keyword also present).
     - Keyword query: Active Watch Edition clips (playable first) → Programmes → Saved Bookmarks → Watch History.
   - **Removed:** `readCachedClipsFromQueryClient` (no scraping TanStack Query cache).
   - **Pinyin scoring (builder's call, note for review):** Simplify `pinyin-match.ts` from 356 LOC down to ~60 LOC using literal tier checks + `pinyin-pro`'s built-in `match()` directly (removing the custom bitmask/DFS/LRU cache while preserving polyphone accuracy like `重庆 → cq / chongqing`, keeping `pinyin-pro` code-split inside the lazy Quick Jump chunk).
7. **Library Drawers (`SavedVideosDrawer` & `WatchHistoryDrawer`):**
   - Both render through `components/VideoDrawer` (which composes `ui/Drawer`, `ui/ConfirmButton`, `ui/StateView`, and `components/VideoListItem`).
   - Both require two-step inline confirmation before clearing all entries.
   - Both mount inner subscriptions only while open (`lazyMount` + `unmountOnExit`) so 4-second playback ticks never re-render closed drawers.
8. **Player Architecture (`features/watch/`):**
   - `artplayer-adapter.ts`: Pure Artplayer wrapper, desktop click/double-click disambiguator, and methods to sync `playbackRate`, `autoPlay`, and `autoPlayNext` settings switches when changed externally (fixing the cross-tab settings desync bug).
   - `use-playback-progress.ts`: Handles throttled 4s history recording, flush on pause/ended/unmount, and one-shot resume with toast notice.
   - `use-cinema-player.ts`: Thin React lifecycle hook orchestrating mount/teardown, quality switch (`原画 / 标清`), auto-play-next, error overlay recovery, and imperative handle.
9. **Testing Strategy:**
   - Remove all test-only override props from production components.
   - Add `web/test/test-utils.tsx` with `renderWithProviders` (`QueryClientProvider` + `MemoryRouter` + `AppToaster`) and `resetAllStores()`.
   - Maintain thorough Vitest suites across `packages/core/test`, `packages/server/test` (adding `/api/v1/spotlight` tests alongside existing API & media security/streaming tests), and `web/test`.

---

## 8. Left to the Builder

The builder has freedom to settle these implementation details without re-asking:
- Exact `oxlint` rule set and `oxfmt` formatting options (sensible strict TS + React 19 + import hygiene defaults).
- Whether `@sctv/core` dev hot-reload uses TypeScript source exports (`"development"` condition) or `tsc --watch` in root `pnpm dev` (whichever works cleanest with `tsx`, `vite`, `vitest`, and `tsc --noEmit`).
- Exact `Hono` Zod validation helper implementation (direct `@hono/zod-validator` if Zod 4 compatible, otherwise a thin 15-line `hono/validator` wrapper over `schema.safeParse`).
- Exact CSS class names, responsive breakpoints, and fine spacing details within CSS Modules while preserving the existing visual look and design tokens.
- Exact internal breakdown of `query-parser.ts` regexes + `dayjs` helpers and unit test file organization.
