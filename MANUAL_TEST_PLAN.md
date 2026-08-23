# Manual Test Plan

Record macOS version, WeaWM commit/signing identity, keyboard, display arrangement, Dock/menu-bar settings, and Stage Manager state. For each placement confirm the local **visible** frame is used, padding is correct, there is no animation/focus theft, and constrained windows produce a HUD.

## Applications and windows

- TextEdit: all nine half choices, thirds singles/strips/rectangles, invalid `1 3` and `1 2 4`, duplicate/order independence, undo, and focus-size restore.
- Terminal and Ghostty: repeat placements; exercise minimum-size constraints.
- Finder and System Settings: ordinary windows and panes; confirm no crash on unusual AX hierarchies.
- Fixed-size dialog/sheet/transient panel and a minimized window: expect specific nonmovable/nonresizable/no-window behavior.
- Two windows from one application: verify undo and focus-size state remain independent and focus does not retarget mid-gesture.
- Select the desktop/no window: expect “No movable window is focused…” without overlay.
- Quit a targeted app during a gesture and try a nonresponding app: expect stale/timeout handling without crash.

## Input and UI

- Physical keypad and MacBook number row: verify distinct mappings, 0 undo, 5 focus size, side-specific left activation modifiers, Right Command cancellation, modifier release/re-press behavior, and swallowed unrecognized keys.
- Confirm overlay appears immediately, never activates, ignores clicks, shows selection validity/cancellation, and disappears on release. Disable overlay and HUD separately.
- Confirm menu status while Accessibility is granted, denied, and revoked while running; dismiss onboarding, recheck without restart, and ensure prompts do not loop intrusively.
- Reload valid and invalid TOML; confirm success/error HUD and last-good config retention. Exercise duplicate, missing, unknown, negative-padding, and generic-Command conflict cases.
- Enable/disable Launch at Login explicitly, log out/in, and inspect System Settings. Verify installation never enables it.

## Displays, Dock, Spaces

- Test Dock left, right, bottom; auto-hide on and off; menu bar on each relevant display. Check padding at every usable edge.
- Test Retina and non-Retina displays if available.
- With Stage Manager off/on, test visible windows in current sets. Record macOS repositioning; WeaWM must not manipulate sets or fight constraints.
- Use multiple Spaces and native-full-screen Spaces; manage only accessible windows in the current Space and confirm WeaWM never moves between Spaces or enters/exits native full screen.
- Test the requested three-display arrangement: Mac display on a stand; landscape display above and roughly centered; portrait display right with its bottom roughly aligned to the Mac display bottom. On each display, focus an existing window and test edge halves, all thirds, full focus size, and restore. Confirm that negative/positive origins and each monitor's menu-bar/Dock-adjusted visible frame are respected. Version 1 does not move windows between these monitors.

## Installation lifecycle

- Build debug/release, install twice with the same signing identity, launch, and confirm configuration survives.
- Run uninstall without an option and verify only the app disappears; reinstall and confirm configuration. Run `--remove-config` and confirm only WeaWM Application Support data is additionally removed.
