# Release TODO

Return to publishing the source on GitHub after the remaining correctness checks.
The optimized overlay passed35,643 overnight placements. The integrated automated suite passes81 tests.
The new Focus matrix passed20/20 cases; mixed coverage passed64/64 on display2.

- [x] Add live Focus / Restore harness coverage: expand/restore in both layout
  modes and key mappings; switch A→B, place B, return/restore A; independently
  expanded windows with identical frames; manually resized expanded window.
- [x] Add right Command cancellation coverage after grid/Focus selection, with
  unchanged-frame observation and a successful fresh gesture afterward (8/8 live
  cases passed on display2).
- [x] Replace geometry-based window identity with retained native Accessibility
  equality; cover coincident windows, fresh lookups, closure and process reuse.
- [x] Integrate the release fixes and test harness into main; reconcile package,
  shared helpers and testing documentation.
- [ ] Run combined automated/live checks and finish outstanding manual release
  checks for permissions, installation, login items, displays and Spaces.
- [ ] Add docs/DEBUGGING.md covering symptoms, Secure Input utility and advisory
  owners, tracing/correlation, sampling integration, bounded reports/privacy,
  harness controls and an implementation map. Link it from README/Installation/
  Testing and move detailed diagnostics out of the ordinary testing guide.
- [ ] Reconcile stale examples and decide retained opt-in diagnostics/test hooks;
  exclude machine-local handoffs, logs, samples and signing material from public
  source. MIT license and macOS CI workflow already exist on the release branch.
- [ ] Install the final tested app normally in Applications; verify normal use
  with detailed tracing/sampling disabled (installed copy is currently older).
- [ ] Choose GitHub owner/name/visibility, create repository, configure origin,
  push integrated source and verify CI (no remote is configured yet).
- [ ] Tag0.1.0 and write release notes. Binary distribution is a separate choice.
