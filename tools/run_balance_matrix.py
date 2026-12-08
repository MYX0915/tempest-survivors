"""Check recorded playtests; open the next game window only with --launch."""

import argparse
import json
import plistlib
import subprocess
import tempfile
from pathlib import Path

from godot_pack import validate_pack_version
from headless_env import isolated_godot_environment
from summarize_balance_playtest import ENVIRONMENT, MATRIX, collect, read_case


RESOLUTIONS = ("960x540", "1440x810", "1920x1080")


def game_paths(install, version):
    install = install.resolve()
    bundle = install if install.suffix == ".app" else install / "TempestSurvivors.app"
    if bundle.is_dir():
        contents = bundle / "Contents"
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        name = info.get("CFBundleExecutable") if isinstance(info, dict) else None
        if not isinstance(name, str) or Path(name).name != name or name in ("", ".", ".."):
            raise ValueError("macOS 试玩包的启动程序名称无效")
        if info.get("CFBundleShortVersionString") != version:
            raise ValueError("macOS 应用的版本与本次试玩指定版本不一致")
        binary, pack = contents / "MacOS" / name, contents / "Resources" / (name + ".pck")
        platform = "macOS"
    else:
        binary, pack = install / "TempestSurvivors.exe", install / "TempestSurvivors.pck"
        platform = "Windows"
    if not binary.is_file() or not pack.is_file():
        raise ValueError("未找到已解压的试玩包及其 PCK")
    validate_pack_version(pack, version, platform)
    return binary, pack


def accepted_cases(output, version, seed, device):
    for biome, heroes in MATRIX.items():
        for hero in heroes:
            path = output / f"{biome}-{hero}.log"
            if not path.exists():
                continue
            try:
                key, case = read_case(path, version, seed)
            except (OSError, ValueError) as exc:
                raise ValueError(f"{path.name}：{exc}") from exc
            if key != (biome, hero) or case["environment"]["input_label"] != device:
                raise ValueError(f"{path.name} 的地图、角色或输入设备不匹配；请使用另一输出目录或移出该日志")
            yield path, key


def launch_case(binary, pack, script, output, version, seed, device, resolution, biome, hero, peer=None):
    with tempfile.TemporaryDirectory(prefix=f"{biome}-{hero}-", dir=output / "attempts") as working:
        attempt = Path(working)
        log = attempt / "game.log"
        cmd = [str(binary), "--main-pack", str(pack), "--script", str(script),
               "--resolution", resolution, "--log-file", str(log), "--",
               f"--biome={biome}", f"--hero={hero}", f"--seed={seed}",
               f"--input={device}", f"--expected-version={version}"]
        # Preserve rejected samples as well, but keep them out of the eight-log input set.
        try:
            with isolated_godot_environment() as env:
                result = subprocess.run(cmd, cwd=attempt, env=env, check=False)
        finally:
            preserved = output / "attempts" / (attempt.name + ".log")
            if log.is_file():
                log.replace(preserved)
        if result.returncode != 0:
            raise ValueError(f"游戏退出码 {result.returncode}，请查看 {preserved}")
        try:
            key, case = read_case(preserved, version, seed)
        except (OSError, ValueError) as exc:
            raise ValueError(f"{exc}；原始日志：{preserved}") from exc
        if key != (biome, hero) or case["environment"]["input_label"] != device:
            raise ValueError("本次日志的地图、角色或输入设备与请求不符")
        environment = case["environment"]
        expected_size = list(map(int, resolution.split("x")))
        if environment["window_px"] != expected_size:
            raise ValueError(f"实际窗口尺寸不符（应为 {resolution}）；原始日志：{preserved}")
        differing = [field for field in ENVIRONMENT if peer is not None and peer[field] != environment[field]]
        if differing:
            raise ValueError(f"两局测试设置不同：{', '.join(differing)}；原始日志：{preserved}")
        # Exclusive creation prevents replacing an accepted result.
        destination = output / f"{biome}-{hero}.log"
        with destination.open("xb") as file:
            file.write(preserved.read_bytes())
        return destination


def resolution_for_pair(requested, peer):
    if peer is None:
        return requested or "1920x1080"
    recorded = "x".join(map(str, peer["window_px"]))
    if recorded not in RESOLUTIONS:
        raise ValueError(f"对照局使用 {recorded}；请按同一尺寸手动采集或在新目录重做两局")
    if requested is not None and requested != recorded:
        raise ValueError(f"续跑应与对照局使用相同尺寸 {recorded}，而非 {requested}")
    return recorded


def main():
    parser = argparse.ArgumentParser(description="默认只检查四图试玩进度；手动指定 --launch 才打开下一局。",
                                     allow_abbrev=False)
    parser.add_argument("--game", type=Path, help="启动试玩时必填：已解压的 Windows 游戏目录或 macOS .app")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--launch", action="store_true", help="仅供手动使用：打开下一局游戏")
    mode.add_argument("--status", action="store_true", help="显式选择默认的只读模式")
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--seed", default="90221")
    parser.add_argument("--input", dest="device", required=True)
    parser.add_argument("--resolution", choices=RESOLUTIONS)
    args = parser.parse_args()
    if args.launch and args.game is None:
        parser.error("--launch 需要 --game")
    output = args.output.resolve()
    script = Path(__file__).with_name("playtest_balance.gd").resolve()
    try:
        seed_number = int(args.seed)
        if str(seed_number) != args.seed or not -(2**63) <= seed_number < 2**63 or seed_number == 0:
            raise ValueError("地图种子必须是非零的 64 位整数")
        if not args.device.strip():
            raise ValueError("请填写输入设备")
        completed = list(accepted_cases(output, args.version, args.seed, args.device))
        summary = collect([path for path, _ in completed], args.version, args.seed)
        if not args.launch or summary["issues"]:
            print(json.dumps(summary, ensure_ascii=False, indent=2))
            return int(bool(summary["issues"]))
        if summary["missing"]:
            if not script.is_file():
                raise ValueError("请将启动器放在 playtest_balance.gd 旁")
            biome, hero = summary["missing"][0].split("/")
            peer_hero = next(other for other in MATRIX[biome] if other != hero)
            peer = summary["cases"].get(f"{biome}/{peer_hero}", {}).get("environment")
            resolution = resolution_for_pair(args.resolution, peer)
            binary, pack = game_paths(args.game, args.version)
            (output / "attempts").mkdir(parents=True, exist_ok=True)
            print(f"已记录 {len(completed)}/8；本次：{biome} / {hero}，种子 {args.seed}，窗口 {resolution}。"
                  "请优先玩到结算；仅评阅中期时可在 10:00 后正常关窗。", flush=True)
            path = launch_case(binary, pack, script, output, args.version, args.seed, args.device, resolution, biome, hero, peer)
            summary = collect([file for file, _ in completed] + [path], args.version, args.seed)
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        if summary["issues"]:
            return 1
        if summary["missing"]:
            print("尚有未记录对局；使用同一命令继续。")
        return 0
    except (OSError, ValueError, plistlib.InvalidFileException) as exc:
        parser.exit(1, f"无法完成本次试玩：{exc}\n")


if __name__ == "__main__":
    raise SystemExit(main())
