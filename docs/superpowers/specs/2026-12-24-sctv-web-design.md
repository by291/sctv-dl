# SCTV 节目浏览、播放与下载 Web 应用设计文档

- **日期**：2026-12-24
- **状态**：已确认（进入实施计划阶段）
- **规模**：完整项目（多包全栈 Web 应用，含纯领域层、轻量同源流式代理服务、面向用户的桌面端流媒体 Web UI）

---

## 1. 背景与目标（Intent & Why）

为四川广播电视台（SCTV）节目回看接口构建一个**专业、结构清晰、可长期维护的桌面端优先 Web 应用**，用于日常浏览节目、检索近十年历史播出日期、在线播放与规范下载视频。

同时，这个项目是整个多端体系的第一站——作者后续计划构建 **Android 端**与 **Flutter 端**（参考已有 Dart 客户端 `DioProgrammeClient` 的严谨分层风格）。因此，本次设计把**领域模型、严格解析规则、错误分类与安全约束**沉淀为独立无框架依赖的 `@sctv/core` 包，使其既服务于 Web 全栈，也能作为后续移动端实现的契约标杆。

---

## 2. 目标、非目标与反目标（Goals / Non-Goals / Anti-Goals）

### 目标（Goals）
1. **节目浏览与收藏**：完整展示 40+ 个节目，支持本地关键词筛选与收藏置顶。
2. **海量历史日期快速翻查**：单节目可包含 3,400+ 个历史日期（跨度近 10 年，如 2017–2026），提供年月快速跳转、仅高亮有播出日期的日历选择、上一期/下一期步进与一键回最新一期。
3. **稳定流畅的桌面在线播放**：通过同源流式代理解决防盗链限制，支持 `Range` 拖动定位、倍速播放、画中画、键盘快捷键、同日内容连续切换与断点续播。
4. **实用可靠的视频下载**：
   - 单条点击直接下载，自动使用规范且安全的文件名（避免浏览器跨域忽略 `download` 属性或下载 500 MB+ 文件撑爆内存）。
   - 多选批量下载，以及一键导出带 `Referer` 和规范文件名的 `aria2c` / `curl` 下载命令脚本，满足批量离线拉取大文件需求。
5. **本地观看记录与偏好持久化**：本地保存收藏节目、最近观看记录与播放进度、默认倍速和主题偏好。
6. **多环境开箱即用**：不仅支持本机 `localhost`，也支持局域网多设备访问以及部署到服务器 / NAS / 公网域名。
7. **专业工程边界**：领域层、服务端代理、Web 表现层物理隔离，代码干净可测、不揉成一坨。

### 非目标（Non-Goals）
- 不实现用户账号体系、应用内置鉴权/限流、云端同步或服务端数据库存储（收藏与观看记录仅存于浏览器本地；公网部署时的访问控制与防刷限流由前置反向代理如 Nginx / Caddy / Cloudflare Access 负责）。
- 不做服务端视频转码、切片缓存或把上游 MP4 落盘到服务器磁盘。
- 不在本阶段搭建 Android / Flutter 代码或将其塞入当前 JS 仓库（当前仓库 `devel/js/sctv-dl` 专注 Web 项目）。
- 不做视频评论区、弹幕或社交分享功能（接口中的 `allowComment` 仅保留或忽略，不开发评论功能）。

### 反目标（Anti-Goals）
- **不允许把前端做成「一坨乱麻」**：禁止在 UI 组件里直接拼上游 URL、散落 `fetch`、裸取 `any` JSON 字段或混写代理/格式化逻辑。
- **不允许开放式代理（Open Proxy / SSRF）**：代理端点绝不能转发任意外部 URL 或内网地址。
- **不允许内存缓冲大文件**：500 MB+ MP4 必须端到端流式透传，服务端不得整包读入内存，前端不得用 `fetch().blob()` 下载大文件。
- **不允许静默失败**：历史老资源 404、防盗链异常、超时或格式变化时必须给出清晰、可恢复的错误反馈。

---

## 3. 实测约束（Verified External Constraints）

以下事实均已通过真实请求验证，设计必须严格遵守：

1. **上游元数据接口**（`https://gw.scgchc.com`）：
   - `GET /app/v1/programs?page=0&size=100` → 返回分页对象 `{ records, total, size, current, pages }`（实测 40 条，~5.5 KB）。`records[]` 原始字段为 `{ id: string, name: string, cover?: string | null, allowComment?: number }`。
   - `GET /app/v1/programs/{programmeId}/dates/list` → 返回倒序数组 `[{ id: string, date: string }]`（实测 3,465 条，~133 KB；实测存在**同一天多条 `dateId`** 的历史情况，例如《四川新闻联播》`2021-06-08` 同时存在 `id: "10790"` 与 `id: "10789"`）。
   - `GET /app/v1/programs/{programmeId}/dates/{dateId}/contents/list` → 返回数组 `[{ id: string, title: string, cover?: string | null, video?: string | null, videoStandard?: string | null, pubTime?: string | null }]`（实测 ~11–13 条，~4.7 KB；`pubTime` 为 `"YYYY-MM-DD HH:mm:ss"` 字符串，部分新期内容还额外提供标清版 `videoStandard`）。
   - 三个接口中的所有 `id`（含 19 位雪花 ID，如 `"2136054622989758465"`）均由上游以 **JSON 字符串** 返回，标准 `JSON.parse()` 不会丢精度。
   - 外层统一信封：`{ rs: number, error?: string, data?: unknown }`，`rs === 200` 为业务成功；`rs !== 200` 时优先读取字符串 `error` 作为业务错误提示（缺失则回退默认提示）。无需额外认证头即可调用。
2. **视频 CDN 防盗链与多域名历史数据**：
   - 新期视频托管在 `https://fscgc.scgchc.com/...`，2022 年等历史期在 `https://fscgc.sctv-tf.com/...`，更早（如 2017 年）存在 `http://h264.sctv-tf.com/...`。
   - `fscgc.scgchc.com` 存在严格 `Referer ACL`：**无 `Referer`、`127.0.0.1`、局域网 IP、外部公网域名均返回 `HTTP 403`**；注入 `Referer: https://kscgc.scgchc.com/`（或 `https://www.sctv.com/`）后正常返回 `HTTP 200`，且支持 `Accept-Ranges: bytes`。
   - 单期完整视频可达 **500 MB 以上**（实测《四川新闻联播》整期 557,826,334 字节）。
3. **封面图片与历史失效资源**：
   - 节目列表中约半数 `cover` 为相对路径（如 `/sctv/1/image/public/...`），补全为 `https://kscgc.scgchc.com/sctv/...` 后可直接 `HTTP 200` 访问，无需 `Referer`。
   - 极早期（如 2017 年）部分 `http://` 历史封面与视频已在上游返回 `HTTP 404`；页面需优雅降级（封面占位图、播放器/下载明确提示资源已失效）。
4. **文件名长度与字符限制**：
   - 新闻标题常包含全角空格（`\u3000`）、中文标点与 100+ 汉字（UTF-8 编码超过 300 字节，超出常见文件系统 255 字节单文件名上限），必须清洗并按字节长度安全截断。
5. **本机运行环境**：Node.js `v26.15.1`、`pnpm 11.28.0`。

---

## 4. 方案对比与选型（Approaches）

在正式设计前评估了三种架构方案：

| 方案 | 核心形态 | 优点 | 取舍 |
|---|---|---|---|
| **方案一（已选定）** | `pnpm workspace`：`packages/core` + `packages/server`（Hono on Node）+ `web/`（React + Vite + TanStack Query + `@ark-ui/react` + CSS Modules） | 领域/代理/UI 物理隔离、零框架耦合；Hono 原生流式处理 `Range`/断连中止极其可控；开发热更新快；单进程/单容器即可部署 | 相比单包多一层 workspace 配置 |
| 方案二 | Next.js（App Router）全栈单体 | 单包开箱即用 | RSC/缓存机制对重本地状态桌面工具站过重，500 MB+ 流式 `Range` 与断连控制坑较多 |
| 方案三 | Nuxt + Nitro（Vue 3 全栈单体） | Nitro 流式代理较轻量，Vue 体系上手快 | 领域层与框架耦合在单包内，桌面端无头组件与 React 生态相比非首选 |

**用户决策确认**：
- 选定 **方案一**；
- 前端目录直接放在仓库根目录 **`web/`**（而非 `packages/web`）；
- UI 基础层采用 **`@ark-ui/react` + CSS Modules**（不使用 Tailwind CSS / shadcn/ui）。

---

## 5. 仓库与分层架构

```text
sctv-dl/
├── package.json                  # workspace 根脚本：dev / build / start / test / lint / typecheck
├── pnpm-workspace.yaml           # packages: ["packages/*", "web"]
├── tsconfig.base.json            # 严格 TS 基线（strict, noUncheckedIndexedAccess, exactOptionalPropertyTypes）
├── docs/superpowers/specs/       # 设计文档与架构约定
├── packages/
│   ├── core/                     # @sctv/core：纯领域模型、严格解析、错误分类、文件名与下载脚本生成
│   └── server/                   # @sctv/server：Hono 网关、上游元数据客户端、流式媒体代理、静态文件托管
└── web/                          # @sctv/web：React 19 + Vite + TanStack Query + @ark-ui/react + CSS Modules
```

### 依赖方向（严格单向）
- `packages/core` → 仅依赖 `zod`（零 DOM、零 Node I/O、零 React 依赖）。
- `packages/server` → 依赖 `@sctv/core`、`hono`、`@hono/node-server`。
- `web/` → 依赖 `@sctv/core`（仅类型、格式化、下载导出器等纯逻辑，绝不直连上游 `gw.scgchc.com`）、React 19、`@tanstack/react-query`、`@ark-ui/react`、`lucide-react`。

---

## 6. 核心领域层设计（`packages/core`）

直接对齐用户已有 Dart 客户端 `DioProgrammeClient` 的语义，保证 Web / Android / Flutter 概念一致：

### 6.1 领域模型
- `Programme`：`{ id: string; name: string; coverUrl: string | null }`
- `BroadcastDate`：`{ id: string; date: string }`（`YYYY-MM-DD`，按日期倒序，允许同一 `date` 对应多个 `id`）
- `ProgrammeContent`：`{ id: string; title: string; coverUrl: string | null; videoUrl: string | null; standardVideoUrl: string | null; pubTime: string | null; playable: boolean }`

### 6.2 错误模型（与 Dart 版对齐）
```ts
export type ProgrammeFailureKind =
  | 'timeout'
  | 'http'
  | 'business'
  | 'malformed'
  | 'network'
  | 'storage';
```
提供 `ProgrammeFailure`（继承 `Error`，携带 `kind`、`message`、`httpStatus?`、`cause?`），以及服务端与前端共享的 JSON 错误响应契约：`{ error: { kind: ProgrammeFailureKind; message: string; upstreamStatus?: number } }`。

### 6.3 严格解析与安全规则
- **ID 校验**：`programmeId` 与 `dateId` 仅允许 `^[A-Za-z0-9_-]{1,64}$`，防止路径穿越或注入。
- **信封与列表级严格校验**：严格检查 `{ rs: number, error?: string, data?: unknown }`；`rs !== 200` 抛出 `business` 错，顶层结构或数组/分页容器畸形时抛出 `malformed` 错。
- **单条历史脏数据优雅降级（设计师决定）**：在 `contents/list` 内部，`id` 与 `title` 为必填字符串；`cover`、`pubTime`、`videoStandard` 容忍缺失或空串（归一化为 `null`）；若某一条的 `video` 缺失、格式非法或不在媒体主机白名单内，**不整天报错**，而是将该条标记为 `videoUrl: null, playable: false`（UI 置灰提示不可播/不可下），避免单条历史脏数据拖垮整期节目。默认播放与下载使用 `videoUrl`（原画），若存在 `standardVideoUrl` 且属于白名单则保留供后续切换或原画失效时提示。
- **封面归一化**：
  - 空字符串 / `null` / 无法解析为合法 URL → `null`
  - 以 `/` 开头（如 `/sctv/...`）→ 拼接默认图片源 `https://kscgc.scgchc.com`
  - 完整 `http://` 或 `https://` URL → 校验为合法 URL 后保留（浏览器侧展示失败时走占位图）
- **媒体主机白名单判定（共享纯函数）**：
  - 允许协议：`https:` 与 `http:`（兼容 2017 等早期归档链接）
  - 禁止 URL 携带 `username`/`password` 或非标准端口（只允许默认 80/443）
  - 主机名必须严格命中受信任后缀白名单：`scgchc.com`、`*.scgchc.com`、`sctv-tf.com`、`*.sctv-tf.com`（统一小写并拒绝尾点/IP 地址）。

### 6.4 文件名净化与下载命令导出
- **文件名规范**：`{date}_{cleanTitle}.mp4`（缺失日期时回退为 `{cleanTitle}.mp4`）。
  - 将 `\u3000` 及连续空白折叠为单个空格；移除 OS 非法字符 `/ \ : * ? " < > |` 与控制字符；移除首尾点号与空格。
  - 按 **UTF-8 字节数** 安全截断标题（确保最终完整文件名 ≤ 180 字节，兼容 macOS / Linux / Windows / NAS）。
- **命令导出器**：
  - `exportAria2Input(items)`：生成标准 `aria2c -i` 输入文本（每条包含 URL、`  header=Referer: https://kscgc.scgchc.com/`、`  out=<filename>`）以及可直接复制执行的 `aria2c` 命令行。
  - `exportCurlScript(items)`：生成带 `#!/usr/bin/env bash` 与 `set -euo pipefail` 的 `curl -L --fail --continue-at - -H 'Referer: https://kscgc.scgchc.com/' -o '<filename>' '<url>'` 脚本（严格单引号转义防 Shell 注入）。

---

## 7. 服务端网关与流式代理设计（`packages/server`）

使用 Hono + `@hono/node-server` 运行在单 Node 进程中。

### 7.1 API 路由
| 路由 | 作用 | 上游映射 | 内存缓存 TTL |
|---|---|---|---|
| `GET /api/health` | 健康检查 | 无 | 无 |
| `GET /api/v1/programmes` | 获取全部节目（默认 `page=0&size=100`） | `GET /app/v1/programs?page=0&size=100` | 5 分钟 |
| `GET /api/v1/programmes/:programmeId/dates` | 获取节目全部播出日期 | `GET /app/v1/programs/:id/dates/list` | 2 分钟 |
| `GET /api/v1/programmes/:programmeId/dates/:dateId/contents` | 获取单日视频列表 | `GET /app/v1/programs/:id/dates/:dateId/contents/list` | 1 分钟 |

**上游元数据客户端约束（与 Dart `DioProgrammeClient` 保持同等严谨度）**：
- 默认超时 `20_000 ms`（支持 `AbortSignal` 随下游请求断开立即取消）。
- `redirect: 'manual'`，拒绝 3xx 重定向（作为 `http` 失败处理）。
- 严格流式读取响应体并限制上限 **2 MB**（超限立即中止并报 `malformed`）。
- 轻量内存 TTL 缓存（含容量上限与并发请求合并 / singleflight，防止短时间内重复打上游；前端支持通过 `?refresh=1` 绕过缓存强制刷新）。

### 7.2 流式媒体代理路由
- `GET /media/video` & `HEAD /media/video`
- **查询参数**：
  - `url`（必填）：待代理的原始视频 URL，必须通过 `@sctv/core` 的受信任主机白名单校验，否则返回 `400 Bad Request`。
  - `download`（可选，`1` 或 `0`，默认 `0`）：为 `1` 时下发附件下载头。
  - `filename`（可选）：经 `@sctv/core` 文件名净化器处理后，以 `Content-Disposition: attachment; filename="fallback.mp4"; filename*=UTF-8''<encoded>` 输出（同时附带 ASCII 安全 fallback 兼容旧客户端）。
- **透传与流控规则**：
  - 向上游注入固定 `Referer: https://kscgc.scgchc.com/`；透传客户端的 `Range`、`If-Range` 请求头。
  - `redirect: 'manual'`，不盲跟重定向（避免绕过主机白名单）。
  - 仅允许透传上游的 `Content-Type`、`Content-Length`、`Content-Range`、`Accept-Ranges`、`ETag`、`Last-Modified`、`Cache-Control` 等安全媒体头；若上游返回 `404` / `403` / `5xx`，直接透传语义清晰的错误状态（如 `404` / `502`）而非返回 HTML 错页。
  - 全程 `ReadableStream` 零落盘、零整包缓存；当浏览器暂停/关闭/取消下载触发连接关闭时，立即 `abort()` 上游请求，杜绝连接与带宽泄漏。

### 7.3 开发、生产托管与公网安全边界
- **日常开发与测试（纯原生，零 Docker）**：全部直接在宿主机 Node + pnpm 下运行——根目录 `pnpm dev` 一键同启 Vite 开发服务器（`:5173`，毫秒级 HMR，`server.proxy` 转发 `/api` 和 `/media`）与 Hono 监听进程（`:3001`，`tsx watch` 秒级热重载）；`pnpm test` 直接跑本地 Vitest。日常开发测试完全不碰容器。
- **生产托管与部署**：`pnpm build && pnpm start` 后，`packages/server` 直接托管 `web/dist` 静态产物，非 `/api/*`、`/media/*` 的 GET 路由回退到 `index.html`；通过环境变量 `HOST`（默认 `0.0.0.0`）、`PORT`（默认 `3000`）配置。`Dockerfile` 仅作为将来需要上服务器 / NAS 部署时的可选产物，不参与日常开发与测试流程。
- **公网访问控制与限流边界（用户已拍板）**：`packages/server` 保持完全无状态、不内置用户鉴权与限流逻辑（仅保留严格的上游主机白名单防 SSRF、元数据 2 MB 上限与断连中止）；公网暴露时由前置反向代理（Nginx / Caddy / Cloudflare Access）统一负责访问控制与带宽/并发限流。

---

## 8. 面向用户的桌面端 Web 界面与交互设计（`web/`）

### 8.1 视觉风格与两层消费级视图（用户已确认）
摒弃后台管理系统风格（无常驻左侧目录栏、无常驻复选框表格、无密集工具条），采用**现代消费级流媒体视频站风格**（参考 YouTube / B站 / Apple TV 的内容优先与呼吸感排版，默认浅色并支持一键切换深色主题，全部基于 CSS Custom Properties 设计令牌 + CSS Modules 实现，配 Crisp Lucide 矢量图标、骨架屏与柔和过渡动效）。

核心分为两层主视图，通过 URL 查询参数同步：

#### 视图一：首页 · 节目广场（`/`）
```text
┌─────────────────────────────────────────────────────────────────────────┐
│ [▶ 川台点播]  节目广场  正在观看      ( 🔍 搜索节目… )       [🕒 观看记录] [☀/☾] │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│  继续观看                                                    全部记录 ›  │
│  ┌─────────────────────┐ ┌─────────────────────┐ ┌─────────────────────┐│
│  │ [▶ 封面] 四川新闻联播 │ │ [▶ 封面] 党建述职会议 │ │ [▶ 封面] 早安四川    ││
│  │ ━━━━━── 剩16分钟    │ │ ━━━━━━━━ 已看完      │ │ ━━━━━━── 剩9分钟    ││
│  └─────────────────────┘ └─────────────────────┘ └─────────────────────┘│
│                                                                         │
│  全部节目 (40)                                         [ 全部 | 我的收藏 ] │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐        │
│  │ [16:9 封面★]│ │ [16:9 封面★]│ │ [16:9 封面☆]│ │ [16:9 封面☆]│        │
│  │ 四川新闻联播 │ │ 早安四川     │ │ 今日视点     │ │ 新闻现场     │        │
│  └─────────────┘ └─────────────┘ └─────────────┘ └─────────────┘        │
└─────────────────────────────────────────────────────────────────────────┘
```
- **极简粘性顶栏**：品牌标识（点击回广场）、主视图切换、居中胶囊搜索框（支持 `/` 快捷键聚焦，实时过滤 40 个节目）、观看记录入口与浅/深色切换。
- **「继续观看」横栏**：从本地观看记录读取最近 3 条，带缩略图、底部进度条与剩余进度提示，点击直接定位到对应节目/日期/视频并续播（无记录或搜索时自动隐藏）。
- **节目海报网格（4 列响应式）**：展示真实节目封面图（相对路径由 `@sctv/core` 补全；加载失败时展示精致的品牌渐变占位封面），悬浮柔和抬起并浮现播放微光，右上角提供轻巧收藏星标，支持「全部 / 我的收藏」胶囊筛选，已收藏节目优先排前。

#### 视图二：节目观看页（`/?programme=<id>&dateId=<id>&video=<id>`）
```text
┌─────────────────────────────────────────────────────────────────────────┐
│ (‹) 四川新闻联播 [★ 已收藏]          [ 右侧选集(B站风) | 宽屏剧场+卡片 ] │
├─────────────────────────────────────────────────────────────────────────┤
│ [今天 12/24] [昨天 12/23] [12月22日] [12月21日] …  [第1档|第2档] [📅历史日历]│
├──────────────────────────────────────────────┬──────────────────────────┤
│ ┌──────────────────────────────────────────┐ │ 本期视频 (13)   [批量下载]│
│ │                                          │ │ ┌──────────────────────┐ │
│ │          16:9 暗色影院播放器              │ │ │[缩略图] 四川新闻联播  │ │
│ │   拖动 · 倍速 · 画质 · PiP · 全屏 · 续播   │ │ │        播放中 · 18:30│ │
│ │                                          │ │ ├──────────────────────┤ │
│ └──────────────────────────────────────────┘ │ │[缩略图] 党建述职会议  │ │
│ 四川新闻联播（2026.12.24）                     │ │ │        18:40  [⬇]   │ │
│ 发布于 2026-12-24 18:30 · 文件名预览           │ │ ├──────────────────────┤ │
│ [ ⬇ 下载视频 ]  [ >_ 下载命令 ]               │ │ │ ...                  │ │
└──────────────────────────────────────────────┴──────────────────────────┘
       (仅在点击「批量下载」进入多选模式并勾选后，底部才浮出半透明批量操作胶囊)
```

### 8.2 关键交互与 `@ark-ui/react` 组件映射
1. **横向播出日期条 + 10 年历史日历浮层**：
   - 顶部横向可滚动胶囊条展示近期播出日期（一键点选，带当前高亮与平滑滚入视口），并支持「上一期 / 下一期」快捷跳转。
   - 右侧「历史日历」按钮触发 `@ark-ui/react` **`Popover` + `DatePicker`** 浮层：支持 2017–2026 年份/月份下拉快速跳转，仅启用该节目 `dates` 中有归档的日期（无播出日灰显禁用）。
   - **同日多期消歧**：命中同一天多个 `dateId`（如 `2021-06-08`）时，日期条旁自动出现紧凑档期切换胶囊（`第 1 档 / 第 2 档`）。
2. **宽屏影院播放器与细腻播控体验**：
   - 基于原生 HTML5 `<video>` 封装沉浸暗色影院舞台（播放源 `/media/video?url=...`），支持 `Range` 自由拖动、自定义美观控制栏或原生增强控制、倍速选择（`0.75x / 1x / 1.25x / 1.5x / 2x`，Ark UI **`Select`**）、当 `standardVideoUrl` 存在时提供 **原画 / 标清** 切换、画中画（PiP）、自动连播下一条开关与全屏。
   - **全局快捷键**（输入框聚焦时自动禁用）：`Space` 播放/暂停、`←/→` 快退/快进 10 秒、`↑/↓` 音量调节、`M` 静音、`F` 全屏、`/` 聚焦搜索、`Esc` 退出批量模式或关闭浮层。
   - **断点续播与容错**：节流保存播放进度到本地存储，再次进入自动从上次位置续播（并轻提示「已从 mm:ss 续播」）；若遇到 2017 等已失效老资源（上游 404），在播放器舞台内优雅展示失效原因与重试/下一条按钮，不黑屏卡死。
3. **干净的选集列表 + 按需「批量下载」模式**：
   - 支持用户一键切换两种消费级观看布局（本地持久化偏好）：默认 **右侧选集列表（YouTube / B站风）**，可选 **宽屏剧场 + 下方 4 列 16:9 卡片网格（Apple TV 风）**。
   - 平时不展示任何勾选框，每条展示 16:9 缩略图、标题（长标题配 Ark UI **`Tooltip`**）、发布时间、观看进度细条，鼠标悬浮显现轻巧的单条下载图标。
   - 点击「批量下载」按钮进入多选模式：条目显现 Ark UI **`Checkbox`** 与全选按钮，勾选 ≥ 1 条时屏幕底部居中浮出悬浮胶囊操作栏（`直接下载` / `导出 aria2c / curl` / `退出`）。
4. **导出下载命令弹窗与观看记录抽屉**：
   - 导出命令使用 `@ark-ui/react` **`Dialog` + `Tabs`**，支持 `aria2c 批量文件`、`curl 脚本`、`原始直链` 三类视图，一键复制或保存为 `.txt` / `.sh` 文件。
   - 观看记录使用 `@ark-ui/react` **`Dialog`** 右侧滑出抽屉，保存最近 100 条观看记录与进度，点击即定位并续播，支持单条移除与清空。
5. **URL 同步、异步状态、骨架屏与轻提示**：
   - URL 查询参数同步当前视图与上下文：`/`（广场）与 `/?programme=1&dateId=2136048946817183746&video=2136054622989758465`（兼容 `?date=YYYY-MM-DD` 回落），刷新与浏览器前进/后退无缝生效。
   - 服务端请求统一由 `@tanstack/react-query` 管理（自带 `AbortSignal` 自动取消旧请求、缓存与骨架屏加载态）；本地持久化（收藏、观看记录、倍速、观看布局、深浅主题）收敛于 `web/src/infrastructure/storage/`。
   - 统一使用 `@ark-ui/react` **`Toast`**（`createToaster`）反馈复制成功、开始下载、续播定位与网络错误。

### 8.3 Web 内部目录分层
```text
web/src/
├── app/                 # 应用入口、QueryClientProvider、Toaster、AppHeader、主视图切换与 URL 同步
├── styles/              # tokens.css（消费级深浅主题色板/字号/间距/圆角/动效）、reset.css
├── infrastructure/
│   ├── api/             # ProgrammeApiClient（请求 /api/v1/* 并还原 ProgrammeFailure）与媒体 URL 构造器
│   └── storage/         # FavoritesStore / WatchHistoryStore / PreferencesStore（含 schema 版本与容错）
├── features/
│   ├── home/            # 首页节目广场（继续观看横栏 + 16:9 节目海报网格 + 筛选搜索）
│   ├── dates/           # 横向播出日期胶囊条 + 历史日历浮层（Ark UI DatePicker）+ 同日多期芯片
│   ├── contents/        # 本期视频列表（支持侧栏选集 / 卡片网格双视图 + 按需批量勾选态）
│   ├── player/          # 影院级播放器、倍速/画质/PiP、快捷键、断点续播、404 容错态
│   ├── downloads/       # 底部悬浮批量操作胶囊 + 导出 aria2c/curl 弹窗
│   └── history/         # 右侧滑出观看记录抽屉
└── ui/                  # 基于 @ark-ui/react + CSS Modules 的薄封装基础组件（Button/Pill/Skeleton/EmptyState/ErrorState 等）
```

---

## 9. 测试与验证策略

- **`packages/core`（Vitest 单元测试）**：
  - 覆盖真实接口快照解析（正常分页/日期/内容、相对封面补全、异常 `rs`、畸形字段、非法 ID 拒绝）。
  - 覆盖媒体主机白名单（放行 `fscgc.scgchc.com` / `fscgc.sctv-tf.com` / `h264.sctv-tf.com`，拦截外部域名、内网 IP、带认证信息 URL、非常规端口）。
  - 覆盖文件名净化与 UTF-8 180 字节截断、`aria2c`/`curl` 导出及 Shell 引号转义。
- **`packages/server`（Vitest + Hono `app.request()` 集成测试，mock 上游 `fetch`）**：
  - 覆盖 `/api/v1/*` 正常返回、2 MB 体积超限拒绝、3xx 重定向拒绝、超时与错误码映射、TTL 缓存与 `?refresh=1`。
  - 覆盖 `/media/video` 白名单 400 拦截、`Referer` 注入、`Range` 206 透传、`download=1` 的 `Content-Disposition`、上游 404 透传与客户端中止传播。
- **`web/`（Vitest + Testing Library + 生产构建验证）**：
  - 覆盖核心 store（收藏、观看记录容量与续播更新、损坏 JSON 容错）与关键交互流程（节目筛选、日期切换、批量选择导出）。
  - 根目录 `pnpm typecheck && pnpm test && pnpm build` 全量通过，并用真实服务启动端到端冒烟验证。

---

## 10. 决策归属说明

### 用户明确拍板
- 运行形态：前端 + 轻量同源流式代理（支持本地、局域网与部署）。
- 架构方案：方案一（`pnpm workspace`：`packages/core` + `packages/server` + 根目录 `web/`）。
- 前端 UI 技术栈：React + Vite + `@ark-ui/react` + CSS Modules（不限成熟工具库）。
- 产品定位与功能：桌面端优先；包含节目浏览与收藏、历史日期快速翻查、在线播放与观看记录、单条下载与批量下载/导出下载命令。
- 公网安全边界：服务端保持无鉴权、无限流的轻量无状态形态，公网访问控制与限流交由外部反向代理负责。

### 设计师默认选型（供审阅确认，可随时调整）
- 仓库边界：当前仓库专注 Web 全栈；领域层与错误分类对齐 Dart 客户端以便未来 Android/Flutter 复用。
- 状态与请求：`@tanstack/react-query` 管理异步数据与自动取消；URL 查询参数以唯一 `dateId` 为主（`?programme=&dateId=&video=`，兼容 `date=` 回落）同步状态；本地数据存 `localStorage`。
- 历史数据容错：
  - 同日多期（实测存在如 `2021-06-08` 两条 `dateId`）在日期栏旁显示档期切换芯片，避免遗漏；
  - 单日内容列表中某条缺少/非法视频链接时仅将该条标为不可播/不可下，不让单条脏数据拖垮整期列表；
  - 保留部分新期视频附带的 `videoStandard` 字段为 `standardVideoUrl`，默认播放/下载原画 `videoUrl`。
- 播放器：基于原生 HTML5 `<video>` + 自定义工具条/快捷键封装（所有上游视频均为标准 MP4，无需引入重型 HLS/DASH 播放器库）。
- 测试与图标：`Vitest` + `lucide-react`；日常开发测试纯宿主机 `pnpm dev` / `pnpm test`（零 Docker），容器化仅在真正需要部署时再按需添加。

### 留给实现计划阶段（Builder）决定的细节
- 具体 CSS 色彩变量色板微调、间距与动画时长。
- `packages/server` 缓存条目数上限与清理策略具体参数。
- 批量触发浏览器下载时的单条间隔毫秒数（如 300–500 ms）与文案细节。
- ESLint / Prettier / Biome 等代码格式化与静态检查具体规则配置。
