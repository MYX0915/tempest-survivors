"""Stage a local SteamPipe Preview without contacting Steam or publishing."""

import argparse
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from xml.parsers.expat import ExpatError
from zipfile import BadZipFile, ZipFile

from godot_pack import validate_pack_version
from pack_windows import WINDOWS_FILES, WINDOWS_FOLDER, WINDOWS_PLAYTEST_NOTE


WINDOWS_LAUNCH = "TempestSurvivors.exe"
MACOS_LAUNCH = "TempestSurvivors.app"
VDF_NAME = "app_build_preview.vdf"


def stream_sha256(source):
    digest = hashlib.sha256()
    while chunk := source.read(1024 * 1024):
        digest.update(chunk)
    return digest.hexdigest()


def sha256(path):
    with path.open("rb") as source:
        return stream_sha256(source)


def windows_zip_digest(source):
    expected = source.with_name(source.name + ".sha256").read_text(encoding="utf-8").split()
    digest = sha256(source)
    if not expected or expected[0].lower() != digest:
        raise ValueError("Windows ZIP 未通过 SHA-256 校验")
    return digest


def validate_windows_zip_entries(archive):
    names = archive.namelist()
    required = {f"{WINDOWS_FOLDER}/{name}" for name in WINDOWS_FILES}
    if len(names) != len(required) or set(names) != required:
        raise ValueError("Windows ZIP 不符合发布文件清单，请重新构建")


def unpack_windows(source, target, version):
    digest = windows_zip_digest(source)
    with ZipFile(source) as archive:
        validate_windows_zip_entries(archive)
        for name in WINDOWS_FILES:
            destination = target / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(f"{WINDOWS_FOLDER}/{name}") as payload, destination.open("wb") as file:
                shutil.copyfileobj(payload, file)
    validate_windows_binary(target, version)
    return digest


def validate_windows_binary(target, version):
    with (target / WINDOWS_LAUNCH).open("rb") as exe:
        header = exe.read(64)
        if len(header) != 64 or not header.startswith(b"MZ"):
            raise ValueError("启动程序不是有效的 Windows PE 文件")
        exe.seek(int.from_bytes(header[60:64], "little"))
        if exe.read(6) != b"PE\0\0\x64\x86":
            raise ValueError("启动程序不属于 Windows x64")
    validate_pack_version(target / "TempestSurvivors.pck", version, "Windows")


def validate_mac_bundle(app, version):
    contents = app / "Contents"
    try:
        with (contents / "Info.plist").open("rb") as file:
            info = plistlib.load(file)
    except (plistlib.InvalidFileException, ExpatError) as error:
        raise ValueError("macOS 应用的 Info.plist 无法读取") from error
    if not isinstance(info, dict):
        raise ValueError("macOS 应用的 Info.plist 格式无效")
    executable = info.get("CFBundleExecutable")
    if not isinstance(executable, str) or not re.fullmatch(r"[\w.-]+", executable) or executable in (".", ".."):
        raise ValueError("macOS 应用缺少有效的 CFBundleExecutable")
    if info.get("CFBundleShortVersionString") != version or not (contents / "MacOS" / executable).is_file():
        raise ValueError("macOS 版本或启动程序不符合本次构建")
    validate_pack_version(contents / "Resources" / f"{executable}.pck", version, "macOS")


def stage_mac(app, target, windows, version):
    if app.name != MACOS_LAUNCH or not app.is_dir() or app.is_symlink():
        raise ValueError(f"请提供已签名且已公证的 {MACOS_LAUNCH}")
    target.mkdir()
    copied = target / MACOS_LAUNCH
    subprocess.run(["ditto", str(app), str(copied)], check=True)
    if any(entry.is_symlink() for entry in copied.rglob("*")):
        raise ValueError("macOS 应用包含未经本流程验证的符号链接")
    validate_mac_bundle(copied, version)
    checks = [
        ("签名", ["codesign", "--verify", "--deep", "--strict", str(copied)]),
        ("公证票据", ["xcrun", "stapler", "validate", str(copied)]),
        ("Gatekeeper", ["spctl", "--assess", "--type", "execute", str(copied)]),
    ]
    for name, command in checks:
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode:
            message = result.stderr.strip() or result.stdout.strip()
            raise ValueError(f"macOS 未通过{name}验证，不能进入 Steam depot：{message}")
    shutil.copytree(windows / "licenses", target / "licenses")
    shutil.copyfile(windows / WINDOWS_PLAYTEST_NOTE, target / "试玩说明.txt")


def preview_vdf(app, depots, version):
    lines = [
        '"AppBuild"', "{", f'    "AppID" "{app}"',
        f'    "Desc" "Tempest Survivors {version} local preview"',
        '    "Preview" "1"', '    "ContentRoot" "../content"',
        '    "BuildOutput" "../output"', '    "Depots"', "    {",
    ]
    for depot_id, folder in depots:
        lines.extend([
            f'        "{depot_id}"', "        {", '            "FileMapping"', "            {",
            f'                "LocalPath" "{folder}/*"', '                "DepotPath" "."',
            '                "Recursive" "1"', "            }", "        }",
        ])
    return "\n".join(lines + ["    }", "}", ""])


def steam_id(value):
    if not re.fullmatch(r"[1-9][0-9]{0,9}", value) or int(value) > 0xFFFFFFFF:
        raise argparse.ArgumentTypeError("Steam ID 必须为正的 32 位整数")
    return value


def stage(args):
    destination = args.output.resolve()
    if destination.exists():
        raise ValueError("输出目录已存在；请选择新目录")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination.parent) as scratch:
        pending = Path(scratch) / "staged"
        content = pending / "content"
        windows = content / "windows"
        scripts = pending / "scripts"
        scripts.mkdir(parents=True)
        digest = unpack_windows(args.windows_zip, windows, args.version)
        depots = [(args.windows_depot or "<WINDOWS_DEPOT_ID>", "windows")]
        launches = {"windows": WINDOWS_LAUNCH}
        if args.macos_app:
            stage_mac(args.macos_app.resolve(), content / "macos", windows, args.version)
            depots.append((args.macos_depot or "<MACOS_DEPOT_ID>", "macos"))
            launches["macos"] = MACOS_LAUNCH
        name = VDF_NAME + ("" if args.app_id else ".template")
        (scripts / name).write_text(preview_vdf(args.app_id or "<APP_ID>", depots, args.version), encoding="utf-8")
        files = {str(file.relative_to(content).as_posix()): sha256(file)
                 for file in sorted(content.rglob("*")) if file.is_file() and not file.is_symlink()}
        report = {"version": args.version, "preview_only": True, "windows_zip_sha256": digest,
                  "launch_paths": launches, "content_sha256": files}
        (pending / "manifest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        pending.rename(destination)
    print(f"已在本地生成 SteamPipe 预览目录：{destination}")


def verify_preview_script(scripts, platforms, version):
    if not scripts.is_dir() or scripts.is_symlink():
        raise ValueError("缺少普通 scripts 目录")
    names = {entry.name for entry in scripts.iterdir()}
    template_name = VDF_NAME + ".template"
    if names not in ({VDF_NAME}, {template_name}):
        raise ValueError("scripts 中必须有且仅有一份预览 VDF")
    template = template_name in names
    path = scripts / (template_name if template else VDF_NAME)
    if not path.is_file() or path.is_symlink():
        raise ValueError("VDF 不是普通文件")
    text = path.read_text(encoding="utf-8")
    if template:
        app_id = "<APP_ID>"
        depot_ids = [f"<{platform.upper()}_DEPOT_ID>" for platform in platforms]
    else:
        app_ids = re.findall(r'^    "AppID" "([0-9]+)"$', text, re.M)
        depot_ids = re.findall(r'^        "([0-9]+)"$', text, re.M)
        if len(app_ids) != 1 or len(depot_ids) != len(platforms) or len(set(depot_ids)) != len(depot_ids):
            raise ValueError("VDF 的 App ID 或 Depot ID 组合不符")
        try:
            app_id = steam_id(app_ids[0])
            depot_ids = [steam_id(value) for value in depot_ids]
        except argparse.ArgumentTypeError as error:
            raise ValueError(f"VDF：{error}") from error
    if text != preview_vdf(app_id, list(zip(depot_ids, platforms)), version):
        raise ValueError("VDF 与生成的只预览配置不符；请重新生成，不要手改")
    return template


def verify_windows_source(source, expected_digest, files):
    if windows_zip_digest(source) != expected_digest:
        raise ValueError("Windows ZIP 的 SHA-256 与发布清单记录的源包不符")
    with ZipFile(source) as archive:
        validate_windows_zip_entries(archive)
        for name in WINDOWS_FILES:
            with archive.open(f"{WINDOWS_FOLDER}/{name}") as payload:
                if stream_sha256(payload) != files[f"windows/{name}"]:
                    raise ValueError(f"Windows ZIP 原始文件与待发货文件不一致：{name}")


def verify_preview(root, version, windows_zip=None):
    manifest = root / "manifest.json"
    if not manifest.is_file() or manifest.is_symlink():
        raise ValueError("缺少普通 manifest.json 发布清单")
    report = json.loads(manifest.read_text(encoding="utf-8"))
    if not isinstance(report, dict) or report.get("version") != version or report.get("preview_only") is not True:
        raise ValueError("发布清单版本或预览标记不符")
    source_digest = report.get("windows_zip_sha256")
    if not isinstance(source_digest, str) or not re.fullmatch(r"[0-9a-f]{64}", source_digest):
        raise ValueError("发布清单缺少有效的 Windows 源 ZIP SHA-256")
    launches = report.get("launch_paths")
    windows = {"windows": WINDOWS_LAUNCH}
    if launches not in (windows, {**windows, "macos": MACOS_LAUNCH}):
        raise ValueError("发布清单的启动项不符")
    platforms = ["windows", "macos"] if "macos" in launches else ["windows"]
    template = verify_preview_script(root / "scripts", platforms, version)
    content = root / "content"
    if content.is_symlink() or {entry.name for entry in content.iterdir()} != set(platforms):
        raise ValueError("待发货目录与发布文件清单不符")
    paths = {}
    for entry in content.rglob("*"):
        relative = entry.relative_to(content).as_posix()
        if entry.is_symlink() or not (entry.is_dir() or entry.is_file()):
            raise ValueError(f"发布文件不是普通文件或目录：{relative}")
        if entry.is_file():
            paths[relative] = entry
    files = report.get("content_sha256")
    if (not isinstance(files, dict) or files.keys() != paths.keys()
            or {name for name in paths if name.startswith("windows/")} != {f"windows/{name}" for name in WINDOWS_FILES}):
        raise ValueError("待发货目录与发布文件清单不符")
    for relative, path in paths.items():
        if sha256(path) != files[relative]:
            raise ValueError(f"待发货文件 SHA-256 校验失败：{relative}")
    validate_windows_binary(content / "windows", version)
    if "macos" in launches:
        validate_mac_bundle(content / "macos" / MACOS_LAUNCH, version)
    if windows_zip is not None:
        verify_windows_source(windows_zip, source_digest, files)
    return {"version": version, "preview_only": True, "template": template, "platforms": platforms,
            "files": len(paths), "windows_source_verified": windows_zip is not None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--windows-zip", type=Path, help="生成时使用的 Windows ZIP，或只读核对时指定的原始 Windows ZIP")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--verify-only", type=Path, metavar="目录", help="只读核对已有预览目录及 VDF，不启动任何程序")
    parser.add_argument("--version", required=True)
    parser.add_argument("--app-id", type=steam_id)
    parser.add_argument("--windows-depot", type=steam_id)
    parser.add_argument("--macos-app", type=Path)
    parser.add_argument("--macos-depot", type=steam_id)
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", args.version):
        parser.error("版本号必须为三段数字")
    if args.verify_only:
        if any((args.output, args.app_id, args.windows_depot, args.macos_app, args.macos_depot)):
            parser.error("--verify-only 不可与预览生成参数同时使用")
        try:
            print(json.dumps(verify_preview(args.verify_only, args.version, args.windows_zip), ensure_ascii=False, indent=2))
        except (BadZipFile, OSError, ValueError) as error:
            parser.exit(1, f"{error}\n")
        return
    if not args.windows_zip or not args.output:
        parser.error("生成预览需要 --windows-zip 与 --output")
    if bool(args.app_id) != bool(args.windows_depot) or bool(args.macos_depot) != bool(args.app_id and args.macos_app):
        parser.error("正式 ID 须按输入平台成组提供；无 ID 时只生成模板")
    if args.macos_depot and args.macos_depot == args.windows_depot:
        parser.error("两个平台不能使用同一个 Depot ID")
    try:
        stage(args)
    except (BadZipFile, OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
