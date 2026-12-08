import json
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from summarize_balance_playtest import CHECKPOINTS, DAMAGE_CHECKPOINTS, MATRIX, collect


def pacing_window(**overrides):
    row = {
        "from_seconds": 0, "through_seconds": 59.98, "launch_probe": False, "samples": 59,
        "p50_ms": 16.2, "p95_ms": 19.0, "p99_ms": 21.0, "max_ms": 21.0,
        "over_budget": 4, "longest_over_budget_streak": 2, "peak_enemies": 35, "peak_projectiles": 12,
        "crossing_samples": 2, "crossing_over_budget": 1, "crossing_p95_ms": 20.0, "crossing_max_ms": 20.0,
    }
    return {**row, **overrides}


def snapshot(seconds):
    return {"seconds": seconds, "hp": 64, "level": 12, "kills": 384, "bosses": 1,
            "gold_total": 350, "last_hit": "thunder", "weapons": {"arcane": 5}, "evolved_weapons": []}


def damage_window(edge, **overrides):
    return {"from_seconds": edge - 60, "through_seconds": edge, "weapon_damage": 7231,
            "hazard_damage": 412, "other_damage": 0, **overrides}


class BalanceSummaryTests(unittest.TestCase):
    def setUp(self):
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)

    def case(self, biome, hero, start=None, end=None, pacing=None, checkpoints=None, suffix="", damage=None, dragon=()):
        header = {
            "schema": 4, "version": "0.2.96", "seed": "90221", "platform": "macOS",
            "os_version": "26.5.1", "cpu": "M5 Pro", "gpu": "M5 Pro", "window_px": [1920, 1080],
            "world_px": [480, 270], "vsync_mode": 1, "max_fps": 0, "input_label": "keyboard",
            "biome": biome, "hero": hero, "launch_probe": False,
        }
        header.update(start or {})
        report = {**snapshot(600.02), "reason": "closed", "observed_seconds": 601}
        report.update(end or {})
        windows = pacing if pacing is not None else [pacing_window()]
        if checkpoints is None:
            checkpoints = [snapshot(second) for second in CHECKPOINTS
                           if second < report["observed_seconds"]]
        entries = [("start", header)] + [("checkpoint", row) for row in checkpoints]
        measured = [damage_window(edge) for edge in DAMAGE_CHECKPOINTS if edge < report["observed_seconds"]]
        entries += [("damage_window", row) for row in (measured if damage is None else damage)]
        entries += [("dragon_window", row) for row in dragon]
        entries += [("frame_pacing", window) for window in windows] + [("end", report)]
        path = self.root / f"{biome}-{hero}{suffix}.log"
        path.write_text("\n".join("PLAYTEST " + json.dumps({"event": event, "metrics": data}) for event, data in entries), encoding="utf-8-sig")
        return path

    def summary(self, *paths):
        return collect(paths, "0.2.96", "90221")

    def test_complete_matrix_allows_verified_early_loss(self):
        paths = [self.case(b, h) for b, heroes in MATRIX.items() for h in heroes if (b, h) != ("woods", "aisha")]
        paths.append(self.case("woods", "aisha", end={"reason": "settled", "seconds": 535, "observed_seconds": 535,
                                                     "status": "loss", "persisted": True, "dust_total": 42}))
        result = self.summary(*paths)
        self.assertTrue(result["matrix_ready_for_review"])
        self.assertEqual(result["cases"]["woods/aisha"]["outcome"], "loss")
        self.assertEqual(result["cases"]["woods/aisha"]["dust_total"], 42)
        self.assertIsNone(result["cases"]["woods/maud"]["dust_total"])
        self.assertEqual(result["cases"]["woods/maud"]["crossing_samples"], 2)

    def test_device_mismatch_and_duplicates_are_reported(self):
        result = self.summary(self.case("king", "maud"), self.case("king", "roland", start={"input_label": "pad"}), self.case("king", "maud", suffix="-retry"))
        self.assertFalse(result["matrix_ready_for_review"])
        self.assertEqual(len(result["issues"]), 2)
        self.assertIn("input_label", " ".join(result["issues"]))
        self.assertIn("woods/maud", result["missing"])

    def test_rejects_probe_early_exit_and_invalid_save(self):
        for kwargs in (
            {"start": {"launch_probe": True}},
            {"end": {"observed_seconds": 599}}, {"start": {"version": "0.2.95"}},
            {"start": {"input_label": ""}}, {"start": {"schema": 3}},
            {"end": {"reason": "settled", "status": "loss", "persisted": False}},
        ):
            with self.subTest(kwargs=kwargs):
                result = self.summary(self.case("woods", "maud", **kwargs))
                self.assertEqual(len(result["issues"]), 1)
                self.assertEqual(result["cases"], {})

    def test_rejects_runtime_errors_even_with_complete_measurements(self):
        for error in ("ERROR:", "SCRIPT ERROR:", "SHADER ERROR:", "FAIL:"):
            with self.subTest(error=error):
                path = self.case("woods", "maud")
                with path.open("a", encoding="utf-8") as log:
                    log.write(f"\n{error} shutdown after end record\n")
                result = self.summary(path)
                self.assertEqual(result["cases"], {})
                self.assertIn(error, " ".join(result["issues"]))

    def test_allows_nonfatal_warnings_without_hiding_performance_samples(self):
        path = self.case("woods", "maud")
        with path.open("a", encoding="utf-8") as log:
            log.write("\nWARNING: attempt recovered before saving\n")
        self.assertEqual(self.summary(path)["cases"]["woods/maud"]["frame_samples"], 59)

    def test_rejects_wrong_fixed_world_buffer_even_if_both_roles_match(self):
        paths = [self.case("woods", hero, start={"world_px": [960, 540]}) for hero in MATRIX["woods"]]
        result = self.summary(*paths)
        self.assertEqual(result["cases"], {})
        self.assertEqual(len(result["issues"]), 2)
        self.assertIn("480", " ".join(result["issues"]))

    def test_dust_requires_a_verified_settlement(self):
        settlement = {"reason": "settled", "status": "loss", "persisted": True}
        for end in (settlement, {**settlement, "dust_total": True}, {**settlement, "dust_total": -1},
                    {"dust_total": 42}):
            with self.subTest(end=end):
                result = self.summary(self.case("woods", "maud", end=end))
                self.assertIn("粉尘收入", " ".join(result["issues"]))
                self.assertFalse(result["cases"])
        result = self.summary(self.case("woods", "maud", end={**settlement, "dust_total": 0}))
        self.assertEqual(result["cases"]["woods/maud"]["dust_total"], 0)

    def test_dust_breakdown_matches_the_verified_total_when_present(self):
        fields = {"base": 101, "boss": 50, "victory": 100, "final_clear": 300, "abyss": 0}
        end = {"reason": "settled", "status": "win", "persisted": True, "dust_total": 551, "dust_breakdown": fields}
        case = self.summary(self.case("woods", "maud", end=end))
        self.assertEqual(case["cases"]["woods/maud"]["dust_breakdown"], fields)
        for override in ({"dust_total": 550}, {"dust_breakdown": {"base": 551}},
                         {"dust_breakdown": {**fields, "abyss": True}}, {"dust_breakdown": None},
                         {"reason": "closed"}):
            with self.subTest(override=override):
                result = self.summary(self.case("woods", "maud", end={**end, **override}))
                self.assertEqual(result["cases"], {})
                self.assertIn("粉尘", " ".join(result["issues"]))

    def test_coverage_separates_terminal_dps_settlements_and_interruptions(self):
        result = self.summary(
            self.case("woods", "maud", end={"reason": "settled", "status": "win", "persisted": True,
                                          "dust_total": 700, "observed_seconds": 1234, "seconds": 1234}),
            self.case("woods", "aisha", end={"reason": "settled", "status": "loss", "persisted": True,
                                           "dust_total": 8, "observed_seconds": 55, "seconds": 55},
                      pacing=[pacing_window(through_seconds=55.0)]),
            self.case("king", "maud"))
        self.assertFalse(result["issues"])
        coverage = result["coverage"]
        self.assertEqual(coverage["damage_windows"], {
            "60": ["king/maud", "woods/maud"], "600": ["king/maud", "woods/maud"], "1200": ["woods/maud"]})
        self.assertEqual(coverage["settlements"], {"win": ["woods/maud"], "loss": ["woods/aisha"]})
        self.assertEqual(coverage["without_settlement"], ["king/maud"])

    def test_dragon_window_deals_only_observed_damage_and_keeps_legacy_logs(self):
        flag = {"dragon_window_enabled": True}
        row = {"from_seconds": 900, "through_seconds": 1200, "weapon_damage": 2000,
               "hazard_damage": 2800, "other_damage": 0, "dragon_max_hp": 5000,
               "dragon_remaining_hp": 200, "nearby_ordinary_at_final": 13}
        end = {"observed_seconds": 1234, "seconds": 1234}
        result = self.summary(self.case("woods", "maud", start=flag, end=end, dragon=[row]),
                              self.case("woods", "aisha", end=end),
                              self.case("king", "maud", start=flag))
        self.assertFalse(result["issues"])
        self.assertEqual(result["coverage"]["dragon_windows"], ["woods/maud"])
        self.assertEqual(result["cases"]["woods/maud"]["dragon_window"], row)
        self.assertIsNone(result["cases"]["woods/aisha"]["dragon_window"])
        self.assertIsNone(result["cases"]["king/maud"]["dragon_window"])

        for options in ({"dragon": []}, {"dragon": [row, row]},
                        {"dragon": [{**row, "dragon_remaining_hp": 0}]},
                        {"dragon": [{**row, "nearby_ordinary_at_final": True}]},
                        {"dragon": [row], "start": {}}, {"dragon": [row], "end": {}}):
            with self.subTest(options=options):
                kwargs = {"start": flag, "end": end, **options}
                rejected = self.summary(self.case("woods", "maud", **kwargs))
                self.assertFalse(rejected["cases"])
                self.assertIn("巨龙", " ".join(rejected["issues"]))

    def test_economy_splits_verified_win_and_loss_without_counting_interruptions(self):
        settled = {"reason": "settled", "persisted": True}
        result = self.summary(
            self.case("woods", "maud", end={**settled, "status": "win", "gold_total": 1500, "dust_total": 700}),
            self.case("woods", "aisha", end={**settled, "status": "loss", "gold_total": 800, "dust_total": 150}),
            self.case("king", "roland", end={**settled, "status": "loss", "gold_total": 1201, "dust_total": 400}),
            self.case("wastes", "maud", end={"gold_total": 2000}),
            self.case("frost", "maud", end={**settled, "persisted": False, "status": "win", "dust_total": 200}),
        )
        self.assertEqual(result["economy_by_outcome"], {
            "win": {
                "gold_total": {"samples": 1, "min": 1500, "median": 1500, "max": 1500,
                               "reference": [800, 1500], "within_reference": 1},
                "dust_total": {"samples": 1, "min": 700, "median": 700, "max": 700,
                               "reference": None, "within_reference": None},
            },
            "loss": {
                "gold_total": {"samples": 2, "min": 800, "median": 1000.5, "max": 1201,
                               "reference": [800, 1500], "within_reference": 2},
                "dust_total": {"samples": 2, "min": 150, "median": 275.0, "max": 400,
                               "reference": None, "within_reference": None},
            },
        })
        self.assertEqual(len(result["issues"]), 1)

    def test_dust_sources_count_only_cases_with_verified_breakdowns(self):
        settled = {"reason": "settled", "persisted": True}
        fields = {"base": 500, "boss": 150, "victory": 100, "final_clear": 300, "abyss": 0}
        result = self.summary(
            self.case("woods", "maud", end={**settled, "status": "win", "dust_total": 1050, "dust_breakdown": fields}),
            self.case("woods", "aisha", end={**settled, "status": "win", "dust_total": 1045}),
            self.case("frost", "maud", end={**settled, "status": "loss", "dust_total": 700}),
            self.case("king", "maud"),
        )
        sources = result["dust_sources_by_outcome"]
        self.assertEqual((sources["win"]["settlements"], sources["win"]["with_breakdown"]), (2, 1))
        self.assertEqual(sources["win"]["components"]["final_clear"], {"samples": 1, "min": 300, "median": 300, "max": 300})
        self.assertEqual(sources["win"]["components"]["abyss"]["median"], 0)
        self.assertEqual(sources["loss"]["components"]["base"], {"samples": 0, "min": None, "median": None, "max": None})

    def test_standard_victory_reference_includes_both_observed_endpoints(self):
        settled = {"reason": "settled", "status": "win", "persisted": True, "optional_boss_defeated": False}
        result = self.summary(
            self.case("woods", "maud", end={**settled, "dust_total": 1077}),
            self.case("woods", "aisha", end={**settled, "dust_total": 1078}),
            self.case("frost", "maud", end={**settled, "dust_total": 1190}),
            self.case("frost", "veyl", end={**settled, "dust_total": 1191}),
        )
        self.assertEqual(result["standard_victory_dust"]["without_optional_boss"], {
            "samples": 4, "min": 1077, "median": 1134.0, "max": 1191,
            "reference": [1078, 1190], "within_reference": 2,
        })

    def test_optional_boss_and_legacy_victories_do_not_use_the_ordinary_dust_reference(self):
        won = {"reason": "settled", "status": "win", "persisted": True}
        result = self.summary(
            self.case("woods", "maud", end={**won, "dust_total": 1295, "optional_boss_defeated": True}),
            self.case("woods", "aisha", end={**won, "dust_total": 1149, "optional_boss_defeated": False}),
            self.case("frost", "maud", end={**won, "dust_total": 1122}),
            self.case("frost", "veyl", end={**won, "status": "loss", "dust_total": 614, "optional_boss_defeated": True}),
        )
        self.assertFalse(result["issues"])
        groups = result["standard_victory_dust"]
        self.assertEqual(groups["without_optional_boss"]["within_reference"], 1)
        for group, value in (("with_optional_boss", 1295), ("unknown", 1122)):
            self.assertEqual(groups[group], {"samples": 1, "min": value, "median": value, "max": value,
                                            "reference": None, "within_reference": None})
        self.assertEqual(result["economy_by_outcome"]["win"]["dust_total"]["samples"], 3)
        self.assertIsNone(result["cases"]["frost/maud"]["optional_boss_defeated"])

    def test_rejects_unverified_optional_boss_status(self):
        settled = {"reason": "settled", "status": "win", "persisted": True, "dust_total": 1149}
        for end in ({**settled, "optional_boss_defeated": "false"}, {**settled, "optional_boss_defeated": 0},
                    {**settled, "optional_boss_defeated": None}, {"optional_boss_defeated": False}):
            with self.subTest(end=end):
                result = self.summary(self.case("woods", "maud", end=end))
                self.assertFalse(result["cases"])
                self.assertIn("隐藏首领", " ".join(result["issues"]))

    def test_economy_marks_empty_groups_as_unmeasured(self):
        result = self.summary(self.case("woods", "maud"))
        for group in result["economy_by_outcome"].values():
            for summary in group.values():
                self.assertEqual(summary["samples"], 0)
                self.assertEqual(summary["within_reference"], 0 if summary["reference"] is not None else None)
                self.assertIsNone(summary["min"])
                self.assertIsNone(summary["median"])
                self.assertIsNone(summary["max"])

    def test_summarizes_effective_dps_without_filling_unreached_windows(self):
        result = self.summary(self.case("woods", "maud", damage=[damage_window(60, weapon_damage=0), damage_window(600)]))
        self.assertFalse(result["issues"])
        windows = result["cases"]["woods/maud"]["damage_windows"]
        self.assertEqual(list(windows), ["60", "600"])
        self.assertEqual(windows["60"]["weapon_dps"], 0.0)
        self.assertEqual(windows["600"]["weapon_dps"], 120.52)
        self.assertEqual(windows["600"]["hazard_dps"], 6.87)
        self.assertEqual(windows["600"]["total_dps"], 127.38)

    def test_damage_references_separate_sources_and_filter_by_observed_loadout(self):
        full = {"arcane": 8, "ice": 8, "fire": 8, "curse": 8, "water": 8, "holy": 8}
        snapshots = [snapshot(second) for second in CHECKPOINTS]
        snapshots[3].update(weapons=full)
        snapshots[5].update(weapons={"arcane": 8}, evolved_weapons=["arcane"])
        settled = {"seconds": 1234, "observed_seconds": 1234, "reason": "settled", "status": "win",
                   "persisted": True, "dust_total": 700}
        result = self.summary(
            self.case("woods", "maud", end=settled, checkpoints=snapshots, damage=[
                damage_window(60, weapon_damage=899, hazard_damage=6000),
                damage_window(600, weapon_damage=12000),
                damage_window(1200, weapon_damage=36000, hazard_damage=12000),
            ]),
            self.case("king", "maud", end={"seconds": 600, "observed_seconds": 600}, damage=[
                damage_window(60, weapon_damage=900, hazard_damage=0),
                damage_window(600, weapon_damage=24000),
            ]),
            self.case("frost", "maud", end={**settled, "status": "loss"}, damage=[
                damage_window(60, weapon_damage=899, hazard_damage=0),
                damage_window(600, weapon_damage=11999, hazard_damage=6000),
                damage_window(1200, weapon_damage=47999, hazard_damage=0),
            ]),
        )
        self.assertFalse(result["issues"])
        one, ten, twenty = (result["damage_vs_reference"][str(edge)] for edge in DAMAGE_CHECKPOINTS)
        self.assertEqual((one["metric"], one["reference"], one["samples"], one["at_or_above_reference"]),
                         ("weapon_dps", 15, 3, 1))
        self.assertEqual(ten["at_or_above_reference"], 2)
        self.assertEqual(ten["configuration"], {
            "condition": "six_maxed_weapons", "observed_loadout": 2,
            "samples": 1, "min": 200.0, "median": 200.0, "max": 200.0, "at_or_above_reference": 1,
        })
        self.assertEqual((twenty["metric"], twenty["reference"], twenty["samples"], twenty["at_or_above_reference"]),
                         ("total_dps", 800, 2, 1))
        self.assertEqual(twenty["configuration"]["samples"], 1)

    def test_damage_reference_does_not_turn_missing_windows_into_zero_dps(self):
        result = self.summary(self.case("woods", "maud"))
        terminal = result["damage_vs_reference"]["1200"]
        self.assertEqual(terminal["samples"], 0)
        self.assertIsNone(terminal["median"])
        self.assertEqual(terminal["configuration"]["observed_loadout"], 0)

    def test_rejects_incomplete_duplicate_or_invalid_damage_windows(self):
        for rows in (
            [damage_window(60)], [damage_window(60), damage_window(60)],
            [damage_window(60), damage_window(600, from_seconds=539)],
            [damage_window(60), damage_window(600, weapon_damage=True)],
            [damage_window(60), damage_window(600, hazard_damage=-1)],
            [damage_window(60), damage_window(600, other_damage=2**31)],
        ):
            with self.subTest(rows=rows):
                result = self.summary(self.case("woods", "maud", damage=rows))
                self.assertIn("有效伤害窗口", " ".join(result["issues"]))
                self.assertFalse(result["cases"])

    def test_rejects_duplicate_pacing_windows_and_incomplete_file(self):
        row = pacing_window(from_seconds=60, through_seconds=119.9)
        self.assertTrue(self.summary(self.case("woods", "maud", pacing=[row, row]))["issues"])
        path = self.root / "truncated.log"
        path.write_text('PLAYTEST {"event":"start","metrics":{}}', encoding="utf-8")
        self.assertTrue(self.summary(path)["issues"])

    def test_disallows_mixed_window_sizes_and_distinguishes_older_logs(self):
        for flag in (True, "false", None):
            with self.subTest(flag=flag):
                result = self.summary(self.case("woods", "maud", end={"window_resized": flag}))
                self.assertIn("窗口尺寸", " ".join(result["issues"]))
                self.assertFalse(result["cases"])
        for end, expected in (({}, None), ({"window_resized": False}, False)):
            with self.subTest(end=end):
                result = self.summary(self.case("woods", "maud", end=end))
                self.assertFalse(result["issues"])
                self.assertIs(result["cases"]["woods/maud"]["window_resized"], expected)

    def test_preserves_milestones_frame_windows_and_slow_runs(self):
        end_window = pacing_window(from_seconds=600, through_seconds=600.85, samples=12, over_budget=3,
                                   longest_over_budget_streak=3, crossing_samples=0, crossing_over_budget=0,
                                   crossing_p95_ms=None, crossing_max_ms=None)
        late = {**snapshot(600.02), "weapons": {"arcane": 8, "fire": 8, "ice": 4}, "evolved_weapons": ["arcane"]}
        result = self.summary(self.case("woods", "maud", pacing=[pacing_window(), end_window],
                                        checkpoints=[snapshot(60.01), snapshot(300.02), snapshot(480.01), late]))
        self.assertFalse(result["issues"])
        report = result["cases"]["woods/maud"]
        self.assertEqual(report["checkpoint_snapshots"]["60"]["weapons"], {"arcane": 5})
        self.assertEqual(report["checkpoint_snapshots"]["480"]["level"], 12)
        self.assertEqual(report["checkpoint_snapshots"]["600"]["weapon_slots"], 3)
        self.assertEqual(report["checkpoint_snapshots"]["600"]["maxed_weapons"], 2)
        self.assertEqual(report["checkpoint_snapshots"]["600"]["evolved_weapons"], ["arcane"])
        self.assertEqual(report["final_snapshot"]["gold_total"], 350)
        self.assertEqual(report["frame_windows"][0]["p95_ms"], 19.0)
        self.assertIsNone(report["frame_windows"][1]["crossing_p95_ms"])
        self.assertEqual((report["frame_samples"], report["frames_over_budget"], report["longest_over_budget_streak"]), (71, 7, 3))

    def test_rejects_incomplete_or_inconsistent_frame_metrics(self):
        for overrides in (
            {"p95_ms": None}, {"p50_ms": float("nan")}, {"p99_ms": 17.0},
            {"crossing_p95_ms": 22.0}, {"crossing_samples": 0, "crossing_over_budget": 0},
            {"over_budget": 0}, {"longest_over_budget_streak": 5}, {"peak_projectiles": True},
            {"from_seconds": 61, "through_seconds": 88.0},
            {"from_seconds": 600, "through_seconds": 601.02},
        ):
            with self.subTest(overrides=overrides):
                result = self.summary(self.case("woods", "maud", pacing=[pacing_window(**overrides)]))
                self.assertEqual(len(result["issues"]), 1)
                self.assertFalse(result["cases"])

    def test_rejects_missing_duplicate_and_malformed_growth_checkpoints(self):
        for rows in ([snapshot(300), snapshot(480), snapshot(600)],
                     [snapshot(60), snapshot(300), snapshot(300), snapshot(600)],
                     [snapshot(60), snapshot(300), {**snapshot(480), "weapons": []}, snapshot(600)],
                     [snapshot(60), snapshot(300), {**snapshot(480), "weapons": {"arcane": 9}}, snapshot(600)],
                     [snapshot(60), snapshot(300), {**snapshot(480), "evolved_weapons": ["arcane"]}, snapshot(600)]):
            with self.subTest(rows=rows):
                result = self.summary(self.case("woods", "maud", checkpoints=rows))
                self.assertIn("成长", " ".join(result["issues"]))
                self.assertFalse(result["cases"])
