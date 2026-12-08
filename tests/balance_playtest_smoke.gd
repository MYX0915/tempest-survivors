extends "res://tools/playtest_balance.gd"

const Witch = preload("res://game/bosses/plague_witch.gd")

var _failures: Array[String] = []
var _pacing: Array[Dictionary] = []
var _damage_samples: Array[Dictionary] = []
var _growth_samples: Array[Dictionary] = []
var _dragon_samples: Array[Dictionary] = []
var _end_count := 0


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_test_pacing_windows()
	await _test_damage_windows()
	await _test_dragon_window()
	_check(_prepare_profile(Characters.KANE), "prepare a separate roster without the normal profile")
	var setup := Profile.new()
	setup.load_from(_profile_path)
	_check(setup.stardust == 0 and Characters.KANE in setup.unlocked_characters and setup.career.is_empty(), "test roster has no purchased progress")
	_arena = _measured_arena()
	_arena.profile_path = _profile_path
	_arena.character = Characters.KANE
	_arena.biome = Biomes.WASTES
	_arena.run_seed_override = 90221
	root.add_child(_arena)
	current_scene = _arena
	_arena.set_physics_process(false)
	_check(_arena._player.max_hp == 130 and _arena._build.weapons.get(&"fire") == 1, "the playtest uses real Kane starting stats")
	await _test_window_size_tracking()
	await _test_live_crossing()
	_arena._time = 60.0
	_watch()
	_watch()
	_check(_growth_samples.size() == 1 and _growth_samples[0]["seconds"] == 60.0
		and _growth_samples[0]["weapons"] == {&"fire": 1} and _growth_samples[0]["evolved_weapons"].is_empty(),
		"first-minute snapshot records the real loadout once")
	_arena._time = 300.01
	_arena._build.weapons[&"fire"] = 8
	_arena._build.passives[&"core"] = _arena._build.PASSIVES[&"core"][2]
	_watch()
	_watch()
	_check(_growth_samples.size() == 2 and _report["seconds"] == 300.01
		and _growth_samples[1]["evolved_weapons"] == ["fire"] and not _reported,
		"next checkpoint records the evolved weapon without counting an ending")
	_sample_frame(11000000, 300.01, true, 1, 2)
	_sample_frame(11015000, 300.03, true, 5, 6)
	_arena._time = 301.2
	_arena._spawn_boss(_arena._player.position)
	var boss: Actor = _arena._boss
	var boss_dust: int = boss.dust_reward
	_arena._defeat(boss)
	var optional := "--optional-boss" in OS.get_cmdline_user_args()
	if optional:
		var witch := Witch.new()
		witch.setup(_arena)
		_arena._register_boss(witch, _arena._player.position + Vector3.RIGHT * 3.0)
		boss_dust += witch.dust_reward
		_arena._defeat(witch)
	setup.load_from(_profile_path)
	_check(boss_dust > 0 and setup.lifetime_stardust == boss_dust, "boss dust is already paid before settlement")
	_arena._player.hp = 1
	_arena._hit_player_with_disaster(25, false, &"thunder")
	if "--blocked-write" in OS.get_cmdline_user_args():
		_check(DirAccess.make_dir_absolute(_profile_path + ".tmp") == OK, "the save staging path can be isolated")
		_arena._finish_run(false)
		_watch()
		setup.load_from(_profile_path)
		_check(_arena._run_finished and not _arena._journal.committed and not _reported
			and setup.lifetime_stardust == boss_dust, "failed settlement preserves paid dust and leaves the log open")
		_check(DirAccess.remove_absolute(_profile_path + ".tmp") == OK, "unblock the save staging path")
	var shutdown := root.get_node("DesktopShutdown")
	shutdown.closing.connect(_watch_close, CONNECT_ONE_SHOT)
	shutdown.closing.emit()
	_check(_reported and _report["reason"] == "settled" and _report["status"] == "loss" and _report["persisted"], "loss settled on close is recorded before unloading")
	_check(_report.get("dust_total") == 25 + boss_dust, "settlement reports survival and boss dust exactly once")
	_check(_report.get("optional_boss_defeated") == optional, "settlement identifies the optional boss only if it was defeated")
	var breakdown: Variant = _report.get("dust_breakdown")
	if _arena.get("_settlement_reward") is Dictionary:
		_check(breakdown == {&"base": 25, &"boss": boss_dust, &"victory": 0, &"final_clear": 0, &"abyss": 0},
			"playtest reports matching categories from the actual reward")
	else:
		_check(breakdown == null, "older compatible desktop builds keep the aggregate without inventing categories")
	_on_close()
	_check(_end_count == 1 and _report["reason"] == "settled" and _report["observed_seconds"] == 301.2
		and not FileAccess.file_exists(_profile_path) and not FileAccess.file_exists(_profile_path + ".bak"),
		"closing emits one result and removes only the isolated save")
	_check(_report.get("window_resized") == true, "the end record rejects timings that mixed multiple window sizes")
	_check(_pacing.size() == 4 and _pacing[3]["from_seconds"] == 300 and _pacing[3]["samples"] == 1, "settlement flushes the partial window and closing does not emit it again")
	_arena.queue_free()
	await process_frame
	for issue in _failures:
		printerr("FAIL: ", issue)
	if _failures.is_empty():
		print("PASS: manual playtest records growth, effective DPS, frame pacing, real chunk crossings and settled stardust from an isolated save.")
	quit(0 if _failures.is_empty() else 1)


func _test_window_size_tracking() -> void:
	var opening_size := root.size
	_track_window_size()
	await process_frame
	_check(not _window_resized and _opening_window_size == opening_size, "an unchanged window size is valid")
	root.size = opening_size + Vector2i(480, 270)
	await process_frame
	_check(root.size != opening_size and _window_resized, "a resize invalidates the timing run")
	root.size = opening_size
	await process_frame
	_check(root.size == opening_size and _window_resized, "returning to the opening size does not revalidate mixed timings")


func _test_pacing_windows() -> void:
	_sample_frame(1000000, 59.00, true, 3, 4)
	_sample_frame(1010000, 59.01, true, 5, 5, Vector2i(1, 0))
	_sample_frame(1030000, 59.03, true, 6, 11, Vector2i(1, 0))
	_sample_frame(1054000, 59.05, true, 10, 7, Vector2i(1, 1))
	_sample_frame(1055000, 59.05, false, 99, 99, Vector2i(2, 1))
	_sample_frame(6000000, 59.05, true, 3, 4, Vector2i(3, 1))
	_sample_frame(6012000, 59.06, true, 9, 8, Vector2i(3, 1))
	_sample_frame(6032000, 60.00, true, 22, 12, Vector2i(4, 1))
	_check(_pacing.size() == 1, "wait and crossing-minute gaps do not produce frames or duplicate windows")
	var pacing: Dictionary = _pacing[0] if not _pacing.is_empty() else {}
	_check(pacing.get("samples") == 4 and pacing.get("p50_ms") == 12.0 and pacing.get("p95_ms") == 24.0 and pacing.get("p99_ms") == 24.0 and pacing.get("max_ms") == 24.0, "real-time percentiles are in milliseconds and never include the simulated pause")
	_check(pacing.get("over_budget") == 2 and pacing.get("longest_over_budget_streak") == 2 and pacing.get("through_seconds") == 59.06, "over-budget streaks and interval end are reported")
	_check(pacing.get("peak_enemies") == 10 and pacing.get("peak_projectiles") == 11, "load peaks exclude inactive and next-window frames")
	_check(pacing.get("crossing_samples") == 2 and pacing.get("crossing_p95_ms") == 24.0 and pacing.get("crossing_max_ms") == 24.0 and pacing.get("crossing_over_budget") == 1, "crossing statistics exclude idle intervals and stationary frames")
	_sample_frame(6048667, 60.01, true, 22, 12, Vector2i(4, 1))
	_sample_frame(10000000, 62.00, false, 0, 0)
	_flush_frames()
	_flush_frames()
	pacing = _pacing[1] if _pacing.size() > 1 else {}
	_check(_pacing.size() == 2 and pacing.get("from_seconds") == 60 and pacing.get("samples") == 1 and pacing.get("over_budget") == 0 and pacing.get("longest_over_budget_streak") == 0, "a partial final window emits once, and exactly 16667 usec meets budget")
	_check(pacing.get("crossing_samples") == 0 and pacing.has("crossing_p95_ms") and pacing.get("crossing_p95_ms") == null and pacing.get("crossing_over_budget") == 0, "no crossing on a minute boundary produces a fake timing or carries previous totals")


func _test_damage_windows() -> void:
	var scratch := DirAccess.create_temp("tempest-balance-damage")
	_arena = _measured_arena()
	_arena.profile_path = scratch.get_current_dir().path_join("profile.cfg")
	root.add_child(_arena)
	_arena.set_physics_process(false)
	var at := Vector3(96, 0, 96)
	var troll: Node = _arena._spawn(&"troll", at)
	var skeleton: Node = _arena._spawn(&"skeleton", at)
	skeleton.hp = 3
	_arena._time = 59.99
	_arena._damage_enemy(skeleton, 100, false, &"", &"arcane")
	_arena._damage_enemy(troll, 12, true, &"thunder")
	_arena._damage_enemy(troll, 4)
	_emit_damage_windows(59.99)
	_check(_damage_samples.is_empty(), "partial DPS minutes are never reported")
	_arena._time = 60.0
	_arena._damage_enemy(troll, 20, false, &"", &"arcane")
	_emit_damage_windows(60.0)
	_check(_damage_samples.size() == 1 and _damage_samples[0] == {
		"from_seconds": 0, "through_seconds": 60, "weapon_damage": 3, "hazard_damage": 12, "other_damage": 4,
	}, "DPS uses actual HP loss, excludes overkill and separates sources at the exact window boundary")
	_arena._time = 540.0
	_arena._damage_enemy(troll, 60, false, &"", &"arcane")
	_arena._time = 600.0
	_arena._damage_enemy(troll, 10, true, &"thunder")
	_emit_damage_windows(1200.0)
	_emit_damage_windows(1200.01)
	_check(_damage_samples.size() == 3 and _damage_samples[1]["weapon_damage"] == 60 and _damage_samples[1]["hazard_damage"] == 0
		and _damage_samples[2]["through_seconds"] == 1200 and _damage_samples[2]["weapon_damage"] == 0, "skipped presentation frames cannot drop or duplicate complete windows, and no hits is a real zero")
	_arena.queue_free()
	await process_frame
	_next_damage_checkpoint = 0
	_damage_samples.clear()


func _test_live_crossing() -> void:
	_measure_frames = true
	_launch_probe = true
	_arena._player.position = Vector3(15.93, 0, 5.5)
	_watch()
	await physics_frame
	Input.action_press(&"move_east")
	for i in range(3):
		_arena._time += 1.0 / 60.0
		_arena._tick_player(1.0 / 60.0)
	Input.action_release(&"move_east")
	await process_frame
	_watch()
	_flush_frames()
	_check(_arena._world._focus == Vector2i(1, 0) and _pacing.size() == 3 and _pacing.back()["crossing_samples"] == 1 and _pacing.back()["launch_probe"], "real arena movement crosses the boundary and the watcher records it in the probe window")
	_measure_frames = false
	_launch_probe = false


func _test_dragon_window() -> void:
	var scratch := DirAccess.create_temp("tempest-balance-dragon")
	_arena = _measured_arena()
	_arena.profile_path = scratch.get_current_dir().path_join("profile.cfg")
	root.add_child(_arena)
	_arena.set_physics_process(false)
	_arena._time = 900.01
	_arena._tick_boss(0.0)
	var dragon: Actor = _arena._active_storm_dragon()
	_arena._apply_enemy_damage(dragon, 200, &"", &"arcane")
	_arena._apply_enemy_damage(dragon, 70, &"thunder")
	_arena._apply_enemy_damage(dragon, 30)
	_emit_dragon_window()
	_check(_dragon_samples.is_empty(), "an unfinished dragon window is not reported")
	var at: Vector3 = _arena._player.position
	_arena._spawn(&"skeleton", at + Vector3.RIGHT)
	_arena._spawn(&"bat", at + Vector3.FORWARD * 2.7)
	_arena._spawn(&"troll", at + Vector3.BACK * 3.0)
	_arena._time = 1200.01
	_arena._tick_boss(0.0)
	_check(_arena._final_spawned, "fixture captures the actual final boss spawn")
	_arena._apply_enemy_damage(dragon, 10, &"", &"arcane")
	_emit_dragon_window()
	_emit_dragon_window()
	_check(_dragon_samples.size() == 1 and _dragon_samples[0] == {
		"from_seconds": 900, "through_seconds": 1200, "weapon_damage": 200, "hazard_damage": 70,
		"other_damage": 30, "dragon_max_hp": 5000, "dragon_remaining_hp": 4700,
		"nearby_ordinary_at_final": 2,
	}, "dragon window captures HP and nearby ordinary enemies at spawn, without post-spawn hits")
	_arena.queue_free()
	await process_frame
	_dragon_reported = false


func _emit(event: String, metrics: Dictionary) -> void:
	if event == "frame_pacing":
		_pacing.append(metrics)
	elif event == "damage_window":
		_damage_samples.append(metrics)
	elif event == "checkpoint":
		_growth_samples.append(metrics)
	elif event == "dragon_window":
		_dragon_samples.append(metrics)
	elif event == "end":
		_end_count += 1
	super._emit(event, metrics)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
