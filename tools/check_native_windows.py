"""Verify Windows release files, isolated save upgrades or native graphics."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
import platform
import re
import struct
import subprocess
import zlib
from pathlib import Path
from tempfile import TemporaryDirectory

from godot_pack import validate_pack_version
from headless_env import isolated_godot_environment
from pack_windows import WINDOWS_FILES


PASS_LINE = "PASS: isolated pack lobby, scene change, input, assets, combat effects and staged desktop shutdown."
ERROR_PATTERN = re.compile(
    r"^\s*(?:ERROR|SCRIPT ERROR|FAIL):|ObjectDB instances leaked|resources still in use",
    re.MULTILINE,
)
RENDER_SIZES = {"normal": (1920, 1080), "paused": (960, 540)}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MAX_CAPTURE_BYTES = 32 * 1024 * 1024


def digest(path):
    checksum = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            checksum.update(chunk)
    return checksum.hexdigest()


def verify_windows_install(install, manifest, version):
    """Compare only the agreed Windows depot payload, not Steam auxiliary files."""
    raw = manifest.read_bytes()
    data = json.loads(raw.decode("utf-8-sig"))
    if not isinstance(data, dict) or data.get("version") != version:
        raise ValueError("发布清单版本与本次验收版本不符")
    launches = data.get("launch_paths")
    if not isinstance(launches, dict) or launches.get("windows") != "TempestSurvivors.exe":
        raise ValueError("发布清单缺少正确的 Windows 启动项")
    files = data.get("content_sha256")
    expected = {f"windows/{name}" for name in WINDOWS_FILES}
    if not isinstance(files, dict) or {name for name in files if name.startswith("windows/")} != expected:
        raise ValueError("发布清单中的 Windows 文件列表与标准发布内容不符")
    for name in WINDOWS_FILES:
        checksum = files[f"windows/{name}"]
        if not isinstance(checksum, str) or not re.fullmatch(r"[0-9a-f]{64}", checksum):
            raise ValueError(f"发布清单缺少有效 SHA-256：{name}")
        path = install / name
        if not path.is_file() or path.is_symlink() or not path.resolve().is_relative_to(install.resolve()):
            raise ValueError(f"安装目录中缺少合法的发布文件：{name}")
        if digest(path) != checksum:
            raise ValueError(f"安装文件与发布清单不符：{name}")
    validate_pack_version(install / "TempestSurvivors.pck", version, "Windows")
    return {"passed": True, "sha256": hashlib.sha256(raw).hexdigest(),
            "content_sha256": {name: files[f"windows/{name}"] for name in WINDOWS_FILES}}


def log_problems(log, version, target, driver, mode):
    problems = []
    if ERROR_PATTERN.search(log):
        problems.append("Godot 日志含错误或资源未释放")
    start = re.search(r"^QA version=(\S+) platform=(\S+) display=(\S+)$", log, re.MULTILINE)
    if not start or start.groups()[:2] != (version, target) or start[3].casefold() == "headless":
        problems.append("未证明指定版本正在目标平台以图形模式运行")
    audio = re.search(r"^AUDIO driver=(\S+) playback_advance=(\d+\.\d+)s ", log, re.MULTILINE)
    if not audio or audio[1] != driver or float(audio[2]) < 0.08:
        problems.append("未证明目标音频驱动正在混音")
    lines = log.splitlines()
    if f"QA close={mode}" not in lines or PASS_LINE not in lines:
        problems.append("未证明指定退出路径成功")
    return problems


def capture_has_complete_rows(path, size):
    """Validate the PNG stream used by Godot's 8-bit RGB(A) frame captures."""
    with path.open("rb") as stream:
        raw = stream.read(MAX_CAPTURE_BYTES + 1)
    if len(raw) > MAX_CAPTURE_BYTES or not raw.startswith(PNG_SIGNATURE):
        return False
    pos = len(PNG_SIGNATURE)
    stride = 0
    compressed = bytearray()
    idat_closed = False
    while pos + 12 <= len(raw):
        length, kind = struct.unpack_from(">I4s", raw, pos)
        last = pos + 8 + length
        if last + 4 > len(raw):
            return False
        data = memoryview(raw)[pos + 8:last]
        checksum, = struct.unpack_from(">I", raw, last)
        if zlib.crc32(data, zlib.crc32(kind)) != checksum:
            return False
        if kind == b"IHDR":
            if pos != len(PNG_SIGNATURE) or length != 13:
                return False
            width, height, bits, color, compression, filters, interlace = struct.unpack(">IIBBBBB", data)
            if (width, height) != size or bits != 8 or color not in (2, 6) or (compression, filters, interlace) != (0, 0, 0):
                return False
            stride = width * (4 if color == 6 else 3) + 1
        elif not stride:
            return False
        elif kind == b"IDAT":
            if idat_closed:
                return False
            compressed.extend(data)
        elif kind == b"IEND":
            if length != 0 or last + 4 != len(raw) or not compressed:
                return False
            decoder = zlib.decompressobj()
            expected = stride * size[1]
            rows = decoder.decompress(compressed, expected + 1)
            return (len(rows) == expected and decoder.eof and not decoder.unused_data
                    and max(rows[::stride]) <= 4)
        elif not kind[:1].islower():
            return False  # Godot captures do not need any other critical chunks.
        elif compressed:
            idat_closed = True
        pos = last + 4
    return False


def render_problems(log, screenshot, size):
    width, height = size
    scale = width // 480
    resolution = f"{width}x{height}"
    prefix = f"RENDER window={resolution} output={resolution}"
    allowed = ([f"{prefix} world=480x270 scale={scale}"], [f"{prefix} world=960x540 scale={scale} art=chronicle"])
    problems = []
    if [line for line in log.splitlines() if line.startswith("RENDER ")] not in allowed:
        problems.append(f"未证明 {resolution} 的原生输出与 {scale} 倍整数缩放")
    try:
        valid = capture_has_complete_rows(screenshot, size)
    except (OSError, zlib.error):
        valid = False
    if not valid:
        problems.append(f"缺少完整且尺寸正确的 {resolution} PNG 截图")
    return problems


def launch_check(command, cwd, launcher_file):
    returncode = None
    problems = []
    with isolated_godot_environment() as env, launcher_file.open("wb") as launcher:
        try:
            returncode = subprocess.run(
                command, cwd=cwd, stdin=subprocess.DEVNULL, stdout=launcher,
                env=env, stderr=subprocess.STDOUT, timeout=30, check=False,
            ).returncode
            if returncode != 0:
                problems.append(f"进程退出码 {returncode}")
        except subprocess.TimeoutExpired:
            problems.append("进程未在 30 秒内退出")
        except OSError as error:
            problems.append(f"无法启动游戏：{error}")
    return returncode, problems


def run_check(executable, pack, script, output, version, target, driver, mode):
    log_file = output / f"{mode}.log"
    launcher_file = output / f"{mode}-launcher.log"
    screenshot = output / f"{mode}.png"
    size = RENDER_SIZES[mode]
    resolution = f"{size[0]}x{size[1]}"
    command = [
        str(executable), "--main-pack", str(pack), "--log-file", str(log_file),
        "--audio-driver", driver, "--resolution", resolution, "--max-fps", "60", "--quit-after", "600",
        "--script", str(script), "--", f"--expected-version={version}", "--verify-audio-mix",
        f"--render-evidence={screenshot.as_posix()}",
    ]
    if mode == "paused":
        command.append("--paused-close")
    with TemporaryDirectory(prefix="tempest-native-") as isolated:
        returncode, problems = launch_check(command, isolated, launcher_file)
    log = log_file.read_text(encoding="utf-8-sig", errors="replace") if log_file.is_file() else ""
    problems.extend(log_problems(log, version, target, driver, mode))
    problems.extend(render_problems(log, screenshot, size))
    return {
        "mode": mode, "passed": not problems, "exit_code": returncode,
        "log": log_file.name if log_file.is_file() else None,
        "resolution": resolution, "screenshot": screenshot.name if screenshot.is_file() else None,
        "launcher_log": launcher_file.name, "problems": problems,
    }


def run_profile_upgrade(previous, current, script, output, target):
    old_executable_hash = digest(previous[0])
    old_pack_hash = digest(previous[1])
    steps = []
    with TemporaryDirectory(prefix="tempest-upgrade-") as isolated:
        profile_path = Path(isolated) / "qa-upgrade-probe.cfg"
        cwd = Path(isolated) / "empty"
        cwd.mkdir()
        for phase, (executable, pack, version) in zip(("seed", "upgrade", "verify"), (previous, current, current)):
            log_file = output / f"profile-{phase}.log"
            launcher_file = output / f"profile-{phase}-launcher.log"
            command = [
                str(executable), "--headless", "--audio-driver", "Dummy", "--main-pack", str(pack), "--log-file", str(log_file),
                "--script", str(script), "--", f"--phase={phase}", f"--expected-version={version}",
                f"--qa-profile={profile_path.as_posix()}",
            ]
            code, problems = launch_check(command, cwd, launcher_file)
            log = log_file.read_text(encoding="utf-8-sig", errors="replace") if log_file.is_file() else ""
            lines = log.splitlines()
            total = 73 if phase == "seed" else 92
            if (not profile_path.is_file() or ERROR_PATTERN.search(log)
                    or f"UPGRADE phase={phase} version={version} platform={target} display=headless" not in lines
                    or f"UPGRADE_OK phase={phase} stardust={total}" not in lines):
                problems.append("缺少正确版本、平台或存档读写证据")
            steps.append({
                "phase": phase, "passed": not problems, "exit_code": code,
                "log": log_file.name if log_file.exists() else None,
                "launcher_log": launcher_file.name, "problems": problems,
            })
            if problems:
                break
    return {
        "previous_version": previous[2], "previous_executable_sha256": old_executable_hash,
        "previous_pack_sha256": old_pack_hash, "passed": len(steps) == 3 and all(s["passed"] for s in steps),
        "steps": steps,
    }


def collect(executable, pack, script, output, version, target, driver, previous=None, manifest=None, *, upgrade_only=False):
    upgrade_script = Path(__file__).with_name("check_profile_upgrade.gd").resolve()
    if upgrade_only and previous is None:
        raise ValueError("仅验证存档升级需要提供旧版试玩包")
    files = (executable, pack)
    if not upgrade_only:
        files += (script,)
    if previous is not None:
        files += (*previous[:2], upgrade_script)
    for path in files:
        if not path.is_file():
            raise ValueError(f"缺少检查所需文件：{path}")
    evidence = verify_windows_install(executable.parent, manifest, version) if manifest is not None else None
    if target == "Windows":
        if evidence is None:
            validate_pack_version(pack, version, "Windows")
        if previous is not None:
            validate_pack_version(previous[1], previous[2], "旧版 Windows")
    executable_hash = evidence["content_sha256"][executable.name] if evidence is not None else digest(executable)
    pack_hash = evidence["content_sha256"][pack.name] if evidence is not None else digest(pack)
    output.mkdir(parents=True, exist_ok=False)
    checks = [
        run_check(executable, pack, script, output, version, target, driver, mode)
        for mode in (() if upgrade_only else ("normal", "paused"))
    ]
    result = {
        "checked_at_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "game_version": version, "host": platform.system(), "host_version": platform.version(),
        "architecture": platform.machine(),
        "windows_target": target == "Windows", "audio_driver": None if upgrade_only else driver,
        "executable_sha256": executable_hash, "pack_sha256": pack_hash,
        "passed": all(check["passed"] for check in checks), "checks": checks,
    }
    if upgrade_only:
        result["scope"] = "profile_upgrade_only"
    if previous is not None:
        upgrade = run_profile_upgrade(previous, (executable, pack, version), upgrade_script, output, target)
        result["profile_upgrade"] = upgrade
        result["passed"] = result["passed"] and upgrade["passed"]
    if evidence is not None:
        try:
            if verify_windows_install(executable.parent, manifest, version) != evidence:
                raise ValueError("验收过程中发布清单被更改")
        except (OSError, ValueError) as error:
            evidence.update(passed=False, problem=str(error))
            result["passed"] = False
        result["release_manifest"] = evidence
    (output / "results.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8",
    )
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--install-dir", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--output", type=Path, help="原生验收报告目录；存档升级或图形验收必填")
    parser.add_argument("--manifest", type=Path, help="核对本批次 SteamPipe manifest.json 与安装文件")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--verify-files-only", action="store_true", help="只读校验清单与文件，不启动游戏")
    action.add_argument("--verify-upgrade-only", action="store_true", help="只以无界面模式验证跨版本存档")
    action.add_argument("--launch", action="store_true", help="手动图形验收，打开游戏窗口并使用原生音频")
    parser.add_argument("--previous-install-dir", type=Path)
    parser.add_argument("--previous-version")
    args = parser.parse_args()
    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        parser.error("--version 必须是试玩包版本号，例如 0.2.2")
    install = args.install_dir.resolve()
    if args.verify_files_only:
        if args.manifest is None:
            parser.error("只校验文件需要 --manifest")
        if args.output is not None or args.previous_install_dir is not None or args.previous_version is not None:
            parser.error("只校验文件不接受 --output 或旧版本参数；结果写到标准输出")
        try:
            evidence = verify_windows_install(install, args.manifest.resolve(), args.version)
        except (OSError, ValueError) as error:
            parser.exit(1, f"发布文件校验未通过：{error}\n")
        print(json.dumps({
            "scope": "release_files_only", "game_version": args.version,
            "native_run_checked": False, "release_manifest": evidence,
        }, ensure_ascii=False, indent=2))
        return 0
    if args.output is None:
        parser.error("原生验收需要 --output")
    if platform.system() != "Windows" or platform.machine().casefold() not in ("amd64", "x86_64"):
        parser.error("请在原生 Windows x64 主机运行；此工具不会用其他平台的资源检查冒充实机验收")
    previous = None
    if args.verify_upgrade_only or args.previous_install_dir is not None or args.previous_version is not None:
        if not args.previous_install_dir or not re.fullmatch(r"\d+\.\d+\.\d+", args.previous_version or ""):
            parser.error("跨版本验证需要同时提供旧版安装目录和版本号")
        folder = args.previous_install_dir.resolve()
        if folder == install or tuple(map(int, args.previous_version.split("."))) >= tuple(map(int, args.version.split("."))):
            parser.error("旧版须使用独立安装目录且版本号小于当前版本")
        previous = (folder / "TempestSurvivors.exe", folder / "TempestSurvivors.pck", args.previous_version)
    output = args.output.resolve()
    try:
        result = collect(
            install / "TempestSurvivors.exe", install / "TempestSurvivors.pck",
            Path(__file__).with_name("check_release_pack.gd").resolve(), output,
            args.version, "Windows", "WASAPI", previous, args.manifest.resolve() if args.manifest else None,
            upgrade_only=args.verify_upgrade_only,
        )
    except (OSError, ValueError) as error:
        parser.exit(1, f"验收未完成：{error}\n")
    for check in result["checks"]:
        print(f"{check['mode']}：{'通过' if check['passed'] else '；'.join(check['problems'])}")
    for step in result.get("profile_upgrade", {}).get("steps", []):
        print(f"存档 {step['phase']}：{'通过' if step['passed'] else '；'.join(step['problems'])}")
    if "release_manifest" in result:
        evidence = result["release_manifest"]
        print(f"发布文件：{'通过' if evidence['passed'] else evidence['problem']}")
    print(f"验收报告：{output / 'results.json'}")
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
