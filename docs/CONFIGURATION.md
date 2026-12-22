# Configuration

[Back to project overview](../README.md)

Configuration lives at `~/Library/Application Support/WeaWM/config.toml`. It is created once and never overwritten on upgrade. Use the menu to open or atomically reload it. A failed reload reports line context where feasible and leaves the last valid configuration active.

```toml
padding = 2
overlay_enabled = true
hud_enabled = true
cancel_key = "rightCommand"

[quarters]
modifiers = ["leftCommand", "leftOption"]
[thirds]
modifiers = ["leftCommand", "leftControl"]

[keypad]
focus_size = "keypad0"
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
focus_size = "digit0"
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

`overlay_enabled` controls the large placement grid shown over the target display while a gesture is active. It includes the available cells, current selection, Focus / Restore control, and cancellation status. `hud_enabled` controls small transient messages for errors and status, such as unavailable Accessibility permission, an invalid target window, or an application-constrained frame. The settings are independent and affect presentation only; disabling either one does not disable window-management behavior.

Supported modifiers are `leftCommand`, `rightCommand`, `leftOption`, `rightOption`, `leftControl`, `rightControl`, `leftShift`, `rightShift`, plus generic `command`, `option`, `control`, and `shift`. Generic Command conflicts with Right Command cancellation and is rejected. Supported keys are `keypad0`…`keypad9`, `keypadEnter`, `digit0`…`digit9`, `return`, `rightCommand`, and `escape`. Keypad and number-row keys remain physically distinct.

The `focus_size` key (normally `0`) toggles Focus / Restore in both quarters and thirds modes and cannot be combined with a grid cell. Quarters mode uses only the configured mappings for cells `1`, `3`, `7`, and `9`. Corner selections are sticky mathematical sets: adjacent pairs cover 50% of the screen, while order and duplicate presses do not matter. All four corners fill the padded usable screen area as an ordinary placement and clear previous Focus/Restore history. Diagonals and three corners are invalid. Cells `2`, `4`, `5`, `6`, and `8` remain configurable because thirds mode uses them, but quarters mode ignores and swallows those keys. An active quarters gesture with no recognized selection is a silent no-op.

Padding is in macOS points, applied to every edge after shared grid boundaries are calculated. Padding 2 puts adjacent managed windows 4 points apart. Negative or geometry-collapsing padding is rejected.

Validation rejects missing or invalid required keys, duplicate cell mappings, focus-size/grid-cell conflicts, identical mode chords, invalid padding, and activation/cancel ambiguity. Existing configuration files are not overwritten during upgrades; change legacy `keypad5` and `digit5` focus mappings to `keypad0` and `digit0` to preserve and reload your configured settings. Until updated, that legacy conflict is rejected and WeaWM runs with its new defaults. macOS offers no comprehensive registry of system-wide and application shortcuts, so external conflicts cannot all be found. While a WeaWM overlay is visible, its gesture consumes nonmodifier input and takes precedence.

To customize a chord, change its physical names, for example `modifiers = ["rightControl", "rightOption"]`, save, and choose Reload Configuration.

The menu's overlay toggle is a runtime override; edit `overlay_enabled` for a durable choice. Launch at Login is intentionally managed in the menu through macOS rather than TOML.
