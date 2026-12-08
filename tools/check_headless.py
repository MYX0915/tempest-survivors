"""Run the source regression suite without opening a window or playing audio."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

if __package__:
    from .headless_env import isolated_godot_environment
else:
    from headless_env import isolated_godot_environment


PROJECT = Path(__file__).resolve().parent.parent
FATAL = re.compile(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR|FAIL):", re.MULTILINE)
CLOSE_OPTIONS = ("--daily-close", "--downed-close", "--blocked-write")


def cases(project):
    for path in sorted((project / "tests").glob("*_smoke.gd")):
        yield path.stem, path.relative_to(project).as_posix(), ()
    for flag in CLOSE_OPTIONS:
        yield f"close_progress_smoke_{flag[2:]}", "tests/close_progress_smoke.gd", (flag,)
    balance = "tests/balance_playtest_smoke.gd"
    if (project / balance).is_file():
        yield "balance_playtest_smoke_optional_boss", balance, ("--optional-boss",)


def classify(code, log):
    if code != 0:
        return f"退出码 {code}"
    if FATAL.search(log):
        return "日志有错误"
    if not re.search(r"^PASS:", log, re.MULTILINE):
        return "缺少完成标记"
    return None


def run_case(engine, project, output, case, timeout):
    name, script, args = case
    command = [engine, "--headless", "--audio-driver", "Dummy", "--path", str(project),
               "--fixed-fps", "60", "--quit-after", "18000", "--script", "res://" + script]
    if args:
        command.extend(("--", *args))
    log_file = output / (name + ".log")
    failure = None
    with isolated_godot_environment() as env, log_file.open("w", encoding="utf-8") as stream:
        try:
            process = subprocess.run(command, cwd=project, stdout=stream, stderr=subprocess.STDOUT,
                                     env=env, timeout=timeout, check=False)
        except subprocess.TimeoutExpired:
            failure = f"超过 {timeout} 秒"
        except OSError as exc:
            failure = f"启动失败：{exc}"
        if failure:
            print(f"FAIL: {failure}", file=stream)
    if failure is None:
        failure = classify(process.returncode, log_file.read_text(encoding="utf-8", errors="replace"))
    return {"case": name, "log": log_file.name, "passed": failure is None, "failure": failure}


def main(argv=None):
    parser = argparse.ArgumentParser(description="在无界面模式运行源码回归；不进行图形、原生音频或实体设备验收。")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--output", type=Path, required=True, help="新的日志目录")
    parser.add_argument("--jobs", type=int, choices=(1, 2), default=1)
    parser.add_argument("--timeout", type=int, default=90, help="每个用例的实际秒数上限")
    args = parser.parse_args(argv)
    if args.timeout < 1:
        parser.error("--timeout 必须大于零")
    binary = shutil.which(args.godot)
    if binary is None:
        parser.error("找不到 Godot；请使用 --godot 或 GODOT_BIN 指定路径")
    engine = str(Path(binary).resolve())
    try:
        version = subprocess.run([engine, "--version"], capture_output=True, text=True, timeout=10, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        parser.error(f"无法核实 Godot 版本：{exc}")
    if version.returncode != 0 or not version.stdout.strip().startswith("4.5.1.stable."):
        parser.error("源码回归要求 Godot 4.5.1 stable")
    selected = list(cases(PROJECT))
    if len(selected) <= len(CLOSE_OPTIONS):
        parser.error("没有找到源码冒烟用例")
    output = args.output.resolve()
    try:
        output.mkdir(parents=True, exist_ok=False)
    except OSError as exc:
        parser.error(f"无法创建独立日志目录：{exc}")

    results = []
    with ThreadPoolExecutor(max_workers=args.jobs) as workers:
        for result in workers.map(lambda case: run_case(engine, PROJECT, output, case, args.timeout), selected):
            results.append(result)
            print(f"{'PASS' if result['passed'] else 'FAIL'} {result['case']}", flush=True)
    passed = sum(result["passed"] for result in results)
    python_log = output / "python-tests.log"
    with python_log.open("w", encoding="utf-8") as stream:
        process = subprocess.run([sys.executable, "-B", "-m", "unittest", "discover", "-s", "tests", "-p", "test_*.py"],
                                 cwd=PROJECT, stdout=stream, stderr=subprocess.STDOUT, check=False)
    report = {"mode": "headless", "audio_driver": "Dummy", "godot": version.stdout.strip(),
              "godot_passed": passed, "godot_failed": len(results) - passed, "cases": results,
              "python": {"passed": process.returncode == 0, "log": python_log.name}}
    (output / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Godot：{passed}/{len(results)}；Python：{'通过' if report['python']['passed'] else '未通过'}；日志：{output}")
    return 0 if passed == len(results) and report["python"]["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
