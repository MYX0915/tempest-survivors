import json
import unittest
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from summarize_unlock_time import summarize


def session(start="2026-11-21T00:00:00Z", end="2026-11-22T16:00:00Z", away=None, version="0.2.218"):
    return {"version": version, "start": start, "end": end, "away": [] if away is None else away}


def report(complete=True, version="0.2.218", fresh=False, combat=357):
    counts = {key: {"unlocked": total, "total": total} for key, total in {
        "maps": 4, "permanent_ranks": 43, "characters": 7, "weather_masteries": 8,
        "boss_codex": 7, "weapon_evolutions": 8, "achievements": 120, "extra_skins": 6, "true_ending": 1,
    }.items()}
    if fresh:
        for key, row in counts.items():
            row["unlocked"] = int(key in ("maps", "characters"))
    elif not complete:
        counts["achievements"] = {"unlocked": 118, "total": 120}
    data = {"schema": 1, "game_version": version, "tracks": counts, "all_unlocked": complete and not fresh,
            "recorded_combat_seconds": combat}
    if fresh:
        data.update(snapshot_kind="new_profile", recovered_from_backup=False, recorded_combat_seconds=None,
                    purchase_gap={"stardust_balance": 0, "claimable_stardust": 0})
    return "Godot Engine\nUNLOCK_PROGRESS " + json.dumps(data)


class UnlockTimeTests(unittest.TestCase):
    def test_subtracts_only_idle_with_offsets_and_ignores_gaps(self):
        rows = [
            session("2026-11-21T11:00:00+08:00", "2026-11-21T15:00:00+08:00",
                    [["2026-11-21T04:00:00Z", "2026-11-21T05:00:00Z"]]),
            session("2026-11-22T03:00:00Z", "2026-11-22T04:00:00Z"),
        ]
        result = summarize(rows)
        self.assertEqual(result["active_seconds"], 4 * 3600)
        self.assertEqual(result["excluded_idle_seconds"], 3600)
        self.assertIsNone(result["within_40_60_hours"])

    def test_inclusive_playtime_range_only_when_all_tracks_are_complete(self):
        for end, expected in [("2026-11-22T15:59:59Z", False), ("2026-11-22T16:00:00Z", True),
                              ("2026-11-23T12:00:00Z", True), ("2026-11-23T12:00:01Z", False)]:
            with self.subTest(end=end):
                result = summarize([session(end=end)], report(), report(fresh=True))
                self.assertIs(result["within_40_60_hours"], expected)
        result = summarize([session()], report(complete=False), report(fresh=True))
        self.assertIs(result["snapshot_all_unlocked"], False)
        self.assertIsNone(result["within_40_60_hours"])

    def test_completed_save_alone_cannot_establish_fresh_playtime(self):
        result = summarize([session()], report())
        self.assertIs(result["snapshot_all_unlocked"], True)
        self.assertIsNone(result["baseline_fresh"])
        self.assertIsNone(result["within_40_60_hours"])

    def test_rejects_a_reused_or_recovered_save_as_baseline(self):
        fresh = report(fresh=True)
        for invalid in [report(), report(complete=False),
                        fresh.replace('"stardust_balance": 0', '"stardust_balance": 1'),
                        fresh.replace('"recovered_from_backup": false', '"recovered_from_backup": true')]:
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                summarize([session()], report(), invalid)
        with self.assertRaisesRegex(ValueError, "结束报告"):
            summarize([session()], fresh, fresh)

    def test_checks_start_and_end_versions_independently(self):
        rows = [session(), session("2026-11-22T17:00:00Z", "2026-11-22T18:00:00Z", version="0.2.299")]
        result = summarize(rows, report(version="0.2.299"), report(fresh=True))
        self.assertIs(result["baseline_fresh"], True)
        self.assertIs(result["within_40_60_hours"], True)
        with self.assertRaisesRegex(ValueError, "版本"):
            summarize(rows, report(version="0.2.299"), report(fresh=True, version="0.2.299"))

    def test_rejects_missing_or_impossible_combat_time(self):
        for seconds in (144001.01, 0, None, True, float("inf"), float("nan")):
            with self.subTest(seconds=seconds), self.assertRaisesRegex(ValueError, "累计战斗时间"):
                summarize([session()], report(combat=seconds), report(fresh=True))
        # Timestamps are recorded to the second, but the in-game clock has fractions.
        self.assertIs(summarize([session()], report(combat=144001), report(fresh=True))["within_40_60_hours"], True)

    def test_rejects_overlap_and_outside_idle(self):
        for invalid in [[session(), session()],
                        [session(away=[["2026-11-20T02:00:00Z", "2026-11-21T01:00:00Z"]])],
                        [session(away=[["2026-11-21T01:00:00Z", "2026-11-21T02:00:00Z"],
                                       ["2026-11-21T01:30:00Z", "2026-11-21T02:30:00Z"]])],
                        [session(start="2026-11-21T00:00:00")],
                        [session(start="2026-11-21T00:00:00+00:99")]]:
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                summarize(invalid)

    def test_requires_a_unique_same_version_report_and_consistent_counts(self):
        report_text = report()
        for invalid in [report(version="0.2.217"), report_text + "\n" + report_text, "ERROR: failed\n" + report_text,
                        report(complete=False).replace('"all_unlocked": false', '"all_unlocked": true')]:
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                summarize([session()], invalid)

    def test_cannot_report_all_unlocked_against_a_shorter_catalog(self):
        prefix, payload = report().split("UNLOCK_PROGRESS ")
        for track in sorted(json.loads(payload)["tracks"].keys() - {"true_ending"}):
            altered = json.loads(payload)
            altered["tracks"][track] = {"unlocked": 1, "total": 1}
            with self.subTest(track=track), self.assertRaisesRegex(ValueError, track):
                summarize([session()], prefix + "UNLOCK_PROGRESS " + json.dumps(altered))
