#!/bin/bash
# Installs or updates Arrack:
#   curl -fsSL https://raw.githubusercontent.com/idiazraz/arrack/main/install.sh | bash
# Downloads the newest release into ~/Arrack and runs its bin/setup. Never needs your password, and leaves Steam, games
# and saves alone. ARRACK_DIR picks another folder.
set -euo pipefail

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { printf '\nArrack: %s\n' "$*" >&2; exit 1; }

main() {
    local repo=${ARRACK_REPO:-https://github.com/idiazraz/arrack.git} dir=${ARRACK_DIR:-$HOME/Arrack} tag=${ARRACK_VERSION:-} up free branch
    [ "$(uname -s)" = Darwin ] || die "this only works on a Mac."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" != 1 ] ||
        die "Apple Silicon isn't supported. Try NotProton: https://github.com/NotProtonNot/NotProton"
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "macOS 15 or later is needed."
    [ "$(id -u)" != 0 ] || die "run this without sudo."
    case "$dir" in /*) ;; *) die "ARRACK_DIR has to be a full path." ;; esac
    case "$dir" in *[[:space:]]*) die "the folder can't have a space in its name: $dir" ;; esac

    # Apple's clang, git and python3. The commands exist without them, but only open a window.
    if ! xcode-select -p >/dev/null 2>&1; then
        say "Arrack needs Apple's Command Line Tools"
        echo "Click Install in the window that opens. This continues when they're ready."
        xcode-select --install >/dev/null 2>&1 || true
        for _ in $(seq 720); do xcode-select -p >/dev/null 2>&1 && break; sleep 5; done
    fi
    xcrun clang --version >/dev/null 2>&1 || die "Apple's Command Line Tools aren't ready. Run 'xcrun clang --version' to see why, then run this again."

    up=$dir; while [ ! -d "$up" ]; do up=$(dirname "$up"); done
    free=$(df -Pk "$up" | awk 'NR==2 {print int($4 / 1048576)}')
    [ -d "$dir/engine/patched" ] || [ "$free" -ge 10 ] || die "about 10 GB of free space is needed, this disk has $free GB."

    if [ -z "$tag" ]; then
        # A tag without "-alpha" counts as newer than the same one with it.
        tag=$(git -c versionsort.suffix=- ls-remote --tags --refs --sort=-v:refname "$repo" 'v*' | sed -n '1s|.*refs/tags/||p') || true
        [ -n "$tag" ] || die "couldn't reach GitHub. Check your connection and run this again."
    fi

    if [ -e "$dir/.git" ]; then
        [ -f "$dir/bin/arrack-run" ] || die "$dir is something else. Set ARRACK_DIR to use another folder."
        branch=$(git -C "$dir" symbolic-ref -q --short HEAD || true)
        [ -z "$branch" ] || die "$dir is a copy you manage with git (branch $branch), so this leaves it alone. Update it with 'git pull' and bin/setup."
        [ -z "$(git -C "$dir" status --porcelain)" ] || die "files in $dir were changed, so this leaves it alone. See 'git -C $dir status'."
        say "Getting Arrack $tag"
        git -C "$dir" fetch -q --depth 1 "$repo" "refs/tags/$tag:refs/tags/$tag" --force
    elif [ -e "$dir" ] && [ -n "$(ls -A "$dir")" ]; then
        die "$dir already has other files in it. Set ARRACK_DIR to use another folder."
    else
        say "Getting Arrack $tag"
        # Moved into place when complete, so an interrupted download can't block the next try.
        rm -rf "$dir.part"; mkdir -p "$(dirname "$dir")"
        git -c advice.detachedHead=false clone -q --depth 1 --branch "$tag" "$repo" "$dir.part"
        [ ! -d "$dir" ] || rmdir "$dir"
        mv "$dir.part" "$dir"
    fi
    # Checked before switching, so an older installed version stays whole.
    git -C "$dir" cat-file -e "$tag:bin/setup" 2>/dev/null || die "Arrack $tag is older than this installer. See docs/install.md in $dir."
    if pgrep -f "^$dir/engine/" >/dev/null; then die "close your Windows games first, then run this again."; fi
    git -C "$dir" -c advice.detachedHead=false checkout -q "$tag"
    exec "$dir/bin/setup" --tidy "$@"
}
# Read completely before anything runs, and keep commands from reading the script as their input.
main "$@" < /dev/null
