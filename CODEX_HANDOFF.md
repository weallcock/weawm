# Codex Handoff

Last updated: 2026-08-30

## Current objective

Fix ordinary placement of windows moved between displays, where resizing before
repositioning can leave the application constrained to its previous height.

## Current state

- Work is on `fix/cross-display-placement`.
- A Ghostty reproduction requested `(866,35,860,1080)` but produced
  `(866,253,860,645)`, proving the screen geometry was correct while height was
  constrained during the intermediate resize.
- Placement now moves before resizing and retries once before reporting a genuine
  application constraint.
- `scripts/logs.sh` now includes info-level messages.
- All 50 automated tests pass, `git diff --check` is clean, and the signed debug
  app bundle builds successfully.
- Manual testing confirmed a Ghostty window moved between displays now reaches the
  requested full-height half without a false size-limit warning.

## Decisions to preserve

- Use position-then-size for ordinary placement so cross-display windows are in
  the target region before the application evaluates the requested size.
- Suppress the first failed-attempt warning and report only after the retry fails.

## Open issues

None recorded.

## Next step

Commit and merge the completed cross-display placement fix into `main`.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
