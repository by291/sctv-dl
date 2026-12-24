# SCTV Web App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a consumer-grade, desktop-first SCTV programme browsing, streaming, and downloading web application with clean three-package separation (`packages/core`, `packages/server`, `web/`).

**Architecture:** `packages/core` holds framework-free TypeScript domain models, Zod parsers, typed `ProgrammeFailure` errors, SSRF-safe media URL validation, UTF-8 filename sanitization, and `aria2c`/`curl` exporters. `packages/server` runs a stateless Hono Node gateway exposing `/api/v1/*` cached metadata endpoints and a zero-buffer `/media/video` streaming proxy (`Referer` injection, `Range`/206 seeking, RFC 5987 download filenames, abort propagation) plus production static hosting. `web/` is a React 19 + Vite + TanStack Query + `@ark-ui/react` + CSS Modules consumer streaming app featuring a Home Programme Gallery and Cinema Watch view.

**Tech Stack:** TypeScript 5, pnpm workspaces, Zod, Hono + `@hono/node-server`, React 19, Vite, `@tanstack/react-query`, `@ark-ui/react`, CSS Modules, `lucide-react`, Vitest + Testing Library.

**Spec:** `docs/superpowers/specs/2026-12-24-sctv-web-design.md`

## Global Constraints

- Workspace layout: `pnpm-workspace.yaml` with `packages/core` (`@sctv/core`), `packages/server` (`@sctv/server`), and root `web/` (`@sctv/web`).
- Daily development and testing MUST run natively on host Node (`v26.15.1`) + `pnpm` (`11.28.0`) with zero Docker usage (`pnpm dev` runs Hono watch on `:3001` + Vite HMR on `:5173`; `pnpm test` runs Vitest).
- `packages/core` has zero DOM, React, or Node I/O dependencies (only `zod` at runtime).
- `web/` MUST use `@ark-ui/react` + CSS Modules (NO Tailwind CSS, NO shadcn/ui) and MUST NOT call `gw.scgchc.com` directly.
- `packages/server` MUST remain completely stateless with no built-in user auth or rate limiting (external reverse proxy owns public access control), while enforcing strict upstream host allowlisting (`scgchc.com`, `*.scgchc.com`, `sctv-tf.com`, `*.sctv-tf.com`), 2 MB metadata body cap, 20s metadata timeout, no redirect following (`redirect: 'manual'`), and zero-buffer video streaming.
- All `id` fields across upstream APIs are JSON strings (including 19-digit Snowflake IDs); entity IDs must match `^[A-Za-z0-9_-]{1,64}$`.
- Upstream metadata origin: `https://gw.scgchc.com`; default relative cover origin: `https://kscgc.scgchc.com`; video proxy Referer header: `https://kscgc.scgchc.com/`.
- Filename sanitization MUST clamp total UTF-8 byte length to `<= 180` bytes (including `.mp4`) without splitting multi-byte UTF-8 characters.

## Review Focus

1. **Duplicate calendar dates (`dateId` disambiguation):** Real upstream data contains multiple `dateId` entries on the same calendar date (e.g. `2021-06-08` → `10790` & `10789`); URL state, calendar selection, and UI must address by `dateId` and surface edition pills without hiding any entry (tested in Tasks 1, 6, 7).
2. **SSRF, off-host redirects, and oversized upstream bodies:** Crafted URLs (`https://fscgc.scgchc.com@evil.com/x.mp4`, private IPs, non-standard ports, trailing dots), upstream 3xx redirects, and > 2 MB metadata payloads must be rejected cleanly with 400/502 (tested in Tasks 1, 3, 4).
3. **Long CJK titles, full-width spaces, and shell metacharacters in exports:** 100+ Chinese character titles with `\u3000`, forbidden OS chars, and shell payloads (`'`, `$(rm -rf)`, backticks) must produce valid `<= 180`-byte UTF-8 filenames and injection-safe `curl`/`aria2c` scripts (tested in Task 2).
4. **Expired 2017 archive media (HTTP 404) & single dirty item in `contents/list`:** A single missing or non-whitelisted `video` URL degrades only that item (`playable: false`) rather than failing the whole day; 404 media returns clean upstream 404 through `/media/video` and shows an in-stage recovery UI (tested in Tasks 1, 4, 7, 8).
5. **Stream abort propagation, stale-request cancellation, and corrupted `localStorage`:** Closing a video stream aborts the upstream fetch; switching programmes/dates cancels superseded queries; malformed JSON in `localStorage` recovers safely to defaults without crashing the app (tested in Tasks 4, 5, 6).

---

## File Structure Map

- Root:
  - `package.json`, `pnpm-workspace.yaml`, `tsconfig.base.json`, `.gitignore`
- `packages/core/`:
  - `package.json`, `tsconfig.json`, `vitest.config.ts`
  - `src/failure.ts`, `src/models.ts`, `src/validators.ts`, `src/parsers.ts`, `src/filename.ts`, `src/exporters.ts`, `src/index.ts`
  - `test/parsers.test.ts`, `test/validators.test.ts`, `test/filename-exporters.test.ts`
- `packages/server/`:
  - `package.json`, `tsconfig.json`, `vitest.config.ts`
  - `src/upstream/programme-client.ts`, `src/cache/ttl-cache.ts`, `src/routes/api.ts`, `src/routes/media.ts`, `src/app.ts`, `src/index.ts`
  - `test/api.test.ts`, `test/media.test.ts`
- `web/`:
  - `package.json`, `tsconfig.json`, `vite.config.ts`, `vitest.config.ts`, `index.html`
  - `src/styles/tokens.css`, `src/styles/reset.css`
  - `src/services/api/programme-api.ts`
  - `src/services/storage/storage-utils.ts`, `favorites-store.ts`, `watch-history-store.ts`, `preferences-store.ts`
  - `src/ui/Button.tsx`, `CoverImage.tsx`, `Skeleton.tsx`, `StateView.tsx`, `Toaster.tsx` (+ `.module.css`)
  - `src/app/use-url-state.ts`, `AppHeader.tsx`, `WatchView.tsx`, `App.tsx`, `main.tsx` (+ `.module.css`)
  - `src/features/home/ContinueWatching.tsx`, `ProgrammeGallery.tsx`, `HomeView.tsx` (+ `.module.css`)
  - `src/features/dates/date-index.ts`, `DateNavigator.tsx`, `HistoricalCalendarPopover.tsx` (+ `.module.css`)
  - `src/features/contents/EpisodesSection.tsx` (+ `.module.css`)
  - `src/features/player/use-player-shortcuts.ts`, `CinemaPlayer.tsx` (+ `.module.css`)
  - `src/features/downloads/BatchActionPill.tsx`, `ExportCommandsDialog.tsx` (+ `.module.css`)
  - `src/features/history/WatchHistoryDrawer.tsx` (+ `.module.css`)
  - `test/stores.test.ts`, `test/programme-api.test.ts`, `test/home-navigation.test.tsx`, `test/dates-contents.test.tsx`, `test/player-exports.test.tsx`

---

### Task 1: Workspace Scaffold & `@sctv/core` Domain Models, Failure Model, Validators, and Parsers

**Files:**
- Create: `.gitignore`, `package.json`, `pnpm-workspace.yaml`, `tsconfig.base.json`
- Create: `packages/core/package.json`, `packages/core/tsconfig.json`, `packages/core/vitest.config.ts`
- Create: `packages/core/src/failure.ts`, `packages/core/src/models.ts`, `packages/core/src/validators.ts`, `packages/core/src/parsers.ts`, `packages/core/src/index.ts`
- Test: `packages/core/test/validators.test.ts`, `packages/core/test/parsers.test.ts`

**Interfaces:**
- Consumes: none (foundation package).
- Produces (exported from `@sctv/core`):
  - `ProgrammeFailureKind = 'timeout' | 'http' | 'business' | 'malformed' | 'network' | 'storage'`
  - `class ProgrammeFailure extends Error { readonly kind: ProgrammeFailureKind; readonly httpStatus?: number; readonly cause?: unknown }`
  - `interface ApiErrorPayload { error: { kind: ProgrammeFailureKind; message: string; upstreamStatus?: number } }`
  - `toApiErrorPayload(failure: ProgrammeFailure): ApiErrorPayload`, `fromApiErrorPayload(payload: unknown): ProgrammeFailure | null`
  - `interface Programme { id: string; name: string; coverUrl: string | null }`
  - `interface BroadcastDate { id: string; date: string }`
  - `interface ProgrammeContent { id: string; title: string; coverUrl: string | null; videoUrl: string | null; standardVideoUrl: string | null; pubTime: string | null; playable: boolean }`
  - Constants: `UPSTREAM_API_ORIGIN = 'https://gw.scgchc.com'`, `DEFAULT_IMAGE_ORIGIN = 'https://kscgc.scgchc.com'`, `MEDIA_REFERER = 'https://kscgc.scgchc.com/'`, `MAXIMUM_METADATA_BODY_BYTES = 2 * 1024 * 1024`, `DEFAULT_REQUEST_TIMEOUT_MS = 20_000`
  - `validateEntityId(raw: string): string` (throws `ProgrammeFailure('malformed', ...)` if not matching `^[A-Za-z0-9_-]{1,64}$`)
  - `isTrustedMediaUrl(raw: string): boolean`
  - `normalizeCoverUrl(raw: unknown): string | null`
  - `parseEnvelope(raw: unknown): unknown`
  - `parseProgrammes(data: unknown): Programme[]`
  - `parseDates(data: unknown): BroadcastDate[]`
  - `parseContents(data: unknown): ProgrammeContent[]`

- [ ] **Step 1: Create root workspace files and `packages/core` package config**

Create `.gitignore` (ignoring `node_modules`, `dist`, `.vite`, `coverage`, `.superpowers`, `.DS_Store`), `pnpm-workspace.yaml` (`packages: ['packages/*', 'web']`), `tsconfig.base.json` (`strict: true`, `noUncheckedIndexedAccess: true`, `exactOptionalPropertyTypes: true`, `moduleResolution: 'Bundler'`, `target: 'ES2023'`), root `package.json` (scripts: `dev`, `build`, `start`, `test`, `typecheck`), and `packages/core/package.json` (dependencies: `zod`; devDependencies: `typescript`, `vitest`), `packages/core/tsconfig.json`, `packages/core/vitest.config.ts`.
Run: `pnpm install`
Expected: lockfile created and dependencies installed cleanly.

- [ ] **Step 2: Write failing tests for validators and parsers**

Create `packages/core/test/validators.test.ts` and `packages/core/test/parsers.test.ts` asserting:
- `validateEntityId('2136048946817183746')` returns `'2136048946817183746'`; rejects `'../1'`, `''`, `'a/b'`, `'a'.repeat(65)` with `ProgrammeFailure` (`kind: 'malformed'`).
- `isTrustedMediaUrl` returns `true` for `https://fscgc.scgchc.com/NewsMedia/a.mp4`, `https://fscgc.sctv-tf.com/a.mp4`, `http://h264.sctv-tf.com/a.mp4`, `https://scgchc.com/a.mp4`; returns `false` for `https://example.com/a.mp4`, `https://evilscgchc.com/a.mp4`, `https://fscgc.scgchc.com@evil.com/a.mp4`, `https://user:pass@fscgc.scgchc.com/a.mp4`, `https://fscgc.scgchc.com:8443/a.mp4`, `https://fscgc.scgchc.com./a.mp4`, `http://127.0.0.1/a.mp4`, `ftp://fscgc.scgchc.com/a.mp4`.
- `normalizeCoverUrl('/sctv/1/a.jpg')` → `'https://kscgc.scgchc.com/sctv/1/a.jpg'`; `normalizeCoverUrl('https://kscgc.sctv-tf.com/a.jpg')` unchanged; `normalizeCoverUrl('')` / `null` / `'not-a-url'` → `null`.
- `parseEnvelope` returns `data` when `rs === 200`; throws `ProgrammeFailure('business', '上游错误')` when `rs !== 200` with string `error`; falls back to `'节目服务暂时不可用'` when `error` missing; throws `ProgrammeFailure('malformed', ...)` when not an object or missing `rs`/`data`.
- `parseProgrammes` parses `{ records: [{ id: '1', name: '四川新闻联播', cover: '/sctv/a.jpg', allowComment: 1 }], total: 40 }` into `[{ id: '1', name: '四川新闻联播', coverUrl: 'https://kscgc.scgchc.com/sctv/a.jpg' }]` and preserves 19-digit string IDs.
- `parseDates` preserves duplicate calendar dates (`[{ id: '10790', date: '2021-06-08' }, { id: '10789', date: '2021-06-08' }]`) in order and throws `malformed` on non-array.
- `parseContents` parses valid items including optional `videoStandard` → `standardVideoUrl`, AND degrades a single item with missing or untrusted `video` URL (`'https://evil.com/x.mp4'` or `''`) to `{ videoUrl: null, playable: false }` without rejecting valid sibling items in the same day.

- [ ] **Step 3: Run tests to verify they fail**

Run: `pnpm --filter @sctv/core test`
Expected: FAIL (modules not found).

- [ ] **Step 4: Implement `failure.ts`, `models.ts`, `validators.ts`, `parsers.ts`, and `index.ts` in `packages/core/src/`**

Implement exact signatures above using `zod` for envelope/container/item validation, strict URL parsing (`new URL(...)`) for `isTrustedMediaUrl`, and explicit `ProgrammeFailure` throwing.

- [ ] **Step 5: Run tests and typecheck to verify Task 1 passes**

Run: `pnpm --filter @sctv/core test && pnpm --filter @sctv/core typecheck`
Expected: All tests PASS and zero TypeScript errors.

- [ ] **Step 6: Commit Task 1**

```bash
git add .gitignore package.json pnpm-workspace.yaml pnpm-lock.yaml tsconfig.base.json packages/core
git commit -m "feat(core): scaffold workspace and implement domain models, validators, and parsers"
```

---

### Task 2: `@sctv/core` Filename Sanitizer and `aria2c` / `curl` Download Exporters

**Files:**
- Create: `packages/core/src/filename.ts`, `packages/core/src/exporters.ts`
- Modify: `packages/core/src/index.ts`
- Test: `packages/core/test/filename-exporters.test.ts`

**Interfaces:**
- Consumes: `MEDIA_REFERER` from `packages/core/src/validators.ts`.
- Produces (exported from `@sctv/core`):
  - `MAXIMUM_FILENAME_UTF8_BYTES = 180`
  - `sanitizeVideoFilename(title: string, date?: string | null): string`
  - `toAsciiFallbackFilename(date?: string | null, id?: string): string` (e.g. `2026-12-24_2136054622989758465.mp4` or `video.mp4`)
  - `interface DownloadExportItem { id: string; title: string; date?: string | null; videoUrl: string }`
  - `exportAria2Input(items: readonly DownloadExportItem[]): string`
  - `exportCurlScript(items: readonly DownloadExportItem[]): string`
  - `exportRawUrls(items: readonly DownloadExportItem[]): string`

- [ ] **Step 1: Write failing tests for filename sanitization and command exporters**

Create `packages/core/test/filename-exporters.test.ts` asserting:
- `sanitizeVideoFilename('四川新闻联播（2026.12.24）', '2026-12-24')` → `'2026-12-24_四川新闻联播（2026.12.24）.mp4'`.
- Full-width spaces `\u3000` and repeated spaces collapse to single spaces; OS illegal chars `/ \ : * ? " < > |` and control chars `\x00-\x1f` are removed; leading/trailing dots/spaces trimmed; empty/all-illegal title falls back to `2026-12-24_video.mp4` (or `video.mp4` without date).
- A 120-character Chinese title (`'王'.repeat(120)`) produces a valid UTF-8 string ending in `.mp4` whose `new TextEncoder().encode(name).length <= 180` and contains no replacement character `\uFFFD` or unpaired UTF-16 surrogates (also test 4-byte emoji `'🎬'.repeat(60)`).
- `exportAria2Input` outputs each URL followed by `  header=Referer: https://kscgc.scgchc.com/` and `  out=<sanitizedFilename>` and strips newlines from titles/URLs.
- `exportCurlScript` starts with `#!/usr/bin/env bash\nset -euo pipefail`, uses `curl -L --fail --continue-at -`, includes `-H 'Referer: https://kscgc.scgchc.com/'`, and safely single-quote escapes a title containing `'; $(rm -rf /) \`whoami\`` so no unescaped single quotes or shell expansions occur outside single quotes.
- `exportRawUrls` joins URLs with `\n`.

- [ ] **Step 2: Run test to verify it fails**

Run: `pnpm --filter @sctv/core test`
Expected: FAIL (`filename` / `exporters` not found).

- [ ] **Step 3: Implement `filename.ts` and `exporters.ts` and re-export from `index.ts`**

For UTF-8 byte clamping, iterate Unicode code points (`for (const char of cleanTitle)`) and accumulate `TextEncoder.encode(char).length` until the budget (`180 - prefixBytes - extBytes`) is exhausted. For POSIX single-quote escaping, wrap in `'...'` and replace every `'` with `'\''`.

- [ ] **Step 4: Run tests and typecheck to verify Task 2 passes**

Run: `pnpm --filter @sctv/core test && pnpm --filter @sctv/core typecheck`
Expected: All tests PASS.

- [ ] **Step 5: Commit Task 2**

```bash
git add packages/core
git commit -m "feat(core): add UTF-8 filename sanitizer and aria2c/curl exporters"
```

---

### Task 3: `@sctv/server` Upstream Metadata Client, TTL Singleflight Cache, and `/api/v1/*` Routes

**Files:**
- Create: `packages/server/package.json`, `packages/server/tsconfig.json`, `packages/server/vitest.config.ts`
- Create: `packages/server/src/upstream/programme-client.ts`, `packages/server/src/cache/ttl-cache.ts`, `packages/server/src/routes/api.ts`
- Test: `packages/server/test/api.test.ts`

**Interfaces:**
- Consumes from `@sctv/core`: `Programme`, `BroadcastDate`, `ProgrammeContent`, `ProgrammeFailure`, `toApiErrorPayload`, `validateEntityId`, `parseEnvelope`, `parseProgrammes`, `parseDates`, `parseContents`, `UPSTREAM_API_ORIGIN`, `MAXIMUM_METADATA_BODY_BYTES`, `DEFAULT_REQUEST_TIMEOUT_MS`.
- Produces:
  - `class TtlSingleflightCache<T>` with `constructor(options: { maxEntries: number; now?: () => number })` and `getOrLoad(key: string, ttlMs: number, loader: () => Promise<T>, options?: { bypass?: boolean }): Promise<T>`
  - `interface ProgrammeClientOptions { fetchImpl?: typeof fetch; origin?: string; timeoutMs?: number; maxBodyBytes?: number }`
  - `class UpstreamProgrammeClient` with `programmes(signal?: AbortSignal): Promise<Programme[]>`, `dates(programmeId: string, signal?: AbortSignal): Promise<BroadcastDate[]>`, `contents(programmeId: string, dateId: string, signal?: AbortSignal): Promise<ProgrammeContent[]>`
  - `createApiRoutes(deps: { client: UpstreamProgrammeClient; cache?: TtlSingleflightCache<unknown> }): Hono` mounting:
    - `GET /health` → `{ status: 'ok' }`
    - `GET /v1/programmes` (5 min TTL, `?refresh=1` bypass)
    - `GET /v1/programmes/:programmeId/dates` (2 min TTL, `?refresh=1` bypass)
    - `GET /v1/programmes/:programmeId/dates/:dateId/contents` (1 min TTL, `?refresh=1` bypass)

- [ ] **Step 1: Scaffold `packages/server` config and install dependencies**

Create `packages/server/package.json` (`@sctv/core: workspace:*`, `hono`, `@hono/node-server`; devDependencies: `tsx`, `typescript`, `vitest`, `@types/node`), `tsconfig.json`, `vitest.config.ts`.
Run: `pnpm install`
Expected: Workspace links `@sctv/core` into `@sctv/server`.

- [ ] **Step 2: Write failing integration tests in `packages/server/test/api.test.ts`**

Test via Hono `app.request(...)` with mocked `fetchImpl`:
- `GET /api/health` returns `200 { status: 'ok' }`.
- `GET /api/v1/programmes` returns `200 { data: Programme[] }`, caches subsequent call (mock `fetch` called once), and `?refresh=1` bypasses cache (mock `fetch` called twice); two concurrent calls coalesce into 1 upstream fetch.
- `GET /api/v1/programmes/1/dates` and `GET /api/v1/programmes/1/dates/2136048946817183746/contents` return normalized JSON `{ data: ... }`.
- Invalid `:programmeId` (e.g. `bad..id` or `%2e%2e`) returns `400` with `ApiErrorPayload` (`kind: 'malformed'`) without calling `fetch`.
- Upstream `302` redirect (with `redirect: 'manual'`) returns `502` (`kind: 'http'`).
- Upstream body exceeding `maxBodyBytes` (both via `Content-Length` header and via chunked stream without `Content-Length`) aborts stream and returns `502` (`kind: 'malformed'`).
- Upstream timeout returns `504` (`kind: 'timeout'`); upstream `rs: 500` returns `502` (`kind: 'business'`).

- [ ] **Step 3: Run tests to verify they fail**

Run: `pnpm --filter @sctv/server test`
Expected: FAIL (files not found).

- [ ] **Step 4: Implement `ttl-cache.ts`, `programme-client.ts`, and `routes/api.ts`**

Use `AbortSignal.any([userSignal, AbortSignal.timeout(timeoutMs)])` and stream-read `response.body` chunk-by-chunk enforcing `maxBodyBytes` before UTF-8 decode + `JSON.parse`. Map `ProgrammeFailure` kinds to HTTP statuses (`timeout → 504`, invalid route param `malformed → 400`, other upstream failures → `502`).

- [ ] **Step 5: Run tests and typecheck to verify Task 3 passes**

Run: `pnpm --filter @sctv/server test && pnpm --filter @sctv/server typecheck`
Expected: All tests PASS.

- [ ] **Step 6: Commit Task 3**

```bash
git add pnpm-lock.yaml packages/server
git commit -m "feat(server): add upstream metadata client, TTL singleflight cache, and /api/v1 routes"
```

---

### Task 4: `@sctv/server` Streaming Media Proxy (`/media/video`) and Server Entrypoint

**Files:**
- Create: `packages/server/src/routes/media.ts`, `packages/server/src/app.ts`, `packages/server/src/index.ts`
- Test: `packages/server/test/media.test.ts`

**Interfaces:**
- Consumes from `@sctv/core`: `isTrustedMediaUrl`, `MEDIA_REFERER`, `sanitizeVideoFilename`, `toAsciiFallbackFilename`.
- Consumes from Task 3: `UpstreamProgrammeClient`, `createApiRoutes`.
- Produces:
  - `createMediaRoutes(deps?: { fetchImpl?: typeof fetch }): Hono` mounting `GET /video` and `HEAD /video`
  - `createApp(options?: { fetchImpl?: typeof fetch; staticDir?: string }): Hono` mounting `/api`, `/media`, and optional static SPA serving when `staticDir` exists.
  - `packages/server/src/index.ts`: starts `@hono/node-server` on `process.env.HOST ?? '0.0.0.0'` and `Number(process.env.PORT ?? 3001)` (production `pnpm start` sets `PORT=3000` or env override).

- [ ] **Step 1: Write failing tests in `packages/server/test/media.test.ts`**

Test via `createApp({ fetchImpl }).request(...)`:
- Missing `url` or untrusted `url` (`https://example.com/a.mp4`, `http://127.0.0.1/a.mp4`, `https://fscgc.scgchc.com@evil.com/a.mp4`, `https://fscgc.scgchc.com:8443/a.mp4`) returns `400` without calling `fetch`.
- Valid `GET /media/video?url=https://fscgc.scgchc.com/a.mp4` with `Range: bytes=0-1023` forwards `Range` and injects `Referer: https://kscgc.scgchc.com/`, returns `206` with `Content-Range`, `Accept-Ranges`, `Content-Type`, `Content-Length`, and streams body bytes unchanged.
- `HEAD /media/video?url=...` sends upstream `HEAD` with `Referer` and returns `200` headers with empty body.
- `GET /media/video?url=...&download=1&filename=2026-12-24_四川新闻联播.mp4` sets `Content-Disposition` containing both ASCII `filename="..."` and RFC 5987 `filename*=UTF-8''2026-12-24_%E5%9B%9B%E5%B7%9D%E6%96%B0%E9%97%BB%E8%81%94%E6%92%AD.mp4` (sanitized through `@sctv/core`).
- Upstream `404` (e.g. 2017 expired media) returns `404` JSON error; upstream `302` redirect returns `502` (never follows redirect).
- Cancelling the downstream response `ReadableStream` (`await res.body.cancel()`) triggers `abort` on the `AbortSignal` passed to upstream `fetch`.

- [ ] **Step 2: Run test to verify it fails**

Run: `pnpm --filter @sctv/server test`
Expected: FAIL (`media` / `app` not found).

- [ ] **Step 3: Implement `routes/media.ts`, `app.ts`, and `index.ts`**

In `routes/media.ts`:
- Validate `url` with `isTrustedMediaUrl`; call upstream `fetch` with `method: c.req.method`, `redirect: 'manual'`, `headers: { Referer: MEDIA_REFERER, ...(Range / If-Range if present) }`, and a dedicated `AbortController` linked to `c.req.raw.signal`.
- Wrap `upstream.body` in a pass-through `ReadableStream` whose `cancel()` calls `upstreamController.abort()` AND cancels the upstream reader so downstream disconnect immediately frees the upstream connection.
- Pass through only allowlisted headers: `content-type`, `content-length`, `content-range`, `accept-ranges`, `etag`, `last-modified`, `cache-control`.
In `app.ts`: mount `/api` and `/media`; if `staticDir` exists on disk, serve static assets via `@hono/node-server/serve-static` and fall back non-API/media `GET` requests to `index.html`.

- [ ] **Step 4: Run tests and typecheck to verify Task 4 passes**

Run: `pnpm --filter @sctv/server test && pnpm --filter @sctv/server typecheck`
Expected: All tests PASS.

- [ ] **Step 5: Commit Task 4**

```bash
git add packages/server
git commit -m "feat(server): add streaming /media/video proxy and Hono app entrypoint"
```

---

### Task 5: `web/` Scaffold, Design System Tokens, Ark UI Primitives, API Client, and Local Stores

**Files:**
- Create: `web/package.json`, `web/tsconfig.json`, `web/vite.config.ts`, `web/vitest.config.ts`, `web/index.html`
- Create: `web/src/styles/tokens.css`, `web/src/styles/reset.css`
- Create: `web/src/services/api/programme-api.ts`
- Create: `web/src/services/storage/storage-utils.ts`, `favorites-store.ts`, `watch-history-store.ts`, `preferences-store.ts`
- Create: `web/src/ui/Button.tsx`, `Button.module.css`, `CoverImage.tsx`, `CoverImage.module.css`, `Skeleton.tsx`, `Skeleton.module.css`, `StateView.tsx`, `StateView.module.css`, `Toaster.tsx`, `Toaster.module.css`
- Test: `web/test/stores.test.ts`, `web/test/programme-api.test.ts`

**Interfaces:**
- Consumes from `@sctv/core`: `Programme`, `BroadcastDate`, `ProgrammeContent`, `ProgrammeFailure`, `fromApiErrorPayload`, `sanitizeVideoFilename`.
- Produces:
  - `class ProgrammeApiClient`:
    - `getProgrammes(options?: { signal?: AbortSignal; refresh?: boolean }): Promise<Programme[]>`
    - `getDates(programmeId: string, options?: { signal?: AbortSignal; refresh?: boolean }): Promise<BroadcastDate[]>`
    - `getContents(programmeId: string, dateId: string, options?: { signal?: AbortSignal; refresh?: boolean }): Promise<ProgrammeContent[]>`
    - `buildVideoStreamUrl(videoUrl: string): string` (`/media/video?url=...`)
    - `buildVideoDownloadUrl(videoUrl: string, filename: string): string` (`/media/video?url=...&download=1&filename=...`)
  - `interface WatchHistoryEntry { programmeId: string; programmeName: string; dateId: string; date: string; contentId: string; title: string; coverUrl: string | null; videoUrl: string; positionSeconds: number; durationSeconds: number; completed: boolean; watchedAt: number }`
  - `favoritesStore`: `load(): string[]`, `toggle(id: string): string[]`, `has(id: string): boolean`
  - `watchHistoryStore`: `load(): WatchHistoryEntry[]`, `record(entry: Omit<WatchHistoryEntry, 'completed' | 'watchedAt'>): WatchHistoryEntry[]` (marks `completed: true` when `durationSeconds > 0 && positionSeconds / durationSeconds >= 0.95`, deduplicates by `contentId`, caps at 100 entries sorted newest first), `remove(contentId: string): WatchHistoryEntry[]`, `clear(): WatchHistoryEntry[]`
  - `interface UserPreferences { theme: 'light' | 'dark'; playbackRate: number; watchLayout: 'side' | 'cinema'; autoPlayNext: boolean }`
  - `preferencesStore`: `load(): UserPreferences`, `update(patch: Partial<UserPreferences>): UserPreferences`
  - Shared UI primitives: `Button`, `CoverImage`, `Skeleton`, `StateView`, `appToaster` & `AppToaster` (using `@ark-ui/react/toast`).

- [ ] **Step 1: Scaffold `web/` package, Vite config (with dev proxy to `:3001`), and install dependencies**

Create `web/package.json` (`@sctv/core: workspace:*`, `react`, `react-dom`, `@tanstack/react-query`, `@ark-ui/react`, `lucide-react`; devDependencies: `vite`, `@vitejs/plugin-react`, `typescript`, `@types/react`, `@types/react-dom`, `vitest`, `jsdom`, `@testing-library/react`, `@testing-library/user-event`, `@testing-library/jest-dom`), `tsconfig.json`, `vite.config.ts` (proxying `/api` and `/media` to `http://127.0.0.1:3001`), `vitest.config.ts` (`environment: 'jsdom'`), `index.html`.
Run: `pnpm install`
Expected: All frontend packages installed cleanly.

- [ ] **Step 2: Write failing tests in `web/test/stores.test.ts` and `web/test/programme-api.test.ts`**

Assert:
- `favoritesStore`: toggles IDs, persists under versioned key `sctv.favorites.v1`, recovers cleanly to `[]` if `localStorage` contains invalid JSON or wrong shape.
- `watchHistoryStore`: upserts by `contentId`, keeps newest first, caps strictly at 100 entries, sets `completed: true` at `>= 95%` progress, supports `remove` and `clear`, recovers cleanly from corrupted JSON.
- `preferencesStore`: defaults to `{ theme: 'light', playbackRate: 1, watchLayout: 'side', autoPlayNext: true }`, merges partial updates, ignores invalid persisted values.
- `ProgrammeApiClient`: parses `{ data }` responses, reconstructs `ProgrammeFailure` from server `ApiErrorPayload`, throws `ProgrammeFailure('network', ...)` on fetch rejection, builds properly encoded `/media/video?url=...&download=1&filename=...` URLs.

- [ ] **Step 3: Run tests to verify they fail**

Run: `pnpm --filter @sctv/web test`
Expected: FAIL (modules not found).

- [ ] **Step 4: Implement CSS tokens/reset, API client, storage services, and base Ark UI primitives**

Craft `tokens.css` with a refined consumer media-app palette (warm crisp light theme & deep cinema slate dark theme via `[data-theme="dark"]`, generous radii `12px`/`16px`/`9999px`, subtle elevation shadows, smooth easing, tabular numerals). Implement `CoverImage` so any broken/404 cover gracefully swaps to a deterministic studio-gradient poster card with programme/clip title watermark instead of a broken image icon.

- [ ] **Step 5: Run tests and typecheck to verify Task 5 passes**

Run: `pnpm --filter @sctv/web test && pnpm --filter @sctv/web typecheck`
Expected: All tests PASS.

- [ ] **Step 6: Commit Task 5**

```bash
git add pnpm-lock.yaml web
git commit -m "feat(web): scaffold web app, design tokens, API & storage services, and base UI"
```

---

### Task 6: `web/` App Header, URL Navigation Sync, Home Programme Gallery (`节目广场`), and Watch History Drawer

**Files:**
- Create: `web/src/app/use-url-state.ts`
- Create: `web/src/app/AppHeader.tsx`, `web/src/app/AppHeader.module.css`
- Create: `web/src/features/home/ContinueWatching.tsx`, `ContinueWatching.module.css`, `ProgrammeGallery.tsx`, `ProgrammeGallery.module.css`, `HomeView.tsx`, `HomeView.module.css`
- Create: `web/src/features/history/WatchHistoryDrawer.tsx`, `WatchHistoryDrawer.module.css`
- Test: `web/test/home-navigation.test.tsx`

**Interfaces:**
- Consumes from Task 5: `Programme`, `WatchHistoryEntry`, `Button`, `CoverImage`, `Skeleton`, `StateView`, `preferencesStore`.
- Produces:
  - `interface RouteState { view: 'home' | 'watch'; programmeId: string | null; dateId: string | null; dateFallback: string | null; videoId: string | null }`
  - `parseRouteState(search: string): RouteState` and `serializeRouteState(state: RouteState): string`
  - `useUrlState()` returning `{ route, goHome, openWatch, updateWatch }` synced with `window.history.pushState` / `popstate`
  - `AppHeader` (brand mark, `节目广场` / `正在观看` tabs, centered search pill with `ref` for `/` shortcut, Watch History button, Light/Dark theme toggle)
  - `HomeView` (`ContinueWatching` strip + `ProgrammeGallery` 4-col responsive 16:9 poster grid with `全部 / 我的收藏` pills, favorite star toggle, favorites-first ordering, skeleton & error retry)
  - `WatchHistoryDrawer` (Ark UI `Dialog` slide-over listing up to 100 entries with progress bar, single delete, clear all, click-to-resume).

- [ ] **Step 1: Write failing tests in `web/test/home-navigation.test.tsx`**

Assert:
- `parseRouteState('?programme=1&dateId=10790&video=v1')` → `{ view: 'watch', programmeId: '1', dateId: '10790', dateFallback: null, videoId: 'v1' }`; `parseRouteState('?programme=1&date=2026-12-24')` → `{ view: 'watch', programmeId: '1', dateId: null, dateFallback: '2026-12-24', videoId: null }`; `parseRouteState('')` → `{ view: 'home', ... }`.
- `HomeView` renders "继续观看" cards when history is non-empty, hides "继续观看" during search, filters programmes by search query, sorts favorited programmes first, filters to only favorites when clicking "我的收藏", and calls `onSelectProgramme` when a card is clicked.
- `WatchHistoryDrawer` renders entries, triggers `onResume(entry)` on click, and calls `onRemove` / `onClear`.

- [ ] **Step 2: Run test to verify it fails**

Run: `pnpm --filter @sctv/web test`
Expected: FAIL (components not found).

- [ ] **Step 3: Implement `use-url-state.ts`, `AppHeader`, `HomeView` (`ContinueWatching`, `ProgrammeGallery`), and `WatchHistoryDrawer`**

Match the approved consumer streaming aesthetic: spacious 16:9 poster cards, subtle hover lift & play shimmer, crisp `lucide-react` SVG icons, clean pill filter controls, and accessible Ark UI `Dialog` slide-over drawer.

- [ ] **Step 4: Run tests and typecheck to verify Task 6 passes**

Run: `pnpm --filter @sctv/web test && pnpm --filter @sctv/web typecheck`
Expected: All tests PASS.

- [ ] **Step 5: Commit Task 6**

```bash
git add web/src web/test
git commit -m "feat(web): implement consumer home gallery, URL state sync, header, and watch history drawer"
```

---

### Task 7: `web/` Watch View — Horizontal Date Strip, Ark UI 10-Year Historical Calendar, Multi-Edition Selector, and Episodes Section

**Files:**
- Create: `web/src/features/dates/date-index.ts`
- Create: `web/src/features/dates/DateNavigator.tsx`, `DateNavigator.module.css`
- Create: `web/src/features/dates/HistoricalCalendarPopover.tsx`, `HistoricalCalendarPopover.module.css`
- Create: `web/src/features/contents/EpisodesSection.tsx`, `EpisodesSection.module.css`
- Test: `web/test/dates-contents.test.tsx`

**Interfaces:**
- Consumes from `@sctv/core` & Task 5: `BroadcastDate`, `ProgrammeContent`, `WatchHistoryEntry`, `CoverImage`, `Skeleton`, `StateView`, `sanitizeVideoFilename`.
- Produces:
  - `buildDateIndex(dates: readonly BroadcastDate[])`: precomputes O(1) lookup maps (`byId`, `byDate: Map<string, BroadcastDate[]>`, `uniqueDates`, `years`, `availableDateSet: Set<string>`) for 3,400+ dates so calendar rendering is instant.
  - `DateNavigator`: horizontal scrollable date pills (with prev/next broadcast day stepping + jump-to-latest), automatic multi-edition pills (`第 1 档 / 第 2 档`) when `byDate.get(active.date).length > 1`, and trigger for `HistoricalCalendarPopover` (using `@ark-ui/react/popover` + `@ark-ui/react/date-picker` with year/month selects and `isDateUnavailable` backed by `availableDateSet`).
  - `EpisodesSection`: renders `side` (YouTube/Bilibili playlist column) or `cinema` (Apple TV 4-column 16:9 card grid), hides checkboxes completely until user clicks `批量下载`, shows Ark UI `Checkbox` + `全选` in batch mode, shows hover single-download button + progress bar + Ark UI `Tooltip` for long titles, and marks `playable: false` items as unavailable (unselectable for download).

- [ ] **Step 1: Write failing tests in `web/test/dates-contents.test.tsx`**

Assert:
- `buildDateIndex` with `[{ id: '10790', date: '2021-06-08' }, { id: '10789', date: '2021-06-08' }, { id: '1', date: '2017-07-01' }]` exposes both editions for `2021-06-08` and marks `2021-06-09` unavailable.
- `DateNavigator` renders multi-edition switching pills (`第 1 档` / `第 2 档`) when active date is `2021-06-08` and invokes `onSelectDateId('10789')` when clicking `第 2 档`.
- `EpisodesSection` renders NO checkboxes in default mode; clicking `批量下载` reveals checkboxes and `全选`; items with `playable: false` show an unavailable badge and cannot be selected for batch download; supports both `layout="side"` and `layout="cinema"`.

- [ ] **Step 2: Run test to verify it fails**

Run: `pnpm --filter @sctv/web test`
Expected: FAIL (modules not found).

- [ ] **Step 3: Implement `date-index.ts`, `DateNavigator`, `HistoricalCalendarPopover`, and `EpisodesSection`**

Use `@ark-ui/react/date-picker`, `@ark-ui/react/popover`, `@ark-ui/react/checkbox`, and `@ark-ui/react/tooltip` styled cleanly with CSS Modules. Ensure the active date pill scrolls smoothly into view when jumping to a historical year via the calendar.

- [ ] **Step 4: Run tests and typecheck to verify Task 7 passes**

Run: `pnpm --filter @sctv/web test && pnpm --filter @sctv/web typecheck`
Expected: All tests PASS.

- [ ] **Step 5: Commit Task 7**

```bash
git add web/src web/test
git commit -m "feat(web): implement horizontal date strip, Ark UI historical calendar, and episodes view"
```

---

### Task 8: `web/` Cinema Player, Batch Download Pill, Export Dialog, Full App Wiring, and End-to-End Verification

**Files:**
- Create: `web/src/features/player/use-player-shortcuts.ts`, `CinemaPlayer.tsx`, `CinemaPlayer.module.css`
- Create: `web/src/features/downloads/BatchActionPill.tsx`, `BatchActionPill.module.css`, `ExportCommandsDialog.tsx`, `ExportCommandsDialog.module.css`
- Create: `web/src/app/WatchView.tsx`, `WatchView.module.css`, `App.tsx`, `main.tsx`
- Modify: `package.json` (ensure root `dev`, `build`, `start`, `test`, `typecheck` work seamlessly)
- Test: `web/test/player-exports.test.tsx`

**Interfaces:**
- Consumes: all previous tasks (`@sctv/core` exporters & filename sanitizer, `ProgrammeApiClient`, all 3 stores, `AppHeader`, `HomeView`, `WatchHistoryDrawer`, `DateNavigator`, `EpisodesSection`, `AppToaster`).
- Produces:
  - `CinemaPlayer`: dark 16:9 cinema stage wrapping `artplayer` (`pnpm --filter @sctv/web add artplayer@latest`) in a clean React component with playback speed (`0.75x–2x`), `原画 / 标清` quality switcher when `content.standardVideoUrl` exists, PiP, web-fullscreen + fullscreen, auto-play-next toggle, throttled progress reporting + auto-resume on ready/loadedmetadata with toast, inline 404/media error recovery overlay (retry + next video), and primary `下载视频` / `下载命令` pills.
  - `usePlayerShortcuts`: global handler (`Space`, `ArrowLeft`/`ArrowRight` ±10s, `ArrowUp`/`ArrowDown` ±10% volume, `m`, `f`, `/` focus search, `Escape` close/exit batch) that automatically ignores events when `target` is `INPUT`, `TEXTAREA`, `SELECT`, or `isContentEditable`.
  - `BatchActionPill`: centered floating glass pill shown when `batchMode && selectedCount > 0` with paced sequential browser download (`350ms` interval via hidden download anchor), open export modal, and exit button.
  - `ExportCommandsDialog`: Ark UI `Dialog` + `Tabs` (`aria2c` / `curl` / `原始直链`) with clipboard copy + file save (`.txt` / `.sh`).
  - Complete `App.tsx` wired with `QueryClientProvider` (`staleTime: 60_000`, `retry: 1`), URL state sync, and live refresh (`?refresh=1`).

- [ ] **Step 1: Write failing tests in `web/test/player-exports.test.tsx`**

Assert:
- `ExportCommandsDialog` switches between `aria2c 批量文件`, `curl 脚本`, and `原始直链` tabs, displaying generated commands containing `Referer: https://kscgc.scgchc.com/` and sanitized filenames.
- `CinemaPlayer` shows an in-stage unavailable/error overlay with retry & next-video buttons when `content.playable === false` or when the `<video>` element emits an `error` event, and shows the `原画 / 标清` toggle only when `standardVideoUrl` is non-null.
- `usePlayerShortcuts` invokes `onTogglePlay` on `Space` when focus is on `document.body`, and does NOT invoke it when focus is inside an `<input>` element.

- [ ] **Step 2: Run test to verify it fails**

Run: `pnpm --filter @sctv/web test`
Expected: FAIL (modules not found).

- [ ] **Step 3: Implement `use-player-shortcuts.ts`, `CinemaPlayer`, `BatchActionPill`, `ExportCommandsDialog`, `WatchView`, `App.tsx`, and `main.tsx`**

Configure root `package.json` `dev` script to run `packages/server` (`tsx watch`) and `web` (`vite`) concurrently on host Node (`pnpm --parallel --filter @sctv/server --filter @sctv/web dev`), `build` to build `core → web → server`, and `start` to launch `packages/server` serving `web/dist` on `PORT=3000`.

- [ ] **Step 4: Run full workspace verification (`typecheck`, `test`, `build`)**

Run: `pnpm typecheck && pnpm test && pnpm build`
Expected: All workspace packages typecheck cleanly, all unit/integration/component tests PASS, and production `web/dist` + server build succeed.

- [ ] **Step 5: Smoke-test the built server against live SCTV API & video Range proxy**

Start the built server briefly on a test port (e.g. `PORT=3099`), verify `GET /api/health`, `GET /api/v1/programmes`, `GET /` (serves `index.html`), and `HEAD /media/video?url=...` (returns `200 video/mp4` with `Accept-Ranges: bytes`), then stop the process cleanly.

- [ ] **Step 6: Commit Task 8**

```bash
git add package.json pnpm-lock.yaml web packages
git commit -m "feat(web): implement cinema player, batch downloads, export dialog, and full app wiring"
```
