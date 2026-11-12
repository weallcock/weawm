#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
placement_log="${WEAWM_PLACEMENT_REPORT:-$repo_dir/build/WeaWMPlacementTest.log}"
if [[ -f "$placement_log" ]]; then
    echo "WARNING: This run will overwrite the previous log: $placement_log" >&2
    echo "Press Control-C within 10 seconds to stop and save it elsewhere." >&2
    sleep 10
fi
app_path="$repo_dir/build/WeaWMPlacementTestApp.app"
binary_path="$app_path/Contents/MacOS/WeaWMPlacementTestApp"
needs_build=true
if [[ "${WEAWM_REBUILD_PLACEMENT_TEST:-0}" != 1 && -x "$binary_path" ]] && /usr/bin/codesign --verify --deep --strict "$app_path" >/dev/null 2>&1; then
    if [[ ! "$repo_dir/Package.swift" -nt "$binary_path" && ! "$repo_dir/Resources/PlacementTestInfo.plist" -nt "$binary_path" && ! "$repo_dir/scripts/build-placement-test-app.sh" -nt "$binary_path" ]] && [[ -z "$(/usr/bin/find "$repo_dir/Sources" -type f -newer "$binary_path" -print -quit)" ]]; then
        needs_build=false
    fi
fi
if [[ "$needs_build" == true ]]; then
    "$repo_dir/scripts/build-placement-test-app.sh" debug
else
    echo "Using verified existing placement-test build: $app_path"
fi
# A nightly batch may finish startup at the cutoff; never inject a new test late.
if [[ -n "${WEAWM_TEST_START_DEADLINE:-}" ]]; then
    if [[ ! "$WEAWM_TEST_START_DEADLINE" =~ ^[0-9]+$ ]]; then
        echo "WEAWM_TEST_START_DEADLINE must be an epoch second." >&2
        exit 2
    fi
    if [[ $(date +%s) -ge "$WEAWM_TEST_START_DEADLINE" ]]; then
        echo "Nightly start cutoff reached; test not launched."
        exit 3
    fi
fi
open -W -n "$app_path" --args "$@" --report "$placement_log"
tail -n 20 "$placement_log"
echo "Full log path: $placement_log"
grep -Eq '^(PASS seed=[0-9]+ completed=[0-9]+ time=.+|STOP seed=[0-9]+ completed=[0-9]+ reason=.+)$' "$placement_log"
