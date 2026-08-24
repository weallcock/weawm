# Configuration

Configuration lives at `~/Library/Application Support/WeaWM/config.toml`. It is created once and never overwritten on upgrade. Use the menu to open or atomically reload it. A failed reload reports line context where feasible and leaves the last valid configuration active.

```toml
padding = 2
overlay_enabled = true
hud_enabled = true
cancel_key = "rightCommand"

[half]
modifiers = ["leftCommand", "leftOption"]
[thirds]
modifiers = ["leftCommand", "leftControl"]

[keypad]
focus_size = "keypad5"
cell1 = "keypad1"
cell2 = "keypad2"
cell3 = "keypad3"
cell4 = "keypad4"
cell5 = "keypad5"
cell6 = "keypad6"
cell7 = "keypad7"
cell8 = "keypad8"
cell9 = "keypad9"

[compact]
focus_size = "digit5"
cell1 = "digit1"
cell2 = "digit2"
cell3 = "digit3"
cell4 = "digit4"
cell5 = "digit5"
cell6 = "digit6"
cell7 = "digit7"
cell8 = "digit8"
cell9 = "digit9"
```

Supported modifiers are `leftCommand`, `rightCommand`, `leftOption`, `rightOption`, `leftControl`, `rightControl`, `leftShift`, `rightShift`, plus generic `command`, `option`, `control`, and `shift`. Generic Command conflicts with Right Command cancellation and is rejected. Supported keys are `keypad0`…`keypad9`, `keypadEnter`, `digit0`…`digit9`, `return`, `rightCommand`, and `escape`. Keypad and number-row keys remain physically distinct.

Half mode uses only the configured mappings for cells `1`, `3`, `7`, and `9`, plus `focus_size` (normally `5`). Corner selections are sticky mathematical sets: adjacent pairs form halves, while order and duplicate presses do not matter. Diagonals, three corners, all four corners, and focus size combined with a corner are invalid. Cells `2`, `4`, `6`, and `8` remain configurable because thirds mode uses them, but half mode ignores and swallows those keys. An active half gesture with no recognized selection is a silent no-op.

Padding is in macOS points, applied to every edge after shared grid boundaries are calculated. Padding 2 puts adjacent managed windows 4 points apart. Negative or geometry-collapsing padding is rejected.

Validation rejects missing or invalid required keys, duplicate cell mappings, focus-size/corner conflicts, identical mode chords, invalid padding, and activation/cancel ambiguity. macOS offers no comprehensive registry of system-wide and application shortcuts, so external conflicts cannot all be found. While a WeaWM overlay is visible, its gesture consumes nonmodifier input and takes precedence.

To customize a chord, change its physical names, for example `modifiers = ["rightControl", "rightOption"]`, save, and choose Reload Configuration.

The menu's overlay toggle is a runtime override; edit `overlay_enabled` for a durable choice. Launch at Login is intentionally managed in the menu through macOS rather than TOML.
