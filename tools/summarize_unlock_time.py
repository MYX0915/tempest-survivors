"""Summarize a human playtime log without starting the game or writing saves."""

import argparse
import json
import re
from datetime import datetime, timedelta, timezone
from pathlib import Path


TIMESTAMP = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)")
VERSION = re.compile(r"\d+\.\d+\.\d+")
# The Early Access acceptance roster, independent of the counts stated in a submitted log.
TRACK_TOTALS = {"maps": 4, "permanent_ranks": 43, "characters": 7, "weather_masteries": 8, "boss_codex": 7,
                "weapon_evolutions": 8, "achievements": 120, "extra_skins": 6, "true_ending": 1}
INITIAL_UNLOCKS = {"maps": 1, "characters": 1}
REPORT_PREFIX = "UNLOCK_PROGRESS "
ERROR_PREFIXES = ("ERROR:", "SCRIPT ERROR:", "SHADER ERROR:", "FAIL:")


def utc_time(value):
    if not isinstance(value, str) or TIMESTAMP.fullmatch(value) is None:
        raise ValueError("时间须带秒和时区，例如 2026-11-24T19:30:00+08:00")
    if value.endswith("Z"):
        value = value[:-1] + "+00:00"
    return datetime.fromisoformat(value).astimezone(timezone.utc)


def playtime(sessions):
    if not isinstance(sessions, list) or not sessions:
        raise ValueError("试玩记录须是包含至少一个时段的数组")
    versions = []
    active = timedelta()
    idle = timedelta()
    last_end = None
    for index, session in enumerate(sessions, 1):
        if not isinstance(session, dict):
            raise ValueError(f"第 {index} 个试玩时段无效")
        version = session.get("version")
        away = session.get("away", [])
        if not isinstance(version, str) or VERSION.fullmatch(version) is None or not isinstance(away, list):
            raise ValueError(f"第 {index} 个时段须填写版本和离席时段数组")
        start, end = utc_time(session.get("start")), utc_time(session.get("end"))
        if start >= end or (last_end is not None and start < last_end):
            raise ValueError(f"第 {index} 个试玩时段倒序、时长为零或与上一段重叠")
        cutoff = start
        skipped = timedelta()
        for interval in away:
            if not isinstance(interval, list) or len(interval) != 2:
                raise ValueError("离席时段须填写[开始时间, 结束时间]")
            leave, back = map(utc_time, interval)
            if not cutoff <= leave < back <= end:
                raise ValueError(f"第 {index} 个时段内的离席记录倒序、重叠或超出本次试玩")
            cutoff = back
            skipped += back - leave
        active += end - start - skipped
        idle += skipped
        last_end = end
        versions.append(version)
    return int(active.total_seconds()), int(idle.total_seconds()), versions, last_end


def read_snapshot(log, version):
    lines = log.splitlines()
    if any(line.startswith(ERROR_PREFIXES) for line in lines):
        raise ValueError("解锁日志包含失败或引擎错误")
    reports = [line[len(REPORT_PREFIX):] for line in lines if line.startswith(REPORT_PREFIX)]
    if len(reports) != 1:
        raise ValueError("解锁日志须包含唯一一条 UNLOCK_PROGRESS 报告")
    report = json.loads(reports[0])
    if not isinstance(report, dict) or report.get("schema") != 1 or report.get("game_version") != version:
        raise ValueError("解锁报告的格式或版本与对应试玩时段不符")
    tracks = report.get("tracks")
    if not isinstance(tracks, dict) or tracks.keys() != TRACK_TOTALS.keys():
        raise ValueError("解锁报告须包含全部验收项目")
    complete = True
    for key, expected_total in TRACK_TOTALS.items():
        row = tracks[key]
        if not isinstance(row, dict):
            raise ValueError(f"解锁分项无效：{key}")
        done, total = row.get("unlocked"), row.get("total")
        if type(total) is not int or total != expected_total:
            raise ValueError(f"解锁分项 {key} 的总数不符：应为 {expected_total}")
        if type(done) is not int or not 0 <= done <= total:
            raise ValueError(f"解锁分项 {key} 的已解锁数无效")
        complete = complete and done == total
    if report.get("all_unlocked") is not complete:
        raise ValueError("分项与全解锁状态不一致")
    return report


def verify_new_profile(report):
    if report.get("snapshot_kind") != "new_profile" or report.get("recovered_from_backup") is not False:
        raise ValueError("开局须使用 --expect-new 生成未创建存档的报告")
    counts = {key: row["unlocked"] for key, row in report["tracks"].items()}
    if any(done != INITIAL_UNLOCKS.get(key, 0) for key, done in counts.items()):
        raise ValueError("开局报告已有推进进度，不是新档")
    wallet = report.get("purchase_gap", {})
    if (report.get("recorded_combat_seconds", -1) is not None or not isinstance(wallet, dict)
            or any(type(wallet.get(key)) is not int or wallet[key] != 0
                   for key in ("stardust_balance", "claimable_stardust"))):
        raise ValueError("开局报告已有战斗或粉尘进度，不是新档")


def summarize(sessions, snapshot=None, baseline=None):
    active, idle, versions, end = playtime(sessions)
    if baseline is not None:
        verify_new_profile(read_snapshot(baseline, versions[0]))
    final = None if snapshot is None else read_snapshot(snapshot, versions[-1])
    if final is not None and final.get("snapshot_kind") == "new_profile":
        raise ValueError("结束报告必须读取实际档案，不能使用 --expect-new")
    complete = None if final is None else final["all_unlocked"]
    ready = baseline is not None and complete
    if ready:
        seconds = final.get("recorded_combat_seconds")
        if type(seconds) not in (int, float) or not 0 < seconds <= active + 1:
            raise ValueError("结束档案的累计战斗时间缺失、无效或超过有效试玩时长")
    return {"source": "manual_session_log", "sessions": len(sessions), "versions": list(dict.fromkeys(versions)),
            "last_end_utc": end.isoformat(), "active_seconds": active, "excluded_idle_seconds": idle,
            "baseline_fresh": True if baseline is not None else None, "snapshot_all_unlocked": complete,
            "within_40_60_hours": 40 * 3600 <= active <= 60 * 3600 if ready else None}


def main():
    parser = argparse.ArgumentParser(description="只读汇总人工试玩时长，不使用战斗时钟或启动游戏。")
    parser.add_argument("sessions", type=Path, help="试玩时段 JSON 文件")
    parser.add_argument("--baseline-log", type=Path, help="第一次试玩前以 --expect-new 生成的开局报告")
    parser.add_argument("--snapshot-log", type=Path, help="最后一个时段结束时的无界面解锁报告")
    args = parser.parse_args()
    try:
        sessions = json.loads(args.sessions.read_text(encoding="utf-8-sig"))
        snapshot = args.snapshot_log.read_text(encoding="utf-8-sig") if args.snapshot_log else None
        baseline = args.baseline_log.read_text(encoding="utf-8-sig") if args.baseline_log else None
        print(json.dumps(summarize(sessions, snapshot, baseline), ensure_ascii=False, indent=2))
    except (OSError, ValueError) as error:
        parser.exit(2, f"无法汇总：{error}\n")


if __name__ == "__main__":
    main()
