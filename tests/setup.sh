#!/bin/bash
# Runs an install script the way Steam does, twice: installers must run once, and failures must be reported.
cd "$(dirname "$0")/.." || exit 1
t=$(mktemp -d "$PWD/build/setup.XXXXXX"); g="$t/My Game"; s="$t/steam/legacycompat"; mkdir -p "$g/redist" "$s"; cp build/setup.exe "$g/redist/"
cat > "$g/installscript.vdf" <<'V'
"InstallScript" { "Registry" { "HKEY_CURRENT_USER\\Software\\ARK" { "string" { "Dir" "%INSTALLDIR%\\x" } "dword" { "N" "7" } } }
  "Run Process" { "Good one" { "HasRunKey" "HKEY_LOCAL_MACHINE\\Software\\ARK" "MinimumHasRunValue" "42" "process 1" "%INSTALLDIR%\\redist\\setup.exe" "command 1" "0 /silent \"two words\"" }
    "Restart" { "process 1" "%INSTALLDIR%\\redist\\setup.exe" "command 1" "3010" } }
  "Run Process On Uninstall" { "Never" { "process 1" "%INSTALLDIR%\\redist\\setup.exe" "command 1" "0 never" } } }
V
echo '"evaluatorscript" { "0" { "script" "installscript.vdf" } }' > "$s/evaluatorscript_1.vdf"
echo '"evaluatorscript" { "Bad" { "process 1" "%INSTALLDIR%\\redist\\setup.exe" "command 1" "9" } }' > "$s/evaluatorscript_2.vdf"
go() { STEAM_COMPAT_INSTALL_PATH="$g" STEAM_COMPAT_DATA_PATH="$t/data" STEAM_COMPAT_CLIENT_INSTALL_PATH="$PWD/build/fakesteam" SteamAppId=480 SteamGameId=480 addon/tools/arrack/run run "$s/iscriptevaluator.exe" "legacycompat\\evaluatorscript_$1.vdf"; rc=$?; cat "$t/data/arrack-setup.log" >> "$t/all.log"; }
bad=0; ok() { if "${@:2}"; then echo "ok   $1"; else echo "FAIL $1"; bad=1; fi; }
go 1; ok "setup succeeds" [ $rc = 0 ]; go 1; ok "second run succeeds" [ $rc = 0 ]
go 2; ok "failure is reported" [ $rc = 1 ]
WINEPREFIX="$t/data/pfx" engine/run/bin/wineserver -k; WINEPREFIX="$t/data/pfx" engine/run/bin/wineserver -w
f="$t/data/pfx/drive_c/setup.txt"; ok "installer ran once, arguments intact" [ "$(tr -d '\r' < "$f" | grep -cF '[0][/silent][two words]')" = 1 ]
ok "setup never connects to Steam" [ "$(grep -cE 'fakesteam|connected to Steam' "$t/all.log")" = 0 ]
ok "uninstall steps skipped" [ "$(grep -c never "$f")" = 0 ]
ok "registry text" grep -q '"Dir"=.*My Game.*x"' "$t/data/pfx/user.reg"; ok "registry number" grep -q '"N"=dword:00000007' "$t/data/pfx/user.reg"
[ $bad = 0 ] && rm -rf "$t" || { grep -vE 'mvk|^\s|VK_' "$t/all.log"; echo "kept $t"; }; exit $bad
