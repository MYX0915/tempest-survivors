import csv
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from tools.replay_matrix import POLICIES, RESULT_FIELDS, ROOT, WEAPON_IDS, check_daily_result, check_replay_identity, daily_seed_and_biome, main, parse_result, require_settled_rows, run_case


class ReplayResultTests(unittest.TestCase):
    def header(self, command):
        options = dict(arg[2:].split("=", 1) for arg in command[command.index("--") + 1:])
        return ("REPLAY biome={biome} seed={seed} seconds={seconds} policy={policy} upgrade_path={upgrade-path}\n"
                .format(**{"upgrade-path": "default", **options}))

    def sample(self, status, hp):
        fields = dict.fromkeys(RESULT_FIELDS, "0")
        fields.update(status=status, hp=str(hp), persisted="true")
        return "RESULT " + " ".join(f"{key}={value}" for key, value in fields.items())

    def test_zero_hp_victory_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "生命归零"):
            parse_result(self.sample("win", 0))

    def test_zero_hp_loss_and_live_win_remain_valid(self):
        self.assertEqual(parse_result(self.sample("loss", 0))["status"], "loss")
        self.assertEqual(parse_result(self.sample("win", 1))["status"], "win")

    def test_victory_requires_final_boss_defeat(self):
        for remaining in (-1, 6479):
            with self.subTest(remaining=remaining), self.assertRaisesRegex(ValueError, "最终首领"):
                parse_result(self.sample("win", 15).replace("final_hp=0", f"final_hp={remaining}"))

    def test_horizon_is_not_a_settlement(self):
        log = self.sample("horizon", 85).replace("persisted=true", "persisted=false")
        row = parse_result(log)
        self.assertEqual(row["status"], "horizon")
        with self.assertRaisesRegex(ValueError, "模拟时限.*frost-90221"):
            require_settled_rows([{**row, "biome": "frost", "seed": 90221}])

    def test_xp_trace_checks_checkpoints_and_inventory(self):
        header = "REPLAY_OPTION xp_trace=on\nSAMPLE seconds=60 weapon_dps=0.00\n"
        first = "XP_TRACE point=60 dropped=50 picked=20 credited=20 visible=15 cached=15 near=8 blocked=2\n"
        end = "XP_TRACE point=end dropped=60 picked=35 credited=40 visible=10 cached=15 near=0 blocked=0\n"
        result = self.sample("loss", 0) + " xp=40"
        row = parse_result(header + first + end + result)
        self.assertEqual(row["xp_cached_60s"], 15)
        self.assertEqual(row["xp_picked_end"], 35)
        self.assertEqual(row["xp_picked_600s"], "")
        for invalid in ("", first + first, first.replace("cached=15", "cached=14"),
                        first.replace("blocked=2", "blocked=9"), first.replace("credited=20", "credited=41")):
            with self.subTest(snapshot=invalid), self.assertRaisesRegex(ValueError, "经验"):
                parse_result(header + invalid + end + result)
        regressed = end.replace("picked=35", "picked=10").replace("cached=15", "cached=40").replace("credited=40", "credited=15")
        with self.assertRaisesRegex(ValueError, "累计"):
            parse_result(header + first + regressed + result)
        with self.assertRaisesRegex(ValueError, "结算"):
            parse_result(header + first + end + result.replace("xp=40", "xp=41"))

    def test_completed_zero_damage_is_distinct_from_unreached_checkpoint(self):
        log = ("SAMPLE seconds=60 weapon_dps=0.00 hazard_dps=0.00 other_dps=0.00 total_dps=0.00\n"
               "SAMPLE seconds=600 weapon_dps=1.02 hazard_dps=0.02 other_dps=0.02 total_dps=1.05\n"
               + self.sample("loss", 0))
        row = parse_result(log)
        self.assertEqual(row["weapon_dps_60s"], "0.00")
        self.assertEqual(row["total_dps_60s"], "0.00")
        self.assertEqual(row["total_dps_600s"], "1.05")
        self.assertEqual(row["total_dps_1200s"], "")

    def test_weapon_capacity_and_ranked_counts_are_separate(self):
        weapons = '{ &"arcane": 8, &"fire": 6, &"ice": 8, &"chain": 1, &"water": 8, &"bone": 5 }'
        result = self.sample("win", 1)
        row = parse_result(f"SAMPLE seconds=600 weapon_dps=201.00 weapons={weapons}\n" + result)
        self.assertEqual((row["weapon_slots_600s"], row["weapon_maxed_600s"], row["weapon_rank_total_600s"]),
                         (6, 3, 36))
        self.assertEqual(row["weapon_dps_600s"], "201.00")
        self.assertEqual(row["weapon_maxed_1200s"], "")
        self.assertEqual(parse_result("SAMPLE seconds=600\n" + result)["weapon_slots_600s"], "")

    def test_invalid_or_duplicate_loadout_evidence_is_not_summarized(self):
        result = self.sample("win", 1)
        for invalid in ('{ &"ice": 9 }', '{ &"unknown": 1 }', '{ &"ice": 1, &"ice": 2 }',
                        '{' + ','.join(f' &"{id}": 1' for id in WEAPON_IDS[:7]) + '}', '??'):
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError, "武器快照"):
                parse_result("SAMPLE seconds=600 weapons=" + invalid + "\n" + result)
        with self.assertRaisesRegex(ValueError, "重复快照"):
            parse_result("SAMPLE seconds=600 weapons={ &\"ice\": 1 }\n" * 2 + result)

    def test_target_trace_checks_time_and_actual_damage(self):
        header = "REPLAY_OPTION target_trace=on\n"
        sample = "SAMPLE seconds=600 weapon_dps=10.00 hazard_dps=5.00 other_dps=0.00 total_dps=15.00\n"
        window = ("TARGET_WINDOW from=540 through=600 open=42.5 covered=1.5 empty=16.0 "
                  "weapon_damage=600 hazard_damage=300 other_damage=0\n")
        result = self.sample("loss", 0)
        self.assertEqual(parse_result(header + sample + window + result)["target_empty_600s"], "16.0")
        self.assertEqual(parse_result(header + result)["target_open_600s"], "")
        for bad in ("", window + window, window.replace("42.5", "nan"), window.replace("16.0", "17.0"),
                    window.replace("hazard_damage=300", "hazard_damage=400")):
            with self.assertRaisesRegex(ValueError, "索敌"):
                parse_result(header + sample + bad + result)

    def test_weapon_trace_reconciles_all_weapon_damage(self):
        header = "REPLAY_OPTION target_trace=on\nREPLAY_OPTION weapon_trace=on\n"
        sample = "SAMPLE seconds=600 weapon_dps=0.50 hazard_dps=0.00 other_dps=0.00 total_dps=0.50\n"
        window = "TARGET_WINDOW from=540 through=600 open=60 covered=0 empty=0 weapon_damage=30 hazard_damage=0 other_damage=0\n"
        weapons = ("WEAPON_WINDOW id=arcane equipped=60 damage=30 hits=2\n"
                   + "".join(f"WEAPON_WINDOW id={id} equipped=0 damage=0 hits=0\n" for id in WEAPON_IDS[1:]))
        result = self.sample("loss", 0)
        self.assertEqual(parse_result(header + sample + window + weapons + result)["arcane_damage_600s"], "30")
        self.assertEqual(parse_result(header + result)["arcane_hits_600s"], "")
        for bad in (weapons.replace("damage=30", "damage=31"), weapons.replace("hits=2", "hits=0"),
                    weapons.replace("id=fire", "id=ice"), weapons.replace("equipped=60", "equipped=61")):
            with self.assertRaisesRegex(ValueError, "武器"):
                parse_result(header + sample + window + bad + result)

    def test_health_trace_checks_window_and_reconciles_effective_damage(self):
        header = "REPLAY_OPTION target_trace=on\nREPLAY_OPTION health_trace=on\n"
        sample = "SAMPLE seconds=600 weapon_dps=10.00 hazard_dps=5.00 other_dps=0.00 total_dps=15.00\n"
        target = "TARGET_WINDOW from=540 through=600 open=60 covered=0 empty=0 weapon_damage=600 hazard_damage=300 other_damage=0\n"
        health = "HEALTH_WINDOW from=540 through=600 opening=50 admitted=1000 restored=30 withdrawn=140 remaining=40 damage=900\n"
        result = self.sample("loss", 0)
        self.assertEqual(parse_result(header + sample + target + health + result)["health_admitted_600s"], 1000)
        self.assertEqual(parse_result(header + result)["health_admitted_600s"], "")
        for bad in ("", health * 2, health.replace("through=600", "through=660"),
                    health.replace("withdrawn=140", "withdrawn=141"),
                    health.replace("restored=30", "restored=-30").replace("admitted=1000", "admitted=1060"),
                    health.replace("admitted=1000", "admitted=1001").replace("damage=900", "damage=901")):
            with self.subTest(window=bad), self.assertRaisesRegex(ValueError, "生命"):
                parse_result(header + sample + target + bad + result)

    def test_terminal_health_trace_stands_alone_and_checks_dps(self):
        header = "REPLAY_OPTION health_trace=terminal\n"
        sample = "SAMPLE seconds=1200 total_dps=15.02\n"
        health = "HEALTH_WINDOW from=1140 through=1200 opening=51 admitted=1000 restored=30 withdrawn=140 remaining=40 damage=901\n"
        result = self.sample("loss", 0)
        self.assertEqual(parse_result(header + sample + health + result)["health_damage_1200s"], 901)
        self.assertEqual(parse_result(header + result)["health_damage_1200s"], "")
        for bad_sample, bad_health in ((sample, ""), ("", health), (sample, health * 2),
                                       (sample, health.replace("from=1140", "from=540")),
                                       (sample.replace("15.02", "15.00"), health),
                                       (sample, health.replace("admitted=1000", "admitted=999"))):
            with self.subTest(sample=bad_sample, window=bad_health), self.assertRaisesRegex(ValueError, "生命"):
                parse_result(header + bad_sample + bad_health + result)

    def test_terminal_target_and_weapon_traces_reconcile_damage(self):
        header = "REPLAY_OPTION target_trace=terminal\nREPLAY_OPTION weapon_trace=on\nREPLAY_OPTION health_trace=terminal\n"
        sample = "SAMPLE seconds=1200 weapon_dps=1.23 hazard_dps=0.28 other_dps=0.00 total_dps=1.52\n"
        window = "TARGET_WINDOW from=1140 through=1200 open=55.25 covered=4.75 empty=0 weapon_damage=74 hazard_damage=17 other_damage=0\n"
        weapons = ("WEAPON_WINDOW id=arcane equipped=60 damage=74 hits=6\n"
                   + "".join(f"WEAPON_WINDOW id={id} equipped=0 damage=0 hits=0\n" for id in WEAPON_IDS[1:]))
        health = "HEALTH_WINDOW from=1140 through=1200 opening=100 admitted=0 restored=0 withdrawn=0 remaining=9 damage=91\n"
        result = self.sample("loss", 0)
        row = parse_result(header + sample + window + weapons + health + result)
        self.assertEqual(row["target_open_1200s"], "55.25")
        self.assertEqual(row["arcane_damage_1200s"], "74")
        self.assertEqual(row["health_damage_1200s"], 91)
        self.assertEqual(parse_result(header + result)["target_open_1200s"], "")
        for bad in (window.replace("from=1140", "from=540"), window.replace("open=55.25", "open=54.25")):
            with self.assertRaisesRegex(ValueError, "索敌"):
                parse_result(header + sample + bad + weapons + health + result)
        with self.assertRaisesRegex(ValueError, "武器"):
            parse_result(header + sample + window + weapons.replace("damage=74", "damage=73") + health + result)

    def test_run_case_passes_only_selected_strategies(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            def replay(command, **kwargs):
                env = kwargs["env"]
                isolated = Path(env["HOME"])
                self.assertTrue(isolated.is_dir())
                self.assertEqual(env["APPDATA"], str(isolated))
                kwargs["stdout"].write(self.header(command) + "REPLAY_OPTION dragon_cues=dodge\n"
                                       "REPLAY_OPTION landmarks=seek\n" + self.sample("win", 15))
                return run.return_value

            run.side_effect = replay
            run.return_value.returncode = 0
            options = {"enemy-cues": "ignore", "dragon-cues": "dodge", "landmarks": "seek", "shadow-step": "dodge"}
            row = run_case("/engine", Path(folder), 1800, options, ("frost", 90221))
            self.assertEqual(row["status"], "win")
            self.assertFalse(Path(run.call_args.kwargs["env"]["HOME"]).exists())
            self.assertEqual(run.call_args.args[0][-7:], [
                "--biome=frost", "--seed=90221", "--policy=winter-dry", "--seconds=1800",
                "--dragon-cues=dodge", "--landmarks=seek", "--shadow-step=dodge",
            ])

    def test_daily_date_uses_the_game_seed_and_map(self):
        self.assertEqual(daily_seed_and_biome("2026-11-23"), ("frost", 25154962))
        self.assertEqual(daily_seed_and_biome("2026-11-19"), ("king", 145572431))
        for day in ("2026-02-29", "2026-2-01", "1969-01-01"):
            with self.subTest(day=day), self.assertRaises(ValueError):
                daily_seed_and_biome(day)

    def test_daily_case_uses_an_independent_profile_and_checks_the_record(self):
        day = "2026-11-23"
        biome, seed = daily_seed_and_biome(day)
        profile = '{"won":false,"seconds":57,"elapsed_cs":5731,"kills":0}'
        log = (f"REPLAY biome={biome} seed={seed} seconds=1800 policy=winter-dry upgrade_path=default\n"
               f"CAREER_DAILY day={day} map={biome} seed={seed} max_hp=100\n"
               f"CAREER_DAILY_ATTEMPT {profile}\nCAREER_DAILY_RECORD {profile}\n"
               + self.sample("loss", 0).replace("seconds=0 ", "seconds=57.32 "))
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            def replay(command, **kwargs):
                self.assertIn(f"--daily={day}", command)
                directory = Path(folder).resolve() / day
                self.assertIn(f"--career-dir={directory}", command)
                self.assertTrue(directory.is_dir())
                self.assertFalse(any(arg.startswith(("--biome=", "--seed=")) for arg in command))
                kwargs["stdout"].write(log)
                return run.return_value

            run.side_effect = replay
            run.return_value.returncode = 0
            row = run_case("/engine", Path(folder), 1800, {}, (biome, seed), day=day)
            self.assertEqual((row["daily_date"], row["elapsed_cs"], row["status"]), (day, 5731, "loss"))
        result = parse_result(log)
        for invalid in (log.replace("max_hp=100", "max_hp=120"), log.replace("RECORD " + profile, "RECORD {}"),
                        log.replace('"elapsed_cs":5731', '"elapsed_cs":5700')):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                check_daily_result(invalid, day, biome, seed, result)

    def test_upgrade_strategy_requires_matching_replay_identity(self):
        for name in ("slots", "early-weapons"):
            with self.subTest(name=name), TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
                def replay(command, **kwargs):
                    self.assertIn(f"--upgrade-path={name}", command)
                    kwargs["stdout"].write(self.header(command) + self.sample("horizon", 85))
                    return run.return_value

                run.side_effect = replay
                run.return_value.returncode = 0
                strategy = {"upgrade-path": name}
                self.assertEqual(run_case("/engine", Path(folder), 600, strategy, ("frost", 90221))["status"], "horizon")
                header = "REPLAY biome=frost seed=90221 seconds=600 policy=winter-dry upgrade_path=default"
                with self.assertRaisesRegex(ValueError, "回放策略"):
                    check_replay_identity(header, "frost", 90221, 600, "winter-dry", strategy, None)

    def test_xp_merchant_policy_requires_matching_replay_identity(self):
        header = "REPLAY biome=frost seed=90221 seconds=720 policy=winter-dry upgrade_path=default\n"
        strategy = {"merchant": "xp"}
        check_replay_identity(header + "REPLAY_OPTION merchant=xp\n", "frost", 90221, 720, "winter-dry", strategy, None)
        for option in ("", "REPLAY_OPTION merchant=seek\n"):
            with self.assertRaisesRegex(ValueError, "回放选项"):
                check_replay_identity(header + option, "frost", 90221, 720, "winter-dry", strategy, None)

    def test_count_curve_requires_explicit_log_marker(self):
        header = "REPLAY biome=frost seed=90221 seconds=600 policy=winter-dry upgrade_path=default\n"
        strategy = {"count-curve": "early"}
        check_replay_identity(header + "REPLAY_OPTION count_curve=early\n",
                              "frost", 90221, 600, "winter-dry", strategy, None)
        with self.assertRaisesRegex(ValueError, "回放选项"):
            check_replay_identity(header, "frost", 90221, 600, "winter-dry", strategy, None)
        for flags in (["--daily-date", "2026-11-23"], ["--weapon-probe", "full"]):
            with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
                args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder,
                        "--seconds", "600", "--count-curve", "early", *flags]
                with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                    main()
                self.assertEqual(error.exception.code, 2)
                run.assert_not_called()

    def test_weapon_probe_requires_a_valid_loadout_event_when_window_completes(self):
        header = ("REPLAY biome=frost seed=90221 seconds=600 policy=winter-dry upgrade_path=default\n"
                  "REPLAY_OPTION weapon_probe=full\n")
        sample = "SAMPLE seconds=600 weapon_dps=172.00\n"
        before = '{ &"arcane": 4, &"ice": 3 }'
        after = '{ &"arcane": 8, &"ice": 8, &"fire": 8, &"chain": 8, &"water": 8, &"bone": 8 }'
        event = f"EVENT weapon_probe=540.00 slots_before=2 slots_after=6 before={before} after={after}\n"
        strategy = {"weapon-probe": "full"}
        check_replay_identity(header + event + sample, "frost", 90221, 600, "winter-dry", strategy, None)
        check_replay_identity(header, "frost", 90221, 600, "winter-dry", strategy, None)
        for bad in ("", event + event, event.replace("540.00", "539.99"), event.replace("slots_after=6", "slots_after=5"),
                    event.replace(after, after.replace('"arcane": 8', '"arcane": 7')),
                    event.replace(after, after.replace('"ice"', '"holy"')),
                    event.replace(after, after.replace('"fire"', '"holy"')),
                    event.replace(after, after.replace('"fire"', '"ice"')),
                    event.replace(" after=" + after, ""),
                    event.replace(after, after.replace('"fire"', '"unknown"'))):
            with self.assertRaisesRegex(ValueError, "探针"):
                check_replay_identity(header + bad + sample, "frost", 90221, 600, "winter-dry", strategy, None)

    def test_ranks_probe_must_max_existing_weapons_without_swapping_slots(self):
        header = ("REPLAY biome=frost seed=90221 seconds=600 policy=winter-dry upgrade_path=default\n"
                  "REPLAY_OPTION weapon_probe=ranks\n")
        event = 'EVENT weapon_probe=540.01 slots_before=2 slots_after=2 before={ &"arcane": 1, &"ice": 4 } after='
        sample = "\nSAMPLE seconds=600 weapon_dps=172.00\n"
        strategy = {"weapon-probe": "ranks"}
        valid = '{ &"arcane": 8, &"ice": 8 }'
        check_replay_identity(header + event + valid + sample, "frost", 90221, 600, "winter-dry", strategy, None)
        for invalid in (valid.replace('"ice": 8', '"ice": 4'), valid.replace('"ice"', '"bone"')):
            with self.assertRaisesRegex(ValueError, "探针"):
                check_replay_identity(header + event + invalid + sample, "frost", 90221, 600, "winter-dry", strategy, None)

    def test_ice_probe_checks_that_only_requested_weapon_ranks_change(self):
        sample = "SAMPLE seconds=600 weapon_dps=172.00\n"
        before = '{ &"arcane": 4, &"ice": 3 }'
        rank_ice = '{ &"arcane": 4, &"ice": 8 }'
        rank_other = '{ &"arcane": 8, &"ice": 3 }'
        for policy, valid, invalid in (("ice", rank_ice, rank_other), ("except-ice", rank_other, rank_ice)):
            header = ("REPLAY biome=frost seed=90221 seconds=600 policy=winter-dry upgrade_path=default\n"
                      f"REPLAY_OPTION weapon_probe={policy}\n")
            event = f"EVENT weapon_probe=540.00 slots_before=2 slots_after=2 before={before} after="
            check_replay_identity(header + event + valid + "\n" + sample, "frost", 90221, 600, "winter-dry",
                                  {"weapon-probe": policy}, None)
            with self.assertRaisesRegex(ValueError, "冰锥"):
                check_replay_identity(header + event + invalid + "\n" + sample, "frost", 90221, 600, "winter-dry",
                                      {"weapon-probe": policy}, None)

    def test_cli_runs_each_requested_seed_against_the_supplied_pack(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            root = Path(folder)
            pack = root / "release build.pck"
            pack.touch()

            def replay(command, **kwargs):
                self.assertIn("--headless", command)
                self.assertEqual(command[command.index("--audio-driver") + 1], "Dummy")
                self.assertIn("--main-pack", command)
                self.assertEqual(command[command.index("--main-pack") + 1], str(pack.resolve()))
                self.assertEqual(command[command.index("--script") + 1], str(ROOT / "tests/expedition_replay.gd"))
                self.assertEqual(kwargs["cwd"], output.resolve())
                kwargs["stdout"].write(self.header(command) + self.sample("win", 15))
                return run.return_value

            run.side_effect = replay
            run.return_value.returncode = 0
            output = root / "results"
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", str(output),
                    "--main-pack", str(pack), "--seed", "18437", "--seed", "18877", "--require-settlement"]
            with patch("sys.argv", args), patch("builtins.print"):
                main()
            with (output / "results.tsv").open() as stream:
                rows = [(row["biome"], int(row["seed"])) for row in csv.DictReader(stream, delimiter="\t")]
            self.assertEqual(rows, [(biome, seed) for biome in POLICIES for seed in [18437, 18877]])

    def test_cli_rejects_zero_or_repeated_seeds_before_running(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            for seeds in [["--seed", "0"], ["--seed", "18437", "--seed", "18437"]]:
                args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder, *seeds]
                with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                    main()
                self.assertEqual(error.exception.code, 2)
            run.assert_not_called()

    def test_standard_matrix_allows_an_hour_in_headless_mode(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            horizon = self.sample("horizon", 80).replace("persisted=true", "persisted=false")

            def replay(command, **kwargs):
                self.assertIn("--headless", command)
                self.assertIn("--seconds=3600", command)
                kwargs["stdout"].write(self.header(command) + horizon)
                return run.return_value

            run.side_effect = replay
            run.return_value.returncode = 0
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder,
                    "--seed", "90221", "--seconds", "3600"]
            with patch("sys.argv", args), patch("builtins.print"):
                main()
            self.assertEqual(run.call_count, len(POLICIES))

    def test_cli_rejects_out_of_range_horizons_before_running(self):
        invalid = [("0", []), ("3601", []), ("1801", ["--mode", "rush"]),
                   ("1801", ["--mode", "standard", "--mode", "abyss"]),
                   ("1801", ["--daily-date", "2026-11-24"])]
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            for seconds, mode_args in invalid:
                args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder,
                        "--seconds", seconds, *mode_args]
                with self.subTest(args=args), patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                    main()
                self.assertEqual(error.exception.code, 2)
            run.assert_not_called()

    def test_cli_crosses_heroes_with_maps_and_keeps_logs_separate(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            def replay(command, **kwargs):
                hero = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--hero="))
                self.assertIn("--upgrade-path=focus", command)
                kwargs["stdout"].write(self.header(command) + f"REPLAY_HERO id={hero}\n" + self.sample("win", 15))
                return run.return_value

            output = Path(folder)
            run.side_effect = replay
            run.return_value.returncode = 0
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder, "--seed", "90221",
                    "--hero", "maud", "--hero", "nyssa", "--upgrade-path", "focus", "--require-settlement"]
            with patch("sys.argv", args), patch("builtins.print"):
                main()
            with (output / "results.tsv").open() as stream:
                rows = [(row["biome"], row["hero"]) for row in csv.DictReader(stream, delimiter="\t")]
            self.assertEqual(rows, [(biome, hero) for biome in POLICIES for hero in ("maud", "nyssa")])
            self.assertEqual(len(list(output.glob("*-90221-*.log"))), 8)

    def test_explicit_hero_rejects_missing_wrong_or_duplicate_identity(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            run.return_value.returncode = 0
            for identity in ("", "REPLAY_HERO id=maud\n", "REPLAY_HERO id=nyssa\n" * 2):
                def replay(command, **kwargs):
                    kwargs["stdout"].write(self.header(command) + identity + self.sample("win", 15))
                    return run.return_value

                run.side_effect = replay
                with self.subTest(identity=identity), self.assertRaisesRegex(ValueError, "实际启用角色"):
                    run_case("/engine", Path(folder), 1800, {}, ("frost", 90221), hero="nyssa")

    def test_cli_rejects_duplicate_or_unknown_heroes(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            for heroes in (["--hero", "maud", "--hero", "maud"], ["--hero", "unknown"]):
                args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder, *heroes]
                with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                    main()
                self.assertEqual(error.exception.code, 2)
            run.assert_not_called()

    def test_cli_crosses_timed_modes_and_checks_the_actual_rules(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            def replay(command, **kwargs):
                mode = next(arg.split("=", 1)[1] for arg in command if arg.startswith("--mode="))
                boss_at, deadline = (600, 900) if mode == "rush" else (1200, 1800)
                self.assertIn("--seconds=1800", command)
                kwargs["stdout"].write(self.header(command) + f"REPLAY_MODE mode={mode} boss_at={boss_at} deadline={deadline}\n"
                                       + self.sample("loss", 0))
                return run.return_value

            run.side_effect = replay
            run.return_value.returncode = 0
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder,
                    "--seed", "71342", "--mode", "rush", "--mode", "abyss", "--require-settlement"]
            with patch("sys.argv", args), patch("builtins.print"):
                main()
            with (Path(folder) / "results.tsv").open() as stream:
                rows = [(row["biome"], row["mode"]) for row in csv.DictReader(stream, delimiter="\t")]
            self.assertEqual(set(rows), {(biome, mode) for biome in POLICIES for mode in ("rush", "abyss")})
            self.assertEqual(len(list(Path(folder).glob("*-71342-*.log"))), 8)

    def test_identity_rejects_missing_or_wrong_mode_and_deadline(self):
        header = "REPLAY biome=frost seed=90221 seconds=1800 policy=winter-dry upgrade_path=default\n"
        valid = "REPLAY_MODE mode=abyss boss_at=1200 deadline=1800\n"
        check_replay_identity(header + valid, "frost", 90221, 1800, "winter-dry", {}, None, mode="abyss")
        for line in ("", valid + valid, valid.replace("abyss", "standard"),
                     valid.replace("boss_at=1200", "boss_at=600"), valid.replace("1800", "1500")):
            with self.subTest(line=line), self.assertRaisesRegex(ValueError, "实际模式"):
                check_replay_identity(header + line, "frost", 90221, 1800, "winter-dry", {}, None, mode="abyss")

    def test_cli_rejects_duplicate_modes_before_running(self):
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder,
                    "--mode", "rush", "--mode", "rush"]
            with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                main()
            self.assertEqual(error.exception.code, 2)
            run.assert_not_called()

    def test_escape_strategy_is_abyss_only(self):
        header = ("REPLAY biome=frost seed=90221 seconds=1800 policy=winter-dry upgrade_path=default\n"
                  "REPLAY_MODE mode=abyss boss_at=1200 deadline=1800\n")
        strategy = {"abyss-after-clear": "escape"}
        check_replay_identity(header + "REPLAY_OPTION abyss_after_clear=escape\n",
                              "frost", 90221, 1800, "winter-dry", strategy, None, mode="abyss")
        with self.assertRaisesRegex(ValueError, "回放选项"):
            check_replay_identity(header, "frost", 90221, 1800, "winter-dry", strategy, None, mode="abyss")
        with TemporaryDirectory() as folder, patch("tools.replay_matrix.subprocess.run") as run:
            args = ["replay_matrix.py", "--godot", sys.executable, "--output", folder, "--abyss-after-clear", "escape"]
            with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                main()
            self.assertEqual(error.exception.code, 2)
            run.assert_not_called()

    def test_identity_detects_wrong_run_or_missing_active_policy(self):
        header = "REPLAY biome=frost seed=90221 seconds=1800 policy=winter-dry upgrade_path=default\n"
        hero = "REPLAY_HERO id=veyl\n"
        dodge = "REPLAY_OPTION shadow_step=dodge\n"
        requested = {"shadow-step": "dodge"}
        check_replay_identity(header + hero + dodge, "frost", 90221, 1800, "winter-dry", requested, "veyl")
        for incorrect in (header + hero, header + hero + dodge + dodge, header + hero + dodge.replace("dodge", "ignore")):
            with self.assertRaisesRegex(ValueError, "回放选项"):
                check_replay_identity(incorrect, "frost", 90221, 1800, "winter-dry", requested, "veyl")
        for incorrect in (header.replace("90221", "9999"), header.replace("frost", "king"), header + header):
            with self.assertRaisesRegex(ValueError, "实际地图"):
                check_replay_identity(incorrect + hero + dodge, "frost", 90221, 1800, "winter-dry", requested, "veyl")
        check_replay_identity(header + "REPLAY_HERO id=maud\n", "frost", 90221, 1800, "winter-dry", requested, "maud")


if __name__ == "__main__":
    unittest.main()
