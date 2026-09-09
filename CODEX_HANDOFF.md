# Codex Handoff

Last updated: 2026-09-09

## Current objective

Improve menu-bar icon visibility with an Apple keypad-like system symbol.

## Current state

- The tested fix is on `main` at commit `bb2018f`.
- Work is on `feature/menu-bar-keypad-icon`, based on `main` at `50b8d10`.
- The status item uses `square.grid.3x3` at 16 points and medium weight, with
  the prior `⌗` glyph retained as a fallback if the symbol is unavailable.
- Placement now tries `positionThenSize` first for cross-display settling, then
  `sizeThenPosition` if the first result is constrained.
- The motivating Ghostty case requested height 521 from a 580-point-tall window.
  Moving it to the lower-region origin first temporarily extended it below the
  display; selecting an upper region resized it, after which the lower placement
  worked.
- All 51 automated tests pass, `git diff --check` is clean, and the signed debug
  app builds successfully.
- The untracked `design/` directory contains the user's overlay mockups and must
  remain unmodified by this fix.

## Decisions to preserve

- Keep the first placement attempt move-first because it fixes stale geometry
  after crossing displays.
- Only report an application size constraint after both distinct mutation orders
  fail.

## Open issues

Visual review of the new icon at actual menu-bar size remains.

## Next step

Run tests and build verification, then have the user visually review the signed
branch build.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
