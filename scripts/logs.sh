#!/bin/bash
set -euo pipefail
/usr/bin/log stream --level info --style compact --predicate 'subsystem == "com.allcock.WeaWM"'
