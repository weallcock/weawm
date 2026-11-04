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

## Randomized placement test application

The opt-in test application creates and closes only its own untitled windows, sends real configured activation and placement keys through the macOS event system, and compares each resulting frame with `GridGeometry`. It does not run under `swift test` or in CI because it controls the live desktop and requires Accessibility permission.

Start the installed WeaWM app, move the pointer to an empty desktop on the monitor to test, and run:

```bash
./scripts/run-placement-test.sh --seed 12345 --iterations 100 --windows 6
```

To repeat shuffled full-coverage cycles until you click the mouse on the test display while its test Space is visible, use:

```bash
./scripts/run-placement-test.sh --seed 12345 --continuous --windows 6
```

Harness-generated events are marked and cannot stop the continuous run themselves. Keystrokes do not stop the run. Clicks on other displays, or while the test Space is hidden, do not stop it. Local stopping clicks are consumed; global clicks are observed without suppression. A normal stop is recorded as `STOP seed=… completed=… reason=…`, distinct from a test failure. Locking or otherwise deactivating the login session pauses the harness; any in-flight placement is cancelled and retried after unlock and display revalidation. Secure Event Input also pauses the harness using the Carbon active-state API, with an advisory registry owner PID recorded in the log, because macOS withholds selection keys from WeaWM while it is active.

Each run writes progress immediately to `build/WeaWMPlacementTest.log`. If that file already exists, the runner warns and waits ten seconds before the test application overwrites it, giving you time to press Control-C and preserve the previous log. The current log and its `.previous` rotated segment are each capped at 5 MiB (10 MiB total), regardless of run duration. Older segments are discarded. Rotation headers retain the seed and completed count. When writing a report, per-placement output is not duplicated to stdout. A report write failure stops the run.

Screen-change notifications are recorded as `SCREEN_CHANGE` entries, including the window index, display index, and frame. These capture reported screen transitions, not a complete video trace. Focus loss pauses injection; pre-gesture display mismatches are checked before input.

The screen containing the pointer is selected by default. Pass `--display N` to select the `NSScreen.screens` index printed at startup. The application aborts before injecting input if any of its windows lands on a different display. The runner uses Launch Services so macOS attributes Accessibility access to **WeaWM Placement Test**, not the invoking terminal. On first use, grant that application when prompted and rerun the same command. Keep the reported seed to reproduce any failure.

The test covers every valid filled thirds rectangle, supported half-mode corner/half placements, order-independent selection, and occasional duplicate selections. It deliberately does not open or close windows belonging to other applications. Secure Event Input, TCC revocation, application-specific constraints, and Space assignment remain manual tests. Focus / Restore is now part of the default generated exercise cycle.

Use `./scripts/logs.sh` for unified application logs. WeaWM does not log window titles, document content, or keys typed outside its gesture.

To check whether macOS Secure Event Input is currently enabled and report advisory process hints, run:

```bash
./scripts/secure-input-owner.sh
```

The check is instantaneous. If the issue is transient, run it while input is being withheld; an earlier or later result cannot establish which process held Secure Event Input at the time.

Known UI automation limits include TCC prompts, System Settings, the Core Graphics event-tap callback itself, application-specific minimum sizes, Dock/menu-bar configuration, Stage Manager, multiple Spaces, and physical monitor arrangements. Fail-open callback decisions are exhaustively tested behind fakes; live TCC revocation and OS-generated tap-disable notifications remain controlled manual checks.

For overnight testing on the horizontal display above the built-in screen:

```bash
./scripts/run-placement-test.sh --seed 12345 --continuous --windows 20 --display 2
```

Keep the Mac awake to continue exercising placements. Locking pauses the harness;
sleep suspends execution. Prevent automatic sleep only if desired, for example by
running the command under `caffeinate -i`. The harness does not change power settings.

## Correlated placement diagnostics

For an extended run with timestamped harness and WeaWM traces, use the diagnostic runner (supply the path to the current build):

```bash
caffeinate -di ./scripts/run-diagnostic-placement-test.sh \
  "$PWD/build/WeaWM.app" \
  --seed 54321 --continuous --windows 20 --display 2
```

The runner restarts WeaWM with tracing enabled by default and verifies a fresh startup readiness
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

### Working in other apps or Spaces

The harness keeps windows in their original Space and does not repeatedly
activate itself. It pauses keyboard injection while another app has focus or
the test Space is hidden, then resumes when the test app is focused again.
A mouse click on the selected display stops continuous mode only while the
test windows are on the active Space. Other-display clicks and all keystrokes
are ignored by the stop monitor. Return through Mission Control or select the
test app through the Dock/Command-Tab to resume without a stopping click.

Real global keyboard gestures require foreground focus. This harness cannot
continue testing those gestures concurrently with typing in another app.
A focus change after injection begins can race with already posted events;
interrupted placements are logged and retried after focus returns.

## Paced versus stress comparisons

The default is now `--mode paced`:35ms between key transitions,250ms settling
following each successful placement, then a seeded1.5–2.5s idle interval before
focusing the next window. `--mode stress` retains120ms focus settling but adds
no inter-key, post-placement, or idle delays. Pacing uses a separate random stream,
so the window/case/digit sequence for a seed is unchanged between modes unless
focus/session interruptions cause retries. Both modes still fail missed frames.
Paced injection checks focus/Space/session between transitions and releases any
remaining synthetic keys/modifiers on interruption before waiting to resume.

The diagnostic runner accepts `--tracing on` (default) or `--tracing off`:

```bash
./scripts/run-diagnostic-placement-test.sh "$PWD/build/WeaWM.app" \
  --mode paced --tracing off --seed 54321 --iterations 100 --windows 20 --display 2
```

Tracing off restarts WeaWM with an empty trace path: no detailed event/stage
logging, diagnostic writer, or main-queue probe. A single atomic startup-ready
file is still checked to verify Accessibility/tap readiness. Harness reports
remain bounded and record mode and actual app-tracing state. Off runs cannot
provide the app-only delay/timeout records; use placement outcomes and observed
responsiveness rather than infer a missing trace means no stall occurred.
Only the diagnostic runner controls app tracing; the ordinary harness runner
leaves the existing app's tracing state unchanged and labels it unknown.

Use the same seed/windows/display for all four combinations: paced/stress with
tracing on/off. Preserve reports before reusing paths, or set
`WEAWM_PLACEMENT_REPORT` and `WEAWM_DIAGNOSTIC_REPORT` to distinct existing-directory
paths. Bounds apply per report pair; named historical reports are additional
fixed-size files. Short checks establish correct pacing and comparable sequences,
not long-term reliability. Compare longer runs before treating the fast-only
failures as a release blocker or as harmless overload.

The placement runner reuses a signature-verified existing harness build when its
sources, package manifest, app plist, and build script are unchanged. Changing
mode, seed, tracing, or window count does not rebuild or re-sign it. A stale,
missing, or invalid build is rebuilt automatically. Set
`WEAWM_REBUILD_PLACEMENT_TEST=1` to force a rebuild. This avoids repeated signing-
key password prompts during comparisons without changing keychain permissions.

### Individual timing options (milliseconds)

- `--key-delay 35`: delay between each key/modifier transition.
- `--key-settling 250`: settle after a successful placement.
- `--idle 1500-2500`: seeded idle range before the next placement. A single
  value, such as `--idle 2000`, gives a fixed delay.

These are the defaults. Each explicit option overrides the corresponding value
from `--mode paced` or `--mode stress`, regardless of argument order. Unspecified
values retain the preset defaults. All durations must be0–3600000ms. For exactly
the existing unpaced stress behavior, use:

```bash
./scripts/run-diagnostic-placement-test.sh "$PWD/build/WeaWM.app" \
  --key-delay 0 --key-settling 0 --idle 0 \
  --seed 54321 --continuous --windows 20 --display 2
```

Timing overrides appear in the START report (`mode=custom`, key_ms, settle_ms,
idle_ms). The normal120ms focus wait and frame verification remain in effect
for all settings; zero disables the three additional pacing delays.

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

## Focus / Restore exercise coverage

`--coverage all` (default) mixes44 grid cases,20 Focus exercises, and8 cancellation exercises.
`--coverage grid` preserves the old grid-only seeded sequence for regression
comparisons. `--coverage focus` runs shuffled Focus exercises only. With at least
two test windows, one20-exercise cycle includes each combination of half/thirds
mode, compact/keypad mapping and these scenarios:

- Expand with configured Focus key0, then restore the exact original frame.
- Expand A, focus/place B, return/restore A; verify B is unchanged by A's restore.
- Expand A and B to identical full usable frames; restore each independently.
- Manually move/resize an expanded test window, then restore its saved frame.
- Place an expanded window; verify that placement clears only its Focus state,
  and the next expand/restore returns to the new placement rather than the old one.

For a single window, only the12 applicable scenarios are generated. `--iterations`
counts complete exercises, not individual key gestures: a Focus exercise has
multiple `STEP_PASS` entries and one final `PASS`. Each step has its own gesture
sequence, paced key events and settling/idle intervals. The harness selects
windows deterministically with AppKit rather than testing macOS Command-backtick
cycling. Focus/session interruptions are logged and restart the scenario after
return; each attempt first clears Focus history through a real, non-no-op grid
placement and sets only its own test-window fixtures. Expected expansion uses the
padded usable display area; expected restore is the actual pre-expansion frame.

Example complete Focus-only cycle (existing timing controls still apply):

```bash
./scripts/run-diagnostic-placement-test.sh /absolute/path/to/WeaWM.app \
  --coverage focus --iterations 20 --windows 20 --display 2 --seed 54321
```

New app traces use `identity=` for app-local native Accessibility identity.
Harness `targetWindowNumber=` is its own Core Graphics window number; these are
different namespaces, so compare PID, per-window exercise outcomes, and stable
identity across that window's gestures rather than equating their numeric values.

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

## Right Command cancellation coverage

The default `--coverage all` cycle includes eight cancellation exercises: both
layout modes and compact/keypad mappings, after selecting a grid region or `0`.
Each sends right Command down/up while the activation chord is still held, then
releases the chord. It checks the window remains unchanged for one second and
verifies a fresh gesture moves it successfully. The fixture starts at a different
frame from either possible placement, so an accidental commit cannot pass as a
no-op. These cases require `cancel_key = "rightCommand"`; other configurations
can use `--coverage grid` or `focus`.

Run just this matrix with:

```bash
./scripts/run-placement-test.sh --coverage cancel --iterations 8 --windows 20 --display 2
```

Core regression coverage also checks that cancellation discards the selected
operation, does not rearm while the activation chord remains held, and permits a
fresh gesture after all keys are released. Live cancellation checks window frames;
overlay dismissal is verified through core effects and remains a visual manual check.
