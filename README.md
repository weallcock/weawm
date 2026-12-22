# weawm - William E Allcock Window Manager

WeaWM is a personal project born out of two ideas:
 - The numeric keypad can be used as a model of the screen to place windows (`1` = lower left corner)
 - weawm gestures MUST be cancelable to avoid conflicts with other apps.  For example, the default activation chord for thirds placement is `Left Command + Left Control`.  The standard macOS command for taking a screenshot to the clipboard is `Command + Control + Shift + 4` which would conflict.  However, by default, `Right Command` cancels any active weawm gesture, so `Left Command + Left Control` will activate the overlay, `Right Command` will cancel it, and then you can complete the screenshot.  Quarters mode (`Left Command + Left Alt`) would also conflict with Force Quit which is `Left Command + Left Alt + Esc`.

# caveat downloador
Downloader be aware: This code is 100% AI generated.  I do not know the Swift programming language and I do not know macOS UI or Accessibility APIs.  There has been zero human review of this code.  It has been tested through daily use and 100s of thousands of automated gestures in overnight random testing. See [SECURITY](docs/SECURITY.md) for a discussion of security aspects, which are minimal.

# Overview
weawm is a lightweight native macOS only menu-bar window manager. It uses Accessibility APIs to resize any movable application window.  For full screen it does not invoke macOS native full screen, it resizes it in the current space (virtual desktop), so windows consume the entire screen but stay in the same space.

## Default Activation Chords

 - `Left Command + Left Option` - Quarters mode: `1` moves and resizes the window to the lower left quarter of the screen, `3` the lower right and so on.  Keys are sticky and additive.  `1` followed by `3` within the same gesture selects both lower quarters.
 - `Left Command + Left Control` - Thirds mode: `1` moves and resizes the window to the lower left third of the screen, `3` the lower right and so on.  Keys are sticky and additive.  `1 2 3` within the same gesture selects the lower third of the screen.
 - In both quarters and thirds modes, `0` expands the window to fill the padded usable screen area.  `0` again returns it to its previous size and position.  The previous position is recorded with the window, so you can make gestures on other windows and then come back and return it to its previous size and position.  Moving or resizing the expanded window manually preserves its saved size and position.
 - `Right Command` cancels the gesture and keys are passed through to other apps.
 - Pressing an activation chord and then releasing without pressing a number does nothing.

## Gestures

A gesture is an activation chord followed by numeric keys.  Hold the activation chord, press one or more mapped keys, then release **all** keys to commit. The target window is captured before the overlay appears and cannot change during the gesture. Unrecognized non-modifier keys are consumed and ignored while the overlay is visible. Right Command immediately cancels and temporarily bypasses weawm and all input passes through until every key and modifier has been released.

weawm is designed to stay out of your way if something goes wrong. Before starting a gesture, it checks that it has the necessary macOS permissions, can detect keyboard input, and has a window it can move. If any of these conditions change or an unexpected error occurs, weawm cancels the gesture, removes any on-screen indicators, and lets your keyboard work normally. Modifier keys such as Shift, Control, Option, and Command always work as usual. If macOS interrupts keyboard monitoring, weawm automatically attempts to restore it without resuming an unfinished gesture. All gesture key combinations can be customized in the configuration file.

## The Overlay
The transparent overlay is "real-time help" and shows a 2×2 grid in quarters mode and a 3×3 grid in thirds mode.  Both keypad (`keypad1`…`keypad9`) and MacBook number-row (`digit1`…`digit9`) input are supported. The overlay shows both configured physical keys for each conceptual cell. It shows Focus / Restore, and cancellation help as well. The overlay can be disabled from the menu by tapping the weawm icon on the menu bar.  Errors use a transient nonmodal HUD.  These can be easy to miss, so if things are not functioning as expected look for these in the top center of the screen.  See [Messages and troubleshooting](docs/MESSAGES.md) for more information.


<p align="center">
  <img src="./images/MenuShowingOverlayControl.png" width="32%">
  <img src="./images/OverlayWithCallouts.png" width="32%">
  <img src="./images/TransientNonModalDialogErrorMessage.png" width="32%">
</p>

# Examples

## Quarters Mode
Default quarters mode is Left Command + Left Option. Keys are sticky and additive.  They form a conceptual 2×2 grid. Pressing a valid numeric key selects the corresponding region and the overlay highlights that region in blue.  Adjacent quarters combine into a single region. Use `7 9` for the top row, `1 3` for the bottom row, `7 1` for the left column, and `3 9` for the right column. Order is irrelevant and duplicate presses have no effect.  All four corners fill the padded usable screen area as an ordinary placement, clearing any previous Focus/Restore history.  Using `0` is much faster / easier and allows you to return the window to its previous size and is recommended.

Keys `2`, `4`, `5`, `6`, and `8` are ignored and swallowed during an active quarters-mode gesture; if no recognized key is selected, releasing the chord silently does nothing.

Diagonals, any three corners, and `0` combined with a corner are invalid. The invalid regions will highlight in red.  Note that you may get an invalid (red) indication temporarily until you complete your selection.  For instance in thirds, as you strike keys `1` would show blue, `4` would show blue, `5` would then turn red, but `2` would then turn it blue again.

## Thirds Mode
Default thirds mode is Left Command + Left Control. Keys are sticky and additive.  They form a conceptual 3×3 grid.

The cells must form one filled rectangle. In thirds mode, `7 8 9` selects the top third; `1 2 4 5` selects the bottom-left two thirds; `1 3` is rejected. Duplicate presses have no effect.

## Quarters and Thirds Examples

<p align="center">
  <img src="./images/Quarters1Selected.png" alt="Quarters mode with the lower left quarter selected" width="49%">
  <img src="./images/InvalidThirds179.png" alt="Thirds mode with an invalid selection of 1, 7 and 9" width="49%">
</p>

In either layout mode, `0` Focus / Restore saves the exact frame, expands to the padded usable frame, and restores on the next toggle. A regular grid placement clears the saved frame.

## Limits

Version 0.1 does not provide monitor/Space movement, animations, native full-screen control, or persistent window state. Stage Manager is best effort. Some applications constrain accessible frames. Shortcut conflicts outside weawm cannot be exhaustively detected.

weawm is a personal project provided as-is, without support, maintenance, compatibility, or response-time commitments. See the [MIT License](LICENSE) for the warranty and liability terms.

For more information please see:
 - [Security](docs/SECURITY.md)
 - [Configuration](docs/CONFIGURATION.md)
 - [Installation](docs/INSTALL.md)
 - [Architecture](docs/ARCHITECTURE.md)
 - [Testing](docs/TESTING.md)
 - [Debugging](docs/DEBUGGING.md)
 - [Messages and troubleshooting](docs/MESSAGES.md)
 - [Manual Test Plan](docs/MANUAL_TEST_PLAN.md)
