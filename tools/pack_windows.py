"""Create a Windows ZIP with an explicit payload and portable filenames."""

import argparse
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


WINDOWS_FOLDER = "TempestSurvivors-windows-x64"
WINDOWS_PLAYTEST_NOTE = "PLAYTEST-zh-CN.txt"
WINDOWS_FILES = (
    "TempestSurvivors.exe",
    "TempestSurvivors.pck",
    WINDOWS_PLAYTEST_NOTE,
    "licenses/Godot/GODOT-COPYRIGHT.txt",
    "licenses/Godot/GODOT-LICENSE.txt",
    "licenses/NotoSansCJK-OFL.txt",
    "licenses/PixelFX/PIXELFX-LICENSE.txt",
    "licenses/PixelFX/PIXELFX-NOTICE.md",
)


def pack_windows(stage, output):
    """Copy only regular release files; ZipFile sets the UTF-8 flag as needed."""
    with TemporaryDirectory(dir=output.parent) as scratch:
        candidate = Path(scratch) / output.name
        with ZipFile(candidate, "w", compression=ZIP_DEFLATED, compresslevel=6) as archive:
            for name in WINDOWS_FILES:
                source = stage / name
                if not source.is_file() or source.is_symlink() or not source.resolve().is_relative_to(stage.resolve()):
                    raise ValueError(f"缺少合法的 Windows 发布文件：{name}")
                archive.write(source, f"{WINDOWS_FOLDER}/{name}")
        candidate.replace(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        pack_windows(args.stage, args.output)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
