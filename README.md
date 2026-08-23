# WeaWM

WeaWM is a lightweight native macOS menu-bar window manager. It treats the keypad—or the number row on a compact keyboard—as a map of the focused window's current monitor. It uses Accessibility APIs to resize any movable application window and never invokes macOS native full screen.

## Gestures

Hold the activation chord, press one or more mapped keys, then release **all** activation modifiers to commit. The target window is captured before the overlay appears and cannot change during the gesture. Unrecognized nonmodifier keys are consumed while the overlay is visible. Right Command cancels.

Default half mode is Left Command + Left Option. One operation is accepted:

```text
7 top-left quarter | 8 top half    | 9 top-right quarter
4 left half        | 5 focus size  | 6 right half
1 bottom-left      | 2 bottom half | 3 bottom-right
                    0 undo
```

Default thirds mode is Left Command + Left Control. Keys are sticky and additive:

```text
7 | 8 | 9
4 | 5 | 6
1 | 2 | 3
```

The cells must form one filled rectangle. `7 8 9` selects the top third; `1 2 4 5` selects the bottom-left two thirds; `1 3` is rejected. Duplicate presses have no effect.

Focus size saves the exact frame, expands to the padded usable frame, and restores on the next toggle. Manual changes during focus size do not replace its saved frame. Ordinary placements clear focus state. Undo is separate, one level per live window, and records only successful ordinary placements.

The transparent, nonactivating overlay shows the active grid, selection validity, and cancellation. It can be disabled. Errors use a transient nonmodal HUD.

Both keypad (`keypad1`…`keypad9`) and MacBook number-row (`digit1`…`digit9`) input are supported. The overlay shows both configured physical keys for each conceptual cell. See [CONFIGURATION.md](CONFIGURATION.md).

## Privacy and limits

WeaWM has no telemetry and makes no network requests. It does not log typed keys, titles, or document data. Version 1 does not provide quarter grids, monitor/Space movement, animations, native full-screen control, or persistent window state. Stage Manager is best effort. Some applications constrain accessible frames. Shortcut conflicts outside WeaWM cannot be exhaustively detected.

See [INSTALL.md](INSTALL.md), [ARCHITECTURE.md](ARCHITECTURE.md), and [MANUAL_TEST_PLAN.md](MANUAL_TEST_PLAN.md).
