# Testing

[Back to project overview](../README.md)

Run all automated XCTest cases:

```bash
./scripts/test.sh
```

or `swift test`. Tests cover shared-boundary geometry, uneven and offset displays, coordinate conversion, padding/gaps, every filled thirds rectangle and invalid shapes, two-phase gesture activation, cancellation bypass and neutral-key rearming, cross-display placement policy, commit/swallowing, fail-open authorization and target failures, tap-disable recovery, shutdown cleanup, transactional focus state, default/invalid configuration, first-run creation, and atomic reload.

Build both configurations with:

```bash
./scripts/build.sh debug
./scripts/build.sh release
```

Follow [MANUAL_TEST_PLAN.md](MANUAL_TEST_PLAN.md) for AX, event-tap, real-display, Stage Manager, and login-item behavior. Those tests require Accessibility permission and cannot safely be ordinary unit tests controlling arbitrary user applications.

An opt-in test host is not included in version 0.1; live adapter scenarios are covered by the manual matrix. Automated AX tests should be added around an injectable fake before expanding AX policy. Use `./scripts/logs.sh` for unified application logs. WeaWM does not log window titles, document content, or keys typed outside its gesture.

Known UI automation limits include TCC prompts, System Settings, the Core Graphics event-tap callback itself, application-specific minimum sizes, Dock/menu-bar configuration, Stage Manager, multiple Spaces, and physical monitor arrangements. Fail-open callback decisions are exhaustively tested behind fakes; live TCC revocation and OS-generated tap-disable notifications remain controlled manual checks.

## Secure Input

Run `./scripts/secure-input-owner.sh` from a normal Terminal while the problem
is occurring. It queries `IsSecureEventInputEnabled` using Swift command-line
tools. Sandboxed checks can incorrectly report disabled. Registry PIDs are
advisory, potentially stale or from other sessions; they do not prove ownership.
Exit 0 means the query succeeded (enabled or disabled); 2 means usage/query failure.

For a live check, enable Terminal → Secure Keyboard Entry, then attempt a WeaWM
gesture. Expect no selection overlay or window movement, a brief blocked notice,
and Secure Input help in the menu. Disable Secure Keyboard Entry and try a fresh
gesture; selection should resume without relaunching WeaWM. Also enable Secure
Keyboard Entry during an active gesture: it must dismiss without moving the
window (the periodic check runs every two seconds). Check menu help with HUD
notifications disabled. Do not type passwords for this test.

Placement feedback allows up to 8 points of difference in position or size before
showing a constraint notice; the 1.5-point placement retry check remains strict.
Repeat Terminal grid placement (captured adjustment: y +2, height -3): no notice
should appear. An Outlook region narrower than its minimum width should still
show a notice. Frame mismatches remain available in info-level logs.

For upper-display placement, test large-to-small moves near the display's bottom
and right boundaries. Shrinking dimensions are now applied before relocation;
growth remains after relocation. Verify final frames and watch for unintended
screen transitions using the harness screen-change diagnostics.

## Correlated placement diagnostics

For an extended run with timestamped harness and WeaWM traces, use the harness
branch's runner (supply the absolute path to the current release build):

```bash
caffeinate -di ./scripts/run-diagnostic-placement-test.sh \
  /private/tmp/weawm-release-fix/build/WeaWM.app \
  --seed 54321 --continuous --windows 20 --display 2
```

The runner restarts WeaWM with tracing enabled and verifies a fresh readiness
record with an enabled tap and Accessibility permission before starting the test.
It leaves that WeaWM running after the test ends. `-di` prevents idle display and
system sleep while the runner is active; locking still pauses the harness.

Reports in the harness `build/` directory:

- `WeaWMPlacementTest.log`: epoch time and monotonic uptime on every line;
  SEND/SENT/PASS include a per-attempt gesture sequence, expected event counts,
  target test window and expected/observed frames.
- `WeaWMGestureDiagnostics.log`: received marked event kinds, activation,
  capture, selections, deferred batches, commit requests/results, tap recovery,
  and health snapshots. Match `gesture=N` and timestamps to the harness report.

Each report retains one 5 MiB current file and one 5 MiB `.previous` segment:
**20 MiB total for both report pairs**. Rotation retains the run/seed context.
The previously failed overnight log is preserved separately under
`WeaWMPlacementTest-failed-2026-10-29.log`.

Detailed app tracing is opt-in through `WEAWM_GESTURE_DIAGNOSTICS`; ordinary
unmarked typing is excluded. Logs contain no key identities, text, window titles,
or document contents. Marked test stages include process/window tokens and
geometry for target verification. App file writes run on a background serial
queue with at most 2048 pending entries; overload records TRACE_DROPPED, and a
write failure disables tracing and emits an error to the unified log. These
conditions limit conclusions and must not be mistaken for lost keyboard events.
No received entries for a sent gesture, activation without selection, a discarded
batch, and a completed frame mutation are distinguishable outcomes; the logs
alone do not establish why macOS withheld or redirected an event.

### Timeout stage timing

Marked gestures include `stage-begin`/`stage-end` around target capture,
validation, overlay show/update/draw/dismiss, and commit application. Individual
AX calls have `ax-begin`/`ax-end` entries naming the attribute or mutation (never
attribute contents). `batch-queue-delay` measures the wait before deferred work;
`tap-callback-end` measures the full callback apart from its final timing record.
A separate 250ms probe reports main-queue delays >=50ms and outstanding probes
>=250ms (at most one report per second while blocked). It keeps only one pending
main-queue probe. These probes run only with diagnostics enabled, retain the
existing bounded writer, and do not perform disk I/O in the event callback.
A long stage or AX call localizes a delay; a probe delay alone does not identify
the operation responsible. The harness still fails missed placements normally.

## Automatic pause stack samples

The diagnostic runner now enables sampling with tracing on by default. Pass
`--sampling off` to keep stage logs without samples; tracing off always disables
sampling too. `WEAWM_PAUSE_SAMPLE_DIR` overrides the default harness
`build/WeaWMPauseSamples` directory. The app itself requires both trace and
`WEAWM_PAUSE_SAMPLES` paths; ordinary untraced use has no probe or sampler.

A background probe detects a main-queue request pending at least250ms. An
independent worker launches `/usr/bin/sample PID 1 10 -file /dev/stdout` (one
second,10ms interval). Only one sampler runs at a time, with60s cooldown and
at most one sample per stalled probe. An8s watchdog terminates a hung sampler,
then force-kills it after2s if necessary. No elevated helper or security setting
changes are made. Permission/launch failures are logged, not bypassed.

`sample-start`, `sample-finish`, `sample-error` and `sample-timeout` correlate
with trace timestamps. Three rotating `pause-0.txt` through `pause-2.txt` slots
retain at most2MiB each (6MiB total). Output is drained but truncated in memory
at the cap; the trace reports truncation. Atomic replacement can temporarily
use one additional2MiB file. Combined retained default app/harness logs+samples
are at most26MiB; named historical copies are additional. Samples include thread
stacks, binary/module paths and process metadata. They are not text/key capture,
but should be reviewed before sharing externally.

A two-second deliberate validation pause is available only when sampling and
tracing are configured and `WEAWM_VALIDATE_PAUSE_SAMPLER=1` is set on app launch.
It runs once, two seconds after startup; do not use this flag in ordinary tests.
The runner explicitly clears it. Verify a sample overlaps validation-pause and
contains the sleeping main-thread stack, then relaunch without the flag.

Sampling adds overhead and startup latency; it may miss a short pause or alter
timing. A stack can localize what WeaWM is doing but does not by itself establish
whether endpoint security software, another process, or scheduling caused a wait.

## Overlay reuse and compositing

The overlay retains one nonactivating, mouse-transparent panel across gestures.
Static grid geometry and tight text layers are reused while mode, labels, size,
or backing scale stay unchanged. Selection updates mutate only layer colors,
outline path and focus/cancel state, with implicit animations disabled; duplicate
selections do not schedule visual updates. No custom full-screen bitmap draw is
performed per key. AppKit tests create views without displaying panels and cover
cache invalidation, neutral resets and stable layer identities.

Live checks: activate/release repeatedly in half and thirds modes; verify labels,
valid/invalid selection colors, combined half outlines, Focus / Restore highlight
and cancellation notice. Reactivation must start neutral. Move between displays
and change configuration to verify scale/geometry/labels refresh. Trace should
show one `overlay-panel created` per app launch and `overlay-cache rebuilt=false`
on repeated same-layout gestures. Repeat the established long paced test with
Show Overlay enabled; a short pass does not establish long-term responsiveness.

## Native window identity regression checks

Core tests verify fresh references after geometry changes, coincident windows,
intentional hash collisions, closure, PID reuse and capacity failure. Adapter
coverage verifies CFEqual across separately created native AX references. The
live harness's Focus cases must verify stable restore through fresh window
lookups, two expanded windows sharing geometry, manual adjustments, and
interleaved placements. After the test process closes its windows/exits, diagnostic
`identity-retired` records should show stale saved identities being cleared.
The private geometry-to-CG-number heuristic has been removed. App `identity=`
is now a local monotonic native-element token, not `targetWindowNumber=` from the
harness; do not compare their numeric values as if they were the same namespace.
