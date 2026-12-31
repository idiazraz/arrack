#!/bin/bash
# The cases where install.sh has to stop without touching anything. Uses a stand-in repository, downloads nothing.
set -euo pipefail
cd "$(dirname "$0")/.."; root=$PWD
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
g() { git -c user.name=test -c user.email=test@localhost -c commit.gpgsign=false -c tag.gpgsign=false -C "$t/repo" "$@"; }
mkdir -p "$t/repo/bin"; git init -q "$t/repo"; touch "$t/repo/bin/arrack-run"; g add -A; g commit -qm old; g tag v0.1.0-alpha
printf '#!/bin/bash\necho "setup $(git -C "$(dirname "$0")" describe --tags) $*"\n' > "$t/repo/bin/setup"; chmod +x "$t/repo/bin/setup"
g add -A; g commit -qm new; g tag v0.2.0-alpha; g commit -q --allow-empty -m newer; g tag v0.10.0-alpha
bad=0
check() { # name, expected text, variables...
    local name=$1 want=$2 out; shift 2
    out=$(env ARRACK_REPO="file://$t/repo" "$@" bash -s -- --no-app < "$root/install.sh" 2>&1) || true
    case "$out" in *"$want"*) echo "ok   $name" ;; *) echo "FAIL $name: $out"; bad=1 ;; esac
}
check "folder with a space" "can't have a space" ARRACK_DIR="$t/a b"
check "relative folder" "full path" ARRACK_DIR=arrack
mkdir "$t/other"; echo mine > "$t/other/file"
check "folder with other files" "already has other files" ARRACK_DIR="$t/other"
[ "$(ls -A "$t/other")" = file ] || { echo "FAIL other files were touched"; bad=1; }
check "no connection" "couldn't reach GitHub" ARRACK_REPO="file://$t/none" ARRACK_DIR="$t/none-dir"
check "release without bin/setup" "older than this installer" ARRACK_VERSION=v0.1.0-alpha ARRACK_DIR="$t/old"
check "copy on a branch" "you manage with git" ARRACK_DIR="$t/repo"
check "installs the version asked for" "setup v0.2.0-alpha --tidy --no-app" ARRACK_VERSION=v0.2.0-alpha ARRACK_DIR="$t/new"
check "updates to the newest" "setup v0.10.0-alpha --tidy --no-app" ARRACK_DIR="$t/new"
echo change >> "$t/new/bin/setup"
check "changed files" "were changed" ARRACK_DIR="$t/new"
exit $bad
