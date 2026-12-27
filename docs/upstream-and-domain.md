# Upstream Protocol, Security Boundaries & Domain Invariants

This document consolidates the verified upstream API contract, security guardrails, filename sanitization rules, and shared product invariants across all three stacks in `sctv-dl`: **Web / Server**, **Native Android**, and **Flutter**. All upstream behaviors documented here were verified directly against live network responses.

---

## 1. Upstream Metadata API (`https://gw.scgchc.com`)

All clients use the public Sichuan Broadcasting Group (四川观察 / SCTV) metadata gateway as their single source of truth. No authentication headers are required:

| Purpose | Method & Path | Observed Behavior & Payload Shape |
| :--- | :--- | :--- |
| Programme catalog | `GET /app/v1/programs?page=0&size=100` | Returns a paginated object `{ records, total, size, current, pages }` (~40 programmes, ~5.5 KB). Fields: `id`, `name`, `cover?`, `allowComment?` (ignored). |
| Broadcast date archive | `GET /app/v1/programs/{programmeId}/dates/list` | Reverse-chronological array `[{ id, date }]` (up to 3,400+ entries per programme spanning 2017–2026, ~133 KB). **Multiple slots can share the same calendar date** (e.g., `2021-06-08` having multiple distinct `id`s); all must be preserved. |
| Broadcast contents | `GET /app/v1/programs/{programmeId}/dates/{dateId}/contents/list` | Array `[{ id, title, cover?, video?, videoStandard?, pubTime? }]` (~11–13 entries, ~4.7 KB). `pubTime` uses `YYYY-MM-DD HH:mm:ss`; newer broadcasts may also expose `videoStandard` (standard-definition MP4). |

### 1.1 Envelope & Parsing Rules
- **Response envelope**: `{ rs: number, error?: string, data?: unknown }`. A response succeeds only when `rs === 200` and `data` is present and structurally valid. `rs !== 200` maps to a `business` failure; schema violations map to `malformed`.
- **Stringified Snowflake IDs**: Every `id` (including 19-digit Snowflake IDs such as `"2136054622989758465"`) must remain a `String` across JSON parsing, domain models, SQLite/Room/Drift tables, routes, and cache keys. Never coerce IDs to `number` or 32/53-bit integers.
- **Per-item dirty data degradation**: Inside `contents/list`, if an individual historical item has a missing, malformed, or untrusted `video` URL, degrade only that item to `playable: false` instead of failing the entire broadcast response.
- **Standard-definition fallback playability**: `playable = (videoUrl != null || standardVideoUrl != null)`. Legacy items that only provide `videoStandard` remain playable and downloadable.
- **Payload size & timeout limits**: Every metadata request enforces a streaming **2 MiB** upper bound and explicit timeouts (20s on Web Server; 15s connect / 20s read on mobile). Oversized responses abort immediately as `malformed` to prevent memory exhaustion.

---

## 2. Media CDNs, Referer ACL & Security Boundaries

### 2.1 Trusted Media Host Allowlist
All three stacks enforce the exact same URL validation policy (`isTrustedMediaUrl`):
- **Allowed schemes**: `https:` and `http:` (`http:` is retained strictly for legacy 2017 archives hosted on `http://h264.sctv-tf.com/...`).
- **Allowed hostnames**: `scgchc.com`, `*.scgchc.com`, `sctv-tf.com`, and `*.sctv-tf.com` (case-insensitive comparison; trailing dots rejected).
- **Hard rejections**:
  - Embedded credentials (`username`/`password`, `@`)
  - Non-default ports (only standard 80/443 permitted)
  - IPv4 / IPv6 literals or backslash paths
  - Any host outside the allowlist (prevents SSRF and open-proxy abuse)

### 2.2 CDN Hotlink Protection & Redirect Containment
- **Referer rule**: `fscgc.scgchc.com` strictly enforces the `Referer` header and returns `HTTP 403` for empty referers, `localhost`, LAN IPs, or third-party origins. Clients and the proxy must inject the following header **only** on requests matching the trusted host allowlist:
  ```text
  Referer: https://kscgc.scgchc.com/
  ```
  Never forward this header to untrusted hosts.
- **No automatic 3xx redirects**: Metadata, image caching, streaming proxy, and download clients disable automatic redirect following (`redirect: 'manual'` / `followRedirects = false`) and reject 3xx responses so an upstream redirect cannot bypass the host allowlist.
- **Narrow cleartext HTTP exceptions (mobile)**:
  - Android (native & Flutter): `network_security_config.xml` sets global `cleartextTrafficPermitted="false"` and allows cleartext exclusively for `sctv-tf.com` (`includeSubdomains="true"`).
  - iOS (Flutter): `Info.plist` sets `NSAllowsArbitraryLoads = false` and enables `NSExceptionAllowsInsecureHTTPLoads` exclusively for `sctv-tf.com` under `NSExceptionDomains`.

### 2.3 Entity IDs & Cover Normalization
- **Entity ID allowlist**: `programmeId` and `dateId` must match `^[A-Za-z0-9_-]{1,64}$` to prevent path traversal and injection.
- **Cover URL normalization (`normalizeCoverUrl`)**:
  - Empty strings, protocol-relative URLs (`//...`), backslash paths (`/\...`), and untrusted absolute URLs normalize to `null`.
  - Root-relative paths (e.g., `/sctv/1/image/public/...`) are prefixed with `https://kscgc.scgchc.com`.
  - Missing or 404 legacy covers (common in 2017 archives) render deterministic seeded gradient placeholders without blocking page load.

---

## 3. Filename Sanitization & UTF-8 Byte Truncation

News titles frequently contain full-width spaces (`\u3000`) and 100+ CJK characters (> 300 UTF-8 bytes), which exceeds the 255-byte filename limit on macOS, Linux, Android, and Windows filesystems. All three stacks implement `sanitizeVideoFilename(title, date?)`:

1. Trim leading/trailing whitespace and strip a single optional trailing `.mp4` extension (case-insensitive).
2. Collapse full-width spaces and runs of whitespace into a single ASCII space.
3. Strip path-illegal characters (`/ \ : * ? " < > |`), ASCII control characters, and lone UTF-16 surrogates.
4. Trim leading/trailing dots and spaces; fall back to `video` if empty.
5. Format as `{date}_{cleanTitle}.mp4` (or `{cleanTitle}.mp4` without a date) and **truncate on Unicode code-point boundaries to `<= 180` UTF-8 bytes** (including `.mp4`), ensuring multi-byte CJK characters and 4-byte emoji surrogate pairs are never split mid-sequence.

---

## 4. Shared Cross-Client Product & Domain Invariants

| Domain Rule | Shared Specification |
| :--- | :--- |
| **Completion threshold** | `>= 95%` (`0.95`) marks a video as completed across all clients; remaining time under 1 second also displays as completed so `00:00 left` never appears. |
| **Auto-resume window** | Resumes automatically at the saved timestamp with a subtle toast/banner when `position > 5s` and progress `< 95%`; otherwise starts from the beginning. |
| **Playback speeds** | `0.75x`, `1x`, `1.25x`, `1.5x`, `2x`. |
| **Historical calendar & multi-slot days** | Reverse-chronological index supporting 10 years / 3,400+ entries. Multiple `dateId`s on the same date map in upstream order to slot 1, slot 2, etc. (`第 1 档`, `第 2 档`, ...). Jumping to a date with no broadcast falls back to the nearest earlier broadcast (or earliest available if before the archive start) with a notice. |
| **Bookmarks & history limits** | Single-video bookmarks (`我的收藏`) are capped at **500** items; watch history is capped at **100** items. Both are ordered by most recent timestamp descending and deduplicated by `contentId`. |
| **Decoupled history persistence** | Local storage persists playback position and programme/date/content references rather than volatile CDN URLs. Reopening from history or bookmarks resolves via `programmeId + dateId + contentId` (preferring locally downloaded files on mobile). |
| **Quick Jump search** | Pure client-side, zero-network search supporting literal CJK, full pinyin, pinyin initials, and Sichuan/Chongqing polyphone overrides (`重庆 -> cq/chongqing`, `都江堰 -> djy/dujiangyan`, `乐山 -> ls/leshan`, `阆中 -> lz/langzhong`). Supports absolute dates (`YYYY-MM-DD`, `YYYY/M/D`, `YYYY.M.D`, `YYYY年M月D日`, `YYYYMMDD`), month-day queries (future dates roll back one year; Feb 29 rolls back to the latest leap year), and relative dates (`今天`/`昨天`/`前天`). Cross-section results deduplicate strictly by `contentId` (bookmarks > history > cached clips), and pinned programmes preserve their exact pin order. |
| **Large-file streaming & offline downloads** | Full daily episodes commonly exceed **500 MB**. Neither server nor client may buffer full videos in memory: Web uses zero-buffer `ReadableStream` proxying and streaming attachment downloads; mobile uses resumable background HTTP `Range` downloads. |
