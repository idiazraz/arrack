#!/bin/bash
# Launcher and helper tests with isolated Steam, settings and engine fixtures.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT

n=0; bad=0
ok() { n=$((n+1)); }
fail() { n=$((n+1)); bad=$((bad+1)); echo "FAIL $1: $2"; }
has() { case "$2" in *"$3"*) ok ;; *) fail "$1" "expected '$3' in: $2" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3' in: $2" ;; *) ok ;; esac; }

# 1. Profile helper tests
out=$("$here/bin/arrack-profile" 307780)
has "MKX verified profile" "$out" "WINEMSYNC=0"

out=$("$here/bin/arrack-profile" 292030)
lacks "Witcher 3 experimental skipped by default" "$out" "ARRACK_ENGINE="

out=$("$here/bin/arrack-profile" 292030 --json)
has "Witcher 3 json marks applied false" "$out" '"applied": false'

out=$("$here/bin/arrack-profile" 620)
has "Portal 2 verified profile" "$out" "ARRACK_ARGS=-force_vendor_id 0x10DE -force_device_id 0x1180"

out=$("$here/bin/arrack-profile" 99999999)
[ -z "$out" ] && ok || fail "unknown appid empty" "$out"

# 2. Privacy redaction tests
raw="path=/Users/secretperson/Library/Steam/userdata/987654321/save
home=$HOME/Documents/file.sav
steam64=76561198012345678
email=player@example.com
lan=192.168.1.42 local=127.0.0.1
\"AccountName\" \"my_secret_acct\"
username=bob_private"

redacted=$(printf '%s\n' "$raw" | "$here/bin/arrack-report" --redact-stdin)
lacks "redacts /Users/<name>" "$redacted" "secretperson"
lacks "redacts HOME" "$redacted" "$HOME"
lacks "redacts Steam64 ID" "$redacted" "76561198012345678"
lacks "redacts userdata account" "$redacted" "987654321"
lacks "redacts email" "$redacted" "player@example.com"
lacks "redacts non-loopback IP" "$redacted" "192.168.1.42"
has "preserves loopback IP" "$redacted" "127.0.0.1"
lacks "redacts AccountName" "$redacted" "my_secret_acct"
lacks "redacts username=" "$redacted" "bob_private"

# 3. Crash report generation + automatic diagnosis + FPS summary
cat > "$t/arrack.log" <<'LOG'
arrack: graphics=run: AMD Navi21, DirectX 11 (from game.exe): DXMT
arrack: engine=/Users/secretperson/Arrack/engine/patched
LOG
for i in $(seq 1 90); do echo "filler line $i" >> "$t/arrack.log"; done
cat >> "$t/arrack.log" <<'LOG'
Failed to load SteamAPI for 76561198012345678
arrack: GPU error 2, passes that did not finish:
RememberIPAddressForLobby
LOG
cat > "$t/arrack-fps.log" <<'FPS'
1700000001 60.0 18.2 1
1700000002 120.0 12.4 2
FPS
cat > "$t/settings" <<'SET'
WINEMSYNC=0
ARRACK_HUD=1
SET

rep=$("$here/bin/arrack-report" --appid 307780 --name "Test Game" --log "$t/arrack.log" --fps-log "$t/arrack-fps.log" --settings "$t/settings")
has "report header" "$rep" "Arrack Privacy-Safe Diagnostic Report"
has "report keeps graphics line past tail" "$rep" "Graphics: arrack: graphics=run:"
has "report FPS avg" "$rep" "avg 90.0"
has "report sound gaps" "$rep" "sound gaps 3"
has "report diagnoses SteamAPI" "$rep" "SteamAPI / DRM startup failure"
has "report diagnoses GPU error" "$rep" "Metal / GPU command error or reset"
has "report diagnoses Source lobby" "$rep" "Source engine lobby/map load exit"
lacks "report redacts username in log" "$rep" "secretperson"
lacks "report redacts steamid in log" "$rep" "76561198012345678"

# 4. Standalone launch & ARRACK_HUD=1 in arrack-run
export ARRACK_HOME="$t/home"
export ARRACK_ENGINE="$t/engine"
mkdir -p "$ARRACK_ENGINE/bin" "$ARRACK_ENGINE/lib/wine/x86_64-windows" "$ARRACK_ENGINE/lib/wine/i386-windows" "$ARRACK_ENGINE/lib/winsteam" "$t/game"
clang -arch x86_64 -dynamiclib -x c -o "$ARRACK_ENGINE/lib/winbridge.dylib" /dev/null
cat > "$ARRACK_ENGINE/bin/wine" <<'W'
#!/bin/bash
[ "$1" = wineboot ] && { mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; echo booted; exit; }
echo "prefix=$WINEPREFIX"
echo "app=${SteamAppId:-UNSET}"
echo "hud=${MTL_HUD_ENABLED:-0}"
for a in "$@"; do echo "arg=$a"; done
exit 9
W
printf '#!/bin/bash\n' > "$ARRACK_ENGINE/bin/wineserver"
chmod +x "$ARRACK_ENGINE/bin/wine" "$ARRACK_ENGINE/bin/wineserver"
for f in wine/x86_64-windows/lsteamclient.dll wine/i386-windows/lsteamclient.dll winsteam/steam.exe winsteam/steamclient.dll winsteam/steamclient64.dll; do
    echo "$f" > "$ARRACK_ENGINE/lib/$f"
done
g="$t/game/demo.exe"; touch "$g"

out=$(ARRACK_HUD=1 ARRACK_PREFIX="$t/pfx" "$here/bin/arrack-run" --standalone "$g" --windowed 2>&1); rc=$?
[ "$rc" = 9 ] && ok || fail "standalone exit code" "rc=$rc"
has "standalone sets custom prefix" "$out" "prefix=$t/pfx"
has "standalone unsets SteamAppId" "$out" "app=UNSET"
has "ARRACK_HUD enables MTL_HUD_ENABLED" "$out" "hud=1"
has "standalone passes exe directly" "$out" "arg=$g"
lacks "standalone skips steam.exe" "$out" 'steam.exe'

# 5. Compile the launcher logic without its GUI entry point. All paths below are temporary.
home="$t/launcher"
steam="$home/Library/Application Support/Steam"
art="$steam/appcache/librarycache"
compat="$steam/steamapps/compatdata/1"
mkdir -p "$art/1/hash" "$compat/settings" || exit 1
for id in 1 2 3 4; do
    printf '"appid" "%s"\n"name" "Game%s"\n' "$id" "$id" > "$steam/steamapps/appmanifest_$id.acf"
done
cat > "$home/compatibility.json" <<'JSON'
{"games":[
    {"appid":1,"name":"Game1","status":"playable_with_issues"},
    {"appid":2,"name":"Game2","status":"menu"},
    {"appid":3,"name":"Game3","status":"blocked"}
]}
JSON
# ImageIO detects the file format from the data. Use the local app image as a valid fallback.
echo corrupt > "$art/1/library_header.jpg"
cp "$here/app/Resources/hero.png" "$art/1/hash/header.jpg"
cp "$here/app/Resources/hero.png" "$art/2_header.jpg"
echo keep > "$compat/settings/sentinel"
echo 'steam.exe: game finished, exit code 3221225477' > "$compat/arrack.log"
printf '1 58.5 20 0\n2 nan 20 0\n' > "$compat/arrack-fps.log"

# Anti-cheat names: at the top, three folders down, one folder too deep, behind a link, and look-alikes.
ac="$home/anticheat"
mkdir -p "$ac"/{top,nested/a/b/c,deep/a/b/c/d,link,names,all} || exit 1
touch "$ac/top/EasyAntiCheat_EOS.exe" "$ac/nested/a/b/c/BEClient_x64.dll" "$ac/deep/a/b/c/d/vgk.sys" \
    "$ac"/names/{AdobeService.exe,unprotect.exe,ricochet.wad,Vanguard.pak} \
    "$ac"/all/{EasyAntiCheat,BattlEye,GameGuard.des,xigncode.log,vgk.sys,Randgrid.sys}
ln -s "$ac/top" "$ac/link/other"
ln -s "$ac/nested" "$ac/rootlink"

swiftc -target x86_64-apple-macosx15.0 -parse-as-library -o "$t/launcher-probe" \
    "$here"/app/Sources/{Models,Artwork,ArrackBackend,PerformanceOverlay,GameActivity}.swift \
    "$here/tests/launcher.swift" || exit 1
mkdir -p "$home/Arrack/bin" "$home/Arrack/build"
echo 'int sleep(int); int main(void) { return sleep(60); }' | clang -x c -o "$home/Arrack/bin/arrack-fake-stm" - || exit 1
cat > "$home/Arrack/bin/arrack-steam" <<'SH'
#!/bin/bash
cd "$(dirname "$0")"; : > ../build/addon.log
./arrack-fake-stm > /dev/null 2>&1 &
pid=$!
{ sleep 2; echo "arrack[$pid]: ready" > ../build/addon.log; } > /dev/null 2>&1 &
SH
chmod +x "$home/Arrack/bin/arrack-steam"
out=$(cd "$home" && HOME="$home" CFFIXED_USER_HOME="$home" "$t/launcher-probe" "$home") || exit 1
has "playable with limitations" "$out" "Game1: Playable with issues, playable=true"
has "menu is not gameplay" "$out" "Game2: Menu reached, playable=false"
has "blocked game" "$out" "Game3: Unsupported, playable=false"
has "missing test record" "$out" "Game4: Untested, playable=false"
has "anti-cheat in the game folder" "$out" 'anti-cheat top=["Easy Anti-Cheat"]'
has "anti-cheat three folders down" "$out" 'anti-cheat nested=["BattlEye"]'
has "anti-cheat search stops below that" "$out" 'anti-cheat deep=[]'
has "anti-cheat search ignores links" "$out" 'anti-cheat link=[]'
has "linked game folder is read" "$out" 'anti-cheat rootlink=["BattlEye"]'
has "similar names are not anti-cheat" "$out" 'anti-cheat names=[]'
has "every anti-cheat name" "$out" 'anti-cheat all=["Easy Anti-Cheat", "BattlEye", "nProtect GameGuard", "XIGNCODE3", "Riot Vanguard", "RICOCHET Anti-Cheat"]'
has "loose exe does not search shared folders" "$out" "standalone depths=[0, 0, 3, 0, 0, 3]"
has "corrupt cover falls back to nested header" "$out" "card 1: image"
has "legacy Steam artwork" "$out" "card 2: image"
has "missing artwork uses initials" "$out" "card 3: initials"
has "blank frame limit" "$out" "limit []: true"
has "below minimum frame limit" "$out" "limit [9]: false"
has "minimum frame limit" "$out" "limit [10]: true"
has "fractional frame limit" "$out" "limit [60.5]: false"
has "core limit survives saving" "$out" "cores kept=ARRACK_CPUS=4;, all=ARRACK_CPUS=0;, odd=ARRACK_CPUS=many;, none=[]"
has "new core limit replaces an unreadable one" "$out" "cores replaced=ARRACK_CPUS=6;OTHER=1;"
has "screen size and options survive saving" "$out" "display kept=ARRACK_SCREEN=2560x1440;ARRACK_ARGS=-dir=a -novid;OTHER=1;"
has "core choices fit the Mac" "$out" "core choices=[2, 4, 6] [2, 4, 5, 6, 8, 12, 16, 24]"
has "AccelVK choice is kept" "$out" "accelvk kept=ARRACK_ENGINE=/a/engine/accelvk;"
has "AccelVK offered only when installed or chosen" "$out" "accelvk offered=false
accelvk offered=true
accelvk offered=true"
has "blank screen size" "$out" "screen []: true"
has "full screen size" "$out" "screen [2560x1440]: true"
has "screen width alone" "$out" "screen [2560]: true"
has "not a screen size" "$out" "screen [wide]: false"
has "unfinished screen size" "$out" "screen [2560x]: false"
has "settings error is reported" "$out" "reset failed, no success banner=true"
[ -f "$compat/settings/sentinel" ] && ok || fail "reset preserves directory" "sentinel missing"
has "waiting for game startup" "$out" "pending=true"
has "frames confirm game startup" "$out" "active=true"
has "crash detected despite fresh FPS log" "$out" "crash beats fresh frames=true"
has "crashed session offers advice" "$out" "crash advice=true"
has "closed Windows folder" "$out" "no lock=false"
has "game open without new frames" "$out" "held lock=true"
has "stale lock file is not a running game" "$out" "released lock=false"
has "Steam connected once it has loaded" "$out" "status after start=true"
has "Steam closed is noticed" "$out" "status after quit=false"
has "Steam restarted elsewhere is noticed" "$out" "status after outside restart=true"
has "ignore invalid last frame" "$out" "last sample=58.5"

echo "$((n-bad))/$n checks passed"
[ "$bad" = 0 ]
