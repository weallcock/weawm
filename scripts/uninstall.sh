#!/bin/bash
set -euo pipefail
install_root="${WEAWM_INSTALL_DIR:-$HOME/Applications}"
target="$install_root/WeaWM.app"
if [[ "$target" != */Applications/WeaWM.app ]]; then echo "Refusing unsafe target: $target" >&2; exit 1; fi
if [[ -d "$target" ]]; then /usr/bin/osascript -e 'tell application "WeaWM" to quit' 2>/dev/null || true; /bin/rm -rf "$target"; echo "Removed $target"; else echo "WeaWM is not installed at $target"; fi
if [[ "${1:-}" == "--remove-config" ]]; then config_dir="$HOME/Library/Application Support/WeaWM"; [[ "$config_dir" == */Library/Application\ Support/WeaWM ]] || exit 1; /bin/rm -rf "$config_dir"; echo "Removed configuration $config_dir"; fi
