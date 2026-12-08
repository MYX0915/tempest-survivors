import json
import plistlib
import subprocess
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from run_balance_matrix import MATRIX, accepted_cases, game_paths, launch_case, main
from pck_fixture import pck_bytes
from summarize_balance_playtest import CHECKPOINTS, DAMAGE_CHECKPOINTS
from test_balance_summary import damage_window, pacing_window, snapshot


class BalanceRunnerTests(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        (self.root / "attempts").mkdir()

    def game_log(self, path, start=None, end=None):
        opening = {
            "schema": 4, "version": "0.2.107", "seed": "90221", "platform": "macOS",
            "os_version": "26.5.1", "cpu": "M5 Pro", "gpu": "M5 Pro", "window_px": [1920, 1080],
            "world_px": [480, 270], "vsync_mode": 1, "max_fps": 0, "input_label": "keyboard",
            "biome": "woods", "hero": "maud", "launch_probe": False,
        }
        closing = {**snapshot(601), "reason": "closed", "observed_seconds": 601}
        opening.update(start or {})
        closing.update(end or {})
        events = [("start", opening), ("frame_pacing", pacing_window())]
        events += [("checkpoint", snapshot(second)) for second in CHECKPOINTS
                   if second <= closing["observed_seconds"]]
        events += [("damage_window", damage_window(edge)) for edge in DAMAGE_CHECKPOINTS
                   if edge <= closing["observed_seconds"]]
        events.append(("end", closing))
        path.write_text("\n".join("PLAYTEST " + json.dumps({"event": name, "metrics": row})
                                   for name, row in events), encoding="utf-8")

    def test_finds_exported_mac_and_windows_programs(self):
        windows = self.root / "windows game with spaces"
        windows.mkdir()
        binary, pack = windows / "TempestSurvivors.exe", windows / "TempestSurvivors.pck"
        with self.assertRaises(ValueError):
            game_paths(windows, "0.2.107")
        for file in (binary, pack):
            file.touch()
        pack.write_bytes(pck_bytes(b"0.2.107"))
        self.assertEqual(game_paths(windows, "0.2.107"), (binary, pack))
        app = self.root / "TempestSurvivors.app"
        contents = app / "Contents"
        (contents / "MacOS").mkdir(parents=True)
        (contents / "Resources").mkdir()
        (contents / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": "Demo", "CFBundleShortVersionString": "0.2.107",
        }))
        binary, pack = contents / "MacOS" / "Demo", contents / "Resources" / "Demo.pck"
        for file in (binary, pack):
            file.touch()
        pack.write_bytes(pck_bytes(b"0.2.107"))
        self.assertEqual(game_paths(app, "0.2.107"), (binary, pack))
        self.assertEqual(game_paths(self.root, "0.2.107"), (binary, pack))
        with self.assertRaisesRegex(ValueError, "应用.*版本"):
            game_paths(app, "0.2.108")
        pack.write_bytes(pck_bytes(b"0.2.106"))
        with self.assertRaisesRegex(ValueError, r"macOS PCK.*0\.2\.106.*0\.2\.107"):
            game_paths(app, "0.2.107")

    def launch(self):
        return launch_case(self.root / "game.exe", self.root / "main.pck", self.root / "probe.gd",
                           self.root, "0.2.107", "90221", "keyboard", "1920x1080", "woods", "maud")

    def test_launch_keeps_isolated_attempt_and_accepts_complete_run(self):
        homes = []

        def game(cmd, cwd, check, env):
            self.assertEqual(cwd.parent, self.root / "attempts")
            home = Path(env["HOME"])
            self.assertTrue(home.is_dir() and not list(home.iterdir()))
            self.assertEqual(env["APPDATA"], str(home))
            homes.append(home)
            (home / "audio.cfg").write_text("test-only")
            self.assertNotIn("--fixed-fps", cmd)
            self.assertNotIn("--verify-launch=true", cmd)
            self.assertEqual(cmd[-5:], ["--biome=woods", "--hero=maud", "--seed=90221",
                                       "--input=keyboard", "--expected-version=0.2.107"])
            self.game_log(Path(cmd[cmd.index("--log-file") + 1]))
            return subprocess.CompletedProcess(cmd, 0)

        with patch("run_balance_matrix.subprocess.run", side_effect=game):
            log = self.launch()
            with self.assertRaises(FileExistsError):
                self.launch()
        self.assertEqual(list(accepted_cases(self.root, "0.2.107", "90221", "keyboard")), [(log, ("woods", "maud"))])
        self.assertEqual(len(list((self.root / "attempts").glob("*.log"))), 2)
        self.assertEqual(len(set(homes)), 2)
        self.assertTrue(all(not home.exists() for home in homes))
        with self.assertRaises(ValueError):
            list(accepted_cases(self.root, "0.2.107", "90221", "gamepad"))

    def test_rejects_probe_wrong_case_early_exit_and_nonzero_process(self):
        for header, end, code in (
            ({"launch_probe": True}, {}, 0), ({"hero": "gareth"}, {}, 0),
            ({"window_px": [960, 540]}, {}, 0), ({"world_px": "480x270"}, {}, 0),
            ({}, {"window_resized": True}, 0), ({}, {"observed_seconds": 200}, 0), ({}, {}, 1),
        ):
            def game(cmd, cwd, check, env):
                self.game_log(cwd / "game.log", start=header, end=end)
                return subprocess.CompletedProcess(cmd, code)

            with patch("run_balance_matrix.subprocess.run", side_effect=game), self.assertRaises(ValueError):
                self.launch()
        self.assertFalse(list(self.root.glob("*.log")))
        self.assertEqual(len(list((self.root / "attempts").glob("*.log"))), 7)

    def test_zero_exit_with_shader_error_is_retained_but_not_accepted(self):
        def game(cmd, cwd, check, env):
            path = cwd / "game.log"
            self.game_log(path)
            with path.open("a", encoding="utf-8") as log:
                log.write("\nSHADER ERROR: unreadable frame\n")
            return subprocess.CompletedProcess(cmd, 0)

        with patch("run_balance_matrix.subprocess.run", side_effect=game), self.assertRaisesRegex(ValueError, "SHADER ERROR"):
            self.launch()
        self.assertFalse((self.root / "woods-maud.log").exists())
        attempt, = (self.root / "attempts").glob("*.log")
        self.assertIn("SHADER ERROR:", attempt.read_text(encoding="utf-8"))

    def test_status_names_invalid_log_and_never_launches(self):
        path = self.root / "woods-maud.log"
        self.game_log(path)
        with path.open("a", encoding="utf-8") as log:
            log.write("\nERROR: shutdown failed\n")
        argv = ["runner", "--output", str(self.root), "--version", "0.2.107", "--input", "keyboard"]
        with patch("sys.argv", argv), patch("run_balance_matrix.subprocess.run") as game, \
                redirect_stderr(StringIO()) as errors, self.assertRaises(SystemExit):
            main()
        game.assert_not_called()
        self.assertIn("woods-maud.log", errors.getvalue())
        self.assertIn("ERROR:", errors.getvalue())

    def test_cli_resumes_all_eight_cases_without_relaunching_completed_ones(self):
        for name in ("TempestSurvivors.exe", "TempestSurvivors.pck"):
            (self.root / name).touch()
        (self.root / "TempestSurvivors.pck").write_bytes(pck_bytes(b"0.2.107"))
        selected = []

        def game(cmd, cwd, check, env):
            options = dict(arg[2:].split("=", 1) for arg in cmd[cmd.index("--") + 1:])
            selected.append((options["biome"], options["hero"]))
            self.game_log(cwd / "game.log", start=options)
            return subprocess.CompletedProcess(cmd, 0)

        argv = ["runner", "--launch", "--game", str(self.root), "--output", str(self.root),
                "--version", "0.2.107", "--input", "keyboard"]
        with patch("sys.argv", argv), patch("run_balance_matrix.subprocess.run", side_effect=game):
            for _ in range(9):
                with redirect_stdout(StringIO()) as output:
                    self.assertEqual(main(), 0)
            self.assertIn('"matrix_ready_for_review": true', output.getvalue())
        self.assertEqual(selected, [(biome, hero) for biome, heroes in MATRIX.items() for hero in heroes])

    def test_status_lists_existing_coverage_and_never_runs_the_game(self):
        self.game_log(self.root / "woods-maud.log")
        untouched = self.root / "not-created"
        for root, accepted in ((self.root, True), (untouched, False)):
            argv = ["runner", "--status", "--output", str(root), "--seed", "90221",
                    "--version", "0.2.107", "--input", "keyboard"]
            with patch("sys.argv", argv), patch("run_balance_matrix.subprocess.run") as game:
                with redirect_stdout(StringIO()) as output:
                    self.assertEqual(main(), 0)
                game.assert_not_called()
            report = json.loads(output.getvalue())
            self.assertEqual("woods/maud" in report["cases"], accepted)
            self.assertEqual(len(report["missing"]), 7 if accepted else 8)
            self.assertFalse(report["matrix_ready_for_review"])
        self.assertFalse(untouched.exists())

    def test_game_path_alone_no_longer_launches_or_creates_directories(self):
        target = self.root / "not-created"
        argv = ["runner", "--game", str(self.root / "never-inspected"), "--output", str(target),
                "--version", "0.2.107", "--input", "keyboard"]
        with patch("sys.argv", argv), patch("run_balance_matrix.game_paths") as resolve, \
                patch("run_balance_matrix.subprocess.run") as game, redirect_stdout(StringIO()) as output:
            self.assertEqual(main(), 0)
        self.assertEqual(len(json.loads(output.getvalue())["missing"]), 8)
        resolve.assert_not_called()
        game.assert_not_called()
        self.assertFalse(target.exists())

    def test_wrong_installed_pack_is_rejected_before_creating_attempt_or_launching(self):
        (self.root / "TempestSurvivors.exe").touch()
        pack = self.root / "TempestSurvivors.pck"
        target = self.root / "not-created"
        argv = ["runner", "--launch", "--game", str(self.root), "--output", str(target),
                "--version", "0.2.107", "--input", "keyboard"]
        for data, message in ((pck_bytes(b"0.2.106"), r"PCK.*0\.2\.106.*0\.2\.107"),
                              (b"GDPC", "PCK 校验失败")):
            with self.subTest(message=message):
                pack.write_bytes(data)
                with patch("sys.argv", argv), patch("run_balance_matrix.subprocess.run", return_value=subprocess.CompletedProcess([], 1)) as game, \
                        redirect_stdout(StringIO()), redirect_stderr(StringIO()) as errors, self.assertRaises(SystemExit) as stopped:
                    main()
                self.assertEqual(stopped.exception.code, 1)
                self.assertRegex(errors.getvalue(), message)
                self.assertFalse(target.exists())
                game.assert_not_called()

    def test_resume_inherits_peer_resolution_and_refuses_explicit_mismatch(self):
        self.game_log(self.root / "woods-maud.log", start={"window_px": [960, 540]})
        argv = ["runner", "--launch", "--game", str(self.root), "--output", str(self.root),
                "--version", "0.2.107", "--input", "keyboard"]

        def game(cmd, cwd, check, env):
            self.assertEqual(cmd[cmd.index("--resolution") + 1], "960x540")
            self.game_log(cwd / "game.log", start={"hero": "aisha", "window_px": [960, 540]})
            return subprocess.CompletedProcess(cmd, 0)

        with patch("run_balance_matrix.game_paths", return_value=(self.root / "game", self.root / "pack")) as resolve, \
                patch("run_balance_matrix.subprocess.run", side_effect=game) as run, redirect_stdout(StringIO()):
            with patch("sys.argv", argv + ["--resolution", "1920x1080"]), \
                    redirect_stderr(StringIO()) as errors, self.assertRaises(SystemExit) as stopped:
                main()
            self.assertEqual(stopped.exception.code, 1)
            self.assertIn("960x540", errors.getvalue())
            resolve.assert_not_called()
            run.assert_not_called()
            with patch("sys.argv", argv):
                self.assertEqual(main(), 0)
            run.assert_called_once()
        self.assertTrue((self.root / "woods-aisha.log").is_file())

    def test_launch_opt_in_is_not_abbreviated_or_combined_with_status(self):
        argv = ["runner", "--game", str(self.root), "--output", str(self.root),
                "--version", "0.2.107", "--input", "keyboard"]
        with patch("run_balance_matrix.subprocess.run") as game:
            for flags in (["--la"], ["--launch", "--status"]):
                with patch("sys.argv", argv + flags), redirect_stderr(StringIO()), self.assertRaises(SystemExit) as stopped:
                    main()
                self.assertEqual(stopped.exception.code, 2)
        game.assert_not_called()

    def test_changed_runtime_setup_does_not_promote_attempt_into_pair(self):
        self.game_log(self.root / "woods-maud.log")
        argv = ["runner", "--launch", "--game", str(self.root), "--output", str(self.root),
                "--version", "0.2.107", "--input", "keyboard"]

        def game(cmd, cwd, check, env):
            self.game_log(cwd / "game.log", start={"hero": "aisha", "gpu": "other GPU"})
            return subprocess.CompletedProcess(cmd, 0)

        with patch("sys.argv", argv), patch("run_balance_matrix.game_paths", return_value=(self.root / "game", self.root / "pack")), \
                patch("run_balance_matrix.subprocess.run", side_effect=game), redirect_stdout(StringIO()), \
                redirect_stderr(StringIO()) as errors, self.assertRaises(SystemExit) as stopped:
            main()
        self.assertEqual(stopped.exception.code, 1)
        self.assertIn("gpu", errors.getvalue())
        self.assertFalse((self.root / "woods-aisha.log").exists())
        self.assertEqual(len(list((self.root / "attempts").glob("*.log"))), 1)
        self.assertTrue((self.root / "woods-maud.log").is_file())

    def test_existing_pair_conflict_stops_launch_before_opening_another_window(self):
        for name in ("TempestSurvivors.exe", "TempestSurvivors.pck"):
            (self.root / name).touch()
        first = self.root / "woods-maud.log"
        second = self.root / "woods-aisha.log"
        self.game_log(first)
        self.game_log(second, start={"hero": "aisha", "window_px": [960, 540]})
        expected_logs = (first.read_bytes(), second.read_bytes())
        argv = ["runner", "--game", str(self.root), "--output", str(self.root),
                "--version", "0.2.107", "--input", "keyboard"]
        for args in (argv, argv + ["--status"]):
            with patch("sys.argv", args), patch("run_balance_matrix.subprocess.run") as game:
                with redirect_stdout(StringIO()) as output:
                    self.assertEqual(main(), 1)
                game.assert_not_called()
            report = json.loads(output.getvalue())
            self.assertIn("window_px", report["issues"][0])
            self.assertFalse(report["matrix_ready_for_review"])
        self.assertEqual((first.read_bytes(), second.read_bytes()), expected_logs)


if __name__ == "__main__":
    unittest.main()
