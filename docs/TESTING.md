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

Build with `./scripts/build.sh diagnostics` (optimized) or `./scripts/build.sh debug`. Only these builds acknowledge harness events, even when tracing is off. With the installed copy closed, start `build/WeaWM.app`, move the pointer to an empty desktop on the monitor to test, and run:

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

The test covers every valid filled thirds rectangle, supported quarters mode placements, order-independent selection, and occasional duplicate selections. It deliberately does not open or close windows belonging to other applications. Secure Event Input, TCC revocation, application-specific constraints, and Space assignment remain manual tests. Focus / Restore is now part of the default generated exercise cycle.

Known UI automation limits include TCC prompts, System Settings, the Core Graphics event-tap callback itself, application-specific minimum sizes, Dock/menu-bar configuration, Stage Manager, multiple Spaces, and physical monitor arrangements. Fail-open callback decisions are exhaustively tested behind fakes; live TCC revocation and OS-generated tap-disable notifications remain controlled manual checks.

For an extended run, select the appropriate display index (2 is only an example):

```bash
./scripts/run-placement-test.sh --seed 12345 --continuous --windows 20 --display 2
```

Keep the Mac awake to continue exercising placements. Locking pauses the harness;
sleep suspends execution. Prevent automatic sleep only if desired, for example by
running the command under `caffeinate -i`. The harness does not change power settings.

For trace correlation and automatic pause samples, see [Debugging](DEBUGGING.md).
The diagnostic runner restarts WeaWM and leaves that diagnostic instance running
when the harness stops; the ordinary runner uses the app already running.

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

The default is `--mode paced`: 35 ms between key transitions, 250 ms settling
following each successful placement, then a seeded 1.5–2.5 s idle interval before
focusing the next window. `--mode stress` retains 120 ms focus settling but adds
no inter-key, post-placement, or idle delays. Pacing uses a separate random stream,
so the window/case/digit sequence for a seed is unchanged between modes unless
focus/session interruptions cause retries. Both modes still fail missed frames.
Paced injection checks focus/Space/session between transitions and releases any
remaining synthetic keys/modifiers on interruption before waiting to resume.

For a diagnostic comparison, run the same seed, coverage, window count and display
with paced/stress presets and tracing on/off. The [debugging guide](DEBUGGING.md)
shows the runner and report-path controls. A short stress failure alone does not
establish failure at a human input rate; compare paced runs and stage timings.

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
values retain the preset defaults. All durations must be 0–3600000 ms. For exactly
the existing unpaced stress behavior, use:

```bash
./scripts/run-diagnostic-placement-test.sh "$PWD/build/WeaWM.app" \
  --key-delay 0 --key-settling 0 --idle 0 \
  --seed 54321 --continuous --windows 20 --display 2
```

Timing overrides appear in the START report (`mode=custom`, key_ms, settle_ms,
idle_ms). The normal 120 ms focus wait and frame verification remain in effect
for all settings; zero disables the three additional pacing delays.

The harness also waits for an explicit completion acknowledgement after each
gesture, including cancellation. A tagged neutral event follows the keyboard
events; WeaWM consumes it and acknowledges it after earlier deferred AX and
overlay work has finished. `SYNC gesture=N completed` records the barrier. This
prevents fixture setup from racing with an intermediate matching reset frame,
without adding key, settling, or idle delays. Both app and harness must be built
from matching sources. A startup handshake rejects older app builds; a missing
acknowledgement fails after five seconds rather than accepting geometry alone.

## Focus / Restore exercise coverage

`--coverage all` (default) mixes 45 grid cases, 20 Focus exercises, and 8 cancellation exercises
(73 exercises with at least two windows).
`--coverage grid` runs grid placements only, including all four quarters mode corners.
Adding this case changes shuffled case order for earlier seeds. `--coverage focus` runs shuffled Focus exercises only. With at least
two test windows, one 20-exercise cycle includes each combination of quarters/thirds
mode, compact/keypad mapping and these scenarios:

- Expand with configured Focus key `0`, then restore the exact original frame.
- Expand A, focus/place B, return/restore A; verify B is unchanged by A's restore.
- Expand A and B to identical full usable frames; restore each independently.
- Manually move/resize an expanded test window, then restore its saved frame.
- Place an expanded window; verify that placement clears only its Focus state,
  and the next expand/restore returns to the new placement rather than the old one.
  Quarters mode uses all four corners here to verify full-area placement clears history.

For a single window, only the 12 applicable scenarios are generated. `--iterations`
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
./scripts/run-placement-test.sh \
  --coverage focus --iterations 20 --windows 20 --display 2 --seed 54321
```

New app traces use `identity=` for app-local native Accessibility identity.
Harness `targetWindowNumber=` is its own Core Graphics window number; these are
different namespaces, so compare PID, per-window exercise outcomes, and stable
identity across that window's gestures rather than equating their numeric values.

## Manual regressions

Use [the manual plan](MANUAL_TEST_PLAN.md) for Secure Input, constraint feedback,
overlay appearance and cross-display placement. [Debugging](DEBUGGING.md) explains
the Secure Input utility, overlay implementation and native identity diagnostics.
Automated core tests cover identity equality, coincident windows, deliberate hash
collisions, closure, process reuse and registry capacity. Presentation/adapter
tests cover fresh native references and overlay layer reuse without showing panels.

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

## Scheduled nightly runs

See [Nightly testing](NIGHTLY_TESTING.md) for the manual-start random
screen/window/seed protocol, 06:00 cutoff, 15-minute check-ins and failure-free
streak reports. Automatic midnight starts are disabled.
`--stop-on-click` enables the continuous-mode mouse-stop control for finite runs.
`--list-displays` prints current NSScreen indices and usable geometry as JSON
without creating test windows or injecting input.
