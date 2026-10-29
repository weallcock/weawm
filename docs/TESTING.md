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

To repeat shuffled full-coverage cycles until you press any physical key or click the mouse, use:

```bash
./scripts/run-placement-test.sh --seed 12345 --continuous --windows 6
```

Harness-generated events are marked and cannot stop the continuous run themselves. Local stopping input is consumed; input delivered to another app is observed without suppression. Physical modifier changes also stop the run. A normal stop is recorded as `STOP seed=… completed=… reason=…`, distinct from a test failure. Locking or otherwise deactivating the login session pauses the harness; any in-flight placement is cancelled and retried after unlock and display revalidation. Secure Event Input also pauses the harness using the Carbon active-state API, with an advisory registry owner PID recorded in the log, because macOS withholds selection keys from WeaWM while it is active.

Each run writes progress immediately to `build/WeaWMPlacementTest.log`. If that file already exists, the runner warns and waits ten seconds before the test application overwrites it, giving you time to press Control-C and preserve the previous log. The current log and its `.previous` rotated segment are each capped at 5 MiB (10 MiB total), regardless of run duration. Older segments are discarded. Rotation headers retain the seed and completed count. When writing a report, per-placement output is not duplicated to stdout. A report write failure stops the run.

Screen-change notifications are recorded as `SCREEN_CHANGE` entries, including the window index, display index, and frame. These capture reported screen transitions, not a complete video trace. Focus loss and pre-gesture display mismatch have distinct failure messages.

The screen containing the pointer is selected by default. Pass `--display N` to select the `NSScreen.screens` index printed at startup. The application aborts before injecting input if any of its windows lands on a different display. The runner uses Launch Services so macOS attributes Accessibility access to **WeaWM Placement Test**, not the invoking terminal. On first use, grant that application when prompted and rerun the same command. Keep the reported seed to reproduce any failure.

The test covers every valid filled thirds rectangle, supported half-mode corner/half placements, order-independent selection, and occasional duplicate selections. It deliberately does not open or close windows belonging to other applications. Focus / Restore, Secure Event Input, TCC revocation, application-specific constraints, and Space assignment remain manual tests.

Use `./scripts/logs.sh` for unified application logs. WeaWM does not log window titles, document content, or keys typed outside its gesture.

To check whether macOS Secure Event Input is currently enabled and identify its owning process, run:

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
