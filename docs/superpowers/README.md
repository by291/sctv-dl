# Superpowers Workspace (`specs/` & `plans/`)

This directory holds **in-progress** design specifications (`specs/`) and implementation plans (`plans/`) created through the **Superpowers** workflow (`brainstorming` / `writing-plans`).

## Routine Maintenance Policy

- Before implementing new features, major refactors, or cross-platform changes, write design specs to `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` and implementation plans to `docs/superpowers/plans/YYYY-MM-DD-<topic>.md`.
- Once an effort has landed and been verified, perform routine cleanup:
  1. Distill lasting architectural decisions, upstream findings, invariants, and operational details into the evergreen docs under [`docs/`](../).
  2. Remove completed point-in-time spec and plan files so outdated drafts do not mislead future work.

For the index of current evergreen documentation, see the root [`README.md`](../../README.md).
