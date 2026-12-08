"""Offline distribution checks; the fixture never contacts Steam."""

import contextlib
import io
import json
import plistlib
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from pck_fixture import pck_bytes
from pack_windows import WINDOWS_FILES, WINDOWS_FOLDER, WINDOWS_PLAYTEST_NOTE, pack_windows
from stage_steam_preview import main, sha256, stage


class SteamPreviewTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.payload = self.root / WINDOWS_FOLDER
        for name in WINDOWS_FILES:
            path = self.payload / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"fixture")
        pe = bytearray(70)
        pe[:2] = b"MZ"
        pe[60:64] = (64).to_bytes(4, "little")
        pe[64:70] = b"PE\0\0\x64\x86"
        (self.payload / "TempestSurvivors.exe").write_bytes(pe)
        (self.payload / "TempestSurvivors.pck").write_bytes(pck_bytes())
        (self.payload / WINDOWS_PLAYTEST_NOTE).write_text("试玩说明", encoding="utf-8")
        (self.payload / "._TempestSurvivors.exe").touch()
        self.archive = self.root / "windows.zip"
        pack_windows(self.payload, self.archive)
        self.checksum = self.archive.with_suffix(".zip.sha256")
        self.write_digest()
        self.output = self.root / "preview"

    def write_digest(self):
        self.checksum.write_text(sha256(self.archive) + "\n", encoding="utf-8")

    def args(self, app_id=None, windows_depot=None):
        return SimpleNamespace(
            output=self.output, windows_zip=self.archive, version="0.1.61",
            app_id=app_id, windows_depot=windows_depot, macos_app=None, macos_depot=None,
        )

    def stage(self, args):
        with contextlib.redirect_stdout(io.StringIO()):
            stage(args)

    def mac_args(self, version):
        args = self.args()
        args.macos_app = self.root / "TempestSurvivors.app"
        contents = args.macos_app / "Contents"
        (contents / "Info.plist").parent.mkdir(parents=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleShortVersionString": args.version, "CFBundleExecutable": "TempestSurvivors",
        }))
        binary = contents / "MacOS/TempestSurvivors"
        binary.parent.mkdir()
        binary.write_bytes(b"fixture")
        pck = contents / "Resources/TempestSurvivors.pck"
        pck.parent.mkdir()
        if version is not None:
            pck.write_bytes(pck_bytes(version=version))
        return args

    @staticmethod
    def mock_mac_commands(command, **kwargs):
        if command[0] == "ditto":
            shutil.copytree(command[1], command[2])
        else:
            assert command[0] in ("codesign", "xcrun", "spctl")
        return SimpleNamespace(returncode=0)

    def test_macos_pack_version_must_match_bundle_and_preview(self):
        args = self.mac_args(b"0.1.60")
        with patch("stage_steam_preview.subprocess.run", side_effect=self.mock_mac_commands):
            with self.assertRaisesRegex(ValueError, r"macOS PCK.*0\.1\.60.*0\.1\.61"):
                self.stage(args)
        self.assertFalse(self.output.exists())

    def test_macos_staging_requires_a_separate_pack(self):
        args = self.mac_args(None)
        with patch("stage_steam_preview.subprocess.run", side_effect=self.mock_mac_commands):
            with self.assertRaisesRegex(ValueError, "macOS.*PCK"):
                self.stage(args)
        self.assertFalse(self.output.exists())

    def test_macos_matching_pack_is_included_after_platform_checks(self):
        args = self.mac_args(b"0.1.61")
        with patch("stage_steam_preview.subprocess.run", side_effect=self.mock_mac_commands) as commands:
            self.stage(args)
        self.assertEqual([call.args[0][0] for call in commands.call_args_list], ["ditto", "codesign", "xcrun", "spctl"])
        manifest = json.loads((self.output / "manifest.json").read_text())
        pack = "macos/TempestSurvivors.app/Contents/Resources/TempestSurvivors.pck"
        self.assertEqual(manifest["launch_paths"]["macos"], "TempestSurvivors.app")
        self.assertEqual(manifest["content_sha256"][pack], sha256(self.output / "content" / pack))

    def test_portable_zip_has_ascii_paths_and_chinese_instructions(self):
        with ZipFile(self.archive) as archive:
            required = {f"{WINDOWS_FOLDER}/{name}" for name in WINDOWS_FILES}
            self.assertEqual(set(archive.namelist()), required)
            self.assertTrue(all(name.isascii() for name in archive.namelist()))
            self.assertEqual(archive.read(f"{WINDOWS_FOLDER}/{WINDOWS_PLAYTEST_NOTE}").decode("utf-8"), "试玩说明")
            self.assertIsNone(archive.testzip())

    def test_pack_does_not_overwrite_when_an_input_is_missing(self):
        old_digest = sha256(self.archive)
        (self.payload / "TempestSurvivors.pck").unlink()
        with self.assertRaisesRegex(ValueError, "PCK|pck"):
            pack_windows(self.payload, self.archive)
        self.assertEqual(sha256(self.archive), old_digest)

    def test_offline_template_and_manifest(self):
        self.stage(self.args())
        scripts = self.output / "scripts"
        self.assertFalse((scripts / "app_build_preview.vdf").exists())
        template = (scripts / "app_build_preview.vdf.template").read_text()
        self.assertIn('"<APP_ID>"', template)
        self.assertIn('"Preview" "1"', template)
        self.assertNotIn("SetLive", template)
        manifest = json.loads((self.output / "manifest.json").read_text())
        self.assertEqual(manifest["launch_paths"], {"windows": "TempestSurvivors.exe"})
        self.assertEqual(manifest["windows_zip_sha256"], sha256(self.archive))
        for path, digest in manifest["content_sha256"].items():
            self.assertEqual(sha256(self.output / "content" / path), digest)

    def test_with_ids_vdf_still_only_previews(self):
        self.stage(self.args("123", "124"))
        vdf = (self.output / "scripts" / "app_build_preview.vdf").read_text()
        self.assertIn('"AppID" "123"', vdf)
        self.assertIn('"124"', vdf)
        self.assertIn('"Preview" "1"', vdf)
        self.assertNotIn("SetLive", vdf)
        with self.assertRaisesRegex(ValueError, "已存在"):
            self.stage(self.args("123", "124"))

    def check_preview(self, version="0.1.61", succeeds=True, source=None):
        cli = ["stage_steam_preview.py", "--verify-only", str(self.output), "--version", version]
        if source is not None:
            cli.extend(["--windows-zip", str(source)])
        with patch.object(sys, "argv", cli), contextlib.redirect_stdout(io.StringIO()) as result, \
                contextlib.redirect_stderr(io.StringIO()) as errors:
            if succeeds:
                main()
                return json.loads(result.getvalue())
            with self.assertRaises(SystemExit) as code:
                main()
            self.assertEqual(code.exception.code, 1)
            return errors.getvalue()

    def test_local_preflight_accepts_template_and_configured_depots_without_launching(self):
        for args in (self.args(), self.args("123", "124")):
            with self.subTest(app=args.app_id):
                self.stage(args)
                with patch("stage_steam_preview.subprocess.run", side_effect=AssertionError("must not launch")):
                    report = self.check_preview()
                self.assertEqual(report["files"], len(WINDOWS_FILES))
                self.assertTrue(report["preview_only"])
                self.assertEqual(report["template"], args.app_id is None)
                self.assertFalse(report["windows_source_verified"])
                shutil.rmtree(self.output)

    def test_preflight_checks_the_original_zip_and_all_eight_payloads(self):
        self.stage(self.args())
        with patch("stage_steam_preview.subprocess.run", side_effect=AssertionError("must not launch")):
            self.assertTrue(self.check_preview(source=self.archive)["windows_source_verified"])
        note_path = f"windows/{WINDOWS_PLAYTEST_NOTE}"
        note = self.output / "content" / note_path
        note.write_bytes(b"different staged release notes")
        manifest = self.output / "manifest.json"
        data = json.loads(manifest.read_text())
        data["content_sha256"][note_path] = sha256(note)
        manifest.write_text(json.dumps(data))
        self.assertFalse(self.check_preview()["windows_source_verified"])
        self.assertIn("原始文件与待发货文件不一致", self.check_preview(source=self.archive, succeeds=False))

    def test_preflight_rejects_an_alternate_source_zip_with_its_own_valid_checksum(self):
        self.stage(self.args())
        (self.payload / WINDOWS_PLAYTEST_NOTE).write_bytes(b"other archive for the same version")
        pack_windows(self.payload, self.archive)
        self.write_digest()
        self.assertIn("发布清单记录的源包不符", self.check_preview(source=self.archive, succeeds=False))

    def test_preflight_rejects_a_missing_source_digest(self):
        self.stage(self.args())
        manifest = self.output / "manifest.json"
        data = json.loads(manifest.read_text())
        del data["windows_zip_sha256"]
        manifest.write_text(json.dumps(data))
        self.assertIn("缺少有效的 Windows 源 ZIP SHA-256", self.check_preview(succeeds=False))

    def test_preflight_rejects_content_changes_and_extra_files(self):
        self.stage(self.args())
        content = self.output / "content/windows"
        note = content / WINDOWS_PLAYTEST_NOTE
        original = note.read_bytes()
        note.write_bytes(b"changed")
        self.assertIn("SHA-256", self.check_preview(succeeds=False))
        note.write_bytes(original)
        extra = content / "local-settings.cfg"
        extra.touch()
        self.assertIn("文件清单", self.check_preview(succeeds=False))
        self.assertTrue(extra.is_file())

    def test_preflight_rejects_configuration_changes(self):
        self.stage(self.args("123", "124"))
        script = self.output / "scripts/app_build_preview.vdf"
        base = script.read_text()
        for text in (base.replace('"Preview" "1"', '"Preview" "0"'),
                     base.replace('"Preview" "1"', '"Preview" "1"\n    "SetLive" "default"'),
                     base.replace('windows/*', 'windows/*.pck')):
            script.write_text(text)
            self.assertIn("VDF", self.check_preview(succeeds=False))
        script.write_text(base)
        self.assertIn("版本", self.check_preview(version="0.1.62", succeeds=False))

    def test_preflight_checks_mac_bundle_even_when_manifest_hash_matches(self):
        args = self.mac_args(b"0.1.61")
        args.app_id, args.windows_depot, args.macos_depot = "123", "124", "125"
        with patch("stage_steam_preview.subprocess.run", side_effect=self.mock_mac_commands):
            self.stage(args)
        with patch("stage_steam_preview.subprocess.run", side_effect=AssertionError("must not launch")):
            self.assertEqual(self.check_preview()["platforms"], ["windows", "macos"])
        relative = "macos/TempestSurvivors.app/Contents/Resources/TempestSurvivors.pck"
        pack = self.output / "content" / relative
        pack.write_bytes(pck_bytes(version=b"0.1.60"))
        manifest = self.output / "manifest.json"
        data = json.loads(manifest.read_text())
        data["content_sha256"][relative] = sha256(pack)
        manifest.write_text(json.dumps(data))
        self.assertIn("macOS PCK", self.check_preview(succeeds=False))

    def test_preflight_rejects_a_link_even_if_its_target_matches_the_hash(self):
        self.stage(self.args())
        note = self.output / "content/windows" / WINDOWS_PLAYTEST_NOTE
        moved = self.root / "same-note.txt"
        note.rename(moved)
        note.symlink_to(moved)
        self.assertIn("普通文件", self.check_preview(succeeds=False))

    def test_partial_real_macos_id_does_not_generate_a_template(self):
        args = self.mac_args(b"0.1.61")
        cli = ["stage_steam_preview.py", "--windows-zip", str(self.archive), "--output", str(self.output),
               "--version", "0.1.61", "--macos-app", str(args.macos_app), "--macos-depot", "123"]
        with patch.object(sys, "argv", cli), patch("stage_steam_preview.subprocess.run", side_effect=self.mock_mac_commands), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit) as code:
                main()
        self.assertEqual(code.exception.code, 2)
        self.assertFalse(self.output.exists())

    def test_digest_mismatch_leaves_no_output(self):
        self.checksum.write_text("bad", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.stage(self.args())
        self.assertFalse(self.output.exists())

    def test_extra_entry_is_rejected_without_extraction(self):
        with ZipFile(self.archive, "a") as archive:
            archive.writestr(f"{WINDOWS_FOLDER}/../unexpected.txt", "test")
        self.write_digest()
        with self.assertRaisesRegex(ValueError, "清单"):
            self.stage(self.args())
        self.assertFalse(self.output.exists())

    def test_wrong_architecture_is_not_staged(self):
        exe = self.payload / "TempestSurvivors.exe"
        exe.write_bytes(exe.read_bytes()[:-2] + b"\x4c\x01")
        pack_windows(self.payload, self.archive)
        self.write_digest()
        with self.assertRaisesRegex(ValueError, "x64"):
            self.stage(self.args())
        self.assertFalse(self.output.exists())

    def test_windows_version_must_match_embedded_project_settings(self):
        args = self.args()
        args.version = "0.1.62"
        with self.assertRaisesRegex(ValueError, r"0\.1\.61.*0\.1\.62"):
            self.stage(args)
        self.assertFalse(self.output.exists())

    def test_bad_pack_metadata_is_not_staged(self):
        pck = self.payload / "TempestSurvivors.pck"
        for broken in (pck_bytes()[:-1], pck_bytes(path=b"not-project.binary"),
                       pck_bytes(version=b"three"), pck_bytes().replace(b"ECFG", b"JUNK", 1)):
            with self.subTest(broken=broken[:12]):
                pck.write_bytes(broken)
                pack_windows(self.payload, self.archive)
                self.write_digest()
                with self.assertRaisesRegex(ValueError, "PCK"):
                    self.stage(self.args())
                self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
