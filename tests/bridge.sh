#!/bin/bash
# Tests the bridge in Wine against a stand-in Steam library, or real Steam with --steam.
cd "$(dirname "$0")/.." || exit 1
export WINEPREFIX=$PWD/build/testpfx WINEDEBUG=err+all,fixme-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree,mshtml='
real="$HOME/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS"
steam=$PWD/build/fakesteam; [ "${1:-}" = --steam ] && steam=$real
# Same files the launcher puts in each game's prefix.
cp engine/run/lib/wine/x86_64-windows/lsteamclient.dll "$WINEPREFIX/drive_c/windows/system32/"
cp engine/run/lib/wine/i386-windows/lsteamclient.dll "$WINEPREFIX/drive_c/windows/syswow64/"
one() { # name, steam folder, exe, args
    local n=$1 s=$2; shift 2
    STEAM_COMPAT_CLIENT_INSTALL_PATH=$s SteamAppId=480 engine/run/bin/wine "$@" > "build/bridge-$n.log" 2>&1 & local p=$!
    ( sleep 40; kill $p 2>/dev/null ) & local k=$!; disown $k
    wait $p; local rc=$?; kill $k 2>/dev/null
    printf '== %s: exit %s\n%s\n' "$n" "$rc" "$(grep -E 'PASS|FAIL|pipe=|fakesteam|:err:' "build/bridge-$n.log")"; return $rc
}
pids=()
one 64bit "$steam" build/bridge64.exe & pids+=($!)
one 32bit "$steam" build/bridge32.exe & pids+=($!)
one 64bit-nosteam /nonexistent build/bridge64.exe none & pids+=($!)
one 32bit-nosteam /nonexistent build/bridge32.exe none & pids+=($!)
rc=0; for p in "${pids[@]}"; do wait "$p" || rc=1; done; exit $rc
