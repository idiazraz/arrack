#!/bin/bash
# Small DirectX 12 checks, then 12 seconds of loading and freeing memory while drawing.
cd "$(dirname "$0")/.." || exit 1
[ -d engine/dx12 ] || { echo "run bin/build-dx12 first"; exit 1; }
export WINEPREFIX=$PWD/build/testpfx-dx12 WINEDEBUG=-all DXMT_LOG_PATH=none WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree,mshtml=' PARTS=ld
rc=0
for t in dx12 dx12-churn; do # Wine is started directly because system tools strip DYLD_*
    DYLD_INSERT_LIBRARIES=$PWD/engine/dx12/lib/winbridge.dylib engine/dx12/bin/wine build/$t.exe > build/$t.log 2>&1 & p=$!
    ( sleep 90; kill -9 $p 2>/dev/null ) > /dev/null 2>&1 & k=$!; disown $k
    wait $p || rc=1; kill $k 2>/dev/null; grep -E '^(ok|FAIL|err)' build/$t.log; grep -q '^ok' build/$t.log && ! grep -q '^FAIL' build/$t.log || rc=1
done
exit $rc
