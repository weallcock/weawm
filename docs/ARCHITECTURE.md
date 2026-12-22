# Architecture

[Back to project overview](../README.md)

- `WeaWMCore/GridGeometry` calculates shared rounded boundaries, validates arbitrary rectangular cell sets, applies padding, and converts AppKit/Accessibility coordinates.
- `GestureMachine` explicitly tracks physical modifiers and keys, two-phase activation, sticky selection sets, temporary cancellation bypass, swallowing, and commit timing. A bypass passes all input through and rearms only after keyboard neutrality. `InputSafetyCoordinator` arms the machine only after authorization, tap-health, and target-capture checks, and makes pass-through the default callback decision. `QuartersMode` applies the deliberate 2×2 supported-selection policy separately from generic rectangle validation.
- `ConfigurationParser/Manager` provides dependency-free TOML-subset parsing, validation, first-run creation, and atomic reload.
- `WindowStateStore` keeps independent in-memory focus-size frames keyed by PID plus live AX object identity. Focus / Restore is a layout-independent operation, normally mapped to `0`. Ordinary placement shrinks dimensions before relocating and defers growth until after relocation, so an oversized intermediate footprint does not spill onto another display. It retries with the reverse mutation order when the first result differs. The retry tolerance is 1.5 points; the user sees a constraint notice only when the final position or size differs by more than 8 points.
- `KeyboardTap` uses a session event tap to observe side-specific flags and suppresses an event only for an explicit `consume` decision from a valid armed gesture. Tap-disable notifications reset application state before re-enable; stop and teardown disable, remove, and invalidate the tap.
- `AccessibilityProvider/AXWindow` captures the focused movable window, applies a requested mutation order, reads the actual frame back, and isolates AX failures.
- `OverlayController` and `HUDController` use nonactivating, mouse-transparent AppKit panels.
- `AppController` coordinates effects, menu status, display selection, placement, focus size, and `SMAppService`.

Event flow is: flags complete chord → pass the modifier event through → verify current authorization and tap health → capture and validate an AX window → arm the gesture → show the mode-specific overlay → collect a mathematical set → wait until every activation modifier is released → recheck authorization and target validity → validate/calculate → set AX size and position → read and compare with a 1.5-point tolerance → dismiss. Target validity is deliberately not queried for each selection key because some applications transiently reject AX queries; the captured target is revalidated immediately before commit instead. Any failed precondition or unexpected transition resets and passes through.

AppKit screen frames use a bottom-left Y axis; Accessibility frames use a global top-left Y axis. Conversion is isolated in `GridGeometry` using the primary screen top and tested for screens above, below, and left. The supplied `NSScreen.visibleFrame` excludes menu bar and Dock.

Grid dimensions and rectangle validation are generic, so a quarter grid can be introduced by configuration rather than rewriting geometry. Input operations are conceptual, allowing future monitor-navigation commands. Monitor and Space movement are deliberately absent.

AX objects can invalidate, applications may reject properties, and dialogs may be nonmovable/nonresizable. WeaWM reports these without crashing and does not fight immediate system/application constraints. Window identity and history are process-local and deliberately not persisted.

## Window identity

`AccessibilityWindowIdentities` retains Accessibility elements and compares them
with Core Foundation `CFEqual`; it never establishes identity from bounds, titles,
CG window-number matching, pointer addresses, or CF hashes. Each distinct native
element receives a monotonic app-local token, scoped by PID and kernel process
birth time. Repeated native references keep their token after moves/resizes;
coincident windows stay distinct. Tokens and Focus history are not persisted.

Window-destruction notifications retire identities and saved frames; observer
registration runs on a worker queue to keep extra IPC out of the tap callback.
Application termination/process-birth changes retire the process's identities.
If an app does not support destruction notifications, its retained identities are
cleared at process termination. At the 4096-reference cap or unavailable process
identity, capture fails rather than evict a live identity or guess a match.
Providers that replace native Accessibility objects are conservatively treated
as new identities; geometry is never used to inherit another object's saved state.

## Diagnostics

The optional trace writer, main-queue probe, pause sampler and live harness are
retained for local troubleshooting. They perform no network requests and detailed
app diagnostics require explicit launch environment settings. See
[Debugging](DEBUGGING.md) for the implementation map, activation controls,
retention bounds and interpretation limits.
