#!/bin/bash
# Tests arrack-mod with made-up mods and a fake Wine.
set -u
here=$(cd "$(dirname "$0")/.." && pwd); t=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$t"' EXIT
export ARRACK_HOME="$t/home" ARRACK_ENGINE="$t/engine" ARRACK_STEAM_ROOT="$t/Steam"
e=$ARRACK_ENGINE; w=$e/lib/wine; g="$t/Steam/steamapps/common/My Game"; c="$t/Steam/steamapps/compatdata/620"
mkdir -p "$e/bin" "$w/x86_64-windows" "$w/i386-windows" "$e/lib/winsteam" "$g/BepInEx" "$c" "$t/Other/steamapps"
clang -arch x86_64 -dynamiclib -x c -o "$e/lib/winbridge.dylib" /dev/null
cat > "$e/bin/wine" <<'W'
#!/bin/bash
[ "$1" = wineboot ] && { mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; exit; }
echo "RUN msync=$WINEMSYNC app=${SteamAppId-none} $*"
W
printf '#!/bin/bash\n' > "$e/bin/wineserver"; chmod +x "$e/bin/wine" "$e/bin/wineserver"
for f in wine/x86_64-windows/lsteamclient.dll wine/i386-windows/lsteamclient.dll winsteam/steam.exe winsteam/steamclient.dll winsteam/steamclient64.dll wine/x86_64-windows/{reg,start,msiexec}.exe; do echo x > "$e/lib/$f"; done
printf '"libraryfolders"\n{\n"0"\n{\n"path"\t\t"%s"\n}\n"1"\n{\n"path"\t\t"%s"\n}\n}\n' "$t/Steam" "$t/Other" > "$t/Steam/steamapps/libraryfolders.vdf"
touch "$t/Steam/steamapps/appmanifest_620.acf" "$t/Other/steamapps/appmanifest_70.acf"
echo original > "$g/data.txt"; echo game > "$g/game.exe"
python3 - "$t" <<'P'
import sys, zipfile, stat
t=sys.argv[1]
def z(name, **files):
    with zipfile.ZipFile(f'{t}/{name}.zip','w') as f:
        for n,b in files.pop('files').items(): f.writestr(n,b)
z('plain', files={'DATA.txt':'modded','new/a.txt':'a'})
z('wrapped', files={'Mod 1.2/bepinex/plugins/w.dll':'w','Mod 1.2/__MACOSX/x':'x'})
z('loader', files={'manifest.json':'{}','icon.png':'','README.md':'','Pack/winhttp.dll':'l','Pack/BepInEx/core/c.dll':'c'})
z('thunder', files={'manifest.json':'{}','icon.png':'','Cool.dll':'d','plugins/P.dll':'p','config/x.cfg':'x','BepInEx/plugins/Q.dll':'q'})
z('clash', files={'new/A.txt':'b'})
z('fomod', files={'fomod/ModuleConfig.xml':'x','a.txt':'a'})
z('escape', files={'../out.txt':'x'}); z('drive', files={'C:/out.txt':'x'}); z('linked', files={'out/x.txt':'x'})
with zipfile.ZipFile(f'{t}/link.zip','w') as f:
    i=zipfile.ZipInfo('l'); i.external_attr=(stat.S_IFLNK|0o777)<<16; f.writestr(i,'/etc')
P
n=0; bad=0; m() { "$here/bin/arrack-mod" --compat "$c" --game "$g" "$@" 2>&1; }
check() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1: $out"; fi; }
has() { check "$1" '[[ $out == *'"$(printf %q "$2")"'* ]]'; }
find "$g" -type f | sort | xargs -I{} shasum "{}" > "$t/before"
out=$(m list); check "empty list" '[ -z "$out" ]'
out=$(m add "$t/plain.zip"); has "zip installed" "installed plain, 2 files"
check "the game's own spelling is used" '[ "$(cat "$g/data.txt")" = modded ] && [ "$(ls "$g" | grep -ci data.txt)" = 1 ]'
out=$(m list); has "mod listed" $'mod\tplain'
out=$(m add "$t/plain.zip"); has "same mod twice" "already installed"
out=$(m add "$t/clash.zip"); has "two mods, one file" "belongs to plain"
out=$(m add "$t/wrapped.zip"); check "wrapper folder dropped" '[ -f "$g/BepInEx/plugins/w.dll" ] && [ ! -e "$g/Mod 1.2" ]'
out=$(m add "$t/loader.zip"); check "mod loader goes next to the game" '[ -f "$g/winhttp.dll" ] && [ -f "$g/BepInEx/core/c.dll" ] && [ ! -e "$g/manifest.json" ]'
out=$(m add "$t/thunder.zip"); check "Thunderstore layout" '[ -f "$g/BepInEx/plugins/thunder/Cool.dll" ] && [ -f "$g/BepInEx/plugins/thunder/P.dll" ] && [ -f "$g/BepInEx/plugins/thunder/Q.dll" ] && [ -f "$g/BepInEx/config/x.cfg" ]'
for z in escape drive; do out=$(m add "$t/$z.zip"); has "$z refused" "unsafe path"; done
out=$(m add "$t/link.zip"); has "links refused" "contains links"
mkdir "$t/out"; ln -s "$t/out" "$g/out"; out=$(m add "$t/linked.zip"); has "links in the game are not followed" "goes through a link"; rm "$g/out"
check "nothing outside the game" '[ -z "$(ls "$t/out")" ] && [ ! -e "$t/Steam/steamapps/common/out.txt" ] && [ -z "$(ls -d "$g"/.arrack-mod-* 2>/dev/null)" ]'
echo mine > "$g/BepInEx/config/x.cfg"; out=$(m remove thunder); has "changed files kept" "kept 1 changed"; rm -r "$g/BepInEx/config"
for z in wrapped loader plain; do out=$(m remove $z); done
mkdir -p "$g/BepInEx"; find "$g" -type f | sort | xargs -I{} shasum "{}" > "$t/after"; check "removing puts the game back" 'cmp -s "$t/before" "$t/after"'
out=$(m list); check "nothing left" '[ -z "$out" ]'
m add "$t/plain.zip" >/dev/null; echo updated > "$g/data.txt"; out=$(m remove plain); has "original kept after a game update" "original files are still in"
check "updated file untouched" '[ "$(cat "$g/data.txt")" = updated ]'
echo x > "$t/Setup.exe"; echo x > "$t/Setup.msi"; echo 'WINEMSYNC=0' > "$c/settings"
out=$(SteamAppId=620 m add "$t/Setup.exe"); has "installer runs" "$t/Setup.exe"; has "same syncing as the game" "msync=0 app=none"; has "Steam shown" 'HKCU\Software\Valve\Steam'
v="$c/pfx/drive_c/Program Files (x86)/Steam/steamapps/libraryfolders.vdf"; out=$(cat "$v")
has "library path" "Z:$(echo "$t/Other" | sed 's|/|\\\\|g')"; has "library games" '"70"'
out=$(m add "$t/Setup.msi"); has "msi" "/i Z:"; check "Steam shown once" '[[ $out != *Valve* ]]'
s="$c/pfx/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/X"; mkdir -p "$s"; touch "$s/My Manager.lnk" "$s/Uninstall My Manager.lnk"
out=$(m list); check "manager listed without its uninstaller" '[ "$out" = $'"'tool\tMy Manager'"' ]'
out=$(m open "My Manager"); has "manager opens" "/wait /unix $s/My Manager.lnk"
out=$(m open Nope); has "unknown manager" "no mod program"
out=$(m add "$t/before"); has "other files" "doesn't know where before belongs"
# Folders, 7z archives and single files
mkdir -p "$t/New Mod/bepinex/plugins" "$t/7z/new" "$g/bin/x64" "$g/asia/mods/2.4.2.10" "$g/asia/mods/2.4.2.9" "$g/Sand/Content/Paks"
echo f > "$t/New Mod/bepinex/plugins/f.dll"; echo s > "$t/7z/new/s.txt"; (cd "$t/7z" && /usr/bin/tar --format 7zip -cf "$t/seven.7z" new)
for f in dxgi.dll icons.wotmod big.pak; do echo $f > "$t/$f"; done; cp "$t/dxgi.dll" "$t/other.dll"; echo junk > "$t/bad.rar"
out=$(m add "$t/New Mod"); check "folder" '[ -f "$g/BepInEx/plugins/f.dll" ]'
out=$(m add "$t/seven.7z"); check "7z" '[ "$(cat "$g/new/s.txt")" = s ]'
out=$(m add "$t/bad.rar"); has "damaged archive" "couldn't be unpacked"
out=$(m --program-dir "$g/bin/x64" add "$t/dxgi.dll"); check "dll goes next to the game's exe" '[ -f "$g/bin/x64/dxgi.dll" ]'; has "place is named" "in bin/x64"
out=$(m --program-dir /tmp add "$t/other.dll"); check "never outside the game" '[ -f "$g/other.dll" ] && [ ! -e /tmp/other.dll ]'
out=$(m add "$t/icons.wotmod"); check "World of Tanks mod goes to the newest version" '[ -f "$g/asia/mods/2.4.2.10/icons.wotmod" ]'
out=$(m add "$t/big.pak"); check "Unreal mod" '[ -f "$g/Sand/Content/Paks/~mods/big.pak" ]'
out=$(m add "$g/BepInEx"); has "the game's own folder" "already part of the game"
out=$(m add "$t/fomod.zip"); has "mod with its own questions" "needs a mod manager"
ln -s /etc "$t/New Mod/etc"; mv "$t/New Mod" "$t/Linked Mod"; out=$(m add "$t/Linked Mod"); has "links in a folder" "contains links"
for z in "New Mod" seven dxgi other icons big; do out=$(m remove "$z"); done; check "all taken out" '[ -z "$(m list | grep "^mod")" ] && [ ! -e "$g/bin/x64/dxgi.dll" ]'
# Vortex and Nexus links
mkdir -p "$g/content" "$g/asia/mods/2.4.2.10" "$g/Sand/Content/Paks"
python3 - "$t" <<'P'
import sys, zipfile
for name, files in {'witcher': ['modCool/content/a.ws', 'dlcCool/content/b.ws'], 'paks': ['readme.txt', 'x.pak', 'x.utoc'],
                    'tank': ['mods/2.4.2.10/y.wotmod', 'Readme.txt'], 'tankwrap': ['Pack/mods/2.4.2.10/z.wotmod']}.items():
    with zipfile.ZipFile(f'{sys.argv[1]}/{name}.zip', 'w') as f:
        for n in files: f.writestr(n, n)
P
out=$(m add "$t/witcher.zip"); check "Witcher 3 mod" '[ -f "$g/Mods/modCool/content/a.ws" ] && [ -f "$g/DLC/dlcCool/content/b.ws" ] && [ ! -e "$g/content/a.ws" ]'; out=$(m remove witcher)
out=$(m add "$t/paks.zip"); check "Unreal mod in a zip" '[ -f "$g/Sand/Content/Paks/~mods/x.pak" ] && [ -f "$g/Sand/Content/Paks/~mods/x.utoc" ] && [ ! -e "$g/readme.txt" ]'
out=$(m add "$t/tank.zip"); check "mod for a game kept in one folder" '[ -f "$g/asia/mods/2.4.2.10/y.wotmod" ] && [ ! -e "$g/mods/2.4.2.10/y.wotmod" ]'
out=$(m add "$t/tankwrap.zip"); check "the same in a wrapper folder" '[ -f "$g/asia/mods/2.4.2.10/z.wotmod" ]'
for z in paks tank tankwrap; do out=$(m remove $z); done; check "these are taken out too" '[ -z "$(m list | grep "^mod")" ] && [ ! -e "$g/Mods/modCool" ]'
v="$c/pfx/drive_c/Program Files/Vortex"; mkdir -p "$v"; touch "$v/Vortex.exe" "$v/chrome_100_percent.pak"
printf 'L\0\0C:\\Program Files\\Vortex\\Vortex.exe\0' > "$s/Vortex.lnk"
out=$(m open Vortex); has "Vortex draws in one process" "Vortex.exe --in-process-gpu"
touch "$t/vortex-setup-2.exe"; out=$(m add "$t/vortex-setup-2.exe"); has "Vortex installs without questions" "vortex-setup-2.exe /S"; has "and opens" "Vortex.exe --in-process-gpu"
nxm='nxm://mygame/mods/1/files/2?key=a-b_c&expires=3&user_id=4'; l() { "$here/bin/arrack-mod" link "$@" 2>&1; }
out=$(l "$nxm"); has "no manager yet" "no game has a mod manager"
cat > "$c/pfx/user.reg" <<'R'
[Software\\Classes\\nxm\\shell\\open\\command] 1798706027
#time=1dd9901a7a75e74
@="\"C:\\Program Files\\Vortex\\Vortex.exe\" -d \"%1\""
R
printf '"AppState"\n{\n"name"\t"My Game"\n"installdir"\t"My Game"\n}\n' > "$t/Steam/steamapps/appmanifest_620.acf"
sent() { for i in 1 2 3 4 5 6 7 8 9 10; do grep -q RUN.*nxm "$c/mods/link.log" 2>/dev/null && break; sleep .3; done; cat "$c/mods/link.log"; }
out=$(l "$nxm"); has "link sent" "sent the link to Vortex for My Game"; out=$(sent); has "link arrives whole" "Vortex.exe --in-process-gpu -d $nxm"
for u in 'nxm://a b' 'nxm://a"b' 'https://example.com' $'nxm://a\nb' '--game'; do out=$(l -- "$u"); check "refused: $u" '[[ $out != *sent* ]]'; done
o="$t/Steam/steamapps/compatdata/621"; mkdir -p "$t/Steam/steamapps/common/Other"; cp -R "$c" "$o"; sed 's/My Game/Other/g' "$t/Steam/steamapps/appmanifest_620.acf" > "$t/Steam/steamapps/appmanifest_621.acf"
out=$(l "$nxm"); has "link goes to its game" "for My Game"
out=$(l "${nxm/mygame/unknown}"); check "asks when unsure" '[[ $out == *"choose"*"620"*"My Game"*"621"*"Other"* ]]'
out=$("$here/bin/arrack-mod" --compat "$o" link "${nxm/mygame/unknown}" 2>&1); has "chosen game" "for Other"
d="/tmp/.wine-$(id -u)/server-$(stat -f '%Xd-%Xi' "$c/pfx" | tr A-F a-f)"
if mkdir -p "$d" 2>/dev/null; then
  chmod 700 "$d"; (cd "$d" && exec python3 -c 'import socket,time;s=socket.socket(socket.AF_UNIX);s.bind("socket");s.listen();time.sleep(20)') & p=$!
  for i in 1 2 3 4 5 6 7 8 9 10; do [ -S "$d/socket" ] && break; sleep .2; done
  out=$(m add "$t/Setup.exe"); has "game open" "close the game"; out=$(m add "$t/wrapped.zip"); has "game open, zip" "close the game"
  kill $p; wait $p 2>/dev/null; rm -f "$d/socket"; rmdir "$d"
fi
echo "$((n-bad))/$n mod checks passed"; [ "$bad" = 0 ]
