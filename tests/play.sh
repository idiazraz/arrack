#!/bin/bash
# Presses "Play" the way Steam does, with brand-new prefixes. Stand-in Steam, or --steam for the real one.
cd "$(dirname "$0")/.." || exit 1
t=$(mktemp -d "$PWD/build/play.XXXXXX") || exit 1; real="$HOME/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS"
# Use the just-built launcher, even if the installed engine predates this checkout.
cp -cRH "${ARRACK_ENGINE:-$PWD/engine/run}" "$t/engine" || exit 1
[ -d "$t/engine" ] && [ ! -L "$t/engine" ] || exit 1
export ARRACK_ENGINE="$t/engine"
new=(build/winsteam/*) # but keep Valve's steamclient files where bin/fetch-steamclient put them
grep -q arrack_room "$ARRACK_ENGINE/lib/winsteam/steamclient64.dll" || new=(build/winsteam/*.exe)
cp "${new[@]}" "$ARRACK_ENGINE/lib/winsteam/" || exit 1
steam=$PWD/build/fakesteam id=480; [ "${1:-}" = --steam ] && steam=$real id=0
tool="$PWD/addon/tools/arrack/./run"
one() { # bits
    local d="$t/My Games/$1 bit"; mkdir -p "$d/bin"; cp "build/game$1.exe" "$d/bin/game.exe"
    local data="$t/compatdata/$1" s=$SECONDS rc bad=0 log
    ( cd "$d" && STEAM_COMPAT_CLIENT_INSTALL_PATH=$steam STEAM_COMPAT_DATA_PATH=$data SteamAppId=$id SteamGameId=$id \
        "$tool" waitforexitandrun "$d/bin/game.exe" -novid "two words" ) & local p=$!
    ( sleep 45; kill $p 2>/dev/null ) & local k=$!; disown $k
    wait $p; rc=$?; kill $k 2>/dev/null; log=$(tr -d '\r' < "$data/arrack.log")
    want() { case "$log" in *"$2"*) ;; *) bad=1; echo "FAIL $1-bit: missing '$2'" ;; esac; }
    want "$1" "GAME PASS"; want "$1" "$1-bit steam-process=1 user=1"; want "$1" "arg=two words"; want "$1" "inside-steamclient=1"
    want "$1" "startup-answer=1"; want "$1" "steam-api-root=1"
    want "$1" "child done"; want "$1" "game finished, exit code 5"; want "$1" "$1 bit
arg="
    case "$log" in *"child done"*"game finished, exit code 5"*) ;; *) bad=1; echo "FAIL $1-bit: launcher did not wait for child" ;; esac
    [ $rc = 5 ] || { bad=1; echo "FAIL $1-bit: exit code $rc"; }
    [ $bad = 0 ] && echo "ok   $1-bit Play path, $((SECONDS-s))s" || { echo "$log" | tail -30; }
    if [ "$rc" = 143 ]; then WINEPREFIX="$data/pfx" "$ARRACK_ENGINE/bin/wineserver" -k; fi
    WINEPREFIX="$data/pfx" "$ARRACK_ENGINE/bin/wineserver" -w & local w=$!; ( sleep 8; kill $w 2>/dev/null ) & wait $w 2>/dev/null
    return $bad
}
one 64 & a=$!; one 32 & b=$!; rc=0; wait $a || rc=1; wait $b || rc=1
if [ $rc = 0 ]; then rm -rf "$t"; else echo "kept $t"; fi; exit $rc
