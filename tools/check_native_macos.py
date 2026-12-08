"""Verify macOS release files, isolated save upgrades or native graphics."""

import argparse
import json
from pathlib import Path
import platform
import plistlib
import re
import subprocess
from xml.parsers.expat import ExpatError

from check_native_windows import collect, digest
from godot_pack import validate_pack_version


def verify_bundle(app, expected_version):
    contents = app / "Contents"
    plist = contents / "Info.plist"
    if app.suffix != ".app" or not plist.is_file() or not plist.resolve().is_relative_to(app):
        raise ValueError("需要已解压的 .app 及其 Info.plist")
    try:
        info = plistlib.loads(plist.read_bytes())
    except (plistlib.InvalidFileException, ExpatError) as error:
        raise ValueError("Info.plist 无法读取") from error
    if not isinstance(info, dict) or info.get("CFBundleShortVersionString") != expected_version:
        raise ValueError("应用程序版本与指定的试玩版本不符")
    name = info.get("CFBundleExecutable")
    if not isinstance(name, str) or not name or Path(name).name != name or name in (".", ".."):
        raise ValueError("Info.plist 中的启动程序名称无效")
    executable, pack = contents / "MacOS" / name, contents / "Resources" / f"{name}.pck"
    for file in (executable, pack):
        if not file.is_file() or file.is_symlink() or not file.resolve().is_relative_to(app):
            raise ValueError(f"缺少应用程序内的发布文件：{file.name}")
    signed = subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)],
                            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30, check=False)
    if signed.returncode != 0:
        raise ValueError(f"macOS 本地签名校验失败：{signed.stderr.strip()}")
    validate_pack_version(pack, expected_version, "macOS")
    return executable, pack


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--version", required=True)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--launch", action="store_true", help="仅手动使用：打开测试窗口并使用 CoreAudio")
    action.add_argument("--verify-upgrade-only", action="store_true", help="只以无界面模式验证跨版本存档")
    parser.add_argument("--output", type=Path, help="存档升级或图形验收的新报告目录")
    parser.add_argument("--previous-app", type=Path, help="存档升级使用的旧版 .app")
    parser.add_argument("--previous-version")
    args = parser.parse_args(argv)
    if platform.system() != "Darwin":
        parser.error("请在 macOS 上运行此检查")
    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        parser.error("--version 必须是试玩包版本号，例如 0.2.218")
    runtime_check = args.launch or args.verify_upgrade_only
    if runtime_check != (args.output is not None):
        parser.error("图形或存档验收必须提供 --output；默认模式只读校验")
    app = args.app.resolve()
    output = args.output.resolve() if args.output is not None else None
    previous_app = None
    if args.verify_upgrade_only:
        if args.previous_app is None or not re.fullmatch(r"\d+\.\d+\.\d+", args.previous_version or ""):
            parser.error("跨版本验证需要同时提供 --previous-app 和 --previous-version")
        previous_app = args.previous_app.resolve()
        if previous_app == app or tuple(map(int, args.previous_version.split("."))) >= tuple(map(int, args.version.split("."))):
            parser.error("旧版须使用独立应用且版本号小于当前版本")
    elif args.previous_app is not None or args.previous_version is not None:
        parser.error("旧版本参数仅用于 --verify-upgrade-only")
    if output is not None and (output.is_relative_to(app) or
                               (previous_app is not None and output.is_relative_to(previous_app))):
        parser.error("报告目录必须在应用程序外")
    try:
        executable, pack = verify_bundle(app, args.version)
        if not runtime_check:
            print(json.dumps({"scope": "release_files_only", "game_version": args.version,
                              "native_run_checked": False, "codesign_verified": True,
                              "executable_sha256": digest(executable), "pack_sha256": digest(pack)},
                             ensure_ascii=False, indent=2))
            return 0
        previous = None
        if previous_app is not None:
            previous = (*verify_bundle(previous_app, args.previous_version), args.previous_version)
        result = collect(executable, pack, Path(__file__).with_name("check_release_pack.gd").resolve(),
                         output, args.version, "macOS", "CoreAudio",
                         previous=previous, upgrade_only=args.verify_upgrade_only)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        parser.exit(1, f"验收未完成：{error}\n")
    for check in result["checks"]:
        print(f"{check['mode']}：{'通过' if check['passed'] else '；'.join(check['problems'])}")
    for step in result.get("profile_upgrade", {}).get("steps", []):
        print(f"存档 {step['phase']}：{'通过' if step['passed'] else '；'.join(step['problems'])}")
    print(f"验收报告：{output / 'results.json'}")
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
