# Codex Handoff

Last updated: 2026-08-30

## Current objective

Move Focus / Restore from `5` to `0` by default and support it in both half and
thirds layout modes.

## Current state

- Work is on `feature/focus-zero-all-layouts`.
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

Update the existing local configuration, then manually verify keypad and
number-row `0` toggle Focus / Restore under both activation chords.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
