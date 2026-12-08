"""Verify native smoke evidence handling without claiming a Windows run."""

import contextlib
import io
import json
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_native_windows as native
from pck_fixture import pck_bytes


def passing_log(mode="normal"):
    width, height = native.RENDER_SIZES[mode]
    resolution = f"{width}x{height}"
    return (
        "QA version=0.2.2 platform=Windows display=windows\n"
        f"RENDER window={resolution} output={resolution} world=480x270 scale={width // 480}\n"
        "AUDIO driver=WASAPI playback_advance=0.10000s since_last_mix=0.004s\n"
        f"QA close={mode}\n{native.PASS_LINE}\n"
    )


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def png_frame(width, height, compressed=None):
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    if compressed is None:
        compressed = zlib.compress(bytes((width * 4 + 1) * height))
    half = len(compressed) // 2
    return (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header) + png_chunk(b"sRGB", b"\0")
            + png_chunk(b"IDAT", compressed[:half]) + png_chunk(b"IDAT", compressed[half:]) + png_chunk(b"IEND", b""))


class WindowsNativeTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.executable = self.root / "TempestSurvivors.exe"
        self.pack = self.root / "TempestSurvivors.pck"
        self.script = self.root / "check_release_pack.gd"
        for item in (self.executable, self.pack, self.script):
            item.write_bytes(item.name.encode())
        self.pack.write_bytes(pck_bytes(b"0.2.2"))
        self.output = self.root / "evidence"

    def collect(self, manifest=None):
        return native.collect(
            self.executable, self.pack, self.script, self.output, "0.2.2", "Windows", "WASAPI",
            manifest=manifest,
        )

    def release_manifest(self):
        manifest = self.root / "manifest.json"
        for name in native.WINDOWS_FILES:
            path = self.root / name
            if not path.exists():
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(name.encode())
        payload = {
            "version": "0.2.2", "launch_paths": {"windows": self.executable.name},
            "content_sha256": {f"windows/{name}": native.digest(self.root / name) for name in native.WINDOWS_FILES},
        }
        manifest.write_text(json.dumps(payload), encoding="utf-8")
        return manifest, payload

    def test_log_requires_all_evidence(self):
        normal = passing_log()
        self.assertEqual([], native.log_problems(normal, "0.2.2", "Windows", "WASAPI", "normal"))
        for log in (
            normal.replace("0.2.2", "0.2.1"), normal.replace("display=windows", "display=headless"),
            normal.replace("platform=Windows", "platform=macOS"), normal.replace("WASAPI", "Dummy"),
            normal.replace("0.10000s", "0.04000s"), normal.replace("QA close=normal", "QA close=paused"),
            normal + "WARNING: ObjectDB instances leaked\n", normal + "SCRIPT ERROR: missing resource\n",
            normal.replace(native.PASS_LINE, ""),
        ):
            with self.subTest(log=log):
                self.assertTrue(native.log_problems(log, "0.2.2", "Windows", "WASAPI", "normal"))

    def test_collects_both_exit_paths_and_hashes_in_new_directory(self):
        def launch(command, **options):
            self.assertTrue(Path(command[0]).is_file())
            self.assertFalse(list(Path(options["cwd"]).iterdir()))
            isolated = Path(options["env"]["APPDATA"])
            self.assertTrue(isolated.is_dir())
            self.assertEqual(list(isolated.iterdir()), [])
            (isolated / "audio.cfg").write_bytes(b"graphical test settings")
            self.assertIn("--expected-version=0.2.2", command)
            self.assertNotIn("--headless", command)
            self.assertEqual(options["timeout"], 30)
            mode = "paused" if "--paused-close" in command else "normal"
            width, height = native.RENDER_SIZES[mode]
            self.assertEqual(command[command.index("--resolution") + 1], f"{width}x{height}")
            screenshot = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--render-evidence="))
            Path(screenshot).write_bytes(png_frame(width, height))
            Path(command[command.index("--log-file") + 1]).write_text(passing_log(mode), encoding="utf-8")
            return subprocess.CompletedProcess(command, 0)

        with patch.object(native.subprocess, "run", side_effect=launch) as runner:
            result = self.collect()
            self.assertEqual(runner.call_count, 2)
            user_dirs = {Path(call.kwargs["env"]["APPDATA"]) for call in runner.call_args_list}
            self.assertEqual(len(user_dirs), 2)
            self.assertTrue(all(not directory.exists() for directory in user_dirs))
            with self.assertRaises(FileExistsError):
                self.collect()
            self.assertEqual(runner.call_count, 2)
        self.assertTrue(result["passed"])
        self.assertEqual(native.digest(self.pack), result["pack_sha256"])
        self.assertEqual(["normal", "paused"], [check["mode"] for check in result["checks"]])
        self.assertEqual(["1920x1080", "960x540"], [check["resolution"] for check in result["checks"]])
        self.assertEqual(["normal.png", "paused.png"], [check["screenshot"] for check in result["checks"]])
        self.assertEqual(result, json.loads((self.output / "results.json").read_text(encoding="utf-8")))

    def test_missing_log_timeout_and_nonzero_exit_cannot_pass(self):
        def launch(command, **options):
            if "--paused-close" in command:
                return subprocess.CompletedProcess(command, 1)
            raise subprocess.TimeoutExpired(command, options["timeout"])

        with patch.object(native.subprocess, "run", side_effect=launch):
            result = self.collect()
        self.assertFalse(result["passed"])
        self.assertIsNone(result["checks"][0]["exit_code"])
        self.assertIn("进程未在 30 秒内退出", result["checks"][0]["problems"])
        self.assertEqual(1, result["checks"][1]["exit_code"])
        self.assertIsNone(result["checks"][1]["log"])

    def test_collect_records_matching_release_manifest(self):
        manifest, payload = self.release_manifest()
        (self.root / "steam-extra.txt").write_bytes(b"outside the depot manifest")
        with patch.object(native, "run_check", return_value={"passed": True}) as runner:
            result = self.collect(manifest)
        self.assertEqual(runner.call_count, 2)
        self.assertTrue(result["passed"])
        report = result["release_manifest"]
        self.assertEqual(native.digest(manifest), report["sha256"])
        self.assertEqual(set(native.WINDOWS_FILES), set(report["content_sha256"]))
        self.assertEqual(payload["content_sha256"]["windows/TempestSurvivors.pck"], result["pack_sha256"])

    def test_manifest_mismatch_refuses_to_launch_or_create_output(self):
        manifest, payload = self.release_manifest()
        original = manifest.read_text(encoding="utf-8")
        file_key = "windows/TempestSurvivors.pck"
        bad_manifests = (
            "not a JSON document",
            original.replace("0.2.2", "0.2.3"),
            original.replace('"windows": "TempestSurvivors.exe"', '"windows": "wrong.exe"'),
            original.replace(file_key, "windows/../TempestSurvivors.pck"),
            original.replace(payload["content_sha256"][file_key], "not-a-hash"),
        )
        with patch.object(native, "run_check") as runner:
            for bad in bad_manifests:
                manifest.write_text(bad, encoding="utf-8")
                with self.assertRaises(ValueError):
                    self.collect(manifest)
                self.assertFalse(self.output.exists())
            manifest.write_text(original, encoding="utf-8")
            (self.root / "licenses/Godot/GODOT-LICENSE.txt").write_bytes(b"different license")
            with self.assertRaisesRegex(ValueError, "GODOT-LICENSE.txt"):
                self.collect(manifest)
            self.assertFalse(self.output.exists())
            runner.assert_not_called()

    def test_files_only_is_read_only_without_windows_or_graphics(self):
        manifest, data = self.release_manifest()
        argv = ["check", "--verify-files-only", "--install-dir", str(self.root),
                "--version", "0.2.2", "--manifest", str(manifest)]
        files_before = {p.relative_to(self.root): p.read_bytes() for p in self.root.rglob("*") if p.is_file()}
        with patch.object(sys, "argv", argv), patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native.subprocess, "run") as runner, contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(0, native.main())
            runner.assert_not_called()
        evidence = json.loads(output.getvalue())
        self.assertEqual("release_files_only", evidence["scope"])
        self.assertFalse(evidence["native_run_checked"])
        self.assertEqual(data["version"], evidence["game_version"])
        self.assertEqual(native.digest(manifest), evidence["release_manifest"]["sha256"])
        self.assertTrue(evidence["release_manifest"]["passed"])
        self.assertEqual(files_before, {p.relative_to(self.root): p.read_bytes() for p in self.root.rglob("*") if p.is_file()})

    def test_files_only_rejects_changed_payload_or_conflicting_options(self):
        manifest, _ = self.release_manifest()
        self.pack.write_bytes(b"changed")
        argv = ["check", "--verify-files-only", "--install-dir", str(self.root),
                "--version", "0.2.2", "--manifest", str(manifest)]
        for arguments, message, code in (
            (argv, "TempestSurvivors.pck", 1),
            (argv[:-2], "需要 --manifest", 2),
            (argv + ["--output", str(self.output)], "不接受", 2),
        ):
            with patch.object(sys, "argv", arguments), patch.object(native.subprocess, "run") as runner, \
                    contextlib.redirect_stderr(io.StringIO()) as error, self.assertRaises(SystemExit) as stopped:
                native.main()
            self.assertEqual(code, stopped.exception.code)
            self.assertIn(message, error.getvalue())
            self.assertFalse(self.output.exists())
            runner.assert_not_called()

    def test_files_only_checks_embedded_version_not_just_matching_hash(self):
        variants = ((pck_bytes(b"0.2.1"), r"PCK.*0\.2\.1.*0\.2\.2"),
                    (pck_bytes(b"0.2.2")[:-1], "PCK 校验失败"))
        for data, message in variants:
            with self.subTest(message=message):
                self.pack.write_bytes(data)
                manifest, _ = self.release_manifest()
                argv = ["check", "--verify-files-only", "--install-dir", str(self.root),
                        "--version", "0.2.2", "--manifest", str(manifest)]
                with patch.object(sys, "argv", argv), patch.object(native.subprocess, "run") as runner, \
                        contextlib.redirect_stdout(io.StringIO()) as output, contextlib.redirect_stderr(io.StringIO()) as error, \
                        self.assertRaises(SystemExit) as stopped:
                    native.main()
                self.assertEqual(1, stopped.exception.code)
                self.assertRegex(error.getvalue(), message)
                self.assertEqual("", output.getvalue())
                runner.assert_not_called()

    def test_native_preflight_stops_mixed_installs_even_without_a_manifest(self):
        previous = self.root / "previous"
        previous.mkdir()
        old_executable = previous / self.executable.name
        old_executable.write_bytes(b"old executable")
        old_pack = previous / self.pack.name
        old_build = (old_executable, old_pack, "0.2.1")
        for current_version, previous_version, rejected in (("0.2.1", "0.2.1", "0.2.2"),
                                                            ("0.2.2", "0.2.2", "0.2.1")):
            with self.subTest(expected=rejected):
                self.pack.write_bytes(pck_bytes(current_version.encode()))
                old_pack.write_bytes(pck_bytes(previous_version.encode()))
                for upgrade_only in (False, True):
                    output = self.root / f"evidence-{rejected}-{upgrade_only}"
                    with patch.object(native, "run_check", return_value={"passed": True}) as launch, \
                            patch.object(native, "run_profile_upgrade", return_value={"passed": True}) as upgrade, \
                            self.assertRaisesRegex(ValueError, f"PCK.*{rejected}"):
                        native.collect(self.executable, self.pack, self.script, output, "0.2.2", "Windows", "WASAPI",
                                       previous=old_build, upgrade_only=upgrade_only)
                    launch.assert_not_called()
                    upgrade.assert_not_called()
                    self.assertFalse(output.exists())

    def test_cli_requires_explicit_launch_even_on_windows(self):
        manifest, _ = self.release_manifest()
        argv = ["check", "--install-dir", str(self.root), "--version", "0.2.2",
                "--output", str(self.output), "--manifest", str(manifest)]
        for arguments in (argv, argv + ["--la"], argv + ["--verify-files-only", "--launch"]):
            with patch.object(sys, "argv", arguments), patch.object(native.platform, "system", return_value="Windows"), \
                    patch.object(native.platform, "machine", return_value="AMD64"), \
                    patch.object(native, "collect") as collect, contextlib.redirect_stderr(io.StringIO()) as error, \
                    self.assertRaises(SystemExit) as stopped:
                native.main()
            self.assertEqual(2, stopped.exception.code)
            self.assertIn("--launch", error.getvalue())
            collect.assert_not_called()
            self.assertFalse(self.output.exists())

    def test_release_file_changed_during_qa_keeps_failed_report(self):
        manifest, _ = self.release_manifest()

        def launch(*_args):
            self.pack.write_bytes(b"changed by an updater")
            return {"passed": True}

        with patch.object(native, "run_check", side_effect=launch):
            result = self.collect(manifest)
        self.assertFalse(result["passed"])
        self.assertFalse(result["release_manifest"]["passed"])
        self.assertIn(self.pack.name, result["release_manifest"]["problem"])
        self.assertEqual(result, json.loads((self.output / "results.json").read_text(encoding="utf-8")))

    def test_cli_requires_same_manifest_bytes_before_and_after_checks(self):
        manifest, _ = self.release_manifest()
        argv = ["check", "--launch", "--install-dir", str(self.root), "--version", "0.2.2",
                "--output", str(self.output), "--manifest", str(manifest)]

        def launch(*_args):
            with manifest.open("a", encoding="utf-8") as stream:
                stream.write("\n")
            return {"passed": True, "mode": "normal"}

        with patch.object(sys, "argv", argv), patch.object(native.platform, "system", return_value="Windows"), \
                patch.object(native.platform, "machine", return_value="AMD64"), \
                patch.object(native, "run_check", side_effect=launch), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(1, native.main())
        result = json.loads((self.output / "results.json").read_text(encoding="utf-8"))
        self.assertFalse(result["passed"])
        self.assertIn("发布清单被更改", result["release_manifest"]["problem"])

    def test_render_rejects_missing_wrong_size_truncated_and_inconsistent_evidence(self):
        capture = self.root / "capture.png"
        size = (960, 540)
        log = passing_log("paused")
        self.assertTrue(native.render_problems(log, capture, size))
        capture.write_bytes(png_frame(1920, 1080))
        self.assertTrue(native.render_problems(log, capture, size))
        capture.write_bytes(png_frame(*size)[:-4])
        self.assertTrue(native.render_problems(log, capture, size))
        capture.write_bytes(png_frame(*size))
        self.assertEqual([], native.render_problems(log, capture, size))
        for wrong in (passing_log(), log.replace("scale=2", "scale=4"), log.replace("world=480x270", "world=960x540"),
                      log.replace("output=960x540", "output=480x270"), log + log):
            self.assertTrue(native.render_problems(wrong, capture, size))

    def test_render_rejects_png_without_complete_decodable_rows(self):
        capture = self.root / "capture.png"
        size = (960, 540)
        stride = size[0] * 4 + 1
        rows = bytearray(stride * size[1])
        good = png_frame(*size)
        crc_bad = bytearray(good)
        crc_bad[29] ^= 1
        rows[0] = 5
        for label, malformed in (
            ("header and footer only", good[:24] + good[-12:]),
            ("wrong CRC", bytes(crc_bad)),
            ("not zlib data", png_frame(*size, b"not-a-valid-stream")),
            ("too few rows", png_frame(*size, zlib.compress(bytes(stride)))),
            ("excess rows", png_frame(*size, zlib.compress(bytes(stride * (size[1] + 1))))),
            ("invalid filter", png_frame(*size, zlib.compress(rows))),
        ):
            with self.subTest(label=label):
                capture.write_bytes(malformed)
                self.assertTrue(native.render_problems(passing_log("paused"), capture, size))

    def test_upgrade_uses_three_processes_and_one_isolated_profile(self):
        previous = self.root / "previous"
        previous.mkdir()
        old_executable = previous / self.executable.name
        old_pack = previous / self.pack.name
        old_executable.write_bytes(b"old executable")
        old_pack.write_bytes(b"old pack")
        self.output.mkdir()
        profiles = []
        user_dirs = []

        def launch(command, **options):
            phase = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--phase="))
            version = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--expected-version="))
            path = Path(next(arg.split("=", 1)[1] for arg in command if arg.startswith("--qa-profile=")))
            profiles.append(path)
            isolated = Path(options["env"]["HOME"])
            user_dirs.append(isolated)
            self.assertTrue(isolated.is_dir())
            self.assertEqual(options["env"]["APPDATA"], str(isolated))
            self.assertEqual(list(isolated.iterdir()), [])
            (isolated / "audio.cfg").write_bytes(b"test settings")
            self.assertEqual(path.parent, Path(options["cwd"]).parent)
            self.assertEqual(path.name, "qa-upgrade-probe.cfg")
            self.assertEqual(path.exists(), phase != "seed")
            path.write_bytes(phase.encode())
            total = 73 if phase == "seed" else 92
            Path(command[command.index("--log-file") + 1]).write_text(
                f"UPGRADE phase={phase} version={version} platform=Windows display=headless\nUPGRADE_OK phase={phase} stardust={total}\n",
                encoding="utf-8",
            )
            return subprocess.CompletedProcess(command, 0)

        with patch.object(native.subprocess, "run", side_effect=launch) as runner:
            report = native.run_profile_upgrade(
                (old_executable, old_pack, "0.2.1"), (self.executable, self.pack, "0.2.2"),
                self.script, self.output, "Windows",
            )
        self.assertTrue(report["passed"])
        self.assertEqual(["seed", "upgrade", "verify"], [step["phase"] for step in report["steps"]])
        self.assertEqual([str(old_executable), str(self.executable), str(self.executable)],
                         [call.args[0][0] for call in runner.call_args_list])
        self.assertEqual(1, len(set(profiles)))
        self.assertFalse(profiles[0].parent.exists())
        self.assertEqual(3, len(set(user_dirs)))
        self.assertTrue(all(not directory.exists() for directory in user_dirs))

    def test_upgrade_only_runs_no_graphical_checks(self):
        previous = self.root / "previous"
        previous.mkdir()
        for name in (self.executable.name, self.pack.name):
            (previous / name).write_bytes(b"previous")
        (previous / self.pack.name).write_bytes(pck_bytes(b"0.2.1"))
        manifest, _ = self.release_manifest()
        argv = ["check", "--verify-upgrade-only", "--install-dir", str(self.root), "--version", "0.2.2",
                "--output", str(self.output), "--previous-install-dir", str(previous), "--previous-version", "0.2.1",
                "--manifest", str(manifest)]

        def launch(command, **options):
            self.assertIn("--headless", command)
            self.assertEqual(command[command.index("--audio-driver") + 1], "Dummy")
            self.assertNotIn("--resolution", command)
            phase = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--phase="))
            version = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--expected-version="))
            test_save = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--qa-profile="))
            Path(test_save).write_bytes(b"isolated")
            total = 73 if phase == "seed" else 92
            Path(command[command.index("--log-file") + 1]).write_text(
                f"UPGRADE phase={phase} version={version} platform=Windows display=headless\nUPGRADE_OK phase={phase} stardust={total}\n",
                encoding="utf-8",
            )
            return subprocess.CompletedProcess(command, 0)

        with patch.object(sys, "argv", argv), patch.object(native.platform, "system", return_value="Windows"), \
                patch.object(native.platform, "machine", return_value="AMD64"), \
                patch.object(native.subprocess, "run", side_effect=launch) as runner, \
                patch.object(native, "run_check") as graphical, contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(0, native.main())
            self.assertEqual(3, runner.call_count)
            graphical.assert_not_called()
        result = json.loads((self.output / "results.json").read_text(encoding="utf-8"))
        self.assertEqual("profile_upgrade_only", result["scope"])
        self.assertEqual([], result["checks"])
        self.assertIsNone(result["audio_driver"])
        self.assertTrue(result["profile_upgrade"]["passed"])
        self.assertTrue(result["release_manifest"]["passed"])
        self.assertFalse(list(self.output.glob("*.png")))

    def test_upgrade_only_requires_distinct_older_build_and_no_other_action(self):
        base = ["check", "--verify-upgrade-only", "--install-dir", str(self.root), "--version", "0.2.2",
                "--output", str(self.output)]
        for extra in ([], ["--previous-install-dir", str(self.root), "--previous-version", "0.2.1"], ["--launch"]):
            with patch.object(sys, "argv", base + extra), patch.object(native.platform, "system", return_value="Windows"), \
                    patch.object(native.platform, "machine", return_value="AMD64"), \
                    patch.object(native.subprocess, "run") as runner, contextlib.redirect_stderr(io.StringIO()), \
                    self.assertRaises(SystemExit) as stopped:
                native.main()
            self.assertEqual(2, stopped.exception.code)
            runner.assert_not_called()
            self.assertFalse(self.output.exists())

    def test_upgrade_rejects_wrong_version_or_missing_persistence(self):
        self.output.mkdir()
        with patch.object(native.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as runner:
            report = native.run_profile_upgrade(
                (self.executable, self.pack, "0.2.1"), (self.executable, self.pack, "0.2.2"),
                self.script, self.output, "Windows",
            )
        self.assertFalse(report["passed"])
        self.assertEqual(1, runner.call_count)
        self.assertIn("缺少正确版本、平台或存档读写证据", report["steps"][0]["problems"])

    def test_collect_marks_optional_upgrade_failure_as_overall_failure(self):
        successful_check = {"passed": True}
        failed_upgrade = {"passed": False, "steps": [{"phase": "seed", "passed": False}]}
        previous_pack = self.root / "previous.pck"
        previous_pack.write_bytes(pck_bytes(b"0.2.1"))
        with patch.object(native, "run_check", return_value=successful_check), \
                patch.object(native, "run_profile_upgrade", return_value=failed_upgrade):
            result = native.collect(
                self.executable, self.pack, self.script, self.output, "0.2.2", "Windows", "WASAPI",
                (self.executable, previous_pack, "0.2.1"),
            )
        self.assertFalse(result["passed"])
        self.assertEqual(failed_upgrade, result["profile_upgrade"])
        self.assertEqual(result, json.loads((self.output / "results.json").read_text(encoding="utf-8")))

    def test_cli_refuses_non_windows_and_non_x64(self):
        argv = ["check", "--launch", "--install-dir", str(self.root), "--version", "0.2.2", "--output", str(self.output)]
        for host, architecture in (("Darwin", "arm64"), ("Windows", "ARM64")):
            with contextlib.ExitStack() as stack:
                stack.enter_context(patch.object(sys, "argv", argv))
                stack.enter_context(patch.object(native.platform, "system", return_value=host))
                stack.enter_context(patch.object(native.platform, "machine", return_value=architecture))
                stack.enter_context(contextlib.redirect_stderr(io.StringIO()))
                with self.assertRaises(SystemExit) as result:
                    native.main()
            self.assertEqual(2, result.exception.code)
            self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
