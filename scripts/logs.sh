#!/bin/bash
set -euo pipefail
/usr/bin/log stream --style compact --predicate 'subsystem == "com.allcock.WeaWM"'
