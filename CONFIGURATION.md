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
undo = "keypad0"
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
undo = "digit0"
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

Padding is in macOS points, applied to every edge after shared grid boundaries are calculated. Padding 2 puts adjacent managed windows 4 points apart. Negative or geometry-collapsing padding is rejected.

Validation rejects unknown/missing keys, duplicate cell mappings, identical mode chords, conflicting undo/focus keys, invalid padding, and activation/cancel ambiguity. macOS offers no comprehensive registry of system-wide and application shortcuts, so external conflicts cannot all be found. While a WeaWM overlay is visible, its gesture consumes nonmodifier input and takes precedence.

To customize a chord, change its physical names, for example `modifiers = ["rightControl", "rightOption"]`, save, and choose Reload Configuration.

The menu's overlay toggle is a runtime override; edit `overlay_enabled` for a durable choice. Launch at Login is intentionally managed in the menu through macOS rather than TOML.
