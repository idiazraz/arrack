#!/bin/bash
# Run one make target; on failure, put the end of its output in the GitHub annotation.
set -uo pipefail
log=$(mktemp)
make "$1" 2>&1 | tee "$log" && exit 0
msg=$(grep -aviE '^ok ' "$log" | tail -25 | sed 's/%/%25/g' | awk '{printf "%s%%0A", $0}')
echo "::error title=make $1::$msg"
exit 1
