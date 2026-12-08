#!/usr/bin/env python3
"""Run the fixed-seed balance matrix and save each replay log."""

import argparse
import csv
import datetime
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

if __package__:
    from .headless_env import isolated_godot_environment
else:
    from headless_env import isolated_godot_environment

ROOT = Path(__file__).resolve().parents[1]
POLICIES = {"woods": "scout", "wastes": "scout", "frost": "winter-dry", "king": "scout"}
SEEDS = (71342, 90221)
HEROES = ("maud", "nyssa", "kane", "roland", "aisha", "veyl", "gareth")
MODES = {"standard": (1200, -1), "rush": (600, 900), "abyss": (1200, 1800)}
MAX_OTHER_SECONDS = 1800
MAX_STANDARD_SECONDS = 3600
RESULT_FIELDS = ("status", "seconds", "level", "kills", "bosses", "gold_total", "dust", "purchases", "guide_charges", "guides_applied", "peak_enemies", "last_hit", "persisted", "final_hp")
CHECKPOINTS = (60, 600, 1200)
DAMAGE_FIELDS = ("weapon_dps", "hazard_dps", "other_dps", "total_dps")
TARGET_TIME_FIELDS = ("open", "covered", "empty")
WEAPON_IDS = ("arcane", "fire", "ice", "chain", "water", "bone", "holy", "curse")
LOADOUT_FIELDS = ("weapon_slots", "weapon_maxed", "weapon_rank_total")
WEAPON_FIELDS = ("equipped", "damage", "hits")
HEALTH_FIELDS = ("opening", "admitted", "restored", "withdrawn", "remaining", "damage")
XP_FIELDS = ("dropped", "picked", "credited", "visible", "cached", "near", "blocked")
STRATEGIES = {
    "upgrade-path": ("default", "focus", "slots", "early-weapons"),
    "enemy-cues": ("ignore", "dodge"),
    "dive-cues": ("ignore", "dodge"),
    "scorch-cues": ("ignore", "dodge"),
    "dragon-cues": ("ignore", "dodge"),
    "wrath-cues": ("ignore", "dodge"),
    "landmarks": ("ignore", "seek"),
    "merchant": ("chance", "seek", "xp", "revival"),
    "guide": ("auto", "off"),
    "solo-weapon": ("off", "on"),
    "shadow-step": ("ignore", "dodge"),
    "abyss-after-clear": ("default", "escape"),
    "weapon-probe": ("off", "ranks", "full", "ice", "except-ice"),
    "target-trace": ("off", "on", "terminal"),
    "weapon-trace": ("off", "on"),
    "health-trace": ("off", "on", "terminal"),
    "xp-trace": ("off", "on"),
    "count-curve": ("default", "early"),
}


def fields(line):
    return dict(re.findall(r"\b(\w+)=(\S*)", line))


def parse_result(log):
    lines = log.splitlines()
    results = [line for line in lines if line.startswith("RESULT ")]
    if len(results) != 1 or re.search(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR|FAIL):", log, re.M):
        raise ValueError("回放没有产生唯一且无错误的结算")
    result = fields(results[0])
    if result.get("status") not in {"win", "loss", "horizon"}:
        raise ValueError("回放输入停滞或结果无效")
    if result["status"] != "horizon" and result.get("persisted") != "true":
        raise ValueError("终局未通过存档校验")
    if result["status"] == "win":
        if int(result.get("hp", 0)) <= 0:
            raise ValueError("玩家生命归零的样本不能计为通关")
        if int(result["final_hp"]) != 0:
            raise ValueError("最终首领未被击败的样本不能计为通关")
    samples, loadouts = {}, {}
    for line in lines:
        if line.startswith("SAMPLE "):
            text, separator, loadout = line.partition(" weapons=")
            sample = fields(text)
            second = int(sample["seconds"])
            if second in samples:
                raise ValueError(f"检查点 {second} 秒有重复快照")
            samples[second] = sample
            if separator and second in CHECKPOINTS:
                loadouts[second] = parse_loadout(loadout, second)
    row = {field: result[field] for field in RESULT_FIELDS}
    for second in CHECKPOINTS:
        row.update({f"{field}_{second}s": samples.get(second, {}).get(field, "") for field in DAMAGE_FIELDS})
        row.update({f"{field}_{second}s": value for field, value in
                    zip(LOADOUT_FIELDS, loadouts.get(second, ("", "", "")))})
    target_at = 0
    if "REPLAY_OPTION target_trace=on" in lines:
        target_at = 600
    elif "REPLAY_OPTION target_trace=terminal" in lines:
        target_at = 1200
    if target_at:
        trace = parse_target_window(lines, samples.get(target_at), through=target_at)
        row.update({f"target_{field}_{target_at}s": trace.get(field, "") for field in TARGET_TIME_FIELDS})
        if "REPLAY_OPTION weapon_trace=on" in lines:
            weapon_rows = parse_weapon_window(lines, trace)
            for weapon in WEAPON_IDS:
                row.update({f"{weapon}_{field}_{target_at}s": weapon_rows.get(weapon, {}).get(field, "") for field in WEAPON_FIELDS})
        if "REPLAY_OPTION health_trace=on" in lines:
            health = parse_health_window(lines, trace)
            row.update({f"health_{field}_600s": health.get(field, "") for field in HEALTH_FIELDS})
    if "REPLAY_OPTION health_trace=terminal" in lines:
        sample = samples.get(1200)
        health = parse_health_window(lines, sample, through=1200)
        row.update({f"health_{field}_1200s": health.get(field, "") for field in HEALTH_FIELDS})
    if "REPLAY_OPTION xp_trace=on" in lines:
        snapshots = parse_xp_trace(lines, samples, int(result["xp"]))
        for point in (*map(str, CHECKPOINTS), "end"):
            suffix = "end" if point == "end" else point + "s"
            row.update({f"xp_{field}_{suffix}": snapshots.get(point, {}).get(field, "") for field in XP_FIELDS})
    return row


def parse_loadout(serialized, second):
    error = ValueError(f"检查点 {second} 秒的武器快照无效")
    if not serialized.startswith("{") or not serialized.endswith("}"):
        raise error
    body = serialized[1:-1].strip()
    ranks = {}
    for item in body.split(",") if body else ():
        match = re.fullmatch(r'\s*&"(\w+)"\s*:\s*([1-8])\s*', item)
        if match is None or match[1] not in WEAPON_IDS or match[1] in ranks:
            raise error
        ranks[match[1]] = int(match[2])
    if len(ranks) > 6:
        raise error
    return len(ranks), sum(rank == 8 for rank in ranks.values()), sum(ranks.values())


def parse_xp_trace(lines, samples, final_xp):
    records = [fields(line) for line in lines if line.startswith("XP_TRACE ")]
    points = [str(second) for second in CHECKPOINTS if second in samples] + ["end"]
    if [record.get("point") for record in records] != points:
        raise ValueError("经验观测必须与已完成检查点及结束快照对应")
    snapshots = {}
    previous = [0, 0, 0]
    for point, record in zip(points, records):
        dropped, picked, credited, visible, cached, near, blocked = (int(record[key]) for key in XP_FIELDS)
        if (min(visible, cached, blocked) < 0 or not blocked <= near <= visible + cached
                or dropped != picked + visible + cached or not picked <= credited <= picked * 2):
            raise ValueError("经验掉落、拾取、加倍和剩余量无法对账")
        current = [dropped, picked, credited]
        if any(new < old for new, old in zip(current, previous)):
            raise ValueError("累计经验观测不得减少")
        snapshots[point] = {key: int(record[key]) for key in XP_FIELDS}
        previous = current
    if snapshots["end"]["credited"] != final_xp:
        raise ValueError("经验观测与结算快照不一致")
    return snapshots


def parse_target_window(lines, sample, through=600):
    windows = [fields(line) for line in lines if line.startswith("TARGET_WINDOW ")]
    if len(windows) != int(sample is not None):
        raise ValueError("索敌观测必须与完整的分钟窗口对应")
    if sample is None:
        return {}
    window = windows[0]
    durations = [float(window[field]) for field in TARGET_TIME_FIELDS]
    if any(not math.isfinite(t) or t < 0 for t in durations) or abs(sum(durations) - 60.0) > 0.00001:
        raise ValueError("索敌状态须完整覆盖 60 秒且不能重叠")
    if (window.get("from"), window.get("through")) != (str(through - 60), str(through)):
        raise ValueError("索敌观测区间无效")
    damage = [int(window[f"{kind}_damage"]) for kind in ("weapon", "hazard", "other")]
    for amount, field in zip(damage + [sum(damage)], DAMAGE_FIELDS):
        if amount < 0 or not math.isclose(amount / 60.0, float(sample[field]), rel_tol=0, abs_tol=0.00501):
            raise ValueError("索敌观测的伤害与回放样本不符")
    return window


def parse_weapon_window(lines, trace):
    records = [fields(line) for line in lines if line.startswith("WEAPON_WINDOW ")]
    if not trace and not records:
        return {}
    weapons = {r["id"]: r for r in records}
    if not trace or len(records) != len(WEAPON_IDS) or set(weapons) != set(WEAPON_IDS):
        raise ValueError("武器观测必须为完整伤害窗口提供全部武器且不能重复")
    total_damage = 0
    for record in weapons.values():
        equipped = float(record["equipped"])
        damage, hits = int(record["damage"]), int(record["hits"])
        if not (0 <= equipped <= 60.0 and 0 <= hits <= damage and (damage == 0) == (hits == 0)):
            raise ValueError("武器观测的装备时间、伤害或命中数无效")
        total_damage += damage
    if total_damage != int(trace["weapon_damage"]):
        raise ValueError("各武器有效伤害之和与回放不符")
    return weapons


def parse_health_window(lines, trace, through=600):
    windows = [fields(line) for line in lines if line.startswith("HEALTH_WINDOW ")]
    if len(windows) != int(bool(trace)):
        raise ValueError("敌人生命对账须与完整的分钟窗口对应")
    if not windows:
        return {}
    window = windows[0]
    if (window.get("from"), window.get("through")) != (str(through - 60), str(through)):
        raise ValueError("敌人生命观测区间无效")
    values = {key: int(window[key]) for key in HEALTH_FIELDS}
    opening, admitted, restored, withdrawn, remaining, damage = values.values()
    if through == 600:
        agrees = damage == sum(int(trace[f"{kind}_damage"]) for kind in ("weapon", "hazard", "other"))
    else:
        agrees = math.isclose(damage / 60.0, float(trace["total_dps"]), rel_tol=0, abs_tol=0.00501)
    if (min(values.values()) < 0 or opening + admitted + restored != withdrawn + remaining + damage
            or not agrees):
        raise ValueError("敌人生命供给、保留量和有效伤害无法对账")
    return values


def check_replay_identity(log, biome, seed, seconds, policy, strategies, hero, mode=None):
    lines = log.splitlines()
    headers = [fields(line) for line in lines if line.startswith("REPLAY ")]
    expected = {"biome": biome, "seed": str(seed), "seconds": str(seconds), "policy": policy,
                "upgrade_path": strategies.get("upgrade-path", STRATEGIES["upgrade-path"][0])}
    if len(headers) != 1 or any(headers[0].get(key) != value for key, value in expected.items()):
        raise ValueError("实际地图、种子、时限或回放策略与请求不符")
    actual_modes = [fields(line) for line in lines if line.startswith("REPLAY_MODE ")]
    expected_modes = []
    if mode is not None:
        boss_at, deadline = MODES[mode]
        expected_modes.append({"mode": mode, "boss_at": str(boss_at), "deadline": str(deadline)})
    if actual_modes != expected_modes:
        raise ValueError("实际模式、首领登场时间或结束时限与请求不符")
    roster = [fields(line).get("id") for line in lines if line.startswith("REPLAY_HERO ")]
    if roster != ([] if hero is None else [hero]):
        raise ValueError("实际启用角色与试验指定角色不符")
    expected_options = []
    for name, choices in STRATEGIES.items():
        value = strategies.get(name, choices[0])
        if name == "upgrade-path" or value == choices[0] or (name == "shadow-step" and hero != "veyl"):
            continue
        expected_options.append({name.replace("-", "_"): value})
    actual_options = [fields(line) for line in lines if line.startswith("REPLAY_OPTION ")]
    if len(actual_options) != len(expected_options) or any(option not in actual_options for option in expected_options):
        raise ValueError("实际启用的回放选项与请求不符")
    probe = strategies.get("weapon-probe", "off")
    if probe != "off":
        check_weapon_probe(lines, probe)


def check_weapon_probe(lines, probe):
    events = [line for line in lines if line.startswith("EVENT weapon_probe=")]
    checkpoint_reached = any(line.startswith("SAMPLE seconds=600 ") for line in lines)
    if len(events) > 1 or (checkpoint_reached and not events):
        raise ValueError("完整的 10 分钟探针须应用一次测试配置")
    if events:
        event = fields(events[0])
        before, after = int(event["slots_before"]), int(event["slots_after"])
        expected = 6 if probe == "full" else before
        if not (540.0 <= float(event["weapon_probe"]) < 600.0 and 1 <= before <= after == expected <= 6):
            raise ValueError("武器探针的应用时间或槽位数无效")
        check_probe_loadout(events[0], probe, before, after)


def check_probe_loadout(line, probe, slots_before, slots_after):
    label = "冰锥对照" if probe in {"ice", "except-ice"} else "武器探针"
    loadouts = line.partition(" before=")[2].split(" after=", 1)
    if len(loadouts) != 2:
        raise ValueError(f"{label}缺少应用前后的装备")
    before, after = (parse_probe_ranks(loadout, slots, label)
                     for loadout, slots in zip(loadouts, (slots_before, slots_after)))
    expected = {weapon: 8 if probe in {"ranks", "full"} or (weapon == "ice") == (probe == "ice")
                else rank for weapon, rank in before.items()}
    if probe == "full":
        missing = [weapon for weapon in WEAPON_IDS if weapon not in before]
        expected.update(dict.fromkeys(missing[:slots_after - slots_before], 8))
    if after != expected:
        raise ValueError(f"{label}实际改变了错误的武器或等级")


def parse_probe_ranks(loadout, slots, label):
    entries = loadout.strip().removeprefix("{").removesuffix("}").strip().split(", ")
    matches = [re.fullmatch(r'&"(\w+)": ([1-8])', entry) for entry in entries]
    if not loadout.startswith("{") or not loadout.endswith("}") or not all(matches):
        raise ValueError(f"{label}装备记录格式无效")
    ranks = {weapon: int(rank) for weapon, rank in (match.groups() for match in matches)}
    if len(entries) != slots or len(ranks) != slots or not ranks.keys() <= set(WEAPON_IDS):
        raise ValueError(f"{label}装备记录与槽位不符")
    return ranks


def daily_seed_and_biome(day):
    parsed = datetime.date.fromisoformat(day)
    if parsed.year < 1970 or parsed.isoformat() != day:
        raise ValueError("每日日期必须使用 YYYY-MM-DD")
    seed = int(hashlib.sha256(f"wrath-daily-v1:{day}".encode()).hexdigest()[:7], 16)
    return tuple(POLICIES)[seed % len(POLICIES)], seed


def check_daily_result(log, day, biome, seed, result):
    lines = log.splitlines()
    start = [fields(line) for line in lines if line.startswith("CAREER_DAILY ")]
    expected = {"day": day, "map": biome, "seed": str(seed), "max_hp": "100"}
    if start != [expected] or result["status"] == "horizon":
        raise ValueError("每日挑战没有按指定日期、固定角色和种子完成结算")
    summaries = []
    for prefix in ("CAREER_DAILY_ATTEMPT ", "CAREER_DAILY_RECORD "):
        payloads = [line[len(prefix):] for line in lines if line.startswith(prefix)]
        if len(payloads) != 1:
            raise ValueError("每日挑战缺少本局和最佳纪录")
        summaries.append(json.loads(payloads[0]))
    attempt, record = summaries
    if (not isinstance(attempt, dict) or attempt != record or attempt.get("won") is not (result["status"] == "win")
            or attempt.get("kills") != int(result["kills"])):
        raise ValueError("独立每日测试档的首局成绩未正确保存")
    centis = attempt.get("elapsed_cs")
    if (type(centis) is not int or centis < 0 or attempt.get("seconds") != centis // 100
            or abs(round(float(result["seconds"]) * 100) - centis) > 1):
        raise ValueError("每日挑战的百分秒成绩与本局不符")
    return centis


def run_case(engine, output, seconds, strategies, case, main_pack=None, hero=None, mode=None, day=None):
    biome, seed = case
    policy = POLICIES[biome]
    label = f"{biome}-{seed}" if hero is None else f"{biome}-{seed}-{hero}"
    if mode is not None:
        label += f"-{mode}"
    if day is not None:
        label = day
    log_path = output / f"{label}.log"
    command = [engine, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60"]
    script = "res://tests/expedition_replay.gd"
    if main_pack is not None:
        command.extend(["--main-pack", str(main_pack)])
        script = str(ROOT / "tests/expedition_replay.gd")
    command.extend(["--script", script, "--"])
    if day is None:
        command.extend([f"--biome={biome}", f"--seed={seed}"])
    else:
        daily_profile = (output / day).resolve()
        daily_profile.mkdir()
        command.extend([f"--daily={day}", f"--career-dir={daily_profile}"])
    command.extend([f"--policy={policy}", f"--seconds={seconds}"])
    command.extend(f"--{name}={value}" for name, value in strategies.items() if value != STRATEGIES[name][0])
    if hero is not None:
        command.append(f"--hero={hero}")
    if mode is not None:
        command.append(f"--mode={mode}")
    with isolated_godot_environment() as env, log_path.open("w", encoding="utf-8") as log_file:
        completed = subprocess.run(command, cwd=output if main_pack is not None else ROOT,
                                   env=env, stdout=log_file, stderr=subprocess.STDOUT, check=False)
    if completed.returncode != 0:
        raise ValueError(f"{log_path.name} 退出码 {completed.returncode}")
    try:
        log = log_path.read_text(encoding="utf-8")
        result = parse_result(log)
        check_replay_identity(log, biome, seed, seconds, policy, strategies, hero, mode)
        if day is not None:
            result["elapsed_cs"] = check_daily_result(log, day, biome, seed, result)
    except (KeyError, ValueError) as error:
        raise ValueError(f"{log_path.name}: {error}") from error
    identity = {} if hero is None else {"hero": hero}
    if mode is not None:
        identity["mode"] = mode
    if day is not None:
        identity["daily_date"] = day
    return {"biome": biome, "seed": seed, **identity, "policy": policy, **result}


def require_settled_rows(rows):
    unfinished = ["-".join(str(row[key]) for key in ("biome", "seed", "hero", "mode") if key in row)
                  for row in rows if row["status"] == "horizon"]
    if unfinished:
        raise ValueError("达到模拟时限，尚未结算：" + "、".join(unfinished))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or shutil.which("godot4") or shutil.which("godot"))
    parser.add_argument("--main-pack", type=Path, help="从指定的导出资源包运行，而非工作区源码")
    parser.add_argument("--seed", type=int, action="append", help="每张图使用的随机种子，可重复指定此选项")
    parser.add_argument("--hero", choices=HEROES, action="append", help="参测角色，可重复指定；默认仅使用茉德")
    parser.add_argument("--mode", choices=MODES, action="append", help="参测模式，可重复指定；默认仅运行标准")
    parser.add_argument("--daily-date", action="append", help="独立测试档中的 UTC 每日挑战日期，可重复指定")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--seconds", type=int, metavar="秒数", help="普通标准局最多 3600 秒，其他矩阵最多 1800 秒")
    parser.add_argument("--jobs", type=int, default=1, choices=range(1, 5))
    for name, choices in STRATEGIES.items():
        parser.add_argument(f"--{name}", default=choices[0], choices=choices)
    parser.add_argument("--require-settlement", action="store_true", help="达到模拟时限但未结算时返回错误")
    args = parser.parse_args()
    if not args.godot:
        parser.error("请使用 --godot 指定 Godot 4.5.1")
    engine = shutil.which(args.godot)
    if engine is None:
        parser.error("找不到指定的 Godot")
    engine = str(Path(engine).resolve())
    seeds = args.seed if args.seed is not None else SEEDS
    if any(seed == 0 or not -(2 ** 63) <= seed < 2 ** 63 for seed in seeds):
        parser.error("随机种子必须是非零的 64 位有符号整数")
    if len(set(seeds)) != len(seeds):
        parser.error("随机种子不能重复")
    heroes = args.hero if args.hero is not None else [None]
    if len(set(heroes)) != len(heroes):
        parser.error("参测角色不能重复")
    modes = args.mode if args.mode is not None else [None]
    if len(set(modes)) != len(modes):
        parser.error("参测模式不能重复")
    strategies = {name: getattr(args, name.replace("-", "_")) for name in STRATEGIES}
    if strategies["abyss-after-clear"] == "escape" and modes != ["abyss"]:
        parser.error("--abyss-after-clear=escape 仅支持 --mode abyss")
    seconds = args.seconds if args.seconds is not None else (1800 if "abyss" in modes or args.daily_date else 1500)
    standard_only = not args.daily_date and all(mode in (None, "standard") for mode in modes)
    limit = MAX_STANDARD_SECONDS if standard_only else MAX_OTHER_SECONDS
    if not 1 <= seconds <= limit:
        parser.error(f"--seconds 必须是 1–{limit} 的整数")
    if strategies["target-trace"] == "on" and seconds < 600:
        parser.error("索敌观测要求至少模拟到 10:00")
    if strategies["target-trace"] == "terminal" and seconds < 1200:
        parser.error("终局索敌观测要求至少模拟到 20:00")
    if strategies["weapon-trace"] == "on" and strategies["target-trace"] == "off":
        parser.error("武器观测须同时启用索敌观测")
    if strategies["health-trace"] == "on" and strategies["target-trace"] != "on":
        parser.error("敌人生命观测须同时启用 --target-trace on")
    if strategies["health-trace"] == "terminal" and seconds < 1200:
        parser.error("终局敌人生命观测要求至少模拟到 20:00")
    if strategies["count-curve"] == "early" and (args.daily_date or strategies["weapon-probe"] != "off"):
        parser.error("早期武器数量曲线对照不能与每日挑战或武器探针同时使用")
    if strategies["weapon-probe"] != "off" and (modes not in ([None], ["standard"]) or seconds != 600 or args.require_settlement):
        parser.error("武器探针仅支持标准模式、--seconds 600 的非结算试验")
    if args.daily_date:
        if args.seed or args.hero or args.mode or strategies["weapon-probe"] != "off":
            parser.error("每日挑战绑定日期对应的种子、角色和模式，不支持武器探针")
        if len(set(args.daily_date)) != len(args.daily_date):
            parser.error("每日日期不能重复")
        try:
            cases = [(*daily_seed_and_biome(day), None, None, day) for day in args.daily_date]
        except ValueError:
            parser.error("每日日期必须是有效的 YYYY-MM-DD")
    else:
        cases = [(biome, seed, hero, mode, None) for biome in POLICIES for seed in seeds for hero in heroes for mode in modes]
    main_pack = args.main_pack.resolve() if args.main_pack is not None else None
    if main_pack is not None and not main_pack.is_file():
        parser.error("找不到指定的导出资源包")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error("输出目录必须为空，避免覆盖既有结果")
    try:
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            rows = list(pool.map(lambda case: run_case(engine, output, seconds, strategies, case[:2], main_pack, *case[2:]), cases))
    except ValueError as error:
        parser.exit(1, f"{error}\n")
    with (output / "results.tsv").open("w", encoding="utf-8", newline="") as result_file:
        writer = csv.DictWriter(result_file, fieldnames=list(rows[0]), delimiter="\t")
        writer.writeheader()
        writer.writerows(rows)
    if args.require_settlement:
        try:
            require_settled_rows(rows)
        except ValueError as error:
            parser.exit(1, f"{error}\n")
    print(f"{len(rows)} 组回放已校验：{output / 'results.tsv'}")


if __name__ == "__main__":
    main()
