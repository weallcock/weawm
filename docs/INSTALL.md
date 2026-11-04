# Installation

[Back to project overview](../README.md)

## Requirements

- macOS 13 Ventura or later.
- Xcode 16 or later, or matching Xcode Command Line Tools with Swift 6 support. If `swift --version` and the installed SDK disagree, update/select Xcode first.
- No package manager, App Store, DMG, or third-party dependency is used.

Clone this repository, then from its root:

```bash
./scripts/setup-signing.sh
./scripts/build.sh release
./scripts/install.sh
open "$HOME/Applications/WeaWM.app"
```

Debug builds use `./scripts/build.sh debug`. `./scripts/install.sh` always creates a release app at `~/Applications/WeaWM.app`; set `WEAWM_INSTALL_DIR` to choose another Applications directory. Re-running it rebuilds and replaces only that bundle. Configuration is preserved.

WeaWM requires a persistent code-signing identity because Accessibility permission and the keyboard event tap are security-sensitive. Create the default self-signed **Code Signing** certificate in your login keychain once:

```bash
./scripts/setup-signing.sh
```

The setup script creates `WeaWM Local Code Signing`, valid for ten years, and grants only `/usr/bin/codesign` and `/usr/bin/security` access to its private key. To use an existing Apple-issued identity instead, set `WEAWM_CODESIGN_IDENTITY` for every build and install. Ad-hoc signing is deliberately rejected.

The stable bundle identifier is `com.allcock.WeaWM`; do not rename the certificate or alternate signing identities. Unsigned, ad-hoc-signed, or inconsistently signed rebuilds may be treated by macOS as different applications and cause Accessibility approval churn. Never commit certificate private keys, exported identities, keychain files, passwords, or other machine-specific secrets. Locally built applications may require Control-click → Open on first launch depending on Gatekeeper policy. Never bypass organizational security policy.

## Accessibility

On first launch, approve the prompt or open System Settings → Privacy & Security → Accessibility, unlock if required, and enable WeaWM. Return to the WeaWM menu-bar item and choose the Accessibility status item to recheck; restart is not normally required. If permission is missing or revoked, WeaWM abandons any gesture, stops consuming input, removes the event tap, and leaves the mouse-accessible menu status available.

For troubleshooting, remove the existing privacy decision, relaunch, and grant it again:

```bash
tccutil reset Accessibility com.allcock.WeaWM
```

Then quit WeaWM, relaunch the consistently signed installed bundle, grant Accessibility again, and choose the Accessibility status item to recheck. If permission still does not attach, confirm that only one WeaWM copy is running and that `codesign -dvv "$HOME/Applications/WeaWM.app"` reports the expected stable authority and bundle identifier before resetting and granting again.

Launch at Login is **not** enabled by installation or first launch. Toggle it explicitly in the menu. This uses `SMAppService` and requires macOS 13+; macOS may expose the item under System Settings → General → Login Items.

For Secure Input, delayed gestures, bounded traces and automatic stack samples,
see [Debugging](DEBUGGING.md). Diagnostic runs leave the diagnostic app running;
quit it and launch the installed app normally to return to ordinary use.

## Uninstall

```bash
./scripts/uninstall.sh
```

This removes only `~/Applications/WeaWM.app`. Preserve configuration by default. To also remove WeaWM's configuration:

```bash
./scripts/uninstall.sh --remove-config
```

The script validates its narrowly scoped target before removal. Disable Launch at Login in the app before uninstalling. Accessibility permission can be reset separately with `tccutil` above.
