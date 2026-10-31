#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
placement_log="$repo_dir/build/WeaWMPlacementTest.log"
if [[ -f "$placement_log" ]]; then
    echo "WARNING: This run will overwrite the previous log: $placement_log" >&2
    echo "Press Control-C within 10 seconds to stop and save it elsewhere." >&2
    sleep 10
fi
"$repo_dir/scripts/build-placement-test-app.sh" debug
app_path="$repo_dir/build/WeaWMPlacementTestApp.app"
open -W -n "$app_path" --args "$@" --report "$placement_log"
tail -n 20 "$placement_log"
echo "Full log path: $placement_log"
grep -Eq '^(PASS seed=[0-9]+ completed=[0-9]+ time=.+|STOP seed=[0-9]+ completed=[0-9]+ reason=.+)$' "$placement_log"
