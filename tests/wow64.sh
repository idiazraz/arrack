#!/bin/bash
# 32-bit system calls: needs an engine, shows no window. ARRACK_ENGINE picks which one.
set -u; cd "$(dirname "$0")/.."
engine=${ARRACK_ENGINE:-$PWD/engine/patched}; t=$(mktemp -d); trap '"$engine/bin/wineserver" -k 2>/dev/null; rm -rf "$t"' EXIT
export WINEPREFIX=$t/pfx WINEDEBUG=-all
cp -cR "$engine/template" "$WINEPREFIX" || exit 1
DYLD_INSERT_LIBRARIES="$engine/lib/winbridge.dylib" perl -e 'alarm shift; exec @ARGV' 90 "$engine/bin/wine" build/wow64.exe; rc=$?
[ $rc = 0 ] && echo "ok" || { echo "FAIL ($rc)"; exit 1; }
