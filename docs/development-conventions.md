# Development Conventions & Workflow

This document defines the long-term engineering conventions for `sctv-dl`, covering code style, per-stack tooling, dependency choices, verification gates, Git commit practices, and the routine lifecycle for `docs/superpowers/`.

---

## 1. General Code Style & Design Principles

1. **Logical blank lines & meaningful comments**
   - Separate distinct logical phases inside functions and blocks with clean blank lines (e.g., input validation, state reads, core computation, side effects/persistence, return values) rather than packing unrelated statements densely together.
   - Write clear, contextual comments explaining *why* non-obvious decisions exist — upstream contract quirks (19-digit Snowflake IDs, `Referer` hotlink rules, legacy 2017 HTTP fallback, `95%` completion threshold), concurrency/lifecycle ordering, and public API contracts — rather than restating syntax.
2. **Avoid legacy compatibility baggage**
   - When refactoring without a requirement to migrate historical draft data, prefer clean schemas (e.g., Room v1, Drift v1, clean Zustand v5 persisted schemas) instead of accumulating dead fields, fallback shims, and migration glue.
3. **Prefer proven ecosystem libraries**
   - Use mature standard libraries and ecosystem packages (Zod, Zustand persistence, TanStack Query, Media Chrome / Media3 / `video_player`, Embla, Ark UI, Drift / Room, Freezed, `lru-cache`, `content-disposition`) instead of hand-rolling fragile custom implementations.
4. **Preserve clean `core/` + `features/` boundaries**
   - All three stacks separate shared domain models, networking, storage, playback engines, and reusable UI primitives into `core/`, while screen orchestration and feature state live under `features/`. Avoid monolithic files and cross-feature dependency cycles.
5. **Repository hygiene**
   - **Never** create or commit a local `.pnpm-store` directory inside the repository; keep package manager caches in their default system locations.

---

## 2. Per-Stack Tooling & Verification Gates

### 2.1 JS Monorepo (`packages/` + `web/`)
- **Styling**: Use **CSS Modules + CSS Custom Properties** (design tokens and light/dark theme variables). **Do not use Tailwind CSS.**
- **Lint & Format**: Standardized on the **Oxc** toolchain (`oxlint` + `oxfmt` at the repo root) rather than per-package ESLint/Prettier setups.
- **Contracts & bundle hygiene**: Zod schemas in `@sctv/core` are the single source of truth; `@sctv/web` consumes `@sctv/server` types strictly via `import type` (`ApiAppType`) so server dependencies never enter the browser bundle.
- **Pre-commit verification**:
  ```bash
  pnpm lint
  pnpm format:check
  pnpm typecheck
  pnpm test
  pnpm build
  ```

### 2.2 Native Android (`android/`)
- **Modularization & build**: Maintain the 5-module structure (`:core:model`, `:core:data`, `:core:media`, `:core:ui`, `:app`) with `build-logic` convention plugins and `libs.versions.toml`.
- **Format & static analysis**: **Spotless (ktlint) + Detekt + Android Lint** under Kotlin 2.5 / AGP 9.
- **Networking discipline**: Never instantiate ad-hoc `OkHttpClient`s bypassing `@BaseOkHttp` / `@MediaOkHttp`; inject `Referer` exclusively through the shared `TrustedRefererInterceptor`.
- **Pre-commit verification**:
  ```bash
  cd android
  ./gradlew spotlessCheck detekt
  ./gradlew testDebugUnitTest
  ./gradlew :app:lintDebug :app:assembleDebug
  ```

### 2.3 Flutter Mobile (`flutter/`)
- **Single-package layered layout**: Keep `lib/app/`, `lib/core/{model,data,media,ui}/`, and `lib/features/`, treating iOS and Android as equal first-class targets.
- **Codegen & strict analysis**: Use `freezed` + `drift_dev` for immutable state and SQLite bindings; strictly comply with `flutter/analysis_options.yaml` (`strict-casts`, `strict-inference`, `strict-raw-types`, and async/resource lints).
- **Shared test doubles**: Place reusable fakes and fixtures in `flutter/test/fakes/` rather than duplicating stubs across test files.
- **Pre-commit verification**:
  ```bash
  cd flutter
  dart format --output=none --set-exit-if-changed lib test
  flutter analyze
  flutter test
  ```

---

## 3. Git Commit Conventions

- **Grouped, logical commits**: Split large features or refactors into cohesive commits along architectural boundaries (e.g., build/tooling, core domain/data, playback engine, individual features, tests, docs) instead of bundling everything into one giant commit.
- **Semantic messages**: Follow Conventional Commits (e.g., `feat(web): ...`, `refactor(android): ...`, `fix(flutter): ...`, `docs: ...`) describing *what* changed and *why*. **Never** use meaningless phase labels such as `phase 1`, `step 2`, or `wip`.
- **Verify before committing**: Run the relevant stack's lint, static analysis, and unit tests before finalizing commits.

---

## 4. Documentation Lifecycle (`docs/` vs. `docs/superpowers/`)

Documentation is split into two explicit layers:

| Location | Role | Lifecycle |
| --- | --- | --- |
| `docs/*.md` | **Evergreen reference docs**: upstream API contracts, domain invariants, current 3-stack architecture, and engineering conventions | Updated continuously as architecture or contracts evolve; serves as the primary technical reference |
| `docs/superpowers/{specs,plans}/` | **Active design specs & implementation plans** produced during Superpowers sessions (`brainstorming` / `writing-plans`) | **Periodically pruned** after work ships: distill lasting knowledge into `docs/*.md`, then remove completed historical specs/plans |

> Pruning `docs/superpowers/` is routine maintenance to prevent stale working docs from cluttering future development — **it does not disable or retire the Superpowers workflow**. New features and refactors should continue writing specs and plans under `docs/superpowers/specs/` and `docs/superpowers/plans/`.
