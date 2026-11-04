# WeaWM

WeaWM is a lightweight native macOS menu-bar window manager. It treats the keypad—or the number row on a compact keyboard—as a map of the focused window's current monitor. It uses Accessibility APIs to resize any movable application window and never invokes macOS native full screen.

## Gestures

Hold the activation chord, press one or more mapped keys, then release **all** activation modifiers to commit. The target window is captured before the overlay appears and cannot change during the gesture. Unrecognized nonmodifier keys are consumed while the overlay is visible. Right Command immediately cancels and temporarily bypasses WeaWM: all input passes through until every key and modifier has been released.

Global input handling is fail-open. WeaWM checks current Accessibility authorization, event-tap health, and a movable focused target before arming a gesture; the activation modifier event itself always passes through. If permission, the target, the event tap, or internal gesture handling becomes uncertain, WeaWM abandons the gesture, removes its overlay, releases the target, and passes keyboard input through. Modifier events are never suppressed. If macOS disables the event tap, partial gesture state is discarded before a safe re-enable is attempted.

Default half mode is Left Command + Left Option. Its corner keys are sticky and form a conceptual 2×2 grid:

```text
7 | 9
1 | 3

0  Focus / Restore
```

A single corner selects that quarter. Adjacent pairs select a half: `7 9` upper, `1 3` lower, `7 1` left, and `9 3` right. Order is irrelevant and duplicate presses have no effect. All four corners fill the padded usable screen area as an ordinary placement, clearing any previous Focus/Restore history. Diagonals, any three corners, and `0` combined with a corner are invalid. Use `0` alone to toggle focus size. Keys `2`, `4`, `5`, `6`, and `8` are ignored and swallowed during an active half-mode gesture; if no recognized key is selected, releasing the chord silently does nothing.

Default thirds mode is Left Command + Left Control. Keys are sticky and additive:

```text
7 | 8 | 9
4 | 5 | 6
1 | 2 | 3
```

The cells must form one filled rectangle. `7 8 9` selects the top third; `1 2 4 5` selects the bottom-left two thirds; `1 3` is rejected. Duplicate presses have no effect.

In either layout mode, `0` Focus / Restore saves the exact frame, expands to the padded usable frame, and restores on the next toggle. Manual changes during focus size do not replace its saved frame. Ordinary placements clear focus state.

The transparent, nonactivating overlay shows a dedicated 2×2 corner grid in half mode, including combined selections, invalidity, pending Focus / Restore, and cancellation. The thirds overlay remains a 3×3 grid. The overlay can be disabled. Errors use a transient nonmodal HUD.

Both keypad (`keypad1`…`keypad9`) and MacBook number-row (`digit1`…`digit9`) input are supported. The overlay shows both configured physical keys for each conceptual cell. See [Configuration](docs/CONFIGURATION.md).

## Privacy and limits

WeaWM has no telemetry and makes no network requests. It does not log typed keys, titles, or document data. Version 0.1 does not provide monitor/Space movement, animations, native full-screen control, or persistent window state. Stage Manager is best effort. Some applications constrain accessible frames. Shortcut conflicts outside WeaWM cannot be exhaustively detected.

WeaWM is a personal project provided as-is, without support, maintenance, compatibility, or response-time commitments. See the [MIT License](LICENSE) for the warranty and liability terms.

See [Installation](docs/INSTALL.md), [Architecture](docs/ARCHITECTURE.md), [Testing](docs/TESTING.md), [Debugging](docs/DEBUGGING.md), and the [Manual Test Plan](docs/MANUAL_TEST_PLAN.md).

Development status and remaining publication work: [Release TODO](docs/RELEASE_TODO.md).
