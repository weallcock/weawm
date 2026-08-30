# Codex Handoff

Last updated: 2026-08-30

## Current objective

Implement immediate temporary input bypass when Right Command cancels an active
WeaWM gesture, allowing conflicting macOS shortcuts to complete normally.

## Current state

- Work is on `feature/temporary-input-bypass`.
- The gesture machine now has an explicit bypass state and tracks mapped and
  unmapped held keys so it rearms only after full keyboard neutrality.
- Right Command immediately abandons the active gesture and all bypassed events
  pass through.
- All 49 automated tests pass.
- Manual macOS testing confirmed Control-Shift-Command-4 reaches the screenshot
  service after Right Command activates bypass.

## Decisions to preserve

- Pass both Right Command press and release through to keep downstream modifier
  state balanced.
- Do not reactivate merely because the activation chord remains held; require all
  modifiers and nonmodifier keys to be released first.

## Open issues

None recorded.

## Next step

Commit and merge the completed temporary-input-bypass feature into `main`.

## Resume checklist

1. Read `AGENTS.md` and this file.
2. Run `git status --short` and inspect recent commits.
3. Confirm the current objective and continue from **Next step**.
4. Before stopping, refresh this file and remove stale details.
