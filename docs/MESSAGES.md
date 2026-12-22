# Messages and troubleshooting

These messages appear in the notification HUD when it is enabled. Text in angle
brackets represents variable details. Dialog titles are listed separately below.

## Permissions and keyboard input

| Message | Meaning and suggested action |
|---|---|
| “Accessibility permission is required; keyboard input is passing through.” | WeaWM cannot control windows without Accessibility permission. Enable it in **System Settings → Privacy & Security → Accessibility**, then recheck permission from the WeaWM menu. |
| “Keyboard monitoring is unavailable; input will pass through.” | WeaWM cannot safely process gestures. Release all keys and modifiers, recheck Accessibility permission, and try a fresh gesture. If the problem persists, restart WeaWM. |
| “Selection blocked by macOS Secure Input. Open the WeaWM menu for help.” | macOS is protecting keyboard input, preventing selection keys from reaching WeaWM. Finish or dismiss password prompts and focus an ordinary document. If Terminal’s Secure Keyboard Entry is enabled, turn it off when no longer needed. WeaWM resumes automatically when Secure Input clears; start a fresh gesture. |
| “No movable window is focused. Select a window and try again.” | WeaWM could not capture a suitable target. Select an ordinary application window and start a new gesture. |

## Selection and placement

| Message | Meaning and suggested action |
|---|---|
| “Focus / Restore cannot be combined with grid cells.” | The gesture combined the Focus / Restore key, normally `0`, with a placement selection. Use Focus / Restore by itself. The selection is rejected. |
| “Selection must form one valid rectangle in quarters mode.” | The selected quarters do not form a supported rectangle. Select one corner, two adjacent corners, or all four corners. Diagonal pairs and three-corner selections are invalid. |
| “Selection must form one filled rectangle.” | The thirds-mode selection contains gaps or forms a nonrectangular shape. Select cells that completely fill one rectangle. The selection is rejected. |
| “Padding is too large for the selected region.” | The configured padding leaves no usable placement area. Reduce `padding` in the configuration and reload it. |
| “This window cannot be resized.” | The application does not permit the requested resize, or the Accessibility operation failed. Try another window or a larger region. |
| “This window cannot be moved.” | The application does not permit the requested move, or the Accessibility operation failed. Try another window. |
| “Window reference is no longer available.” | The captured window became unavailable, or another window-access operation failed. Select the window again and start a fresh gesture. |
| “Window placement adjusted by the application’s constraints.” | The application did not accept the exact requested frame, even after placement retries. Its minimum size or other constraints may prevent an exact fit. |
| “Original display geometry is unavailable; the restored frame was constrained to the current display.” | Focus / Restore could not use the original display geometry. The restored frame was adjusted to fit the current display. |

## Configuration and login

| Message | Meaning and suggested action |
|---|---|
| “Invalid configuration: `<details>`” | The configuration could not be loaded at startup. WeaWM uses its defaults. Correct the reported problem and reload the configuration. |
| “Configuration reload failed: `<details>`” | The edited configuration could not be loaded. The previous active configuration remains in use. Correct the problem and reload again. |
| “Launch at Login could not be changed: `<details>`” | macOS rejected the login-registration change. Read the accompanying system error and check Login Items settings or applicable device-management restrictions. |

Configuration parser errors may include a `Line <number>:` prefix.

| Configuration error | Suggested correction |
|---|---|
| `Expected key = value.` | Write each setting as a key followed by `=` and its value. |
| `Duplicate key '<key>'.` | Remove the duplicate setting. |
| `Missing required key '<key>'.` | Restore the required setting using the documented configuration format. |
| `Expected quoted string for '<key>'.` | Enclose the value in double quotation marks. |
| `Expected true or false for '<key>'.` | Use the unquoted Boolean value `true` or `false`. |
| `Expected modifier array.` | Use a bracketed modifier list, such as `["leftCommand", "leftOption"]`. |
| `Unknown modifier '<name>'.` | Use a supported physical modifier name. Names are case-sensitive. |
| `Activation modifiers must be nonempty and unique.` | Specify at least one modifier and remove repeated entries. |
| `Unknown key name '<name>'.` | Use a supported physical key name. Names are case-sensitive. |
| `Duplicate cell mapping in [<section>].` | Assign a different physical key to each grid cell within that section. |
| `Focus-size key conflicts with a grid cell in [<section>].` | Assign Focus / Restore a key that is not already mapped to a grid cell. |
| `Padding must be a nonnegative number.` | Set `padding` to zero or a positive number. |
| `Right Command cancellation conflicts with a generic/right Command activation modifier.` | With Right Command cancellation enabled, use `leftCommand` rather than `command` or `rightCommand` in activation chords. |
| `Quarters and thirds activation chords must differ.` | Configure different modifier combinations for the two layout modes. |

File-access failures can also appear in configuration error details. Their wording
comes from macOS and may vary. See [Configuration](CONFIGURATION.md) for supported
settings and key names.

## Informational messages

| Message | Meaning |
|---|---|
| “Accessibility permission is available.” | The permission recheck succeeded and keyboard monitoring started successfully. |
| “Configuration reloaded.” | The configuration was loaded and applied successfully. |

## Dialog titles

| Title | Meaning |
|---|---|
| “WeaWM needs Accessibility permission” | The onboarding dialog is requesting the permission needed to read, move, and resize the focused window. |
| “macOS Secure Input is blocking selection” | The Secure Input help dialog confirms that Secure Input is currently enabled. |
| “Secure Input is currently off” | The Secure Input help dialog confirms that Secure Input is not currently enabled. |

For diagnostic logs, test-harness failures, and further investigation, see
[Debugging](DEBUGGING.md).
