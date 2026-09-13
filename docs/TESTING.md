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
