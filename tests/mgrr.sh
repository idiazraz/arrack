#!/bin/bash
# Observe only by default. Never restart Steam, dismiss dialogs or kill a game.
set -eu
cd "$(dirname "$0")/.."
log="${STEAM_COMPAT_DATA_PATH:-$HOME/Library/Application Support/Steam/steamapps/compatdata/235460}/arrack.log"
game() { ps -axo pid=,comm= | awk '/METAL GEAR RISING REVENGEANCE[.]exe$/ { print $1; exit }'; }
case "${1:-}" in
    --launch)
        if [ -z "$(game)" ]; then
            pid=$(pgrep -x steam_osx | head -1)
            [ -n "$pid" ] && grep -qF "arrack[$pid]: ready" build/addon.log ||
                { echo "Start Steam through Arrack first." >&2; exit 1; }
            build/sendlink "$pid" steam://rungameid/235460
        fi ;;
    '') ;;
    *) echo "usage: tests/mgrr.sh [--launch]" >&2; exit 2 ;;
esac
seen=
deadline=$((SECONDS + 120))
while ((SECONDS < deadline)); do
    pid=$(game)
    if [ -n "$pid" ]; then
        seen=1
        files=$(lsof -Fn -p "$pid" 2>/dev/null || true)
        if grep -qi '/GameData/movie_ui/Title_Alpha[.]usm$' <<< "$files"; then
            echo "PASS: Windows game opened the title movie. Gameplay unverified."
            exit 0
        fi
    elif [ -n "$seen" ]; then
        echo "Game exited before title movie was observed."
        break
    fi
    sleep 1
done
echo "Title movie not observed. Check $log for this run."
if [ -f "$log" ]; then
    grep -Ei 'Unhandled (exception|stack overflow)|game finished|mvk-error|arrack: .*missing' "$log" | tail -5
fi
exit 1
