#!/bin/bash
# Render-only probe. No microphone access or Steam session required.
set -eu
cd "$(dirname "$0")/.."
engine=${ARRACK_ENGINE:-$PWD/engine/run}
t=$(mktemp -d "$PWD/build/audio.XXXXXX")
cp -cR "$engine/template" "$t/pfx"
export WINEPREFIX="$t/pfx" WINEDEBUG=-all ARRACK_SOUND_LOG=1
export WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree,mshtml='
for busy in 0 4; do
    log="$t/output-$busy.log"
    DYLD_INSERT_LIBRARIES="$PWD/build/winbridge.dylib" "$engine/bin/wine" build/sound.exe 5 2 "$busy" >"$log" 2>&1 &
    pid=$!
    ( sleep 30; kill "$pid" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    timer=$!
    rc=0; wait "$pid" || rc=$?
    kill "$timer" 2>/dev/null || :
    wait "$timer" 2>/dev/null || :
    if [ "$rc" != 0 ] || ! grep -q '^period ' "$log"; then
        echo "Audio probe failed (exit $rc). See $log" >&2; exit 1
    fi
    grep -E '^(period |blocks )' "$log"; echo
done
"$engine/bin/wineserver" -w
rm -rf "$t"
