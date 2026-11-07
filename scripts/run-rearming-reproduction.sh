#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -ne 1 ]]; then
    echo "usage: $0 /absolute/path/WeaWM.app" >&2
    exit 2
fi
app_path="$1"
run_stamp="$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$repo_dir/build"
summary="$repo_dir/build/rearming-$run_stamp-summary.txt"
failed=0
for coverage in all cancel; do
    if [[ "$coverage" == all ]]; then iterations=73; else iterations=80; fi
    report_base="$repo_dir/build/rearming-$run_stamp-$coverage"
    echo "Starting overlay=on coverage=$coverage, $iterations exercises; report: $report_base.log"
    status=0
    WEAWM_PLACEMENT_REPORT="$report_base.log" \
    WEAWM_DIAGNOSTIC_REPORT="$report_base-app.log" \
    WEAWM_PAUSE_SAMPLE_DIR="$report_base-samples" \
    "$repo_dir/scripts/run-diagnostic-placement-test.sh" "$app_path" \
        --tracing on --sampling on --overlay on \
        --key-delay 0 --key-settling 0 --idle 0 \
        --seed 54321 --iterations "$iterations" --coverage "$coverage" --windows 20 --display 2 || status=$?
    echo "coverage=$coverage overlay=on exit=$status report=$report_base.log" | tee -a "$summary"
    if [[ "$status" -ne 0 ]]; then failed=1; fi
done
echo "Reproduction finished. Summary: $summary"
echo "WeaWM remains in diagnostic mode with overlay on. Restart normally after evidence collection."
exit "$failed"
