"""Synthetic Steam and GPU records only. No live launch or system logs."""
from contextlib import redirect_stdout
from datetime import datetime
import io
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch, Mock

BIN = Path(__file__).resolve().parents[1] / "bin"
gpu = runpy.run_path(str(BIN / "check-gpu"))
main = runpy.run_path(str(BIN / "test-game"))["main"]
LOG = """[2026-12-30 12:00:00] AppID 620 adding PID 42
[2026-12-30 12:01:00] AppID 620 no longer tracking PID 42
"""
REPORT = """Date/Time: Wed Dec 30 12:00:30 2026
Application: wine
VM Protection Fault (GFX) status: Page GPUAddress = 0x1234
R/W = RD Task: 42 VA status: valid
"""
EARLY = REPORT.replace("12:00:30", "11:59:59")
OTHER = REPORT.replace("Task: 42", "Task: 88")


def summary(report, log=LOG):
    out = io.StringIO()
    with redirect_stdout(out):
        gpu["summarize"](report, gpu["sessions"](log))
    return out.getvalue()


class Attribution(unittest.TestCase):
    def test_reports(self):
        self.assertIn("620 | process", summary(REPORT))
        self.assertIn("620 | time only", summary(OTHER))
        self.assertIn("- | unknown", summary(EARLY))
        self.assertEqual("", summary(REPORT.replace("wine", "OtherApp")))
        self.assertEqual("", summary(""))
        self.assertEqual("", summary("Date/Time: bad\nApplication: wine"))
        self.assertIn("time only", summary(REPORT.split("VA status")[0]))
        self.assertIn("unknown", summary(REPORT, LOG.splitlines()[0]))
        self.assertIn("unknown", summary(REPORT, LOG.replace("12:01:00", "99:99:99")))

    def test_pid_reuse(self):
        later = LOG.replace("620", "730").replace("12:0", "13:0")
        self.assertIn("730 | process", summary(REPORT.replace("12:", "13:"), LOG + later))
        self.assertIn("unknown", summary(REPORT.replace("12:00:30", "12:30:00"), LOG + later))

    def run_fake(self, report, log=LOG, previous=None):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            (base / "logs").mkdir()
            if log is not None:
                (base / "logs/gameprocess_log.txt").write_text(log)
            if previous:
                (base / "db").write_text(json.dumps({"games": [previous]}))
            (base / "appmanifest_620.acf").touch()
            def launch(*args):
                if report is not None:
                    (base / "late.gpuRestart").write_text(report)
                return Mock(returncode=0)
            fake = dict(STEAM=base, APPS=base, DIAG=base,
                        get_arrack_steam_pid=lambda: 1, get_system_info=lambda: {"arrack_commit": "test"},
                        parse_acf=lambda p: dict(state_flags=4, name="Demo", buildid="1", installdir="Demo"),
                        inspect_install_dir=lambda p: dict(native_mac=False, anti_cheat=[]),
                        find_game_pids=Mock(side_effect=[[], [42]]), run_cmd=launch,
                        close_test_game=lambda *args: "closed")
            out = io.StringIO()
            argv = ["test-game", "620", "--duration", "0", "--db", str(base / "db")]
            start = int(datetime(2026, 12, 30, 12, 0).timestamp()) * 10**9
            with patch.dict(main.__globals__, fake), patch("sys.argv", argv), redirect_stdout(out), \
                    patch("time.sleep"), patch("time.time_ns", side_effect=[start, start + 60 * 10**9]):
                rc = main()
            return rc, json.loads(out.getvalue())

    def test_safety_stop(self):
        for log in (None, LOG.splitlines()[0], LOG.replace("620", "730"),
                    LOG + LOG.replace("620", "730")):
            rc, result = self.run_fake(REPORT, log)
            self.assertEqual((rc, result["status"], result["gpu_resets_delta"]), (1, "blocked", 0))
        for field in ("gpu_resets_delta", "gpu_reports_unmatched"):
            with self.assertRaisesRegex(SystemExit, "Skip unattended"):
                self.run_fake(None, previous={"appid": 620, field: 1})

    def test_prior_session(self):
        old = LOG.replace("12:00:00", "11:59:00").replace("12:01:00", "11:59:59")
        self.assertIn("620 | process", summary(EARLY, old))
        _, result = self.run_fake(EARLY, old + LOG)
        self.assertEqual(result["gpu_resets_delta"], 0)

    def test_runner(self):
        for name, report, count in [("match", REPORT, 1), ("other PID", OTHER, 0),
                                    ("early", EARLY, 0), ("none", None, 0),
                                    ("other app", REPORT.replace("wine", "Safari"), 0),
                                    ("cut off", REPORT[:30], 0)]:
            with self.subTest(name=name):
                rc, result = self.run_fake(report)
                self.assertEqual(rc, int(report is not None))
                self.assertEqual(result["gpu_resets_delta"], count)
                self.assertEqual(result["gpu_reports_unmatched"], int(report is not None) - count)
                if report is not None and not count:
                    self.assertEqual(result["status"], "blocked")
                self.assertEqual(result["status"] == "gpu_reset", bool(count))


if __name__ == "__main__":
    unittest.main()
