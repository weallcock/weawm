#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
configuration="${1:-debug}"
case "$configuration" in debug|release) ;; *) echo "usage: $0 [debug|release]" >&2; exit 2;; esac
cd "$repo_dir"
swift build -c "$configuration" --product WeaWMPlacementTestApp
binary_path="$(swift build -c "$configuration" --show-bin-path)/WeaWMPlacementTestApp"
app_dir="$repo_dir/build/WeaWMPlacementTestApp.app"
if [[ "$app_dir" != "$repo_dir/build/WeaWMPlacementTestApp.app" ]]; then echo "Refusing unsafe build path: $app_dir" >&2; exit 1; fi
/bin/rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS"
cp "$binary_path" "$app_dir/Contents/MacOS/WeaWMPlacementTestApp"
cp "$repo_dir/Resources/PlacementTestInfo.plist" "$app_dir/Contents/Info.plist"
identity="${WEAWM_CODESIGN_IDENTITY:-WeaWM Local Code Signing}"
if ! security find-identity -v -p codesigning | grep -Fq "\"$identity\""; then
    echo "No usable code-signing identity named '$identity' was found." >&2
    exit 1
fi
codesign --force --sign "$identity" --identifier com.allcock.WeaWM.PlacementTest "$app_dir"
codesign --verify --deep --strict --verbose=2 "$app_dir"
echo "Built $app_dir"
