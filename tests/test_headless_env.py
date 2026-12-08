"""Verify the opt-in QA launcher without starting any game or editor."""

from contextlib import redirect_stderr
from io import StringIO
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

from tools.headless_env import main


class IsolatedLauncherTests(unittest.TestCase):
    def test_requires_an_explicit_mode_and_executable(self):
        with patch("tools.headless_env.subprocess.run") as run, redirect_stderr(StringIO()):
            for args in ([], ["Godot"], ["--headless"], ["--other", "Godot"]):
                self.assertEqual(main(args), 2)
            run.assert_not_called()

    def test_isolates_child_and_preserves_mode_arguments_and_status(self):
        for mode in ("--headless", "--launch"):
            with self.subTest(mode=mode):
                children = []
                args = ["a game.exe", "--audio-driver", "Dummy", "--", "--frontier=frost"]

                def child(command, *, env, check):
                    expected = [*args[:3], mode, *args[3:]] if mode == "--headless" else args
                    self.assertEqual(command, expected)
                    self.assertFalse(check)
                    directory = Path(env["HOME"])
                    self.assertTrue(directory.is_dir())
                    for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                        self.assertEqual(Path(env[key]), directory)
                    (directory / "fake-test-settings.cfg").touch()
                    children.append(directory)
                    return subprocess.CompletedProcess(command, 17)

                with patch("tools.headless_env.subprocess.run", side_effect=child):
                    self.assertEqual(main([mode, *args]), 17)
                self.assertEqual(len(children), 1)
                self.assertFalse(children[0].exists())

    def test_headless_is_the_last_engine_option_before_the_other_user_separator(self):
        with patch("tools.headless_env.subprocess.run", return_value=subprocess.CompletedProcess([], 0)) as run:
            self.assertEqual(main(["--headless", "Godot", "--display-driver", "macos", "++", "--script-option"]), 0)
        self.assertEqual(run.call_args.args[0],
                         ["Godot", "--display-driver", "macos", "--headless", "++", "--script-option"])

    def test_reports_a_failed_launch(self):
        with patch("tools.headless_env.subprocess.run", side_effect=FileNotFoundError("fixture")), redirect_stderr(StringIO()) as err:
            self.assertEqual(main(["--headless", "missing"]), 2)
        self.assertIn("fixture", err.getvalue())
