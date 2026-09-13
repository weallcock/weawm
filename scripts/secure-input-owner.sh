#!/bin/bash
set -euo pipefail

usage() {
    echo "usage: $0" >&2
    echo "Reports the process that currently owns macOS Secure Event Input." >&2
}

if [[ $# -ne 0 ]]; then
    usage
    exit 2
fi

registry="$(/usr/sbin/ioreg -l -w 0 2>/dev/null)" || {
    echo "Could not read the macOS I/O Registry." >&2
    exit 2
}

owner_pid="$(printf '%s\n' "$registry" | /usr/bin/sed -nE 's/.*"kCGSSessionSecureInputPID"[[:space:]]*=[[:space:]]*([0-9]+).*/\1/p' | /usr/bin/head -n 1)"

if [[ -z "$owner_pid" ]]; then
    echo "Secure Event Input is not enabled."
    exit 0
fi

echo "Secure Event Input owner PID: $owner_pid"
if ! /bin/ps -p "$owner_pid" -o pid=,user=,comm=; then
    echo "The owner process exited before it could be identified." >&2
fi
