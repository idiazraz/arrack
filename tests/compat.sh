#!/bin/bash
# Unit checks for bin/test-game parsers, privacy redaction, and markdown rendering.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
python3 -m py_compile "$here/bin/test-game"
python3 - "$here/bin/test-game" "$t" "$here/app/Sources/ArrackBackend.swift" <<'PY'
import importlib.util, json
from importlib.machinery import SourceFileLoader
from pathlib import Path
import sys

spec = importlib.util.spec_from_loader("test_game", SourceFileLoader("test_game", sys.argv[1]))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
tmp = Path(sys.argv[2])

# The app and this tool must warn about the same anti-cheats.
import re
swift = Path(sys.argv[3]).read_text().split("antiCheatNames: [(String, String)] = [")[1].split("\n    ]")[0]
assert dict(re.findall(r'\(#"(.+?)"#, "(.+?)"\)', swift)) == mod.ANTICHEAT_NAMES, swift
game = tmp / "anticheat"
(game / "Bin/Win64").mkdir(parents=True)
for name in ("BEService_x64.exe", "AdobeService.exe", "unprotect.exe", "ricochet.wad", "vgk.sys"):
    (game / "Bin/Win64" / name).touch()
assert mod.inspect_install_dir(game)["anti_cheat"] == ["BEService_x64.exe", "vgk.sys"]

from unittest.mock import patch
from types import SimpleNamespace
processes = r"""10 Z:\Steam\common\Demo Game\game.exe
11 C:\Windows\msiexec.exe
12 /bin/bash
13 Z:\Steam\common\Demo Game\UnityCrashHandler64.exe
14 Z:\Steam\common\Other\game.exe"""
with patch.object(mod, "run_cmd", return_value=SimpleNamespace(stdout=processes)) as cmd:
    assert mod.find_game_pids("Demo Game") == [10]
    cmd.assert_called_once_with(["ps", "-axo", "pid=,comm="])

prefix = tmp / "pfx"
prefix.mkdir()
(prefix / "system.reg").touch()
log = "arrack: engine=/repo/engine/patched"
with patch.object(mod, "game_images", side_effect=[{10: "Demo Game.exe"}, {}]), \
        patch.object(mod, "post_external_quit", return_value=True) as ext_quit, \
        patch.object(mod.subprocess, "run") as run:
    assert mod.close_test_game(tmp, "Demo Game", {10}, log) == "external_quit"
    ext_quit.assert_called_once_with(prefix)
    run.assert_not_called()
with patch.object(mod, "game_images", side_effect=[{10: "Demo Game.exe"}, {}]), \
        patch.object(mod, "post_external_quit", return_value=False), \
        patch.object(mod.subprocess, "run") as run:
    assert mod.close_test_game(tmp, "Demo Game", {10}, log) == "window_close"
    args, kwargs = run.call_args
    assert args[0][1:] == [r"C:\windows\system32\taskkill.exe", "/IM", "Demo Game.exe"]
    assert kwargs["env"]["WINEPREFIX"] == str(prefix)
with patch.object(mod, "game_images", return_value={11: "Other.exe"}), \
        patch.object(mod, "post_external_quit") as ext_quit, \
        patch.object(mod.subprocess, "run") as run:
    assert mod.close_test_game(tmp, "Demo Game", {10}, log) == "still_running"
    ext_quit.assert_not_called()
    run.assert_not_called()
with patch.object(mod, "DIAG", tmp):
    first = tmp / "old.gpuRestart"
    first.touch()
    before = mod.gpu_reports()
    first.unlink()
    (tmp / "new.gpuRestart").touch()
    assert mod.gpu_reports() - before == {"new.gpuRestart"}

rows = [{"name": "Example", "status": status, "verification": check} for status, check in [
    ("menu", "menu"), ("blocked", "startup"), ("native_mac", "inspect"),
    ("playable_with_issues", "gameplay"), ("experimental", "benchmark")]]
assert "**4 Windows games tested** · 1 with verified gameplay" in mod.render_markdown({"games": rows})

fps = mod.parse_fps_log("100 60.0 18.5 0\n101 120.0 10.2 1\n")
assert fps == {"samples": 2, "avg_fps": 90.0, "min_fps": 60.0, "max_fps": 120.0, "worst_frame_ms": 18.5, "sound_gaps": 1}, fps

alog = mod.parse_arrack_log(
    "arrack: engine=/Users/alice/Arrack/engine/patched\n"
    "arrack: kept existing users/steamuser untouched (2 conflict(s) with users/alice)\n"
    "info:  Using feature level D3D_FEATURE_LEVEL_11_0\n"
    "Unhandled exception at /Users/alice/secret 76561198000000001\n"
    "steam.exe: game finished, exit code 0\n"
)
assert alog["engine"] == "patched"
assert alog["graphics_api"] == "DX11 (DXMT)"
assert alog["cloud_conflicts"] == 2
assert alog["exit_code"] == 0
assert alog["error_highlights"] and "alice" not in alog["error_highlights"][0] and "76561198000000001" not in alog["error_highlights"][0]

cloud = mod.parse_cloud_delta([
    "[2026] [AppID 550] Upload OK for file SECRET",
    "[2026] [AppID 551] Upload OK for file OTHER",
    "[2026] [AppID 550] Download OK for file SECRET",
    "[2026] [AppID 550] Skipping download of file SECRET to our platform, failed to resolve path",
    "[2026] [AppID 550] YldWriteCacheDirectoryToFile - empty vector, deleting '~/remotecache.vdf'",
    "[2026] [AppID 550] deleting file SECRET",
], 550)
assert cloud == {"cloud_uploaded": 1, "cloud_downloaded": 1, "cloud_unresolved": 1, "cloud_persisted": 0, "cloud_deleted": 1}, cloud

for field, label in (("cloud_uploaded", "uploaded"), ("cloud_persisted", "retained")):
    assert f"2 {label}" in mod.render_markdown({"games": [{"appid": 550, field: 2}]})
    assert "1 deleted!" in mod.render_markdown({"games": [{"appid": 550, field: 2, "cloud_deleted": 1}]})

db = tmp / "compat.json"; md = tmp / "compat.md"
mod.upsert_db(db, md, {
    "appid": 550, "name": "Demo", "status": "rendered", "verification": "startup",
    "engine": "patched", "graphics_api": "DX11 (DXMT)", "avg_fps": 60.0,
    "worst_frame_ms": 20.0, "sound_gaps": 0, "cloud_downloaded": 1,
    "cloud_unresolved": 0, "cloud_conflicts": 0, "cloud_deleted": 0,
    "gpu_resets_delta": 0, "notes": "Path /Users/alice/foo",
}, {"cpu": "TestCPU", "gpu": "TestGPU", "macos": "26"})
text = md.read_text()
assert "Demo" in text and "alice" not in text and "TestGPU" in text
assert "## Reported by users" not in text
report = {"appid": 550, "name": "Community", "source": "user_report", "issue": 1,
          "status": "playable", "verification": "gameplay", "notes": "/Users/alice/foo",
          "hardware": {"gpu": "OtherGPU", "macos": "26.7"}}
mod.upsert_db(db, md, report)
main, reports = md.read_text().split("## Reported by users")
assert "**1 Windows games tested** · 0 with verified gameplay" in main
assert "Demo" in main and "Community" not in main and "OtherGPU" not in main
assert "Community" in reports and "OtherGPU, macOS 26.7" in reports and "alice" not in reports
mod.upsert_db(db, md, {"appid": 550, "name": "Retested"})
assert "Retested" in md.read_text() and "Community" in md.read_text()
print("ok   test-game parsers, redaction, and markdown rendering")
PY
"$here/bin/test-game" --render-only --db "$here/docs/compatibility.json" --md "$t/live.md" >/dev/null
cmp -s "$here/docs/compatibility.md" "$t/live.md"
echo "ok   docs/compatibility.md matches compatibility.json"
