#!/bin/bash
# Compares GPU freezes with and without two switches. See docs/freeze-test.md.
# THIS CAN FREEZE THE GRAPHICS CARD AND RESTART THE MAC. Without --run it only prints the plan.
#   tests/freeze-ab.sh [--run] [--seconds N] [--rounds N] --engine DIR --appid ID --out DIR GAME.exe [args...]
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
run=0 seconds=600 rounds=3 engine= appid= out=
reports=${ARRACK_REPORTS:-/Library/Logs/DiagnosticReports}
die() { echo "freeze-ab: $*" >&2; exit 2; }
while [ $# -gt 0 ]; do
    case "$1" in
        --run) run=1; shift ;;
        --seconds|--rounds|--engine|--appid|--out) [ $# -ge 2 ] || die "$1 needs a value"; v=${1#--}; printf -v "$v" %s "$2"; shift 2 ;;
        --*) die "unknown option $1" ;;
        *) break ;;
    esac
done
for v in seconds rounds appid; do case "${!v}" in ''|0*|*[!0-9]*) die "--$v needs a number" ;; esac; done
[ -n "$out" ] || die "--out is missing"; [ $# -ge 1 ] || die "no game given"
[ -x "$engine/bin/wine" ] || die "no engine at '$engine'"
so=$engine/lib/wine/x86_64-unix/winemetal.so
{ grep -aq DXMT_SERIAL_COMPUTE "$so" && grep -aq DXMT_ENCODER_STATUS "$so"; } 2>/dev/null || die "this engine doesn't have the two switches"

# One change at a time. Each round uses another order, so heat or time of day doesn't favour one of them.
orders=("plain status both" "status both plain" "both plain status")
plan=()
for ((i = 0; i < rounds; i++)); do for arm in ${orders[i % 3]}; do plan+=("$arm"); done; done
# Go on after the runs that are already finished.
results=$out/results.tsv; done_runs=0
[ ! -f "$results" ] || done_runs=$(($(wc -l < "$results") - 1))
echo "plan: ${plan[*]}, up to $seconds seconds each, $done_runs done"
[ "$run" = 1 ] || { echo "nothing was started; add --run to start"; exit 0; }

mkdir -p "$out"
[ ! -e "$out/STOP" ] || die "a run ended in a freeze: $(cat "$out/STOP"). Restart the Mac, then remove $out/STOP to go on"
! pgrep -x wineserver >/dev/null || die "a Windows program is running, close it first"
if [ -f "$out/running" ]; then
    read -r n arm < "$out/running"
    printf '%s\t%s\t-\t-\tcut off\n' "$n" "$arm" >> "$results"
    mv "$out/running" "$out/STOP"
    die "run $n ($arm) was cut off, probably by a restart of the Mac. It is noted; remove $out/STOP to go on"
fi
[ -f "$results" ] || printf 'run\tarm\tseconds\tframes\tresult\n' > "$results"
count() { find "$reports" -name '*.gpuRestart' 2>/dev/null | wc -l; }
prefix=${ARRACK_PREFIX:?set ARRACK_PREFIX to the prefix of the game}
finish() { WINEPREFIX=$prefix "$engine/bin/wineserver" -k 2>/dev/null || true; }
trap finish EXIT; trap 'rm -f "$out/running"; exit 130' INT TERM

for ((i = done_runs; i < ${#plan[@]}; i++)); do
    arm=${plan[i]} n=$((i + 1)) switches=()
    case "$arm" in status) switches=(DXMT_ENCODER_STATUS=1) ;; both) switches=(DXMT_ENCODER_STATUS=1 DXMT_SERIAL_COMPUTE=1) ;; esac
    log=$out/$n-$arm.log fps=$out/$n-$arm.fps; : > "$fps"; before=$(count); start=$SECONDS result="game ended"
    echo "run $n of ${#plan[@]}: $arm"
    echo "$n $arm" > "$out/running"; sync  # still there if the whole Mac goes down
    # The first two also ask for execution status, which would make every arm the same.
    env -u DXMT_LABEL_PASSES -u ARRACK_GPU_LOG -u DXMT_ENCODER_STATUS -u DXMT_SERIAL_COMPUTE ${switches[@]+"${switches[@]}"} \
        ARRACK_ENGINE="$engine" ARRACK_FPS_LOG="$fps" "$here/bin/arrack-run" --appid "$appid" "$@" > "$log" 2>&1 &
    pid=$!
    while kill -0 $pid 2>/dev/null; do
        if [ "$(count)" != "$before" ] || grep -aqE 'Device error at frame|GPU Hang|Caused GPU' "$log"; then result=freeze; break; fi
        [ $((SECONDS - start)) -lt "$seconds" ] || { result=time; break; }
        sleep 0.5
    done
    took=$((SECONDS - start)); finish; wait $pid 2>/dev/null || true
    # A reset report can come a little after the game has gone.
    [ "$result" = freeze ] || { sleep "${ARRACK_AB_SETTLE:-10}"; [ "$(count)" = "$before" ] || result=freeze; }
    if [ "$result" != freeze ]; then
        for s in ${switches[@]+"${switches[@]}"}; do grep -aqF "arrack: ${s%=1} is on" "$log" || result="invalid: ${s%=1} not seen"; done
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$n" "$arm" "$took" "$(($(wc -l < "$fps")))" "$result" >> "$results"; rm -f "$out/running"
    if [ "$result" = freeze ]; then
        echo "run $n ($arm) on $(date)" > "$out/STOP"
        echo "the graphics card froze, stopping here. Restart the Mac before going on."; exit 1
    fi
done
cat "$results"
