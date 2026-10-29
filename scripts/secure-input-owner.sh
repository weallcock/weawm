#!/bin/bash
set -euo pipefail
if [[ $# -ne 0 ]]; then
    echo "usage: $0" >&2
    exit 2
fi
# Use the API for active state. Registry entries can outlive their assertion.
# Run from a normal Terminal session: sandboxed API checks can report false.
if ! active="$(/usr/bin/swift -e 'import Carbon; print(IsSecureEventInputEnabled() ? "true" : "false")')"; then
    echo "Could not query Secure Input (Swift command-line tools are required). State unknown." >&2
    exit 2
fi
case "$active" in
    true) echo "Secure Input: enabled (keyboard event taps may be blocked)." ;;
    false) echo "Secure Input: disabled." ;;
    *) echo "Unexpected Secure Input response; state unknown." >&2; exit 2 ;;
esac
if ! registry="$(/usr/sbin/ioreg -l -w 0 2>/dev/null)"; then
    echo "Could not read registry owner hints; active state above is still valid." >&2
    exit 0
fi
owner_pids="$(printf '%s\n' "$registry" | /usr/bin/sed -nE 's/.*"kCGSSessionSecureInputPID"[[:space:]]*=[[:space:]]*([0-9]+).*/\1/p' | /usr/bin/sort -u)"
if [[ -z "$owner_pids" ]]; then
    echo "No registry owner hint available; this does not establish ownership."
else
    echo "Registry owner hints (may be stale or from another session; not proof of ownership):"
    while IFS= read -r owner_pid; do
        echo "PID: $owner_pid"
        /bin/ps -p "$owner_pid" -o pid=,user=,comm= || echo "Process no longer exists or is inaccessible."
    done <<< "$owner_pids"
fi
echo "Run from a normal Terminal, not a sandbox; sandboxed checks may incorrectly report disabled."
