#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
configuration="${1:-debug}"
case "$configuration" in
    debug|release) set -- -c "$configuration" ;;
    diagnostics) set -- -c release --scratch-path .build/diagnostics -Xswiftc -DWEAWM_DIAGNOSTICS ;;
    *) echo "usage: $0 [debug|release|diagnostics]" >&2; exit 2 ;;
esac
cd "$repo_dir"
swift build "$@" --product WeaWM
binary_path="$(swift build "$@" --show-bin-path)/WeaWM"
app_dir="$repo_dir/build/WeaWM.app"
if [[ "$app_dir" != "$repo_dir/build/WeaWM.app" ]]; then echo "Refusing unsafe build path: $app_dir" >&2; exit 1; fi
/bin/rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources/Documentation"
cp "$binary_path" "$app_dir/Contents/MacOS/WeaWM"
cp "$repo_dir/Resources/Info.plist" "$app_dir/Contents/Info.plist"
cp "$repo_dir/README.md" "$repo_dir/LICENSE" "$repo_dir/docs/"*.md "$app_dir/Contents/Resources/Documentation/"
identity="${WEAWM_CODESIGN_IDENTITY:-WeaWM Local Code Signing}"
if ! security find-identity -v -p codesigning | grep -Fq "\"$identity\""; then
    cat >&2 <<EOF
No usable code-signing identity named "$identity" was found.

Run ./scripts/setup-signing.sh once, or set WEAWM_CODESIGN_IDENTITY to an
existing Developer ID/Application Development identity. Ad-hoc signing is
intentionally disabled because it does not provide a stable Accessibility
identity across rebuilds.
EOF
    exit 1
fi
codesign --force --sign "$identity" --identifier com.allcock.WeaWM "$app_dir"
codesign --verify --deep --strict --verbose=2 "$app_dir"
echo "Built $app_dir"
