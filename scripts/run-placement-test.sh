#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
"$repo_dir/scripts/build-placement-test-app.sh" debug
report_path="$(mktemp "${TMPDIR:-/tmp}/weawm-placement-report.XXXXXX")"
trap '/bin/rm -f "$report_path"' EXIT
app_path="$repo_dir/build/WeaWMPlacementTestApp.app"
open -W -n "$app_path" --args "$@" --report "$report_path"
cat "$report_path"
grep -Eq '^PASS seed=[0-9]+ completed=[0-9]+$' "$report_path"
