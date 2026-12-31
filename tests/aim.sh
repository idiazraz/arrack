#!/bin/bash
# Aims with a made-up mouse at several spots, with ARRACK_SCREEN on a scaled desktop. Takes over the mouse for about a minute,
# inside its own black window. Needs Accessibility permission for the terminal. ARRACK_ENGINE picks another engine.
cd "$(dirname "$0")/.." || exit 1
e=${ARRACK_ENGINE:-$PWD/engine/patched} t=$(mktemp -d "$PWD/build/aim.XXXXXX") || exit 1
export WINEPREFIX=$t/pfx WINEDEBUG=-all ARRACK_SCREEN=${ARRACK_SCREEN:-2560x1440}
trap '"$e/bin/wineserver" -k 2>/dev/null; "$e/bin/wineserver" -w 2>/dev/null; rm -rf "$t"' EXIT
"$e/bin/wine" wineboot -i >/dev/null 2>&1; rc=0
# shellcheck disable=SC2086 # several arguments
one() { # program, its arguments, the mover's arguments
    "$e/bin/wine" "build/$1.exe" $2 > "$t/out" 2>/dev/null & local p=$!
    for _ in $(seq 200); do grep -q ready "$t/out" && break; sleep .1; done; sleep 1
    build/aim $3 || echo "the mouse mover stopped: $?"
    wait $p || rc=1; tr -d '\r' < "$t/out"
}
for spot in "1280 611" "1281 613 raw" "1280 719"; do one aim "$spot"; done
one edge "0 0 2560 1440" "edge 170"; one edge "101 103 301 303" "edge 30"; one edge "1280 611 1281 612" "edge 10"
exit $rc
