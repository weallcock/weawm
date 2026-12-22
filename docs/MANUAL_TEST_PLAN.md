# Manual Test Plan

[Back to project overview](../README.md)

Record macOS version, WeaWM commit/signing identity, keyboard, display arrangement, Dock/menu-bar settings, and Stage Manager state. For each placement confirm the local **visible** frame is used, padding is correct, there is no animation/focus theft, and constrained windows produce a HUD.

## Applications and windows

- TextEdit: individual quarters; adjacent pairs `7 9`, `1 3`, `7 1`, and `9 3`; thirds singles/strips/rectangles; duplicate/order independence; and focus-size restore.
- Terminal and Ghostty: repeat placements; exercise minimum-size constraints.
- Finder and System Settings: ordinary windows and panes; confirm no crash on unusual AX hierarchies.
- Fixed-size dialog/sheet/transient panel and a minimized window: expect specific nonmovable/nonresizable/no-window behavior.
- Two windows from one application: verify focus-size state remains independent and focus does not retarget mid-gesture.
- Select the desktop/no window: expect “No movable window is focused…” without overlay.
- Quit a targeted app during a gesture and try a nonresponding app: expect stale/timeout handling without crash.

## Input and UI

- Physical keypad and MacBook number row: verify distinct mappings; sticky quarters corners; `0` Focus / Restore in both quarters and thirds modes; ignored/swallowed quarters mode `2`, `4`, `5`, `6`, and `8`; side-specific left activation modifiers; immediate Right Command bypass; and modifier release/re-press behavior.
- In quarters mode, verify diagonals, every three-corner set and focus plus a corner leave the frame and history unchanged. All four corners must fill the usable area as an ordinary placement and clear older Focus/Restore history. After that, `0` twice must return to the full-area placement, not an older frame. An unrecognized-only gesture should be silent.
- Confirm the quarters overlay is a 2×2 `7 9 / 1 3` grid, joins adjacent selections visually, marks invalid selections, shows pending Focus / Restore outside the grid, never activates, ignores clicks, preserves focus, and disappears on release. Confirm the thirds overlay remains unchanged. Disable overlay and HUD separately.
- Confirm menu status while Accessibility is granted, denied, and revoked while running; dismiss onboarding, recheck without restart, and ensure prompts do not loop intrusively.
- With a mouse-accessible recovery path available, confirm an unapproved build never shows the overlay or consumes the activation event or later typing. Revoke Accessibility while idle and while an overlay is visible; input must pass through, the overlay must disappear, and no window/history/focus state may change.
- Confirm Right Command cancels even after the target window closes, immediately dismisses the overlay, and passes it and all following input through. While holding the activation chord, tap Right Command and complete Control-Shift-Command-4; verify macOS captures the screen to the clipboard. Confirm WeaWM does not rearm until every modifier and nonmodifier key is released, including an otherwise-unmapped held key, and that all modifier press/release events reach the focused application.
- Move a Ghostty window from a Retina display to a differently sized landscape display, then place it into a pair of vertically adjacent quarters. Confirm dimensions shrink before relocation and grow afterward, the window reaches the requested frame without a false size-limit warning, and still reports genuine constraints after one retry.
- Observe timeout/user-input tap-disable recovery when naturally available: partial selection must be discarded, the overlay and target cleared, and input passed through. Do not deliberately overload or disable the tap if doing so risks losing the available recovery path.
- While a gesture is visible, use the mouse to open the menu-bar item and quit. Confirm teardown removes the overlay and event tap and normal typing remains available.
- Reload valid and invalid TOML; confirm success/error HUD and last-good config retention. Exercise duplicate, missing, unknown, negative-padding, and generic-Command conflict cases.
- Enable/disable Launch at Login explicitly, log out/in, and inspect System Settings. Verify installation never enables it.

## Displays, Dock, Spaces

- Test Dock left, right, bottom; auto-hide on and off; menu bar on each relevant display. Check padding at every usable edge.
- Test Retina and non-Retina displays if available.
- With Stage Manager off/on, test visible windows in current sets. Record macOS repositioning; WeaWM must not manipulate sets or fight constraints.
- Use multiple Spaces and native-full-screen Spaces; manage only accessible windows in the current Space and confirm WeaWM never moves between Spaces or enters/exits native full screen.
- If available, test a three-display arrangement with the built-in display, a landscape display above it and a portrait display to its right. On each display, focus an existing window and test pairs of adjacent quarters, all thirds, full focus size, and restore. Confirm that negative/positive origins and each monitor's menu-bar/Dock-adjusted visible frame are respected. Version 0.1 does not move windows between these monitors.

## Installation lifecycle

- Build debug/release, install twice with the same signing identity, launch, and confirm configuration survives.
- Run uninstall without an option and verify only the app disappears; reinstall and confirm configuration. Run `--remove-config` and confirm only WeaWM Application Support data is additionally removed.

## Secure Input and placement regressions

- In Terminal, toggle **Terminal → Secure Keyboard Entry** while Terminal is
  frontmost and attempt a gesture. Confirm no selection/placement while blocked,
  menu help remains accessible, and a fresh gesture works after unchecking it.
  Also test with a different app focused; Secure Input effects can vary by context.
  If activation modifiers reach WeaWM, expect a rate-limited blocked notice.
- Enable Secure Keyboard Entry during an active gesture. When the active-state
  check detects it (periodic interval: two seconds), the overlay must dismiss
  without placement. Check Secure Input help with HUD notifications disabled.
  Use ordinary text windows; no password entry is needed.
- Compare `./scripts/secure-input-owner.sh` during and after the symptom from a
  normal Terminal. Treat registry PIDs as advisory. See [Debugging](DEBUGGING.md)
  for recovery and diagnostic limitations.
- Repeat Terminal grid placement with small frame rounding differences: no
  constraint notice should appear for differences within 8 points. Select an
  Outlook region narrower than its minimum width: a genuine constraint should
  still show the notice. Check actual frames, not just notification presence.
- On a display above the primary display, test large-to-small placements near
  bottom/right boundaries. Watch for unintended display transitions.
- Reactivate the overlay repeatedly in each mode: labels, neutral reset, valid
  and invalid colors, outlines around adjacent quarters, Focus highlight and cancellation
  should remain correct. Change display scale/geometry and key configuration to
  check cache refresh. Use [diagnostics](DEBUGGING.md) to inspect panel/cache reuse.
