#!/bin/bash
# Checks tests/freeze-ab.sh with a stand-in engine. Draws nothing.
set -u
here=$(cd "$(dirname "$0")/.." && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
n=0; bad=0
has() { n=$((n+1)); case "$out" in *"$2"*) ;; *) bad=$((bad+1)); echo "FAIL $1: wanted '$2' in: $out" ;; esac; }
e=$t/engine; w=$e/lib/wine; mkdir -p "$e/bin" "$w/x86_64-windows" "$w/i386-windows" "$w/x86_64-unix" "$e/lib/winsteam" "$t/reports" "$t/bin"
clang -arch x86_64 -dynamiclib -x c -o "$e/lib/winbridge.dylib" /dev/null
for f in wine/x86_64-windows/lsteamclient.dll wine/i386-windows/lsteamclient.dll winsteam/steam.exe winsteam/steamclient.dll winsteam/steamclient64.dll; do echo x > "$e/lib/$f"; done
cat > "$e/bin/wine" <<'W'
#!/bin/bash
[ "$1" = wineboot ] && { mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; exit; }
echo "label=${DXMT_LABEL_PASSES:-no} log=${ARRACK_GPU_LOG:-no}"
echo "1 60 1 0" >> "$ARRACK_FPS_LOG"
[ -n "${FAKE_SILENT:-}" ] || for s in DXMT_ENCODER_STATUS DXMT_SERIAL_COMPUTE; do [ "${!s:-0}" = 1 ] && echo "arrack: $s is on"; done
[ "${DXMT_SERIAL_COMPUTE:-0}${DXMT_ENCODER_STATUS:-0}" = "${FAKE_FREEZE:-none}" ] && : > "$ARRACK_REPORTS/new.gpuRestart"
exec sleep "${FAKE_SECONDS:-0}"
W
printf '#!/bin/bash\n' > "$e/bin/wineserver"; chmod +x "$e/bin/"*
printf '#!/bin/bash\n[ -e "%s/busy" ]\n' "$t" > "$t/bin/pgrep"; chmod +x "$t/bin/pgrep"
touch "$t/game.exe"
export PATH="$t/bin:$PATH" ARRACK_PREFIX="$t/pfx" ARRACK_REPORTS="$t/reports" ARRACK_AB_SETTLE=0 ARRACK_HOME="$t/home" DXMT_LABEL_PASSES=1 ARRACK_GPU_LOG=1
ab() { out=$("$here/tests/freeze-ab.sh" --rounds 1 --seconds 20 --engine "$e" --appid 1 --out "$@" "$t/game.exe" 2>&1); rc=$?; }
ab "$t/o"; has "engine without switches" "doesn't have the two switches"
echo "DXMT_SERIAL_COMPUTE DXMT_ENCODER_STATUS" > "$w/x86_64-unix/winemetal.so"
ab "$t/o"; has "plan" "plan: plain status both"; has "starts nothing" "nothing was started"
n=$((n+1)); [ ! -e "$t/o" ] && [ ! -e "$t/pfx" ] || { bad=$((bad+1)); echo "FAIL the plan left files"; }
touch "$t/busy"; ab "$t/o" --run; has "other game open" "is running"; rm "$t/busy"
ab "$t/o" --run; out=$(cat "$t/o/results.tsv"); has "plain run" $'1\tplain\t'; has "both run" $'3\tboth\t'; has "ended" "game ended"
n=$((n+1)); case "$out" in *invalid*|*freeze*) bad=$((bad+1)); echo "FAIL clean runs: $out" ;; esac
out=$(cat "$t/o/1-plain.log"); has "status really off" "label=no log=no"
n=$((n+1)); case "$out" in *"is on"*) bad=$((bad+1)); echo "FAIL plain had a switch on" ;; esac
FAKE_SILENT=1 ab "$t/s" --run; out=$(cat "$t/s/results.tsv"); has "switch not working" "invalid: DXMT_SERIAL_COMPUTE not seen"
FAKE_FREEZE=01 FAKE_SECONDS=15 ab "$t/f" --run; has "stops on a freeze" "the graphics card froze"
out=$(cat "$t/f/results.tsv"); has "freeze noted" $'\tfreeze'
n=$((n+1)); case "$out" in *both*) bad=$((bad+1)); echo "FAIL went on after a freeze" ;; esac
ab "$t/f" --run; has "refuses after a freeze" "a run ended in a freeze"
rm "$t/f/STOP" "$t/reports/new.gpuRestart"; ab "$t/f" --run; has "goes on" "2 done"; out=$(cat "$t/f/results.tsv"); has "last run" $'3\tboth\t'
mkdir "$t/c"; printf 'run\n' > "$t/c/results.tsv"; echo "1 plain" > "$t/c/running"
ab "$t/c" --run; has "Mac went down" "was cut off"; out=$(cat "$t/c/results.tsv"); has "cut off noted" $'1\tplain\t-\t-\tcut off'
echo "$((n-bad))/$n checks passed"; [ $bad = 0 ]
