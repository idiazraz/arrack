"""Use the fake engine from run.sh. Never touch a live game or Steam folder."""
import os
from pathlib import Path
import runpy
import signal
import subprocess
import sys
import time
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
base = Path(sys.argv[1])
data = base / "compat data"
sessions = data / "arrack-sessions"
env = dict(os.environ, HOME=str(base), STEAM_COMPAT_DATA_PATH=str(data),
           STEAM_COMPAT_CLIENT_INSTALL_PATH=str(base), ARRACK_NO_PROFILE="1")
wine = base / "engine dir/bin/wine"
if wine.is_symlink():
    raise RuntimeError("expected fake Wine")
if Path(env["ARRACK_ENGINE"]) != wine.parents[1] or "echo booted" not in wine.read_text():
    raise RuntimeError("run through tests/run.sh with its disposable fake engine")
wine.write_text("""#!/bin/bash
if [ "$1" = wineboot ]; then mkdir -p "$WINEPREFIX/drive_c/windows/syswow64"; exit; fi
echo 'PRIVATE' >&2
echo 'arrack: GPU error 3, passes that did not finish:' >&2
printf 'PRIVATE\\n1700000000 59.9 20.0 1\\n' >> "$ARRACK_FPS_LOG"
if [ "$STALL" = yes ]; then exec sleep 30; fi
exit 7
""")


def launch(app="1407200", **extra):
    return subprocess.Popen([root / "addon/tools/arrack/run", "waitforexitandrun",
                             sys.argv[2], "PRIVATE"], env=dict(env, SteamAppId=app, **extra),
                            start_new_session=True)


def wait_for(check):
    for _ in range(100):
        if check():
            return
        time.sleep(0.1)
    raise AssertionError("session recording timed out")


assert launch("620").wait() == 7
assert launch(ARRACK_CRASH_LOG="0").wait() == 7
game = launch(STALL="yes", ARRACK_FPS_CAP="PRIVATE", ARRACK_GPU_LOG="1")
try:
    wait_for(lambda: any("frame " in p.read_text() and p.read_text().count("heartbeat") >= 7
                         for p in sessions.glob("*.log")))
    first, = sessions.glob("*.log")
    assert game.poll() is None
finally:
    # Only this test's private fake Wine + recorder process group.
    if game.poll() is None:
        os.killpg(game.pid, signal.SIGKILL)
    game.wait()

saved = first.read_text()
assert "engine=custom" in saved and "metal_error 3" in saved
assert saved.count("frame 1700000000 59.9 20.0 1") == 1
assert "launcher_gone" not in saved and "PRIVATE" not in saved
assert "gpu_log=1" in saved and "cap=other" in saved
assert first.stat().st_mode & 0o077 == 0
for i in range(5):
    (sessions / f"wot-2000010{i+1}-000000-aaaaaaaa.log").touch()
other = sessions / "keep.log"
other.touch()
assert launch().wait() == 7
wait_for(lambda: any("launcher_gone" in p.read_text() for p in sessions.glob("*.log")))
assert first.read_text() == saved and other.exists()
assert len(list(sessions.glob("wot-*.log"))) == 5
# A blocked destination must not affect Wine's exit code.
sessions.rename(data / "saved")
sessions.touch()
assert launch().wait() == 7
wait_for(lambda: "session recording stopped" in (data / "arrack.log").read_text())

# Exercise the actual sync path and force the fallback used by other filesystems.
helper = runpy.run_path(str(root / "bin/record-session"))
with (data / "saved/keep.log").open("ab") as out, patch("os.fsync", wraps=os.fsync) as sync:
    with patch("fcntl.fcntl", side_effect=OSError):
        helper["flush"](out.fileno())
    sync.assert_called_once_with(out.fileno())
print("ok   WoT session survives abrupt stop and relaunch, privacy and retention")
