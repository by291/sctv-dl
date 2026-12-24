# SCTV Programme Browser, Player & Downloader — Web App Design

- **Date:** 2026-12-24
- **Status:** Ready for Review
- **Scope:** Full project (multi-package TypeScript web application: pure core library, lightweight same-origin streaming gateway, desktop-first consumer web UI)

---

## 1. Intent & Why

Build a clean, well-structured, desktop-first consumer web application for browsing Sichuan Radio and Television (SCTV) programmes, navigating ~10 years of historical broadcast archives, streaming episodes smoothly, and downloading videos reliably with clean filenames or batch offline scripts.

The primary engineering priority is maintainability and clear separation of concerns: pure domain logic, the streaming HTTP gateway, and the React UI live in isolated packages so the codebase stays crisp and easy to evolve rather than turning into a tangled monolith.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Consumer-grade programme browsing & favorites:** Display all 40+ programmes in a visual 16:9 poster gallery with instant local search and pinned favorites.
2. **Fast navigation across ~10 years of historical dates:** Individual programmes can have 3,400+ broadcast dates (e.g. 2017–2026). Provide a horizontal recent-date strip, previous/next broadcast-day stepping, an on-demand historical calendar with year/month jump that highlights only available broadcast dates, and multi-edition switching when a calendar day contains multiple broadcast entries.
3. **Smooth desktop playback:** Stream MP4 videos through a same-origin proxy that satisfies CDN referer checks and supports HTTP `Range` seeking, playback speed control, Original/Standard quality switching when available, Picture-in-Picture, keyboard shortcuts, and automatic resume.
4. **Reliable single & batch downloads:**
   - One-click direct download with sanitized, OS-safe filenames without loading 500 MB+ videos into browser or server memory.
   - On-demand batch mode (hidden by default to keep the interface clean) supporting sequential browser downloads and one-click export of `aria2c` input files and `curl` shell scripts with required `Referer` headers and clean filenames.
5. **Local watch history & preferences:** Persist watch history (with resume position), favorites, theme, playback speed, and watch-page layout preference in browser `localStorage`.
6. **Flexible deployment:** Work seamlessly on `localhost`, over LAN (phones/tablets/other desktops), and when deployed behind a public domain or NAS.

### Non-Goals
- No user accounts, built-in server authentication/rate limiting, cloud sync, or server-side database. Watch history, favorites, and preferences are stored locally in the browser; public-internet access control and rate limiting are handled by an external reverse proxy (e.g. Nginx, Caddy, Cloudflare Access).
- No server-side video transcoding, HLS repackaging, or caching MP4 files on server disk.
- No comments, danmaku, or social features (the upstream `allowComment` field is ignored).

### Anti-Goals
- **No tangled architecture:** UI components must never build upstream URLs, scatter raw `fetch` calls, read untyped JSON payloads, or mix formatting/proxy logic with presentation.
- **No open proxy / SSRF:** The media proxy must strictly enforce a trusted-host allowlist and never follow redirects or forward arbitrary/private URLs.
- **No full-file buffering:** 500 MB+ MP4s must stream end-to-end without server memory buffering or browser `fetch().blob()` downloads.
- **No silent failures:** Expired historical resources (404), timeouts, and malformed payloads must surface clear, recoverable UI states.

---

## 3. Verified Upstream Constraints

All findings below were verified directly against the live upstream endpoints:

1. **Upstream metadata API (`https://gw.scgchc.com`):**
   - `GET /app/v1/programs?page=0&size=100` → paginated object `{ records, total, size, current, pages }` (40 programmes observed, ~5.5 KB). Raw `records[]` fields: `{ id: string, name: string, cover?: string | null, allowComment?: number }`.
   - `GET /app/v1/programs/{programmeId}/dates/list` → descending array `[{ id: string, date: string }]` (3,465 entries observed for Programme `1`, ~133 KB). **Duplicate calendar dates exist in real data** (e.g. `2021-06-08` has both `id: "10790"` and `id: "10789"`).
   - `GET /app/v1/programs/{programmeId}/dates/{dateId}/contents/list` → array `[{ id: string, title: string, cover?: string | null, video?: string | null, videoStandard?: string | null, pubTime?: string | null }]` (~11–13 items observed, ~4.7 KB; `pubTime` is `"YYYY-MM-DD HH:mm:ss"`; some newer clips also include an optional `videoStandard` SD MP4 URL).
   - All `id` fields across all three endpoints (including 19-digit Snowflake IDs such as `"2136054622989758465"`) are serialized as **JSON strings**, so standard `JSON.parse()` is precision-safe.
   - Common response envelope: `{ rs: number, error?: string, data?: unknown }`, where `rs === 200` indicates success. No auth headers are required.
2. **Video CDN Referer ACL & historical host diversity:**
   - Recent videos live on `https://fscgc.scgchc.com/...`, 2022 archives on `https://fscgc.sctv-tf.com/...`, and older 2017 archives on `http://h264.sctv-tf.com/...`.
   - `fscgc.scgchc.com` enforces a strict Referer ACL: **empty `Referer`, `127.0.0.1`, LAN IPs, and external domains all receive `HTTP 403`**; injecting `Referer: https://kscgc.scgchc.com/` returns `HTTP 200` with `Accept-Ranges: bytes`.
   - Full daily episodes commonly exceed **500 MB** (e.g. 557,826,334 bytes observed).
3. **Cover images & expired legacy media:**
   - Roughly half of programme `cover` values are relative paths (e.g. `/sctv/1/image/public/...`), which resolve cleanly against `https://kscgc.scgchc.com` (`HTTP 200`, no `Referer` required).
   - Very old archive entries (e.g. 2017 `http://` URLs) can return `HTTP 404` upstream for both covers and videos; the UI must degrade gracefully with poster fallbacks and clear in-player error states.
4. **Filename byte limits & characters:**
   - News titles frequently contain full-width spaces (`\u3000`) and 100+ Chinese characters (> 300 UTF-8 bytes, exceeding the 255-byte single-filename limit on macOS/Linux/Windows). Filenames must be sanitized and clamped by UTF-8 byte length.
5. **Local toolchain:** Node.js `v26.15.1`, `pnpm 11.28.0`.

---

## 4. Approaches Considered & Selected

Three architectural approaches were evaluated:

| Approach | Shape | Strengths | Trade-offs |
|---|---|---|---|
| **Approach 1 (Selected)** | `pnpm` workspace: `packages/core` + `packages/server` (Hono on Node) + root `web/` (React 19 + Vite + TanStack Query + `@ark-ui/react` + CSS Modules) | Physical isolation between domain, streaming proxy, and UI; crisp control over `Range` streaming and abort propagation; fast native dev HMR; single-process production server | Light workspace configuration overhead compared to a single package |
| Approach 2 | Next.js (App Router) full-stack monolith | Single package out of the box | RSC and caching semantics add unnecessary weight for a client-state-heavy desktop media app; fine-grained 500 MB+ `Range` streaming and abort handling are more awkward |
| Approach 3 | Nuxt + Nitro (Vue 3 monolith) | Lightweight Nitro streaming proxy and fast Vue DX | Couples domain, server, and UI in one framework tree; React + Ark UI ecosystem is preferred |

**User decisions locked in:**
- **Approach 1** with `web/` directly at the repository root (instead of `packages/web`).
- **`@ark-ui/react` + CSS Modules** for UI primitives and styling (no Tailwind CSS, no shadcn/ui).
- **Native host dev/test only** (`pnpm dev` / `pnpm test`, zero Docker in daily development or testing).
- **Stateless auth-free server** (public-domain access control and rate limiting delegated to an external reverse proxy).

---

## 5. Repository Layout & Dependency Boundaries

```text
sctv-dl/
├── package.json                  # Root scripts: dev / build / start / test / typecheck
├── pnpm-workspace.yaml           # packages: ["packages/*", "web"]
├── tsconfig.base.json            # Strict TS baseline (strict, noUncheckedIndexedAccess, exactOptionalPropertyTypes)
├── docs/superpowers/specs/       # Design documentation
├── packages/
│   ├── core/                     # @sctv/core: pure domain models, Zod parsers, errors, URL allowlist, filename & exporters
│   └── server/                   # @sctv/server: Hono gateway, upstream client, TTL cache, streaming proxy, static hosting
└── web/                          # @sctv/web: React 19 + Vite + TanStack Query + @ark-ui/react + CSS Modules
```

### Strict Unidirectional Dependencies
- `packages/core` → runtime dependency on `zod` only (zero DOM, React, or Node I/O imports).
- `packages/server` → depends on `@sctv/core`, `hono`, `@hono/node-server`.
- `web/` → depends on `@sctv/core`, `react`, `react-dom`, `@tanstack/react-query`, `@ark-ui/react`, `lucide-react`. Never calls `gw.scgchc.com` directly.

---

## 6. Core Domain Layer (`packages/core`)

### 6.1 Domain Models
- `Programme`: `{ id: string; name: string; coverUrl: string | null }`
- `BroadcastDate`: `{ id: string; date: string }` (`YYYY-MM-DD`, descending; multiple entries may share the same `date`)
- `ProgrammeContent`: `{ id: string; title: string; coverUrl: string | null; videoUrl: string | null; standardVideoUrl: string | null; pubTime: string | null; playable: boolean }`

### 6.2 Typed Failure Model
```ts
export type ProgrammeFailureKind =
  | 'timeout'
  | 'http'
  | 'business'
  | 'malformed'
  | 'network'
  | 'storage';
```
`ProgrammeFailure extends Error` carries `kind`, `message`, optional `httpStatus`, and `cause`. Server and web share the error envelope `{ error: { kind: ProgrammeFailureKind; message: string; upstreamStatus?: number } }`.

### 6.3 Parsing & Security Validation
- **Entity ID validation:** `programmeId` and `dateId` must match `^[A-Za-z0-9_-]{1,64}$` to block path traversal and injection.
- **Envelope & collection strictness:** Validate `{ rs: number, error?: string, data?: unknown }` strictly; `rs !== 200` throws `business`, invalid top-level/array shapes throw `malformed`.
- **Per-item degradation for dirty historical rows (designer's call):** Inside `contents/list`, `id` and `title` are required strings; `cover`, `pubTime`, and `videoStandard` may be null/empty (normalized to `null`); if an individual item has a missing, malformed, or untrusted `video` URL, degrade only that item to `videoUrl: null, playable: false` rather than failing the entire day. Valid `videoStandard` URLs are preserved as `standardVideoUrl` for optional quality switching.
- **Cover URL normalization:**
  - Empty / `null` / unparseable → `null`
  - Leading `/` (e.g. `/sctv/...`) → prefixed with `https://kscgc.scgchc.com`
  - Valid `http://` or `https://` URL → preserved as-is
- **Trusted media URL allowlist:**
  - Protocols: `https:` and `http:` (supporting 2017 legacy URLs)
  - Rejects embedded credentials (`username`/`password`), non-default ports (only standard 80/443), IP literals, and trailing dots
  - Hostname (lowercased) must match `scgchc.com`, `*.scgchc.com`, `sctv-tf.com`, or `*.sctv-tf.com`.

### 6.4 Filename Sanitizer & Command Exporters
- **Filename format:** `{date}_{cleanTitle}.mp4` (or `{cleanTitle}.mp4` when date is absent).
  - Collapses `\u3000` and whitespace runs to single spaces; strips `/ \ : * ? " < > |` and ASCII control chars; trims leading/trailing dots and spaces; falls back to `video` if empty.
  - Clamps total filename length to **`<= 180` UTF-8 bytes** (including `.mp4`) iterating by Unicode code point so multi-byte characters and surrogate pairs are never split.
- **Exporters:**
  - `exportAria2Input(items)` → standard `aria2c -i` input list with `  header=Referer: https://kscgc.scgchc.com/` and `  out=<filename>`.
  - `exportCurlScript(items)` → `#!/usr/bin/env bash` + `set -euo pipefail` script using `curl -L --fail --continue-at - -H 'Referer: https://kscgc.scgchc.com/' -o '<escaped>' '<escaped>'` with strict POSIX single-quote escaping.
  - `exportRawUrls(items)` → newline-delimited URLs.

---

## 7. Server Gateway & Streaming Proxy (`packages/server`)

Runs on Hono + `@hono/node-server` in a single stateless Node process.

### 7.1 Metadata API Routes
| Route | Purpose | Upstream Target | In-Memory TTL |
|---|---|---|---|
| `GET /api/health` | Health check | — | — |
| `GET /api/v1/programmes` | List programmes (`page=0&size=100`) | `GET /app/v1/programs?page=0&size=100` | 5 min |
| `GET /api/v1/programmes/:programmeId/dates` | List broadcast dates | `GET /app/v1/programs/:id/dates/list` | 2 min |
| `GET /api/v1/programmes/:programmeId/dates/:dateId/contents` | List day contents | `GET /app/v1/programs/:id/dates/:dateId/contents/list` | 1 min |

**Upstream client safeguards:**
- `20_000 ms` timeout linked with client `AbortSignal`.
- `redirect: 'manual'`; any 3xx response is rejected as `http`.
- Streaming body reader capped at **2 MB** (`2 * 1024 * 1024` bytes); oversize responses abort immediately and fail with `malformed`.
- Bounded in-memory TTL cache with singleflight concurrent request coalescing; `?refresh=1` bypasses cache on demand.

### 7.2 Streaming Media Proxy
- `GET /media/video` & `HEAD /media/video`
- **Query parameters:**
  - `url` (required): validated against `isTrustedMediaUrl`; invalid URLs return `400 Bad Request`.
  - `download` (optional, `1` | `0`, default `0`): when `1`, emits `Content-Disposition: attachment; filename="<ascii-fallback>"; filename*=UTF-8''<encoded-sanitized-name>`.
  - `filename` (optional): sanitized through `@sctv/core` before formatting RFC 5987 header.
- **Streaming & security behavior:**
  - Injects `Referer: https://kscgc.scgchc.com/` and forwards `Range` and `If-Range`.
  - `redirect: 'manual'` (rejects upstream 3xx with `502` to prevent allowlist bypass).
  - Forwards only safe media headers (`content-type`, `content-length`, `content-range`, `accept-ranges`, `etag`, `last-modified`, `cache-control`). Propagates upstream `404`/`403`/`416` cleanly.
  - Zero-buffer `ReadableStream` passthrough; cancelling the downstream stream or disconnecting the client immediately aborts the upstream fetch.

### 7.3 Development, Production Hosting & Security Boundary
- **Daily development & testing (native host, zero Docker):** `pnpm dev` launches Vite (`:5173`, instant HMR, proxying `/api` and `/media` to `:3001`) alongside Hono (`:3001`, `tsx watch`). `pnpm test` runs Vitest directly on the host.
- **Production serving:** `pnpm build && pnpm start` serves `web/dist` directly from `packages/server` with SPA fallback to `index.html` on `HOST` (default `0.0.0.0`) and `PORT` (default `3000`). Containerization (`Dockerfile`) is deferred until deployment if needed and is never part of dev/test.
- **Public access control (user decision):** `packages/server` stays completely stateless with no built-in auth or rate limiting; public deployments place an external reverse proxy (Nginx / Caddy / Cloudflare Access) in front.

---

## 8. Consumer Desktop Web Interface & Interactions (`web/`)

### 8.1 Design Language & Two-View Consumer Flow (User Approved)
Rather than an admin dashboard (no persistent left directory sidebar, no exposed checkbox tables, no boxy toolbars), the interface follows a **modern consumer streaming aesthetic** (inspired by YouTube / Bilibili / Apple TV): generous breathing room, 16:9 poster-first imagery, clean pill controls, crisp `lucide-react` SVG icons, skeleton loading states, subtle hover motion, and full light/dark theming powered by CSS Custom Properties + CSS Modules.

Two top-level views synced via URL query parameters:

#### View 1: Home / Programme Gallery (`/`)
- **Sticky translucent header:** Brand mark (returns Home), `节目广场` / `正在观看` nav pills, centered search pill (`/` shortcut to focus, instant filtering across 40 programmes), Watch History button, and Light/Dark theme toggle.
- **Continue Watching strip:** Displays up to 3 recent watch-history items with 16:9 thumbnails, progress bars, and one-click resume (hidden when empty or while searching).
- **Programme Poster Grid (4-column responsive):** Large 16:9 visual cards rendering real programme cover images (falling back gracefully to deterministic studio-gradient poster covers if an image 404s), hover lift + play shimmer, corner star button, and `全部 / 我的收藏` segmented filter pills with favorites surfaced first.

#### View 2: Watch Page (`/programmes/:programmeId?dateId=<id>&video=<id>`)
- **Programme bar:** Back button to Gallery, programme title, favorite pill, and a subtle layout toggle switching between **Side Playlist (YouTube/Bilibili style, default)** and **Wide Theater + 4-Col Card Grid (Apple TV style)**, persisted in user preferences.
- **Horizontal broadcast date strip + 10-year historical calendar:**
  - Scrollable recent-date pills with smooth active scroll-into-view and prev/next broadcast day steppers.
  - Multi-edition disambiguation pills (`第 1 档 / 第 2 档`) automatically appear beside the strip whenever the active calendar date has multiple `dateId` entries (e.g. `2021-06-08`).
  - Right-aligned `历史日历` button opens an `@ark-ui/react` **`Popover` + `DatePicker`** supporting instant year/month jumping across 2017–2026 while disabling non-broadcast dates (`isDateUnavailable`).
- **Cinema 16:9 video stage & primary actions:**
  - Dark theater player powered by **`artplayer`** (wrapped in a clean React component) streaming via `/media/video?url=...`, with `Range` seeking, playback speed (`0.75x / 1x / 1.25x / 1.5x / 2x`), `原画 / 标清` quality switching whenever `standardVideoUrl` is present, Picture-in-Picture, web-fullscreen & native fullscreen, auto-play-next toggle, throttled watch-progress persistence, and automatic resume with toast notification.
  - Global keyboard shortcuts (`Space` play/pause, `←/→` ±10s, `↑/↓` volume, `M` mute, `F` fullscreen, `/` focus search, `Esc` exit batch mode or close overlays), automatically suppressed when focus is inside text inputs.
  - Inline recovery overlay (retry + jump to next clip) when a legacy video is unplayable or returns `404`.
  - Clean pill actions below the stage: `下载视频` (direct same-origin attachment download with sanitized filename) and `下载命令` (opens export modal for the active clip).
- **Clean episode list & on-demand batch download mode:**
  - Checkboxes are **hidden by default**; each item shows its 16:9 thumbnail, full-episode badge/time/progress bar, full-title Ark UI **`Tooltip`**, and a subtle hover download icon.
  - Clicking `批量下载` enters batch mode, revealing Ark UI **`Checkbox`** controls and `全选`. Selecting ≥ 1 item raises a centered floating glass action pill (`直接下载` paced sequentially / `导出 aria2c / curl` / `退出`).
- **Export dialog, Watch History drawer & Toasts:**
  - Export modal uses Ark UI **`Dialog` + `Tabs`** (`aria2c 批量文件`, `curl 脚本`, `原始直链`) with one-click copy and `.txt`/`.sh` file save.
  - Watch History uses an Ark UI **`Dialog`** slide-over drawer (up to 100 entries, progress bars, single delete, clear all, click-to-resume).
  - Feedback toasts use Ark UI **`Toast`** (`createToaster`).

### 8.2 Internal `web/` Module Structure
```text
web/src/
├── app/                 # Entrypoint, QueryClientProvider, AppHeader, URL sync, AppShell, WatchView
├── styles/              # tokens.css (light/dark design tokens, radii, shadows, motion), reset.css
├── services/
│   ├── api/             # ProgrammeApiClient (/api/v1/* + typed ProgrammeFailure) & media URL builders
│   └── storage/         # FavoritesStore, WatchHistoryStore, PreferencesStore (versioned + corruption-safe)
├── features/
│   ├── home/            # ContinueWatching, ProgrammeGallery, HomeView
│   ├── dates/           # Date index, horizontal DateNavigator, HistoricalCalendarPopover (Ark UI DatePicker)
│   ├── contents/        # EpisodesSection (side playlist + cinema card grid + on-demand batch selection)
│   ├── player/          # CinemaPlayer, keyboard shortcuts, quality/speed/PiP, resume & 404 recovery
│   ├── downloads/       # Floating BatchActionPill, ExportCommandsDialog (Ark UI Dialog + Tabs)
│   └── history/         # WatchHistoryDrawer (Ark UI Dialog slide-over)
└── ui/                  # Thin CSS Modules primitives over @ark-ui/react (Button, CoverImage, Skeleton, StateView, Toaster)
```

---

## 9. Testing & Verification Strategy

- **`packages/core` (Vitest):** Real upstream response snapshots, 19-digit string IDs, duplicate calendar dates, dirty-item degradation, relative cover resolution, SSRF allowlist rejection, UTF-8 180-byte filename truncation, and shell-safe `aria2c`/`curl` generation.
- **`packages/server` (Vitest + Hono `app.request()`):** `/api/v1/*` caching, `?refresh=1`, singleflight coalescing, 2 MB oversize rejection, 3xx redirect rejection, timeout/error mapping; `/media/video` allowlist 400 rejection, `Referer` injection, `Range` 206 passthrough, `HEAD`, RFC 5987 `Content-Disposition`, upstream 404 passthrough, and downstream-cancel abort propagation.
- **`web/` (Vitest + Testing Library):** Versioned storage resilience (corrupted JSON, 100-item eviction), API client URL/error handling, URL state sync (`dateId` & `?date=` fallback), home filtering/favorites, multi-edition date switching, default-clean vs batch-mode episodes, player error state & shortcut suppression, and export dialog tabs.
- **Full verification:** `pnpm typecheck && pnpm test && pnpm build`, plus live smoke test of the built server against `/api/health`, `/api/v1/programmes`, `/`, and `HEAD /media/video`.

---

## 10. Decision Ownership

### Decided by User
- Runtime model: frontend + lightweight same-origin streaming proxy (local, LAN, and deployed).
- Architecture: `pnpm` workspace with `packages/core`, `packages/server`, and root `web/`.
- Frontend stack: React + Vite + `@ark-ui/react` + CSS Modules.
- UX direction: desktop-first consumer streaming look & feel (Home Gallery + Cinema Watch view, hidden-by-default batch mode, favorites, 10-year date navigation, watch history, single & batch downloads + command export).
- Dev/test workflow: 100% host-native `pnpm dev` / `pnpm test` (no Docker in dev or testing).
- Security boundary: stateless auth-free server; external reverse proxy owns public access control and rate limiting.

### Designer Calls (Confirmed / Open to Override)
- State, routing & data fetching: `react-router` (`/` and lazy-loaded `/programmes/:programmeId?dateId=&video=`, with redirect support for legacy `/?programme=...` links), `@tanstack/react-query` for caching and automatic request cancellation, and Zustand v5 backed by versioned `localStorage` for local persistence.
- Historical data resilience: multi-edition pills for duplicate calendar dates; per-item degradation (`playable: false`) for dirty/missing video URLs; optional `standardVideoUrl` quality switch.
- Video player: **`artplayer`** wrapped in a clean React `CinemaPlayer` component (consumer-grade controls, quality switch, web/native fullscreen, PiP, and shortcuts over standard MP4 streams).
- Tooling & icons: `Vitest` + `lucide-react`.

### Left to Implementation
- Exact CSS token color shades, spacing micro-adjustments, and transition timings.
- Bounded in-memory cache max entry count and eviction details.
- Sequential browser batch-download pacing interval (e.g. 300–500 ms).
