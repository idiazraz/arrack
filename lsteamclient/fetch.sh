#!/bin/bash
# Puts together the source of the Steam bridge (lsteamclient) in deps/lsteamclient. Valve's code and NotProton's
# macOS port of it aren't part of this repository: their licence, the Steamworks SDK licence, doesn't let us
# republish them. This downloads both at pinned versions and changes one line.
#   WORK: where Proton's lsteamclient is or goes   TREE: the result
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); mkdir -p "$root/deps"; cd "$root/deps"
commit=afbe97f124e0089573dceffafc166545efd0b895
if [ "$(git -C notproton rev-parse HEAD 2>/dev/null || true)" != $commit ]; then
    rm -rf notproton; git init -q notproton
    ( cd notproton; git remote add origin https://github.com/NotProtonNot/NotProton
      git sparse-checkout set lsteamclient
      git fetch -q --depth 1 --filter=blob:none origin $commit; git checkout -q FETCH_HEAD )
fi
WORK=${WORK:-$PWD/proton} TREE=${TREE:-$PWD/lsteamclient}; export WORK TREE
notproton/lsteamclient/fetch.sh
# STEAMCLIENT_CALL aborts on failure, which would kill the game when Steam is missing. Return NULL instead.
python3 - "$TREE/steamclient_main.c" <<'P'
import sys
p = sys.argv[1]; s = open(p).read()
old = "if (STEAMCLIENT_CALL( steamclient_init, &params )) return 0;"
assert s.count(old) == 1, "NotProton's file changed"
open(p, "w").write(s.replace(old, 'if (steamclient_call( unix_steamclient_init, &params, "steamclient_init" )) return 0;'))
P
