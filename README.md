# sctv-dl

Multi-platform client and streaming proxy monorepo for Sichuan TV (SCTV / 四川观察) broadcast archives, featuring programme browsing, video playback, a historical broadcast calendar, instant pinyin/date Quick Jump search, bookmarks and watch history, and original-quality downloads.

## Clients & Services

| Subproject          | Directory                                      | Core Stack                                                                                                             | Upstream Access                                                             | Architecture Guide                                  |
| ------------------- | ---------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- | --------------------------------------------------- |
| **Web + BFF Proxy** | `packages/core`<br>`packages/server`<br>`web/` | TypeScript · pnpm · Hono v5 · Zod · React 19 · Vite 8 · CSS Modules · Zustand · TanStack Query · Media Chrome · Oxc    | Via `@sctv/server` BFF aggregation and zero-buffer `Range` video proxy      | [Web & Server Architecture](docs/web-and-server.md) |
| **Native Android**  | `android/`                                     | Kotlin 2.5 · AGP 9 · Jetpack Compose · Nav3 · Hilt · Room · OkHttp 5 · Media3 · WorkManager · Coil 3                   | Direct client connection to upstream gateway and media CDNs (`com.sctv.dl`) | [Native Android Architecture](docs/android.md)      |
| **Flutter Mobile**  | `flutter/`                                     | Flutter 3.47+ · Dart 3.13+ · Riverpod 3 · Drift 2 · Freezed 3 · GoRouter 18 · Dio 5 · `video_player` · `audio_service` | Direct iOS & Android client (`com.sctv.dl.flutter`)                         | [Flutter Mobile Architecture](docs/flutter.md)      |

## Documentation

- [Upstream Protocol, Security Boundaries & Domain Invariants](docs/upstream-and-domain.md)
- [Web & Server Architecture (`@sctv/core` / `@sctv/server` / `@sctv/web`)](docs/web-and-server.md)
- [Native Android Architecture (`android/`)](docs/android.md)
- [Flutter Mobile Architecture (`flutter/`)](docs/flutter.md)
- [Development Conventions & Workflow](docs/development-conventions.md)
- [Superpowers Specs & Plans Workspace](docs/superpowers/README.md)

## Quick Start

### Web & Server

Requirements: Node.js 22+, `pnpm` (managed via Corepack / `packageManager`).

```bash
pnpm install
pnpm dev            # Run @sctv/core, @sctv/server (3001), and @sctv/web (5173) in parallel
```

Verification and production run:

```bash
pnpm lint && pnpm format:check && pnpm typecheck && pnpm test
pnpm build && pnpm start
```

### Native Android

Requirements: JDK 21, Android SDK 37 (`minSdk = 31`).

```bash
cd android
./gradlew spotlessCheck detekt
./gradlew testDebugUnitTest
./gradlew :app:assembleDebug
```

### Flutter Mobile

Requirements: Flutter 3.47+ / Dart 3.13+; Android `minSdk = 31` / `targetSdk = 37`, iOS `15.0+`.

```bash
cd flutter
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```
