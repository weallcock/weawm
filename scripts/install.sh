#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
install_root="${WEAWM_INSTALL_DIR:-$HOME/Applications}"
target="$install_root/WeaWM.app"
"$repo_dir/scripts/build.sh" release
mkdir -p "$install_root"
if [[ -e "$target" && ! -d "$target/Contents" ]]; then echo "Refusing to replace unexpected path: $target" >&2; exit 1; fi
staging_dir="$(mktemp -d "$install_root/.WeaWM-install.XXXXXX")"
trap 'rm -rf "$staging_dir"' EXIT
staged_app="$staging_dir/WeaWM.app"
ditto "$repo_dir/build/WeaWM.app" "$staged_app"
codesign --verify --deep --strict --verbose=2 "$staged_app"
/usr/bin/osascript -e 'tell application id "com.allcock.WeaWM" to quit' 2>/dev/null || true
# ditto merges directory trees, which can leave obsolete resources inside an
# existing app bundle and invalidate its signature. Replace this exact bundle.
rm -rf "$target"
mv "$staged_app" "$target"
codesign --verify --deep --strict --verbose=2 "$target"
echo "Installed $target. Launch with: open '$target'"
