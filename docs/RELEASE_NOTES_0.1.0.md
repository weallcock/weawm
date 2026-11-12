# weawm 0.1.0 — draft release notes

First source release of a native macOS menu-bar window manager.

- Place windows in quarters or thirds using the keypad or number row; combine
  selected cells into larger rectangles.
- Expand and restore each window with `0`, preserving independent window history.
- Cancel immediately with Right Command and pass input through until all held
  keys and modifiers are released.
- Configure activation chords, mappings, padding, overlay and HUD preferences.
- Keep window placement within the current display and Space, without invoking
  native macOS full screen.

Requires macOS 13 or newer, Swift 6 to build, and Accessibility permission to
move windows. See [Installation](INSTALL.md) and [Configuration](CONFIGURATION.md).
This release is source-only; signing locally is part of installation. No
notarized downloadable app bundle is included.

Validation: 87 Swift tests, 11 nightly-supervisor tests, manual installation and
permission checks, and an aggregate 122,778 successful live exercises since the
last observed product failure. The two latest randomized nights each completed
40,000 exercises across all three connected displays.

Applications may impose minimum sizes or other frame constraints. Stage Manager
support is best effort. Version 0.1 does not move windows between monitors or
Spaces, control native full screen, or persist window history between launches.

Provided as-is under the MIT license, without support or maintenance commitments.
