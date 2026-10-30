#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -lt 1 ]]; then
    echo "usage: $0 /absolute/path/WeaWM.app [placement test options]" >&2
    exit 2
fi
app_path="$1"
shift
if [[ "$app_path" != /* || ! -x "$app_path/Contents/MacOS/WeaWM" ]]; then
    echo "Supply an absolute path to a built WeaWM.app." >&2
    exit 2
fi
/usr/bin/codesign --verify --deep --strict "$app_path"
mkdir -p "$repo_dir/build"
diagnostic_log="$repo_dir/build/WeaWMGestureDiagnostics.log"
if [[ -f "$diagnostic_log" ]]; then
    echo "WARNING: This run replaces $diagnostic_log (and reuses its bounded .previous segment)." >&2
    echo "Press Control-C within 10 seconds to preserve those files first." >&2
    sleep 10
fi
diagnostic_session="$(/usr/bin/uuidgen)"
/usr/bin/osascript -e 'tell application id "com.allcock.WeaWM" to quit' 2>/dev/null || true
/usr/bin/open -n "$app_path" --env "WEAWM_GESTURE_DIAGNOSTICS=$diagnostic_log" --env "WEAWM_DIAGNOSTIC_SESSION=$diagnostic_session"
ready=false
for attempt in {1..15}; do
    if [[ -f "$diagnostic_log" ]] && /usr/bin/grep -Fq "ready session=$diagnostic_session authorized=true tap=true" "$diagnostic_log"; then
        ready=true
        break
    fi
    sleep 1
done
if [[ "$ready" != true ]]; then
    echo "WeaWM did not confirm diagnostic readiness with Accessibility permission and an enabled tap." >&2
    echo "Check $diagnostic_log and Accessibility settings; test not started." >&2
    exit 1
fi
echo "WeaWM diagnostics: $diagnostic_log (10 MiB maximum including .previous)"
"$repo_dir/scripts/run-placement-test.sh" "$@"
