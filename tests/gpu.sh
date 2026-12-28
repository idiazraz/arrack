#!/bin/bash
# Runs the D3D11 test offscreen and in a window, side by side.
cd "$(dirname "$0")/.." || exit 1
engine=${ARRACK_ENGINE:-$PWD/engine/run}
prefix=$(mktemp -d "$PWD/build/gpu.XXXXXX") || exit 1
cp -cR "$engine/template" "$prefix/pfx" || exit 1
export WINEPREFIX="$prefix/pfx" WINEDEBUG=err+all,fixme-all DXMT_LOG_PATH=none
export WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree,mshtml='
rm -f build/window.png
one() { # name, args...: Wine is started directly because system tools strip DYLD_*
    local name=$1; shift
    DYLD_INSERT_LIBRARIES=$PWD/build/winbridge.dylib:$PWD/build/capture.dylib \
        "$engine/bin/wine" build/d3d11.exe "$@" > "build/$name.log" 2>&1 & local p=$!
    ( sleep 45; kill $p 2>/dev/null ) > /dev/null 2>&1 & local k=$!; disown $k
    wait $p; local rc=$?; kill $k 2>/dev/null
    echo "== $name: exit $rc"; grep -E '^(err|warn|adapter|DXMT|centre|PASS|FAIL|capture|arrack|[0-9]+ frames)|:err:' "build/$name.log"
    return $rc
}
one offscreen & a=$!
ARRACK_CAPTURE=$PWD/build/window.png one window window & b=$!
rc=0; wait $a || rc=1; wait $b || rc=1
"$engine/bin/wineserver" -w
if [ "$rc" = 0 ]; then rm -rf "$prefix"; fi
exit $rc
