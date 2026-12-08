"""Check the macOS acceptance entry point without launching a game window."""

import contextlib
import io
import json
from pathlib import Path
import plistlib
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_native_macos as native
from pck_fixture import pck_bytes


class MacNativeTests(unittest.TestCase):
    def setUp(self):
        sandbox = TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        self.root = Path(sandbox.name)
        self.app = self.root / "Tempest Survivors.app"
        bundle = self.app / "Contents"
        self.exe = bundle / "MacOS" / "天灾幸存者"
        self.pack = bundle / "Resources" / "天灾幸存者.pck"
        for path in (self.exe, self.pack):
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(path.name.encode())
        self.pack.write_bytes(pck_bytes(b"0.2.218"))
        self.plist = bundle / "Info.plist"
        self.argv = ["--app", str(self.app), "--version", "0.2.218"]
        self.write_plist()

    def write_plist(self, version="0.2.218", name="天灾幸存者"):
        self.plist.write_bytes(plistlib.dumps({
            "CFBundleShortVersionString": version, "CFBundleExecutable": name,
        }))

    def test_default_verifies_signature_and_hashes_but_never_launches(self):
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as codesign, \
                patch.object(native, "collect") as collect, contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(0, native.main(self.argv))
        collect.assert_not_called()
        self.assertEqual(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(self.app.resolve())],
                         codesign.call_args.args[0])
        evidence = json.loads(output.getvalue())
        self.assertFalse(evidence["native_run_checked"])
        self.assertTrue(evidence["codesign_verified"])
        self.assertEqual(evidence["pack_sha256"], native.digest(self.pack))
        self.assertEqual([self.app], list(self.root.iterdir()))

    def test_explicit_manual_mode_uses_macos_target_and_core_audio(self):
        folder = self.root / "report"
        checks = [
            {"mode": "normal", "passed": True, "problems": []},
            {"mode": "paused", "passed": False, "problems": ["missing render evidence"]},
        ]
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native, "verify_bundle", return_value=(self.exe, self.pack)), \
                patch.object(native, "collect", return_value={"passed": False, "checks": checks}) as collect, \
                contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(1, native.main(self.argv + ["--launch", "--output", str(folder)]))
        self.assertEqual(collect.call_args.args[0:2], (self.exe, self.pack))
        self.assertEqual(collect.call_args.args[3:], (folder.resolve(), "0.2.218", "macOS", "CoreAudio"))
        self.assertIn("missing render evidence", output.getvalue())

    def test_invalid_version_or_executable_and_signature_failure_stop_before_graphics(self):
        cases = [("0.2.217", self.exe.name, "版本"), ("0.2.218", "../outside", "名称"),
                 ("0.2.218", self.exe.name, "签名")]
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native.subprocess, "run", return_value=subprocess.CompletedProcess([], 1, "", "bad seal")), \
                patch.object(native, "collect") as collect:
            for version, name, message in cases:
                self.write_plist(version, name)
                with self.subTest(message=message), contextlib.redirect_stderr(io.StringIO()) as output, \
                        self.assertRaises(SystemExit) as stopped:
                    native.main(self.argv + ["--launch", "--output", str(self.root / "report")])
                self.assertEqual(1, stopped.exception.code)
                self.assertIn(message, output.getvalue())
        collect.assert_not_called()
        self.assertFalse((self.root / "report").exists())

    def test_launch_flags_are_required_together(self):
        with patch.object(native.platform, "system", return_value="Darwin"), patch.object(native, "verify_bundle") as verify:
            for flags in (["--launch"], ["--output", str(self.root / "report")]):
                with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as stopped:
                    native.main(self.argv + flags)
                self.assertEqual(2, stopped.exception.code)
        verify.assert_not_called()

    def test_upgrade_only_routes_both_bundles_to_headless_collector(self):
        old = self.root / "Previous.app"
        old_exe = old / "Contents/MacOS/Tempest"
        old_pack = old / "Contents/Resources/Tempest.pck"
        folder = self.root / "upgrade"
        flags = ["--verify-upgrade-only", "--previous-app", str(old),
                 "--previous-version", "0.2.217", "--output", str(folder)]
        result = {"passed": True, "checks": [], "profile_upgrade": {
            "steps": [{"phase": phase, "passed": True, "problems": []}
                      for phase in ("seed", "upgrade", "verify")],
        }}
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native, "verify_bundle", side_effect=[(self.exe, self.pack), (old_exe, old_pack)]) as verify, \
                patch.object(native, "collect", return_value=result) as collect, \
                contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(0, native.main(self.argv + flags))
        self.assertEqual(verify.call_args_list[0].args, (self.app.resolve(), "0.2.218"))
        self.assertEqual(verify.call_args_list[1].args, (old.resolve(), "0.2.217"))
        self.assertEqual(collect.call_args.kwargs, {
            "previous": (old_exe, old_pack, "0.2.217"), "upgrade_only": True,
        })
        self.assertIn("存档 verify：通过", output.getvalue())

    def test_invalid_upgrade_modes_do_not_verify_or_launch(self):
        old = self.root / "Previous.app"
        folder = self.root / "report"
        action = ["--verify-upgrade-only", "--output", str(folder)]
        previous = ["--previous-app", str(old), "--previous-version", "0.2.217"]
        cases = [
            previous,
            action,
            action + ["--previous-app", str(old)],
            action + ["--previous-app", str(self.app), "--previous-version", "0.2.217"],
            action + ["--previous-app", str(old), "--previous-version", "0.2.218"],
            action + previous + ["--launch"],
            ["--verify-upgrade-only", "--output", str(old / "report")] + previous,
        ]
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native, "verify_bundle") as verify, patch.object(native, "collect") as collect:
            for flags in cases:
                with self.subTest(flags=flags), contextlib.redirect_stderr(io.StringIO()), \
                        self.assertRaises(SystemExit) as stopped:
                    native.main(self.argv + flags)
                self.assertEqual(2, stopped.exception.code)
        verify.assert_not_called()
        collect.assert_not_called()

    def test_failed_previous_bundle_stops_before_collecting(self):
        old = self.root / "Previous.app"
        folder = self.root / "upgrade"
        flags = ["--verify-upgrade-only", "--previous-app", str(old),
                 "--previous-version", "0.2.217", "--output", str(folder)]
        verification = [(self.exe, self.pack), ValueError("旧应用签名无效")]
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native, "verify_bundle", side_effect=verification), \
                patch.object(native, "collect") as collect, contextlib.redirect_stderr(io.StringIO()) as output, \
                self.assertRaises(SystemExit) as stopped:
            native.main(self.argv + flags)
        self.assertEqual(1, stopped.exception.code)
        self.assertIn("旧应用签名无效", output.getvalue())
        collect.assert_not_called()
        self.assertFalse(folder.exists())

    def test_invalid_plist_is_rejected_before_any_process_launch(self):
        self.plist.write_bytes(b'<?xml version="1.0"?><plist><dict>')
        with patch.object(native.subprocess, "run") as run, self.assertRaisesRegex(ValueError, "Info.plist"):
            native.verify_bundle(self.app.resolve(), "0.2.218")
        run.assert_not_called()

    def test_readonly_rejects_wrong_or_invalid_embedded_version_even_with_valid_signature(self):
        for payload, message in ((pck_bytes(b"0.2.217"), "0.2.217"),
                                 (pck_bytes(b"0.2.218")[:-1], "PCK 校验失败")):
            with self.subTest(message=message):
                self.pack.write_bytes(payload)
                with patch.object(native.platform, "system", return_value="Darwin"), \
                        patch.object(native.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)), \
                        patch.object(native, "collect") as collect, contextlib.redirect_stdout(io.StringIO()) as output, \
                        contextlib.redirect_stderr(io.StringIO()) as error, self.assertRaises(SystemExit) as stopped:
                    native.main(self.argv)
                self.assertEqual(1, stopped.exception.code)
                self.assertIn(message, error.getvalue())
                self.assertEqual("", output.getvalue())
                collect.assert_not_called()

    def test_previous_bundle_pack_must_match_before_upgrade_creates_output(self):
        old = self.root / "Previous.app"
        for relative in ("MacOS/天灾幸存者", "Resources/天灾幸存者.pck", "Info.plist"):
            file = old / "Contents" / relative
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes((self.app / "Contents" / relative).read_bytes())
        old_plist = old / "Contents/Info.plist"
        info = plistlib.loads(old_plist.read_bytes())
        info["CFBundleShortVersionString"] = "0.2.217"
        old_plist.write_bytes(plistlib.dumps(info))
        folder = self.root / "upgrade"
        flags = ["--verify-upgrade-only", "--previous-app", str(old),
                 "--previous-version", "0.2.217", "--output", str(folder)]
        with patch.object(native.platform, "system", return_value="Darwin"), \
                patch.object(native.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)), \
                patch.object(native, "collect", return_value={"passed": True, "checks": []}) as collect, \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as error, \
                self.assertRaises(SystemExit) as stopped:
            native.main(self.argv + flags)
        self.assertEqual(1, stopped.exception.code)
        self.assertRegex(error.getvalue(), r"PCK.*0\.2\.218.*0\.2\.217")
        collect.assert_not_called()
        self.assertFalse(folder.exists())
