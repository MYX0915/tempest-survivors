import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from check_headless import cases, classify, run_case


class HeadlessCheckTests(unittest.TestCase):
    def test_process_status_and_engine_log_both_matter(self):
        self.assertIsNone(classify(0, "WARNING: intentional failure fixture\nPASS: done"))
        self.assertIsNotNone(classify(0, "Godot Engine\n"))
        self.assertIsNotNone(classify(3, "PASS: done"))
        for label in ("ERROR", "SCRIPT ERROR", "SHADER ERROR", "FAIL"):
            with self.subTest(label=label):
                self.assertIsNotNone(classify(0, f"{label}: bad state\nPASS: done"))

    def test_always_runs_headless_with_dummy_audio_and_keeps_output(self):
        with TemporaryDirectory() as scratch:
            root = Path(scratch)

            def engine(command, **kwargs):
                self.assertEqual(command[:4], ["godot", "--headless", "--audio-driver", "Dummy"])
                self.assertEqual(command[-3:], ["res://tests/close_progress_smoke.gd", "--", "--daily-close"])
                self.assertEqual(kwargs["cwd"], root)
                self.assertEqual(kwargs["timeout"], 20)
                kwargs["stdout"].write("PASS: done\n")
                return subprocess.CompletedProcess(command, 0)

            case = ("close_daily", "tests/close_progress_smoke.gd", ("--daily-close",))
            with patch("check_headless.subprocess.run", side_effect=engine):
                result = run_case("godot", root, root, case, 20)
            self.assertTrue(result["passed"])
            self.assertIn("PASS: done", (root / result["log"]).read_text())

    def test_timeout_is_not_accepted_and_is_kept_in_the_case_log(self):
        with TemporaryDirectory() as scratch:
            root = Path(scratch)
            case = ("slow", "tests/slow_smoke.gd", ())
            with patch("check_headless.subprocess.run", side_effect=subprocess.TimeoutExpired("godot", 1)):
                result = run_case("godot", root, root, case, 1)
            self.assertFalse(result["passed"])
            self.assertIn("超过 1 秒", (root / result["log"]).read_text())

    def test_each_godot_case_uses_a_fresh_temporary_user_data_directory(self):
        with TemporaryDirectory() as scratch:
            root = Path(scratch)
            launches = []

            def engine(command, **kwargs):
                env = kwargs["env"]
                data = Path(env["HOME"])
                self.assertEqual({env[key] for key in ("HOME", "XDG_DATA_HOME", "APPDATA")}, {str(data)})
                self.assertEqual(env["PATH"], os.environ["PATH"])
                self.assertTrue(data.is_dir())
                self.assertEqual(list(data.iterdir()), [])
                launches.append(data)
                (data / "profile.cfg").write_text("isolated")
                if len(launches) == 2:
                    raise subprocess.TimeoutExpired(command, 1)
                kwargs["stdout"].write("PASS: done\n")
                return subprocess.CompletedProcess(command, 0)

            case = ("user_data", "tests/profile_recovery_smoke.gd", ())
            parent_home = os.environ.get("HOME")
            with patch("check_headless.subprocess.run", side_effect=engine):
                self.assertTrue(run_case("godot", root, root, case, 1)["passed"])
                self.assertFalse(run_case("godot", root, root, case, 1)["passed"])
            self.assertEqual(os.environ.get("HOME"), parent_home)
            self.assertEqual(len(set(launches)), 2)
            self.assertTrue(all(not data.exists() for data in launches))

    def test_lists_source_smokes_and_distinct_close_and_balance_cases(self):
        with TemporaryDirectory() as scratch:
            root = Path(scratch)
            tests = root / "tests"
            tests.mkdir()
            (tests / "close_progress_smoke.gd").touch()
            (tests / "other_smoke.gd").touch()
            (tests / "balance_playtest_smoke.gd").touch()
            (tests / "benchmark.gd").touch()
            selected = list(cases(root))
        self.assertEqual(len(selected), 7)
        self.assertEqual(len({name for name, _, _ in selected}), 7)
        self.assertIn(("other_smoke", "tests/other_smoke.gd", ()), selected)
        self.assertIn(("balance_playtest_smoke_optional_boss", "tests/balance_playtest_smoke.gd", ("--optional-boss",)), selected)
