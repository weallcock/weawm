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
