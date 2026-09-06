# Codex Handoff

Last updated: 2026-08-30

## Current objective

No active implementation task. Focus / Restore now defaults to `0` in both layout
modes and is merged into `main`.

## Current state

- The completed feature is on `main` at commit `a58ee83`.
- Default keypad and number-row focus mappings are now `keypad0` and `digit0`.
- Focus is recognized and displayed in both layout modes; combining it with grid
  cells is invalid.
- Existing configuration files must be updated manually because WeaWM deliberately
  does not overwrite user configuration during upgrades.
- All 51 automated tests pass, `git diff --check` is clean, and the signed debug
  app bundle builds successfully.

## Decisions to preserve

- Preserve configurable focus mappings, but reject collisions with any of the nine
  grid-cell mappings now that focus works in thirds mode.

## Open issues

None recorded.

## Next step

Choose the next objective and replace this section when work begins.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
