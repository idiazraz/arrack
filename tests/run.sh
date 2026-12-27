#!/bin/bash
# Tests arrack-run against a fake Wine.
set -u
here=$(cd "$(dirname "$0")/.." && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
export ARRACK_HOME="$t/home dir"; export ARRACK_ENGINE="$t/engine dir"; mkdir -p "$ARRACK_ENGINE/bin" "$ARRACK_ENGINE/lib" "$t/My Game"
clang -arch x86_64 -dynamiclib -x c -o "$ARRACK_ENGINE/lib/winbridge.dylib" /dev/null
cat > "$ARRACK_ENGINE/bin/wine" <<'W'
#!/bin/bash
[ "$1" = wineboot ] && { mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; echo booted; exit; }
echo "prefix=$WINEPREFIX"; echo "ovr=$WINEDLLOVERRIDES"; echo "app=$SteamAppId"; echo "cwd=$PWD"
echo "hud=${MTL_HUD_ENABLED:-0}"; for a in "$@"; do echo "arg=$a"; done; exit 7
W
printf '#!/bin/bash\n' > "$ARRACK_ENGINE/bin/wineserver"; chmod +x "$ARRACK_ENGINE/bin/wineserver"
w="$ARRACK_ENGINE/lib/wine"; mkdir -p "$w/x86_64-windows" "$w/i386-windows" "$ARRACK_ENGINE/lib/winsteam"
for f in wine/x86_64-windows/lsteamclient.dll wine/i386-windows/lsteamclient.dll winsteam/steam.exe winsteam/steamclient.dll winsteam/steamclient64.dll; do echo "$f" > "$ARRACK_ENGINE/lib/$f"; done
chmod +x "$ARRACK_ENGINE/bin/wine"; g="$t/My Game/game.exe"; touch "$g"
n=0; bad=0; r="$here/bin/arrack-run"
has() { n=$((n+1)); case "$out" in *"$2"*) ;; *) bad=$((bad+1)); echo "FAIL $1: wanted '$2' in: $out" ;; esac; }
out=$("$r" --appid 620 hud=1 "$g" -novid "two words" 2>&1); rc=$?
n=$((n+1)); [ $rc = 7 ] || { bad=$((bad+1)); echo "FAIL rc=$rc"; }
has prefix "prefix=$ARRACK_HOME/compatdata/620/pfx"; has overrides "ovr=winemenubuilder.exe=d"
has appid "app=620"; has cwd "/My Game"; has hud "hud=1"; has args "arg=two words"
has "first run" booted; has "steam.exe" 'arg=C:\Program Files (x86)\Steam\steam.exe'
n=$((n+1)); cmp -s "$w/i386-windows/lsteamclient.dll" "$ARRACK_HOME/compatdata/620/pfx/drive_c/windows/syswow64/lsteamclient.dll" || { bad=$((bad+1)); echo "FAIL bridge not installed"; }
out=$("$r" --appid 620 "$g" 2>&1); n=$((n+1)); case "$out" in *booted*) bad=$((bad+1)); echo "FAIL set up twice" ;; esac
out=$("$r" --appid ../x "$g" 2>&1); has "path in appid" "bad or missing appid"
out=$("$r" --appid 2>&1); has "missing value" "needs a value"
out=$("$r" --appid 620 "$t/none.exe" 2>&1); has "missing game" "game not found"
out=$(cd "$t/My Game" && "$r" --appid 620 game.exe 2>&1); has "relative path" "arg=$t/My Game/game.exe"
tool="$here/addon/tools/arrack/run"
out=$(STEAM_COMPAT_DATA_PATH="$t/data dir" SteamAppId=620 "$tool" waitforexitandrun "$g" -x 2>&1); rc=$?; out=$(cat "$t/data dir/arrack.log"); has "Steam tool prefix" "prefix=$t/data dir/pfx"; has "Steam tool args" "arg=-x"
n=$((n+1)); [ $rc = 7 ] || { bad=$((bad+1)); echo "FAIL tool rc=$rc"; }
out=$(SteamAppId=620 "$tool" run "$g" 2>&1); has "Steam tool without data path" "is not set"
rm "$ARRACK_ENGINE/lib/winbridge.dylib"; out=$("$r" --appid 620 "$g" 2>&1); has "missing adapter" "window adapter missing"
echo "$((n-bad))/$n checks passed"; [ $bad = 0 ]
