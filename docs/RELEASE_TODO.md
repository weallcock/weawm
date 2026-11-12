# Release TODO

Testing is accepted as sufficient for v0.1 by the user on November 6, 2026.
The failure-free aggregate is now 122,778 live exercises, including two latest
40,000-exercise randomized nights across three displays. The automated suites
pass 87 Swift tests and 11 nightly-supervisor tests. Remaining work is release preparation and publication.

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
- [x] Verify actual launch after logout/login (user confirmed; one installed app
  process verified afterward). Default uninstall/reinstall,
  configuration preservation and normal use afterward passed. Permission
  revocation/regrant passed after fixing coordinator health in 49ec804.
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
- [x] Review historical local handoffs before the first public push: reviewed
  all 12 file-history commits (11 retained versions and the removal). They contain
  development notes, branch names, test results and window geometry; no secrets
  or sensitive personal content found. Keep existing history. The current handoff
  remains ignored. At the user's request before publication, author/committer
  work-email metadata was subsequently replaced with the personal email; file
  trees were preserved and an ignored local backup retains original history.
- [x] Complete v0.1 stress validation; user accepted testing on November 6.
  Historical zero-delay failures remain unresolved: completion
  synchronization fixed the fixture/reset race. A later run passed 1,588
  exercises before a tap interruption. The finite overlay-off comparison passed
  2,000 exercises; overlay-on failed immediately after cancellation despite all
  events and the completion acknowledgement arriving. Count-only rearming
  diagnostics are installed. The November 5–6 overnight runs passed 23,153
  exercises / 52,416 gestures across mixed stress, preferred pacing and
  cancellation stress with overlays and diagnostics enabled. Neither failure
  reproduced; their causes remain unresolved. Local evidence is indexed in
  build/overnight-results-2026-11-06.md. Native lifecycle tracing also exposed a
  startup exclusivity crash during preflight; its conflicting input-state read
  was removed, 87 tests passed, and both finite launches and overnight runs passed.
- [x] Install the tested main build normally in Applications; verify normal use
  with detailed tracing/sampling disabled. Signature and configuration preservation
  verified; user confirmed Accessibility, placements, Focus/Restore and cancellation.
- [x] Review and commit the remaining implementation, diagnostic harness, tests
  and documentation changes, including completion synchronization and count-only
  rearming diagnostics.
- [x] Choose GitHub owner/name/visibility: `weallcock/weawm`, public; use personal
  email for all author/committer metadata.
- [ ] Finish GitHub authentication, create repository, configure origin, push
  reviewed source after documentation sign-off, and verify CI.
- [ ] Finalize draft docs/RELEASE_NOTES_0.1.0.md, tag 0.1.0 after the final
  documentation review and CI pass. Binary distribution is a separate choice.
