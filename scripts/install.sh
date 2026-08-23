#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
install_root="${WEAWM_INSTALL_DIR:-$HOME/Applications}"
target="$install_root/WeaWM.app"
"$repo_dir/scripts/build.sh" release
mkdir -p "$install_root"
if [[ -e "$target" && ! -d "$target/Contents" ]]; then echo "Refusing to replace unexpected path: $target" >&2; exit 1; fi
/usr/bin/osascript -e 'tell application id "com.allcock.WeaWM" to quit' 2>/dev/null || true
ditto "$repo_dir/build/WeaWM.app" "$target"
codesign --verify --deep --strict --verbose=2 "$target"
echo "Installed $target. Launch with: open '$target'"
