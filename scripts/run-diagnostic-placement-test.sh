#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -lt 1 ]]; then
    echo "usage: $0 /absolute/path/WeaWM.app [--tracing on|off] [--sampling on|off] [--overlay on|off] [placement test options]" >&2
    exit 2
fi
app_path="$1"
shift
tracing=on
sampling=on
overlay=""
test_args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --overlay)
            if [[ $# -lt 2 || ( "$2" != on && "$2" != off ) ]]; then
                echo "--overlay requires on or off." >&2
                exit 2
            fi
            overlay="$2"
            shift 2
            ;;
        --tracing)
            if [[ $# -lt 2 || ( "$2" != on && "$2" != off ) ]]; then
                echo "--tracing requires on or off." >&2
                exit 2
            fi
            tracing="$2"
            shift 2
            ;;
        --sampling)
            if [[ $# -lt 2 || ( "$2" != on && "$2" != off ) ]]; then
                echo "--sampling requires on or off." >&2
                exit 2
            fi
            sampling="$2"
            shift 2
            ;;
        --app-tracing)
            echo "Use --tracing on|off; app tracing metadata is set by this runner." >&2
            exit 2
            ;;
        *) test_args+=("$1"); shift ;;
    esac
done
if [[ "$app_path" != /* || ! -x "$app_path/Contents/MacOS/WeaWM" ]]; then
    echo "Supply an absolute path to a built WeaWM.app." >&2
    exit 2
fi
/usr/bin/codesign --verify --deep --strict "$app_path"
mkdir -p "$repo_dir/build"
diagnostic_log="${WEAWM_DIAGNOSTIC_REPORT:-$repo_dir/build/WeaWMGestureDiagnostics.log}"
ready_file="$repo_dir/build/WeaWMPlacementTest.ready"
if [[ "$tracing" == on && -f "$diagnostic_log" ]]; then
    echo "WARNING: This run replaces $diagnostic_log (and reuses its bounded .previous segment)." >&2
    echo "Press Control-C within 10 seconds to preserve those files first." >&2
    sleep 10
fi
diagnostic_session="$(/usr/bin/uuidgen)"
/usr/bin/osascript -e 'tell application id "com.allcock.WeaWM" to quit' 2>/dev/null || true
trace_path=""
sample_path=""
if [[ "$tracing" == on && "$sampling" == on ]]; then
    sample_path="${WEAWM_PAUSE_SAMPLE_DIR:-$repo_dir/build/WeaWMPauseSamples}"
fi
if [[ "$tracing" == on ]]; then trace_path="$diagnostic_log"; fi
/usr/bin/open -n "$app_path" --env "WEAWM_GESTURE_DIAGNOSTICS=$trace_path" --env "WEAWM_DIAGNOSTIC_SESSION=$diagnostic_session" --env "WEAWM_DIAGNOSTIC_READY_FILE=$ready_file" --env "WEAWM_PAUSE_SAMPLES=$sample_path" --env "WEAWM_VALIDATE_PAUSE_SAMPLER=" --env "WEAWM_TEST_OVERLAY=$overlay"
ready=false
for attempt in {1..15}; do
    if [[ -f "$ready_file" ]] && /usr/bin/grep -Fq "ready session=$diagnostic_session authorized=true tap=true" "$ready_file"; then
        ready=true
        break
    fi
    sleep 1
done
if [[ "$ready" != true ]]; then
    echo "WeaWM did not confirm diagnostic readiness with Accessibility permission and an enabled tap." >&2
    echo "Check $ready_file and Accessibility settings; test not started." >&2
    exit 1
fi
if [[ "$tracing" == on ]]; then
    echo "WeaWM diagnostics: $diagnostic_log (10 MiB maximum including .previous)"
    if [[ -n "$sample_path" ]]; then
        echo "Automatic pause samples: $sample_path (3 slots, 2 MiB each; at most one per minute)"
    else
        echo "Automatic pause sampling: off"
    fi
else
    echo "WeaWM detailed tracing: off (no stage logs or main-queue probe; startup readiness only)"
fi
test_args+=(--app-tracing "$tracing")
"$repo_dir/scripts/run-placement-test.sh" "${test_args[@]}"
