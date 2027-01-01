# Web & Server Architecture (`packages/core`, `packages/server`, `web/`)

The JavaScript stack is a `pnpm` monorepo built for a desktop-first streaming experience: `@sctv/core` provides pure domain models and contracts, `@sctv/server` acts as a lightweight stateless same-origin gateway and streaming proxy (solving browser CORS and CDN `Referer` restrictions), and `@sctv/web` delivers the React 19 UI.

---

## 1. Workspace Topology & Toolchain

```text
sctv-dl/
├── package.json              # Root scripts: dev / build / start / test / typecheck / lint / format
├── pnpm-workspace.yaml       # ["packages/*", "web"]
├── tsconfig.base.json        # strict / noUncheckedIndexedAccess / exactOptionalPropertyTypes
├── .oxlintrc.json            # oxlint configuration
├── .oxfmtrc.json             # oxfmt configuration
├── packages/
│   ├── core/                 # @sctv/core: domain models, Zod schemas, date/filename utilities, CLI exporters
│   └── server/               # @sctv/server: Hono v5 gateway, BFF, LRU cache, media proxy, static hosting
└── web/                      # @sctv/web: React 19 + Vite 8 + Ark UI + CSS Modules
```

### Dependency & Toolchain Rules
- **One-way dependency graph**: `@sctv/core` depends only on `zod` (no DOM, React, or Node I/O). Both `@sctv/server` and `@sctv/web` consume `@sctv/core`. `@sctv/web` imports only the `ApiAppType` type (`import type`) from `@sctv/server` for end-to-end Hono RPC typing, ensuring zero server runtime code enters the browser bundle.
- **Lint & Format**: Unified **Oxc** toolchain (`oxlint` + `oxfmt`) configured at the repository root.
- **Styling**: **No Tailwind CSS**. Uses native **CSS Modules + CSS Custom Properties** (`styles/tokens.css`) paired with headless `@ark-ui/react` primitives and centralized keyframes in `styles/animations.css`.
- **Paths & ESM extensions**: `web/` uses `@/* -> ./src/*` aliases without `.js` import suffixes. `packages/core` and `packages/server` compile directly with `tsc` to Node ESM with explicit `.js` relative import extensions and no `DOM` lib in `tsconfig.json`.

---

## 2. `@sctv/core` (`packages/core/`)

Pure TypeScript domain package marked `"sideEffects": false` for clean frontend tree-shaking.

- **`models.ts`**: Zod schemas as the single source of truth exporting `Programme`, `BroadcastDate`, `ProgrammeContent`, `SpotlightSlide`, upstream constants, and envelope schemas.
- **`failure.ts`**: Strongly typed `ProgrammeFailure` (`timeout | http | business | malformed | network`) plus shared wire serialization (`toApiErrorPayload` / `fromApiErrorPayload`).
- **`dates.ts`**: `ISO_DATE_PATTERN`, `isIsoDateString`, `findLatestBroadcastDate`, `selectLatestBroadcastDates`.
- **Validation & parsers**: `validateEntityId`, `isTrustedMediaUrl`, `normalizeCoverUrl`, and upstream paginated/list parsers with per-item degradation and `videoStandard` fallback playability.
- **`filename.ts`**: UTF-8 180-byte code-point-safe `sanitizeVideoFilename`, `toAsciiFallbackFilename`, and batch exporters for `aria2c` input files, `curl` Bash scripts, and raw URL lists.

---

## 3. `@sctv/server` (`packages/server/`)

Single-process stateless Hono v5 server (`@hono/node-server`) with no built-in accounts, auth, or database. Public access control and rate limiting are delegated to an upstream reverse proxy (Nginx / Caddy / Cloudflare Access).

### 3.1 Metadata & BFF Routes
| Route | Query Params | Cache TTL | Purpose |
| :--- | :--- | :--- | :--- |
| `GET /api/health` | — | — | Health check `{ status: 'ok' }` |
| `GET /api/v1/programmes` | `?refresh=1` | 5 min | Full programme catalog |
| `GET /api/v1/programmes/:programmeId/dates` | `?refresh=1&limit=<pos-int>` | 2 min | Programme broadcast date archive |
| `GET /api/v1/programmes/:programmeId/dates/:dateId/contents` | `?refresh=1` | 1 min | Broadcast video items |
| `GET /api/v1/spotlight` | `?pinnedIds=id1,id2&refresh=1` | Reuses child caches | **Home Spotlight BFF**: collapses 9 frontend waterfall requests into 1 parallel aggregation; prioritizes up to 4 `pinnedIds`, backfills to 4 programmes, fetches latest episodes concurrently, and skips individual programme failures gracefully. |

- **Caching (`src/cache/app-cache.ts`)**: `lru-cache` (`max: 512`) with singleflight in-flight deduplication and TTL expiration. Failures are never cached; `?refresh=1` bypasses cached entries.
- **Error mapping (`src/app.ts`)**: Zod param/query validation errors throw `BadRequestError` -> HTTP `400`; upstream timeouts -> `504`; remaining upstream/parsing/network failures -> `502` (no stack traces leaked).
- **Compression**: `hono/compress` is mounted only on `/api/*` and static assets — **never on `/media/*`**, avoiding wasted CPU and preserving exact `Content-Length` / `Range` semantics.

### 3.2 Same-Origin Media Proxy (`GET` / `HEAD /media/video`)
- Parameters: `url` (required, strictly validated with `isTrustedMediaUrl`, `400` otherwise), `download` (`1` generates an RFC 5987 `Content-Disposition` attachment header via `content-disposition`), and `filename` (sanitized via `@sctv/core`).
- Behavior: injects `Referer: https://kscgc.scgchc.com/`, forwards `Range` / `If-Range`, uses `redirect: 'manual'` (`502` on 3xx), forwards only an explicit response header allowlist plus `X-Content-Type-Options: nosniff`, and enforces a 15-second response-header timeout.
- **Zero-buffer streaming & abort propagation**: Pipes the upstream `ReadableStream` directly to the client and immediately aborts the upstream `AbortController` if the client disconnects or cancels the stream.

### 3.3 Production Static Hosting & Graceful Shutdown
- After `pnpm build`, `@sctv/server` serves `web/dist` directly (hashed assets with `immutable` caching, HTML with `no-cache`) and provides SPA fallback routing after explicit JSON 404 handlers for `/api/*` and `/media/*`.
- `src/index.ts` handles `SIGINT` / `SIGTERM` for graceful server shutdown.

---

## 4. `@sctv/web` (`web/`)

### 4.1 Directory Structure
```text
web/src/
├── app/         # App (QueryClient / Router / ErrorBoundary / Toaster), RootLayout, AppHeader, routes.ts
├── api/         # Hono RPC client (hc<ApiAppType>) + TanStack Query v5 queryOptions factories
├── stores/      # Zustand v5 + persist + Zod validation + cross-tab storage rehydration
├── ui/          # Pure design-system primitives (Button, IconButton, Badge, CoverImage, Drawer, ConfirmButton, StateView, Skeleton, ErrorBoundary)
├── components/  # Reusable media-domain components (MediaThumbnail, VideoListItem, VideoDrawer)
├── lib/         # theme (single writer + View Transition), dayjs formatting, tinykeys shortcuts, motion, errors
├── styles/      # tokens.css, reset.css, animations.css
└── features/
    ├── home/    # HomePage, SpotlightCarousel (Embla), ContinueWatching, ProgrammeGallery (@formkit/auto-animate)
    ├── watch/   # WatchPage, CinemaPlayer (Media Chrome), use-cinema-player, use-watch-shortcuts, use-playback-progress, EpisodesSection, DateNavigator, HistoricalCalendarPopover, download-utils
    ├── library/ # SavedVideosDrawer, WatchHistoryDrawer (built on VideoDrawer + two-step clear confirm)
    └── search/  # QuickJumpDialog (Ark UI Dialog + Combobox), quick-jump-engine, query-parser, pinyin-match
```

### 4.2 Key Frontend Architecture Decisions
- **Persisted stores (`stores/`)**: Unified `VideoRef` payload under `.v2` keys (`sctv.preferences.v2`, `sctv.favorites.v2`, `sctv.bookmarks.v2`, `sctv.history.v2`), validated with Zod on read and automatically synced across browser tabs via `storage` events calling `rehydrate()`. Transient drawers/dialogs are coordinated exclusively by `useOverlayStore` (`'search' | 'saved' | 'history' | null`) so overlays never stack.
- **Theme system (`lib/theme.ts`)**: Supports `system | light | dark` (defaulting to `system`), tracks `prefers-color-scheme`, uses an inline boot script in `web/index.html` to set `data-theme` before first paint (eliminating FOUC), and animates manual toggles with View Transitions when `prefers-reduced-motion` is not active.
- **Native routing & `<Link>` semantics**: Canonical routes are `/` and `/programmes/:programmeId?dateId=&date=&video=&refresh=1`. All navigation triggers use React Router `<Link>` so middle-click, Cmd/Ctrl-click, and copy-link work natively.
- **Player & keyboard shortcuts**: `CinemaPlayer` renders standard HTML5 `<video>` inside `media-chrome/react`; `use-cinema-player.ts` manages quality switching (`原画 / 标清`), playback-rate & preference sync, desktop single/double-click disambiguation, and centered text OSD notices; `use-playback-progress.ts` throttles saves every 4 seconds and flushes immediately on pause/end/unmount. `tinykeys` manages shortcuts (`⌘K`/`Ctrl+K` or `/` in `RootLayout`; `Space`, `←/→`, `↑/↓`, `M`, `F` in `use-watch-shortcuts.ts`; `Esc` in `EpisodesSection`), automatically suppressed inside inputs and overlays.
- **Code splitting & performance**: `HomePage` and `WatchPage` (with `media-chrome`) are lazily split into route chunks, while `QuickJumpDialog` and library drawers are statically bundled so first open is instant without chunk-fetch stutter. Dialog/drawer roots still use `lazyMount` + `unmountOnExit` so closed overlays render zero DOM and hold zero store subscriptions.

---

## 5. Development, Build & Verification Commands

```bash
# Install dependencies
pnpm install

# Local development (core watch, Hono :3001, Vite :5173 proxy)
pnpm dev

# Quality gates
pnpm lint
pnpm format:check
pnpm typecheck
pnpm test

# Production build & run (defaults to 0.0.0.0:3000; override with HOST / PORT)
pnpm build
pnpm start
```
