# Security

WeaWM is a small, local-only macOS window manager. This page describes what it
can access on your Mac so you can decide whether to build and run it.

## Network

WeaWM makes no network connections. It does not use networking APIs, has no
update check, telemetry or analytics, and has no third-party dependencies. The
build uses only the Swift toolchain and Apple frameworks.

## Permissions

- **Accessibility.** WeaWM needs this macOS permission to read and set the
  position and size of the focused window. Accessibility access is powerful:
  macOS also uses it to let an app watch keyboard input. WeaWM uses it
  only to move windows and to recognize its own key chords.
- **Keyboard event tap.** WeaWM watches key presses and modifier keys for the
  current login session, so it can see every keystroke. It acts only on its
  configured chords and digits, and it blocks only the keys that are part of a
  gesture. Everything else passes through unchanged. Key contents are never
  written to disk or to the system log.
- **Secure Input.** When macOS Secure Input is on (for example in a password
  field), macOS withholds keystrokes from WeaWM, and WeaWM refuses to select
  windows.
- The app is not sandboxed or notarized, and it has no special entitlements.

## Disk access

In normal use WeaWM writes only one file:

| Path | Contents | Permissions |
| --- | --- | --- |
| `~/Library/Application Support/WeaWM/` | configuration directory | `0700` |
| `~/Library/Application Support/WeaWM/config.toml` | key chords and display settings | `0600` |

WeaWM creates the configuration file only if it is missing, and never
overwrites it. It writes files through a temporary file that it creates
exclusively, does not follow symbolic links, and flushes to disk before
renaming the file into place. The app reads its bundled documentation when you
open it from the menu. It does not read or write any other files.

The system log (`log show --predicate 'subsystem == "com.allcock.WeaWM"'`)
records only general events such as event-tap restarts, timing warnings and
window-capture failures. It never records key contents.

## Diagnostics and test tools

The release build installed by `scripts/install.sh` contains no diagnostic
code. Debug builds and `scripts/build.sh diagnostics` builds can write reports
and stack samples (via `/usr/bin/sample`). They do so only when you set
environment variables that name the paths. The test scripts put these files
under the ignored `build/` directory. WeaWM refuses a report directory that is
not owned by you or that other users can write to, and it creates report files
`0600` in `0700` directories. The reports contain event types, timing and window
geometry, never key contents. Even so, treat them as private.

The optional placement test app (`WeaWMPlacementTestApp`) also needs
Accessibility, and it sends synthetic keystrokes to drive WeaWM. Build and
authorize it only if you plan to run the live tests, and remove its
Accessibility permission afterward. Nothing in the repository installs a
LaunchAgent or other background job. The nightly tests run only when you start
them by hand.

## Build and install scripts

- `scripts/setup-signing.sh` creates a self-signed code-signing certificate and
  private key in your login keychain. It marks the certificate as trusted for
  code signing only, so the app keeps a stable Accessibility identity across
  rebuilds. That key could sign other code your account would trust for code
  signing. To revoke it, delete the "WeaWM Local Code Signing" identity in
  Keychain Access.
- `scripts/install.sh` builds a release copy, checks its signature, and replaces
  only `~/Applications/WeaWM.app`. It quits a running WeaWM via AppleScript.
- `scripts/uninstall.sh` removes the app bundle. With `--remove-config` it
  also removes the configuration directory. Each script refuses to act on
  unexpected paths.

None of the scripts uses `sudo` or writes outside your home directory, the
repository and the system temporary directory.

## Reporting a vulnerability

Please report security problems privately, not in a public issue. On this
repository's **Security** tab, choose **Report a vulnerability** to open a
GitHub private vulnerability report, which only the maintainer can see.

Please include:

- the WeaWM version or commit you tested
- your macOS version
- steps to reproduce the problem
- what an attacker could do with it

I aim to reply within two weeks. This is a personal project, and fixes go into
the latest release only, currently 0.1.0.
