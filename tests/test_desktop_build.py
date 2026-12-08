"""Exercise macOS archive staging without running Godot or requiring a signed fixture."""

from hashlib import sha256
import os
from pathlib import Path
import platform
import shutil
import subprocess
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile


@unittest.skipUnless(platform.system() == "Darwin", "macOS desktop packaging uses ditto")
class DesktopBuildTests(unittest.TestCase):
    def test_macos_build_ignores_old_stage_and_keeps_zip_on_failure(self):
        source = Path(__file__).resolve().parents[1]
        with TemporaryDirectory() as folder:
            root = Path(folder)
            for name in (
                "tools/build_desktop.sh",
                "tools/check_native_macos.py",
                "tools/godot_pack.py",
                "tools/check_native_windows.py",
                "tools/headless_env.py",
                "tools/pack_windows.py",
                "tools/check_release_pack.gd",
                "tools/check_profile_upgrade.gd",
                "tests/combat_benchmark.gd",
                "tests/frontier_stream_benchmark.gd",
                "tests/frontier_state_benchmark.gd",
                "assets/licenses/GODOT-LICENSE.txt",
                "assets/licenses/GODOT-COPYRIGHT.txt",
                "assets/fx/PIXELFX-LICENSE.txt",
                "assets/fx/PIXELFX-NOTICE.md",
                "assets/fonts/licenses/NotoSansCJK-OFL.txt",
                "docs/desktop-playtest.txt",
                "docs/manual-acceptance-record.md",
                "docs/macos-native-qa.txt",
                "docs/windows-native-qa.txt",
            ):
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(source / name, path)

            # Simulate a file left next to a previous export and unrelated to the release.
            stale = root / "builds/TempestSurvivors-macos/internal-notes.txt"
            stale.parent.mkdir(parents=True)
            stale.write_text("local test notes", encoding="utf-8")
            bin_dir = root / "bin"
            bin_dir.mkdir()
            self.write_executable(bin_dir / "codesign", "#!/bin/bash\nexit 0\n")
            self.write_executable(bin_dir / "ditto", """#!/bin/bash
if [[ "${FAIL_ARCHIVE:-0}" == 1 ]]; then
    printf 'incomplete test archive' > "${@: -1}"
    exit 9
fi
exec /usr/bin/ditto "$@"
""")
            self.write_executable(bin_dir / "godot", """#!/bin/bash
set -eu
if [[ "$1" == --version ]]; then
    echo 4.5.1.stable.fixture
    exit 0
fi
[[ "$1" == --headless ]]
if [[ " $* " == *" --main-pack "* ]]; then
    [[ "$HOME" != "$CALLER_HOME" && -d "$HOME" && "$XDG_DATA_HOME" == "$HOME" ]]
    [[ " $* " == *" --audio-driver Dummy "* ]]
    printf '%s\n' "$HOME" > "$CALLER_HOME/check-home.txt"
    touch "$HOME/default-qa-settings.cfg"
fi
for arg in "$@"; do
    if [[ "$arg" == *.app ]]; then
        if [[ "${FAIL_EXPORT:-0}" == 1 ]]; then
            exit 7
        fi
        mkdir -p "$arg/Contents/MacOS"
        /usr/libexec/PlistBuddy -c 'Add :CFBundleExecutable string Fixture' "$arg/Contents/Info.plist"
        exit 0
    fi
done
echo 'PASS: fixture'
""")
            caller_home = root / "caller"
            caller_home.mkdir()
            env = {**os.environ, "PATH": f"{bin_dir}:{os.environ['PATH']}", "GODOT_BIN": str(bin_dir / "godot"),
                   "HOME": str(caller_home), "CALLER_HOME": str(caller_home), "FAIL_EXPORT": "0", "FAIL_ARCHIVE": "0"}
            command = ["/bin/bash", str(root / "tools/build_desktop.sh"), "macos"]
            result = subprocess.run(command, env=env, capture_output=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertFalse(Path((caller_home / "check-home.txt").read_text().strip()).exists())
            self.assertFalse((caller_home / "default-qa-settings.cfg").exists())
            archive = root / "builds/TempestSurvivors-macos.zip"
            with ZipFile(archive) as bundle:
                contents = bundle.namelist()
            self.assertFalse(any(name.endswith("/" + stale.name) for name in contents), contents)
            self.assertTrue(stale.is_file())
            self.assertIn("TempestSurvivors-macos/TempestSurvivors.app/Contents/Info.plist", contents)
            published = archive.read_bytes()
            checksum = archive.with_suffix(".zip.sha256")
            published_checksum = checksum.read_bytes()
            qa_archive = archive.parent / "TempestSurvivors-macOS-QA.zip"
            with ZipFile(qa_archive) as bundle:
                self.assertEqual(set(bundle.namelist()), {
                    "check_native_macos.py", "check_native_windows.py", "pack_windows.py", "headless_env.py", "godot_pack.py",
                    "check_release_pack.gd", "check_profile_upgrade.gd", "README-zh-CN.txt", "ACCEPTANCE-zh-CN.md",
                    "combat_benchmark.gd", "frontier_stream_benchmark.gd", "frontier_state_benchmark.gd",
                })
                for script in ("combat_benchmark.gd", "frontier_stream_benchmark.gd", "frontier_state_benchmark.gd"):
                    self.assertEqual(bundle.read(script), (source / "tests" / script).read_bytes())
                self.assertEqual(bundle.read("ACCEPTANCE-zh-CN.md"), (source / "docs/manual-acceptance-record.md").read_bytes())
                self.assertIsNone(bundle.testzip())
            qa_archive.unlink()
            qa = subprocess.run([*command[:-1], "macos-qa"],
                                env={**env, "GODOT_BIN": "/dev/null"},
                                capture_output=True, timeout=30)
            self.assertEqual(qa.returncode, 0, qa.stdout + qa.stderr)
            self.assertTrue(qa_archive.is_file())
            self.assertEqual(qa_archive.with_suffix(".zip.sha256").read_text(encoding="ascii"),
                             f"{sha256(qa_archive.read_bytes()).hexdigest()}  {qa_archive.name}\n")
            windows_qa = subprocess.run([*command[:-1], "windows-qa"],
                                        env={**env, "GODOT_BIN": "/dev/null"},
                                        capture_output=True, timeout=30)
            self.assertEqual(windows_qa.returncode, 0, windows_qa.stdout + windows_qa.stderr)
            windows_archive = archive.parent / "TempestSurvivors-Windows-QA.zip"
            self.assertEqual(windows_archive.with_suffix(".zip.sha256").read_text(encoding="ascii"),
                             f"{sha256(windows_archive.read_bytes()).hexdigest()}  {windows_archive.name}\n")
            with ZipFile(windows_archive) as bundle:
                self.assertIsNone(bundle.testzip())
                self.assertEqual(bundle.read("ACCEPTANCE-zh-CN.md"), (source / "docs/manual-acceptance-record.md").read_bytes())
                self.assertEqual(bundle.read("headless_env.py"), (source / "tools/headless_env.py").read_bytes())
            self.assertEqual(archive.read_bytes(), published)
            self.assertEqual(checksum.read_bytes(), published_checksum)
            for flag, code in (("FAIL_EXPORT", 7), ("FAIL_ARCHIVE", 9)):
                with self.subTest(flag=flag):
                    failure = subprocess.run(command, env={**env, flag: "1"}, capture_output=True, timeout=30)
                    self.assertEqual(failure.returncode, code, failure.stdout + failure.stderr)
                    self.assertEqual(archive.read_bytes(), published)
                    self.assertEqual(checksum.read_bytes(), published_checksum)
                    self.assertFalse(list(archive.parent.glob(".desktop-stage.*")))

    def test_balance_qa_keeps_published_pair_when_crc_check_fails(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            tools = root / "tools"
            docs = root / "docs"
            tools.mkdir()
            docs.mkdir()
            builder = Path(__file__).resolve().parents[1] / "tools/build_desktop.sh"
            shutil.copyfile(builder, tools / builder.name)
            for name in ("playtest_balance.gd", "read_unlock_progress.gd", "summarize_unlock_time.py",
                         "run_balance_matrix.py", "godot_pack.py", "headless_env.py", "summarize_balance_playtest.py"):
                (tools / name).write_text("fixture", encoding="utf-8")
            (docs / "balance-playtest.md").write_text("manual", encoding="utf-8")
            command = ["/bin/bash", str(tools / builder.name), "balance-qa"]
            first = subprocess.run(command, capture_output=True, timeout=30)
            self.assertEqual(first.returncode, 0, first.stdout + first.stderr)
            archive = root / "builds/TempestSurvivors-Balance-QA.zip"
            checksum = archive.with_suffix(".zip.sha256")
            original = archive.read_bytes()
            original_checksum = checksum.read_text(encoding="ascii")
            self.assertEqual(original_checksum, f"{sha256(original).hexdigest()}  {archive.name}\n")

            (docs / "balance-playtest.md").write_text("new contents", encoding="utf-8")
            (root / "sitecustomize.py").write_text(
                'import zipfile\nzipfile.ZipFile.testzip = lambda self: "README-zh-CN.md"\n', encoding="utf-8")
            failed = subprocess.run(command, env={**os.environ, "PYTHONPATH": str(root)},
                                    capture_output=True, timeout=30)
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn("验收工具 ZIP 损坏", failed.stderr.decode("utf-8"))
            self.assertEqual(archive.read_bytes(), original)
            self.assertEqual(checksum.read_text(encoding="ascii"), original_checksum)

    @staticmethod
    def write_executable(path, script):
        path.write_text(script, encoding="utf-8")
        path.chmod(0o700)
