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

To repeat shuffled full-coverage cycles until you press any physical key in the foreground test application, use:

```bash
./scripts/run-placement-test.sh --seed 12345 --continuous --windows 6
```

Harness-generated events are marked and cannot stop the continuous run themselves. The stopping key is consumed by the test application; physical modifier changes also stop the run. Locking or otherwise deactivating the login session pauses the harness; any in-flight placement is cancelled and retried after unlock and display revalidation. Secure Event Input also pauses the harness, with its owner PID recorded in the log, because macOS withholds selection keys from WeaWM while it is active.

Each run writes progress immediately to `build/WeaWMPlacementTest.log`. If that file already exists, the runner warns and waits ten seconds before the test application overwrites it, giving you time to press Control-C and preserve the previous log. Only the latest run is retained automatically, so log growth is bounded by a single run.

The screen containing the pointer is selected by default. Pass `--display N` to select the `NSScreen.screens` index printed at startup. The application aborts before injecting input if any of its windows lands on a different display. The runner uses Launch Services so macOS attributes Accessibility access to **WeaWM Placement Test**, not the invoking terminal. On first use, grant that application when prompted and rerun the same command. Keep the reported seed to reproduce any failure.

The test covers every valid filled thirds rectangle, supported half-mode corner/half placements, order-independent selection, and occasional duplicate selections. It deliberately does not open or close windows belonging to other applications. Focus / Restore, Secure Event Input, TCC revocation, application-specific constraints, and Space assignment remain manual tests.

Use `./scripts/logs.sh` for unified application logs. WeaWM does not log window titles, document content, or keys typed outside its gesture.

To check whether macOS Secure Event Input is currently enabled and identify its owning process, run:

```bash
./scripts/secure-input-owner.sh
```

The check is instantaneous. If the issue is transient, run it while input is being withheld; an earlier or later result cannot establish which process held Secure Event Input at the time.

Known UI automation limits include TCC prompts, System Settings, the Core Graphics event-tap callback itself, application-specific minimum sizes, Dock/menu-bar configuration, Stage Manager, multiple Spaces, and physical monitor arrangements. Fail-open callback decisions are exhaustively tested behind fakes; live TCC revocation and OS-generated tap-disable notifications remain controlled manual checks.
