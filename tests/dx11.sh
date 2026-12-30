#!/bin/bash
# Pixel checks for patched DXMT. Keep them separate from the stock smoke test.
set -eu
cd "$(dirname "$0")/.."
engine=${ARRACK_ENGINE:-$PWD/engine/patched}
[ -x "$engine/bin/wine" ] || { echo "Run bin/build-patched first" >&2; exit 1; }
t=$(mktemp -d "$PWD/build/dx11.XXXXXX")
cp -cR "$engine/template" "$t/pfx"
export WINEPREFIX="$t/pfx" WINEDEBUG=-all DXMT_LOG_PATH=none
export WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree,mshtml='
for test in ${*:-bias cbuffer clear cracks rebind empty uploads loops outputs refused tess}; do
    log="$t/$test.log"
    limit=45; [ "$test" = tess ] && limit=120
    DYLD_INSERT_LIBRARIES="$PWD/build/winbridge.dylib" "$engine/bin/wine" "build/$test.exe" >"$log" 2>&1 &
    pid=$!
    ( sleep "$limit"; kill "$pid" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    timer=$!
    rc=0; wait "$pid" || rc=$?
    kill "$timer" 2>/dev/null || :
    wait "$timer" 2>/dev/null || :
    if [ "$rc" != 0 ] || ! grep -q '^ok' "$log"; then
        echo "FAIL $test ($rc), see $log" >&2; tail -5 "$log"; exit 1
    fi
    echo "PASS $test ($(grep -c '^ok' "$log") checks)"
done
"$engine/bin/wineserver" -w
rm -rf "$t"
