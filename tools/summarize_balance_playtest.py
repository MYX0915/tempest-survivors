"""Check coverage and comparability of the documented four-map playtest matrix."""

import argparse
import json
import math
from pathlib import Path
from statistics import median


MATRIX = {
    "woods": ("maud", "aisha"),
    "wastes": ("maud", "aisha"),
    "frost": ("maud", "veyl"),
    "king": ("maud", "roland"),
}
ENVIRONMENT = ("platform", "os_version", "cpu", "gpu", "window_px", "world_px", "vsync_mode", "max_fps", "input_label")
REPORT_SCHEMA = 4
ERROR_PREFIXES = ("ERROR:", "SCRIPT ERROR:", "SHADER ERROR:", "FAIL:")
WORLD_PX = (480, 270)
CHECKPOINTS = (60, 300, 480, 600, 900, 1200)
MAX_WEAPON_SLOTS = 6
MAX_WEAPON_RANK = 8
DAMAGE_CHECKPOINTS = (60, 600, 1200)
DAMAGE_WINDOW_SECONDS = 60
DAMAGE_COUNTS = ("weapon_damage", "hazard_damage", "other_damage")
DAMAGE_REFERENCE = {
    60: ("weapon_dps", 15, DAMAGE_COUNTS[:1], None),
    600: ("weapon_dps", 200, DAMAGE_COUNTS[:1], "six_maxed_weapons"),
    1200: ("total_dps", 800, DAMAGE_COUNTS, "evolved_weapon"),
}
DUST_FIELDS = ("base", "boss", "victory", "final_clear", "abyss")
SNAPSHOT_COUNTS = ("hp", "level", "kills", "bosses", "gold_total")
FRAME_QUANTILES = ("p50_ms", "p95_ms", "p99_ms", "max_ms")
CROSSING_QUANTILES = ("crossing_p95_ms", "crossing_max_ms")
FRAME_COUNTS = ("samples", "over_budget", "longest_over_budget_streak", "peak_enemies", "peak_projectiles",
                "crossing_samples", "crossing_over_budget")
FRAME_BUDGET_MS = 16.667
GOLD_REFERENCE = (800, 1500)
STANDARD_VICTORY_DUST_REFERENCE = (1078, 1190)


def number(value):
    return type(value) in (int, float) and (type(value) is int or math.isfinite(value))


def read_case(path, version, seed):
    events = []
    for line_no, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        for prefix in ERROR_PREFIXES:
            if line.startswith(prefix):
                raise ValueError(f"第 {line_no} 行包含运行错误（{prefix}）")
        if line.startswith("PLAYTEST "):
            try:
                row = json.loads(line[len("PLAYTEST "):])
            except ValueError as exc:
                raise ValueError(f"第 {line_no} 行不是有效的 PLAYTEST JSON") from exc
            if not isinstance(row, dict) or not isinstance(row.get("event"), str) or not isinstance(row.get("metrics"), dict):
                raise ValueError(f"第 {line_no} 行缺少事件类型或指标")
            events.append(row)
    kinds = [row["event"] for row in events]
    if kinds[:1] != ["start"] or kinds[-1:] != ["end"] or kinds.count("start") != 1 or kinds.count("end") != 1:
        raise ValueError("缺少唯一的开局或结束记录")
    start, end = events[0]["metrics"], events[-1]["metrics"]
    if start.get("launch_probe") is not False or "verify_launch" in kinds:
        raise ValueError("启动探针或未标明采样方式的日志不纳入人工对照")
    if start.get("schema") != REPORT_SCHEMA or start.get("version") != version or start.get("seed") != seed:
        raise ValueError(f"要求格式 {REPORT_SCHEMA}，且版本和种子必须匹配")
    if (any(key not in start or start[key] is None for key in ENVIRONMENT)
            or not isinstance(start["input_label"], str) or not start["input_label"].strip()):
        raise ValueError("缺少设备、显示设置或 --input 标签")
    for key in ("window_px", "world_px"):
        size = start[key]
        if not isinstance(size, list) or len(size) != 2 or any(type(axis) is not int or axis <= 0 for axis in size):
            raise ValueError(f"{key} 必须包含正整数宽度和高度")
    if tuple(start["world_px"]) != WORLD_PX:
        raise ValueError("战场缓冲必须是 480×270，不能用不同内部负载的日志对照")
    window_resized = end.get("window_resized")
    if "window_resized" in end and window_resized is not False:
        raise ValueError("窗口尺寸在对局中改变或尺寸记录无效；请保持同一尺寸重新采集")
    biome, hero = start.get("biome"), start.get("hero")
    if not isinstance(biome, str) or hero not in MATRIX.get(biome, ()):
        raise ValueError("地图与角色组合不在四图对照表中")
    elapsed = end.get("observed_seconds")
    if not number(elapsed) or elapsed < 0:
        raise ValueError("结束记录缺少有效对局时长")
    reason = end.get("reason")
    settled = reason == "settled"
    if (settled and (end.get("persisted") is not True or end.get("status") not in ("win", "loss"))
            or not settled and reason not in ("closed", "left_case")):
        raise ValueError("结算未复读成功或退场原因无效")
    dust = end.get("dust_total")
    if (settled and (type(dust) is not int or dust < 0)) or (not settled and "dust_total" in end):
        raise ValueError("粉尘收入必须来自已复读的正常结算")
    optional_boss = end.get("optional_boss_defeated")
    if "optional_boss_defeated" in end and (not settled or type(optional_boss) is not bool):
        raise ValueError("隐藏首领击败状态必须来自已复读的正常结算，并且为布尔值")
    breakdown = end.get("dust_breakdown")
    if "dust_breakdown" in end and (not settled or not isinstance(breakdown, dict)
            or set(breakdown) != set(DUST_FIELDS)
            or any(type(amount) is not int or amount < 0 for amount in breakdown.values())
            or sum(breakdown.values()) != dust):
        raise ValueError("粉尘各项明细必须与已复读的总收入相符")
    if elapsed < 600 and not (settled and end["status"] == "loss"):
        raise ValueError("未到 10:00，也没有在此前正常失败结算")
    pacing = [r["metrics"] for r in events if r["event"] == "frame_pacing"]
    checkpoint_rows = [r["metrics"] for r in events if r["event"] == "checkpoint"]
    damage_rows = [r["metrics"] for r in events if r["event"] == "damage_window"]
    dragon_rows = [r["metrics"] for r in events if r["event"] == "dragon_window"]
    return (biome, hero), {
        "log": str(path), "seconds": elapsed, "outcome": end["status"] if settled else reason,
        "dust_total": dust, "dust_breakdown": breakdown, "optional_boss_defeated": optional_boss,
        "environment": {key: start[key] for key in ENVIRONMENT},
        "window_resized": window_resized,
        "checkpoint_snapshots": checkpoint_snapshots(checkpoint_rows, elapsed),
        "final_snapshot": read_snapshot(end, 0, elapsed),
        "damage_windows": summarize_damage(damage_rows, elapsed),
        "dragon_window": read_dragon_window(dragon_rows, elapsed, start.get("dragon_window_enabled", False)),
        **summarize_pacing(pacing, elapsed),
    }


def read_dragon_window(rows, elapsed, enabled):
    if type(enabled) is not bool or len(rows) > int(enabled and elapsed >= 1200):
        raise ValueError("风暴巨龙窗口重复、未启用或超出已观察时间")
    if not rows:
        if enabled and elapsed > 1200:
            raise ValueError("已进入终局但缺少风暴巨龙窗口")
        return None
    row = rows[0]
    fields = ("from_seconds", "through_seconds", *DAMAGE_COUNTS,
              "dragon_max_hp", "dragon_remaining_hp", "nearby_ordinary_at_final")
    if (any(type(row.get(key)) is not int or row[key] < 0 for key in fields)
            or (row["from_seconds"], row["through_seconds"]) != (900, 1200)
            or row["dragon_max_hp"] <= 0 or row["nearby_ordinary_at_final"] > 500
            or sum(row[key] for key in DAMAGE_COUNTS) + row["dragon_remaining_hp"] != row["dragon_max_hp"]):
        raise ValueError("风暴巨龙伤害与终局剩余生命无法对账")
    return {key: row[key] for key in fields}


def summarize_damage(rows, elapsed):
    required = sum(edge < elapsed for edge in DAMAGE_CHECKPOINTS)
    possible = sum(edge <= elapsed for edge in DAMAGE_CHECKPOINTS)
    if not required <= len(rows) <= possible:
        raise ValueError("有效伤害窗口缺失或超出已观察时间")
    result = {}
    for edge, row in zip(DAMAGE_CHECKPOINTS, rows):
        start = edge - DAMAGE_WINDOW_SECONDS
        if (type(row.get("from_seconds")) is not int or row["from_seconds"] != start
                or type(row.get("through_seconds")) is not int or row["through_seconds"] != edge
                or any(type(row.get(key)) is not int or not 0 <= row[key] <= 2**31 - 1 for key in DAMAGE_COUNTS)):
            raise ValueError("有效伤害窗口顺序、时长或伤害计数无效")
        counts = {key: row[key] for key in DAMAGE_COUNTS}
        result[str(edge)] = {
            "from_seconds": start, "through_seconds": edge, **counts,
            **{key.replace("_damage", "_dps"): round(value / DAMAGE_WINDOW_SECONDS, 2)
               for key, value in counts.items()},
            "total_dps": round(sum(counts.values()) / DAMAGE_WINDOW_SECONDS, 2),
        }
    return result


def read_snapshot(row, minimum, maximum):
    seconds, weapons = row.get("seconds"), row.get("weapons")
    evolved = row.get("evolved_weapons")
    if (not number(seconds) or not minimum <= seconds <= maximum
            or any(type(row.get(key)) is not int or row[key] < 0 for key in SNAPSHOT_COUNTS)
            or row["level"] < 1 or not isinstance(row.get("last_hit"), str)
            or not isinstance(weapons, dict) or not 1 <= len(weapons) <= MAX_WEAPON_SLOTS
            or any(not key or type(level) is not int or not 1 <= level <= MAX_WEAPON_RANK
                   for key, level in weapons.items())
            or not isinstance(evolved, list)
            or any(not isinstance(key, str) or weapons.get(key) != MAX_WEAPON_RANK for key in evolved)
            or len(set(evolved)) != len(evolved)):
        raise ValueError("成长快照时间或指标无效")
    return {
        **{key: row[key] for key in ("seconds", *SNAPSHOT_COUNTS, "last_hit", "weapons", "evolved_weapons")},
        "weapon_slots": len(weapons),
        "maxed_weapons": sum(rank == MAX_WEAPON_RANK for rank in weapons.values()),
    }


def checkpoint_snapshots(rows, elapsed):
    required = sum(second < elapsed for second in CHECKPOINTS)
    possible = sum(second <= elapsed for second in CHECKPOINTS)
    if not required <= len(rows) <= possible:
        raise ValueError("成长检查点缺失或超出已观察时间")
    result = {}
    for i, row in enumerate(rows):
        second = CHECKPOINTS[i]
        later = CHECKPOINTS[i + 1] if i + 1 < len(CHECKPOINTS) else math.inf
        found = read_snapshot(row, second, min(elapsed, later))
        if found["seconds"] >= later:
            raise ValueError("成长检查点重复或次序无效")
        result[str(second)] = found
    return result


def ordered_timings(values):
    return all(number(value) and value > 0 for value in values) and values == sorted(values)


def read_pacing_window(row, previous_start, elapsed):
    start, through = row.get("from_seconds"), row.get("through_seconds")
    if (row.get("launch_probe") is not False or type(start) is not int or start < 0
            or start % 60 != 0 or start <= previous_start or not number(through)
            or not start <= through <= min(start + 60, elapsed)):
        raise ValueError("帧时间窗口重复、含探针样本或时间范围无效")
    if any(type(row.get(key)) is not int or row[key] < 0 for key in FRAME_COUNTS):
        raise ValueError(f"{start} 秒窗口缺少有效的帧计数或负载峰值")
    samples, slow = row["samples"], row["over_budget"]
    crossing, crossing_slow = row["crossing_samples"], row["crossing_over_budget"]
    streak = row["longest_over_budget_streak"]
    if (samples <= 0 or not 0 <= slow <= samples or not int(slow > 0) <= streak <= slow
            or not 0 <= crossing_slow <= min(slow, crossing) or crossing - crossing_slow > samples - slow):
        raise ValueError(f"{start} 秒窗口帧计数不一致")
    timings = [row.get(key) for key in FRAME_QUANTILES]
    if not ordered_timings(timings) or (timings[-1] > FRAME_BUDGET_MS) != (slow > 0):
        raise ValueError(f"{start} 秒窗口帧耗时缺失或次序无效")
    crossing_timings = [row.get(key) for key in CROSSING_QUANTILES]
    if crossing == 0:
        if any(key not in row or row[key] is not None for key in CROSSING_QUANTILES):
            raise ValueError(f"{start} 秒窗口没有跨区块样本，耗时须为 null")
    elif (not ordered_timings(crossing_timings) or crossing_timings[-1] > timings[-1]
          or (crossing_timings[-1] > FRAME_BUDGET_MS) != (crossing_slow > 0)):
        raise ValueError(f"{start} 秒窗口跨区块耗时缺失或不一致")
    return {key: row[key] for key in ("from_seconds", "through_seconds", *FRAME_COUNTS, *FRAME_QUANTILES, *CROSSING_QUANTILES)}


def summarize_pacing(windows, elapsed):
    checked = []
    previous_start = -1
    for row in windows:
        checked.append(read_pacing_window(row, previous_start, elapsed))
        previous_start = row["from_seconds"]
    if not checked:
        raise ValueError("没有可用的帧时间样本")
    return {
        "frame_samples": sum(row["samples"] for row in checked),
        "frames_over_budget": sum(row["over_budget"] for row in checked),
        "longest_over_budget_streak": max(row["longest_over_budget_streak"] for row in checked),
        "crossing_samples": sum(row["crossing_samples"] for row in checked),
        "crossing_over_budget": sum(row["crossing_over_budget"] for row in checked),
        "frame_windows": checked,
    }


def summarize_economy(cases):
    totals = {}
    for outcome in ("win", "loss"):
        group = [case for case in cases.values() if case["outcome"] == outcome]
        totals[outcome] = {
            "gold_total": economy_range([case["final_snapshot"]["gold_total"] for case in group], GOLD_REFERENCE),
            "dust_total": economy_range([case["dust_total"] for case in group], None),
        }
    return totals


def summarize_victory_dust(cases):
    wins = [case for case in cases.values() if case["outcome"] == "win"]
    return {
        label: economy_range([case["dust_total"] for case in wins if case["optional_boss_defeated"] is status],
                             STANDARD_VICTORY_DUST_REFERENCE if status is False else None)
        for label, status in (("without_optional_boss", False), ("with_optional_boss", True), ("unknown", None))
    }


def economy_range(values, reference):
    if reference is None:
        return {**sample_range(values), "reference": None, "within_reference": None}
    lower, upper = reference
    return {**sample_range(values), "reference": [lower, upper],
            "within_reference": sum(lower <= value <= upper for value in values)}


def sample_range(values):
    return {
        "samples": len(values),
        "min": min(values) if values else None,
        "median": median(values) if values else None,
        "max": max(values) if values else None,
    }


def summarize_dust_sources(cases):
    by_outcome = {}
    for outcome in ("win", "loss"):
        group = [case for case in cases.values() if case["outcome"] == outcome]
        with_breakdown = [case["dust_breakdown"] for case in group if case["dust_breakdown"] is not None]
        by_outcome[outcome] = {
            "settlements": len(group),
            "with_breakdown": len(with_breakdown),
            "components": {key: sample_range([items[key] for items in with_breakdown]) for key in DUST_FIELDS},
        }
    return by_outcome


def summarize_damage_references(cases):
    result = {}
    for edge, (metric, reference, sources, condition) in DAMAGE_REFERENCE.items():
        checkpoint = str(edge)
        damage, configured = [], []
        observed_loadout = 0
        for case in cases.values():
            window = case["damage_windows"].get(checkpoint)
            if window is None:
                continue
            amount = sum(window[key] for key in sources)
            damage.append(amount)
            if condition is None:
                continue
            snapshot = case["checkpoint_snapshots"].get(checkpoint)
            if snapshot is None:
                continue
            observed_loadout += 1
            if ((condition == "six_maxed_weapons" and snapshot["maxed_weapons"] == MAX_WEAPON_SLOTS)
                    or (condition == "evolved_weapon" and snapshot["evolved_weapons"])):
                configured.append(amount)
        row = {"metric": metric, "reference": reference, **damage_stats(damage, reference)}
        if condition is not None:
            row["configuration"] = {"condition": condition, "observed_loadout": observed_loadout,
                                    **damage_stats(configured, reference)}
        result[checkpoint] = row
    return result


def damage_stats(amounts, reference):
    def dps(amount):
        return round(amount / DAMAGE_WINDOW_SECONDS, 2)

    return {
        "samples": len(amounts),
        "min": dps(min(amounts)) if amounts else None,
        "median": dps(median(amounts)) if amounts else None,
        "max": dps(max(amounts)) if amounts else None,
        "at_or_above_reference": sum(amount >= reference * DAMAGE_WINDOW_SECONDS for amount in amounts),
    }


def collect(paths, version, seed):
    cases, issues = {}, []
    for path in paths:
        try:
            key, case = read_case(path, version, seed)
        except (OSError, ValueError) as exc:
            issues.append(f"{path}: {exc}")
            continue
        if key in cases:
            issues.append(f"{path}: {key[0]}/{key[1]} 日志重复，请只提交一局")
        else:
            cases[key] = case
    missing = []
    for biome, heroes in MATRIX.items():
        pair = [(biome, hero) for hero in heroes]
        missing.extend("/".join(key) for key in pair if key not in cases)
        if all(key in cases for key in pair):
            first, second = (cases[key]["environment"] for key in pair)
            differing = [key for key in ENVIRONMENT if first[key] != second[key]]
            if differing:
                issues.append(f"{biome}: 两局设备或显示设置不同：{', '.join(differing)}")
    valid_cases = {"/".join(key): case for key, case in sorted(cases.items())}
    return {
        "version": version, "seed": seed, "matrix_ready_for_review": not missing and not issues,
        "missing": missing, "issues": issues,
        "economy_by_outcome": summarize_economy(valid_cases),
        "standard_victory_dust": summarize_victory_dust(valid_cases),
        "dust_sources_by_outcome": summarize_dust_sources(valid_cases),
        "damage_vs_reference": summarize_damage_references(valid_cases),
        "coverage": {
            "dragon_windows": [key for key, case in valid_cases.items() if case["dragon_window"] is not None],
            "damage_windows": {str(edge): [key for key, case in valid_cases.items()
                                           if str(edge) in case["damage_windows"]]
                               for edge in DAMAGE_CHECKPOINTS},
            "settlements": {outcome: [key for key, case in valid_cases.items() if case["outcome"] == outcome]
                            for outcome in ("win", "loss")},
            "without_settlement": [key for key, case in valid_cases.items() if case["dust_total"] is None],
        },
        "cases": valid_cases,
    }


def main():
    parser = argparse.ArgumentParser(description="检查四图对照日志是否齐全、可比；不判定人工平衡通过。")
    parser.add_argument("--version", required=True)
    parser.add_argument("--seed", default="90221")
    parser.add_argument("logs", nargs="+", type=Path)
    args = parser.parse_args()
    result = collect(args.logs, args.version, args.seed)
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["matrix_ready_for_review"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
