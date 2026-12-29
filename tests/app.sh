#!/bin/bash
# Unit tests for Phase 3 helpers: profiles, privacy-redacted crash reports, standalone launch, and ARRACK_HUD.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d)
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
arrack: engine=/Users/secretperson/Arrack/engine/patched
Failed to load SteamAPI for 76561198012345678
arrack: GPU error 2, passes that did not finish:
RememberIPAddressForLobby
LOG
cat > "$t/arrack-fps.log" <<'FPS'
1700000001 60.0 18.2 0
1700000002 120.0 12.4 2
FPS
cat > "$t/settings" <<'SET'
WINEMSYNC=0
ARRACK_HUD=1
SET

rep=$("$here/bin/arrack-report" --appid 307780 --name "Test Game" --log "$t/arrack.log" --fps-log "$t/arrack-fps.log" --settings "$t/settings")
has "report header" "$rep" "Arrack Privacy-Safe Diagnostic Report"
has "report FPS avg" "$rep" "avg 90.0"
has "report sound gaps" "$rep" "sound gaps 2"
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

echo "$((n-bad))/$n checks passed"
[ "$bad" = 0 ]
