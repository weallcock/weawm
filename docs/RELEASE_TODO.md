# Release TODO

Return to publishing the source on GitHub after the remaining correctness checks.
The optimized overlay passed 35,643 overnight placements. The integrated automated suite passes 84 tests.
The new Focus matrix passed 20/20 cases; mixed coverage passed 64/64 on display 2.

- [x] Add live Focus / Restore harness coverage: expand/restore in both layout
  modes and key mappings; switch A→B, place B, return/restore A; independently
  expanded windows with identical frames; manually resized expanded window.
- [x] Add right Command cancellation coverage after grid/Focus selection, with
  unchanged-frame observation and a successful fresh gesture afterward (8/8 live
  cases passed on display 2).
- [x] Replace geometry-based window identity with retained native Accessibility
  equality; cover coincident windows, fresh lookups, closure and process reuse.
- [x] Integrate the release fixes and test harness into main; reconcile package,
  shared helpers and testing documentation.
- [ ] Verify actual launch after logout/login. Default uninstall/reinstall,
  configuration preservation and normal use afterward passed. Permission
  revocation/regrant passed after fixing coordinator health in b6a7e55.
  Config-removing uninstall and the optional extended environment matrix remain
  untested. Combined automated/live
  checks pass; user confirmed normal placements, cancellation, all three displays,
  Space isolation, Secure Input recovery, overlay/HUD toggles, invalid selection
  and Launch at Login registration toggles on the installed app.
- [x] Add docs/DEBUGGING.md covering symptoms, Secure Input utility and advisory
  owners, tracing/correlation, sampling integration, bounded reports/privacy,
  harness controls and an implementation map. Link it from README/Installation/
  Testing and move detailed diagnostics out of the ordinary testing guide.
- [x] Reconcile stale examples and decide retained opt-in diagnostics/test hooks;
  exclude machine-local handoffs, logs, samples and signing material from public
  source. MIT license and macOS CI workflow are on main.
- [ ] Review historical local handoffs before the first public push; they are
  excluded from the current tree but remain in Git history. No history rewrite
  has been performed.
- [x] Install the tested main build normally in Applications; verify normal use
  with detailed tracing/sampling disabled. Signature and configuration preservation
  verified; user confirmed Accessibility, placements, Focus/Restore and cancellation.
- [ ] Choose GitHub owner/name/visibility, create repository, configure origin,
  push integrated source and verify CI (no remote is configured yet).
- [ ] Tag 0.1.0 and write release notes. Binary distribution is a separate choice.
