# Codex Handoff

Last updated: 2026-09-09

## Current objective

No active implementation task. The placement retry-order fix is merged into
`main`; a menu-bar icon visibility improvement is next.

## Current state

- The tested fix is on `main` at commit `bb2018f`.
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

None recorded.

## Next step

Create a feature branch from `main` to compare a larger menu-bar mark with a
compact 3×3 keypad/keycap icon.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
