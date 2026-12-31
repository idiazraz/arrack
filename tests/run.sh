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
out=$("$r" --appid 235460 "$g" 2>&1)
has "Metal Gear respects a custom engine" "app=235460"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$t/steam"
mkdir -p "$t/steam/logs"
printf '%s\n' '[2026-12-28 14:03:30] [AppID 620] Skipping download of file PRIVATE to our platform, failed to resolve path' > "$t/steam/logs/cloud_log.txt"
out=$("$here/bin/check-cloud" 62); has "cloud ID exact match" "No matching errors"
out=$(STEAM_COMPAT_CLIENT_INSTALL_PATH="$t/steam/Steam.AppBundle/Steam/Contents/MacOS" "$here/bin/check-cloud" 620); status=$?
has "cloud log fallback from AppBundle" "1 unresolved download"
n=$((n+1)); if [ "$status" != 1 ] || [[ $out == *PRIVATE* ]]; then echo "FAIL cloud fallback status or privacy"; bad=$((bad+1)); fi
printf '%s\n' '[2026-12-28 14:03:31] [AppID 621]     Skipping rule 4 because ResolvePath (WinAppDataLocal, PRIVATE) failed' '[2026-12-28 14:03:32] [AppID 621] Successfully synced to ChangeNumber 0' >> "$t/steam/logs/cloud_log.txt"
out=$("$here/bin/check-cloud" 621); status=$?
has "skipped cloud rule despite reported sync" "1 skipped sync rules"
n=$((n+1)); if [ "$status" != 1 ] || [[ $out == *PRIVATE* ]]; then echo "FAIL cloud rule privacy or status"; bad=$((bad+1)); fi
tool="$here/addon/tools/arrack/run"
out=$(STEAM_COMPAT_DATA_PATH="$t/data dir" SteamAppId=620 "$tool" waitforexitandrun "$g" -x 2>&1); rc=$?; out=$(cat "$t/data dir/arrack.log"); has "Steam tool prefix" "prefix=$t/data dir/pfx"; has "Steam tool args" "arg=-x"
has "profile launch options" $'arg=-x\narg=-force_vendor_id\narg=0x10DE'
printf 'ARRACK_ARGS=-one *\n' > "$t/data dir/settings"
STEAM_COMPAT_DATA_PATH="$t/data dir" SteamAppId=620 "$tool" waitforexitandrun "$g" -x >/dev/null 2>&1; out=$(cat "$t/data dir/arrack.log")
has "settings replace profile launch options" $'arg=-x\narg=-one\narg=*'; rm "$t/data dir/settings"
STEAM_COMPAT_DATA_PATH="$t/data dir" SteamAppId=620 ARRACK_NO_PROFILE=1 "$tool" waitforexitandrun "$g" -x >/dev/null 2>&1; out=$(cat "$t/data dir/arrack.log")
n=$((n+1)); case "$out" in *force_vendor*) bad=$((bad+1)); echo "FAIL launch options without a profile";; esac
STEAM_COMPAT_DATA_PATH="$t/data dir" SteamAppId=620 "$tool" waitforexitandrun "$g" -x >/dev/null 2>&1; out=$(cat "$t/data dir/arrack.log")
has "cloud warning" "1 unresolved download"
n=$((n+1)); case "$out" in *PRIVATE*) bad=$((bad+1)); echo "FAIL private filename logged";; esac
n=$((n+1)); [ $rc = 7 ] || { bad=$((bad+1)); echo "FAIL tool rc=$rc"; }
out=$(SteamAppId=620 "$tool" run "$g" 2>&1); has "Steam tool without data path" "is not set"
rm "$ARRACK_ENGINE/lib/winbridge.dylib"; out=$("$r" --appid 620 "$g" 2>&1); has "missing adapter" "window adapter missing"
# Cloud link & non-destructive pre-sync checks
wineuser=${USER:-$(id -un)}
pfx620="$ARRACK_HOME/compatdata/620/pfx"
n=$((n+1))
if [ "$(readlink "$pfx620/drive_c/users/steamuser")" != "$wineuser" ] ||
   [ "$(readlink "$pfx620/drive_c/users/$wineuser/My Documents")" != "Documents" ] ||
   [ "$(readlink "$pfx620/drive_c/users/$wineuser/Application Data")" != "AppData/Roaming" ] ||
   [ "$(readlink "$pfx620/drive_c/users/$wineuser/Local Settings/Application Data")" != "../AppData/Local" ]; then
    bad=$((bad+1)); echo "FAIL cloud symlinks missing or wrong"
fi
# Recreate missing bridge so subsequent arrack-run calls work
clang -arch x86_64 -dynamiclib -x c -o "$ARRACK_ENGINE/lib/winbridge.dylib" /dev/null
# Pre-populated Steam Cloud directory before first launch must merge without overwriting or failing
mkdir -p "$ARRACK_HOME/compatdata/622/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game"
printf 'cloud-data' > "$ARRACK_HOME/compatdata/622/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/save.bin"
mkdir -p "$ARRACK_ENGINE/template/drive_c/windows/syswow64"
printf 'template-reg' > "$ARRACK_ENGINE/template/system.reg"
out=$("$r" --appid 622 "$g" 2>&1); rc=$?
n=$((n+1))
if [ $rc != 7 ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/622/pfx/drive_c/users/$wineuser/AppData/Local/Game/save.bin" 2>/dev/null)" != "cloud-data" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/622/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/save.bin" 2>/dev/null)" != "cloud-data" ]; then
    bad=$((bad+1)); echo "FAIL pre-populated cloud dir merge (rc=$rc): $out"
fi
# Conflict preservation (two-phase atomic): neither conflicting nor sibling files move out
mkdir -p "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/$wineuser/AppData/Local/Game"
printf 'local-save' > "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/$wineuser/AppData/Local/Game/save.bin"
mkdir -p "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game"
printf 'cloud-conflict' > "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/save.bin"
printf 'cloud-other' > "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/other.bin"
out=$("$r" --appid 623 "$g" 2>&1); rc=$?
n=$((n+1))
if [ $rc != 7 ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/$wineuser/AppData/Local/Game/save.bin" 2>/dev/null)" != "local-save" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/save.bin" 2>/dev/null)" != "cloud-conflict" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/steamuser/Local Settings/Application Data/Game/other.bin" 2>/dev/null)" != "cloud-other" ] ||
   [ -e "$ARRACK_HOME/compatdata/623/pfx/drive_c/users/$wineuser/AppData/Local/Game/other.bin" ] ||
   [[ $out != *"kept existing users/steamuser untouched"* ]]; then
    bad=$((bad+1)); echo "FAIL cloud atomic conflict preservation (rc=$rc): $out"
fi
# Modern paths + byte-identical duplicate deduplication -> symlink created
mkdir -p "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/AppData/Local/Same"
printf 'same-data' > "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/AppData/Local/Same/dup.sav"
mkdir -p "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/Documents/Modern"          "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/AppData/Local/Modern"          "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/AppData/Roaming/Modern"          "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/Local Settings/Application Data/Same"
printf 'mod-a' > "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/Documents/Modern/a.sav"
printf 'mod-b' > "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/AppData/Local/Modern/b.sav"
printf 'mod-c' > "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/AppData/Roaming/Modern/c.sav"
printf 'same-data' > "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser/Local Settings/Application Data/Same/dup.sav"
out=$("$r" --appid 624 "$g" 2>&1); rc=$?
n=$((n+1))
if [ $rc != 7 ] ||
   [ "$(readlink "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/steamuser")" != "$wineuser" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/Documents/Modern/a.sav" 2>/dev/null)" != "mod-a" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/AppData/Local/Modern/b.sav" 2>/dev/null)" != "mod-b" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/AppData/Roaming/Modern/c.sav" 2>/dev/null)" != "mod-c" ] ||
   [ "$(cat "$ARRACK_HOME/compatdata/624/pfx/drive_c/users/$wineuser/AppData/Local/Same/dup.sav" 2>/dev/null)" != "same-data" ]; then
    bad=$((bad+1)); echo "FAIL modern cloud merge & dedup (rc=$rc): $out"
fi
# Engine auto-selection precedence: ARRACK_ENGINE > engine/patched > engine/mgrr (235460) > engine/run
frepo="$t/fake repo"
mkdir -p "$frepo/bin" "$frepo/engine/run/bin" "$frepo/engine/run/lib/wine/x86_64-windows" "$frepo/engine/run/lib/wine/i386-windows" "$frepo/engine/run/lib/winsteam"
cp "$r" "$frepo/bin/arrack-run"
cp -R "$frepo/engine/run" "$frepo/engine/patched"
for eng in run patched; do
    ed="$frepo/engine/$eng"
    cp "$ARRACK_ENGINE/lib/winbridge.dylib" "$ed/lib/winbridge.dylib"
    printf '#!/bin/bash
[ "$1" = wineboot ] && { mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; exit; }
echo "picked=%s"
exit 7
' "$eng" > "$ed/bin/wine"
    chmod +x "$ed/bin/wine"
    printf '#!/bin/bash
' > "$ed/bin/wineserver"; chmod +x "$ed/bin/wineserver"
    for f in wine/x86_64-windows/lsteamclient.dll wine/i386-windows/lsteamclient.dll winsteam/steam.exe winsteam/steamclient.dll winsteam/steamclient64.dll; do echo "$f" > "$ed/lib/$f"; done
done
out=$(env -u ARRACK_ENGINE "$frepo/bin/arrack-run" --appid 620 "$g" 2>&1); has "auto-select patched (620)" "picked=patched"
out=$(env -u ARRACK_ENGINE "$frepo/bin/arrack-run" --appid 235460 "$g" 2>&1); has "auto-select patched (235460)" "picked=patched"
out=$("$frepo/bin/arrack-run" --appid 620 "$g" 2>&1); has "explicit ARRACK_ENGINE wins" "arg=C:\Program Files (x86)\Steam\steam.exe"
has "explicit engine explains itself" "arrack: graphics=engine dir: chosen in"
# bin/arrack-select may pick another installed engine, but can never stop a game from starting.
cp -R "$frepo/engine/patched" "$frepo/engine/dx12"; sed -i '' s/picked=patched/picked=dx12/ "$frepo/engine/dx12/bin/wine"
selector() { printf '#!/bin/bash\n%s\n' "$1" > "$frepo/bin/arrack-select"; chmod +x "$frepo/bin/arrack-select"; }
pickrun() { out=$(env -u ARRACK_ENGINE "$@" "$frepo/bin/arrack-run" --appid 620 "$g" 2>&1); }
selector 'echo dx12; echo "args=$*" >&2'; pickrun; has "selector's engine is used" "picked=dx12"
has "selector remembers next to the prefix" "args=--state $ARRACK_HOME/compatdata/620/arrack-graphics.json $g"
pickrun ARRACK_SETUP=1; has "setup programs skip the selector" "picked=patched"
out=$("$frepo/bin/arrack-run" --appid 620 "$g" 2>&1); n=$((n+1)); case "$out" in *"args=--state"*) bad=$((bad+1)); echo "FAIL selector asked despite a manual choice" ;; esac
selector 'exit 1'; pickrun; has "selector fails" "picked=patched"
selector 'echo missing'; pickrun; has "selector picks a missing engine" "picked=patched"
selector 'echo ../engine/dx12'; pickrun; has "selector prints a path" "picked=patched"
cp "$here/bin/arrack-select" "$frepo/bin/arrack-select"; pickrun; has "real selector" "picked=patched"; has "real selector explains itself" "arrack: graphics=patched: "
# AccelVK gets its environment only when the check passes, otherwise the game starts with Metal.
cp -R "$frepo/engine/patched" "$frepo/engine/accelvk"; mkdir -p "$frepo/engine/accelvk/share/vulkan/icd.d"
echo '{}' > "$frepo/engine/accelvk/share/vulkan/icd.d/accelvk.json"
# Compiled, because macOS strips DYLD_* from scripts.
clang -arch x86_64 -x c -o "$frepo/engine/accelvk/bin/wine" - <<'C'
#include <stdio.h>
#include <stdlib.h>
#define E(n) (getenv(n) ? getenv(n) : "")
int main(void) { return printf("picked=accelvk id=%s icd=%s cap=%s hud=%s libs=%s dyld=%s\n", E("ARRACK_N21_ID"), E("VK_DRIVER_FILES"),
    E("DXVK_FRAME_RATE"), E("DXVK_HUD"), E("DYLD_FALLBACK_LIBRARY_PATH"), E("DYLD_INSERT_LIBRARIES")) < 0; }
C
accel() { out=$(ARRACK_ENGINE="$frepo/engine/accelvk" ARRACK_FPS_CAP=144 "$frepo/bin/arrack-run" --appid 620 hud=1 "$g" 2>&1); }
cp "$ARRACK_ENGINE/lib/winbridge.dylib" "$t/steam/gameoverlayrenderer.dylib"
selector 'echo ARRACK_N21_ID=70'; accel
has "AccelVK starts" "picked=accelvk id=70 icd=$frepo/engine/accelvk/share/vulkan/icd.d/accelvk.json cap=144 hud=fps libs=$frepo/engine/accelvk/lib:/usr/lib dyld=$frepo/engine/accelvk/lib/winbridge.dylib"
n=$((n+1)); case "$out" in *gameoverlayrenderer*) bad=$((bad+1)); echo "FAIL AccelVK loads the Steam overlay" ;; esac
selector 'echo "arrack: not using AccelVK: test" >&2; exit 1'; accel
has "AccelVK refused" "picked=patched"; has "refusal is explained" "not using AccelVK: test"
rm "$t/steam/gameoverlayrenderer.dylib"
rm "$frepo/bin/arrack-select"
accel; has "AccelVK without the check" "picked=patched"
rm -rf "$frepo/engine/patched"
out=$(env -u ARRACK_ENGINE "$frepo/bin/arrack-run" --appid 620 "$g" 2>&1); has "fallback to run without patched" "picked=run"
n=$((n+1))
grep -q '"arrack_proton"' "$here/addon/tools/arrack/compatibilitytool.vdf" || { bad=$((bad+1)); echo "FAIL compatibilitytool.vdf missing arrack_proton"; }
echo "$((n-bad))/$n checks passed"; [ $bad = 0 ]
