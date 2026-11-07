#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "usage: $0 /absolute/path/WeaWM.app [iterations-per-setting=2000]" >&2
    exit 2
fi
app_path="$1"
iterations="${2:-2000}"
if [[ ! "$iterations" =~ ^[1-9][0-9]*$ ]]; then
    echo "Iterations must be positive." >&2
    exit 2
fi
run_stamp="$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$repo_dir/build"
summary="$repo_dir/build/zero-overlay-$run_stamp-summary.txt"
failed=0
for overlay in on off; do
    report_base="$repo_dir/build/zero-overlay-$run_stamp-$overlay"
    echo "Starting overlay=$overlay, $iterations exercises; report: $report_base.log"
    status=0
    WEAWM_PLACEMENT_REPORT="$report_base.log" \
    WEAWM_DIAGNOSTIC_REPORT="$report_base-app.log" \
    WEAWM_PAUSE_SAMPLE_DIR="$report_base-samples" \
    "$repo_dir/scripts/run-diagnostic-placement-test.sh" "$app_path" \
        --tracing on --sampling on --overlay "$overlay" \
        --key-delay 0 --key-settling 0 --idle 0 \
        --seed 54321 --iterations "$iterations" --coverage all --windows 20 --display 2 || status=$?
    echo "overlay=$overlay exit=$status report=$report_base.log" | tee -a "$summary"
    if [[ "$status" -ne 0 ]]; then failed=1; fi
done
echo "Comparison finished. Summary: $summary"
echo "WeaWM remains in diagnostic mode with overlay off; restart normally after collecting evidence."
exit "$failed"
