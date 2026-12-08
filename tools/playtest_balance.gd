extends SceneTree

const Actor = preload("res://game/actor.gd")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Profile = preload("res://game/profile.gd")
const CHECKPOINTS := [60, 300, 480, 600, 900, 1200]
const DAMAGE_CHECKPOINTS := [60, 600, 1200]
const DAMAGE_WINDOW_SECONDS := 60
const PROFILE_SUFFIXES := ["", ".bak", ".damaged", ".tmp", ".bak.tmp"]
const OPTIONAL_BOSS_RECORD := "seen.boss.plague_witch"
const FRAME_WINDOW_SECONDS := 60
const FRAME_BUDGET_USEC := 16667
const REPORT_SCHEMA := 4

class MeasuredArena extends "res://game/arena.gd":
	var damage_windows: Dictionary[int, Vector3i] = {}
	var dragon_window := {}
	var dragon_damage := Vector3i.ZERO
	var dragon_max_hp := 0

	func _register_boss(boss: BossActor, at: Vector3) -> void:
		super._register_boss(boss, at)
		if boss is StormDragon:
			dragon_max_hp = boss.max_hp

	func _tick_boss(delta: float) -> void:
		if dragon_max_hp > 0 and not _final_spawned and _time >= FINAL_ARRIVAL and dragon_window.is_empty():
			var dragon := _active_storm_dragon()
			var nearby := 0
			for enemy in _enemies:
				if enemy.hp > 0 and not (enemy is BossActor or enemy is EncounterPart or enemy is WrathElement):
					nearby += int(enemy.position.distance_squared_to(_player.position) < 2.8 * 2.8)
			dragon_window = {
				"from_seconds": int(DRAGON_ARRIVAL), "through_seconds": int(FINAL_ARRIVAL),
				"weapon_damage": dragon_damage.x, "hazard_damage": dragon_damage.y, "other_damage": dragon_damage.z,
				"dragon_max_hp": dragon_max_hp, "dragon_remaining_hp": dragon.hp if dragon != null else 0,
				"nearby_ordinary_at_final": nearby,
			}
		super._tick_boss(delta)

	func _apply_enemy_damage(enemy: Actor, damage: int, hazard: StringName = &"", weapon: StringName = &"", hit_cap := 0) -> void:
		var edge := (floori(_time / DAMAGE_WINDOW_SECONDS) + 1) * DAMAGE_WINDOW_SECONDS
		var hp := enemy.hp
		super._apply_enemy_damage(enemy, damage, hazard, weapon, hit_cap)
		if enemy.hp >= hp:
			return
		var channel := 1 if hazard != &"" else (0 if weapon != &"" else 2)
		if enemy is StormDragon and dragon_window.is_empty():
			dragon_damage[channel] += hp - enemy.hp
		if edge not in DAMAGE_CHECKPOINTS:
			return
		var totals := damage_windows.get(edge, Vector3i.ZERO) as Vector3i
		totals[channel] += hp - enemy.hp
		damage_windows[edge] = totals

var _arena: Node
var _profile_path := ""
var _report := {}
var _next_checkpoint := 0
var _next_damage_checkpoint := 0
var _dragon_reported := false
var _last_second := -1
var _last_observed := 0.0
var _reported := false
var _measure_frames := false
var _launch_probe := false
var _opening_window_size := Vector2i.ZERO
var _window_resized := false
var _frame_window := -1
var _frame_through := 0.0
var _last_frame_usec := -1
var _last_frame_chunk := Vector2i.ZERO
var _frame_times := PackedInt64Array()
var _crossing_times := PackedInt64Array()
var _crossing_over_budget := 0
var _over_budget := 0
var _slow_streak := 0
var _longest_streak := 0
var _peak_enemies := 0
var _peak_projectiles := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var options := _options()
	var version: String = ProjectSettings.get_setting("application/config/version")
	if options.has("expected-version") and options["expected-version"] != version:
		printerr("FAIL: expected game version %s, found %s" % [options["expected-version"], version])
		root.get_node("DesktopShutdown").request_close(2)
		return
	var biome := StringName(options.get("biome", ""))
	var hero := StringName(options.get("hero", ""))
	var seed_text := String(options.get("seed", ""))
	var seed_value := int(seed_text) if seed_text.is_valid_int() else 0
	if DisplayServer.get_name() == "headless" or biome not in Biomes.ORDER or hero not in Characters.ORDER or seed_value == 0 or str(seed_value) != seed_text:
		printerr("FAIL: use a graphical launch with --biome=<map> --hero=<id> --seed=<nonzero integer>")
		root.get_node("DesktopShutdown").request_close(2)
		return
	if not _prepare_profile(hero):
		printerr("FAIL: cannot create isolated playtest profile")
		root.get_node("DesktopShutdown").request_close(1)
		return
	var shutdown := root.get_node("DesktopShutdown")
	shutdown.ready_to_quit.connect(_on_close)
	_arena = _measured_arena()
	_arena.biome = biome
	_arena.character = hero
	_arena.profile_path = _profile_path
	_arena.run_seed_override = seed_value
	root.add_child(_arena)
	current_scene = _arena
	# The arena settles first; capture it before shutdown unloads the scene.
	shutdown.closing.connect(_watch_close)
	var health: int = Characters.DATA[hero]["hp"]
	var weapon: StringName = Characters.DATA[hero]["weapon"]
	if _arena.character != hero or _arena._player.max_hp != health or _arena._build.weapons.get(weapon) != 1:
		printerr("FAIL: the exported arena did not use the requested starting loadout")
		shutdown.request_close(1)
		return
	root.title = "天灾幸存者 · 平衡试玩"
	_launch_probe = options.get("verify-launch", "") == "true"
	_track_window_size()
	_report = {
		"schema": REPORT_SCHEMA,
		"version": version, "platform": OS.get_name(),
		"os_version": OS.get_version(), "cpu": OS.get_processor_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"window_px": [_opening_window_size.x, _opening_window_size.y], "max_fps": Engine.max_fps, "vsync_mode": DisplayServer.window_get_vsync_mode(),
		"world_px": [_arena._world_view.size.x, _arena._world_view.size.y],
		"input_label": options.get("input", ""),
		"biome": biome, "hero": hero, "seed": seed_text, "max_hp": health, "weapon": weapon, "launch_probe": _launch_probe,
		"dragon_window_enabled": true,
	}
	_emit("start", _report)
	_report = _snapshot()
	_measure_frames = true
	if _launch_probe:
		for index in range(12):
			await process_frame
			_watch()
		_emit("verify_launch", {"simulation_started": _arena._time > 0.0})
		shutdown.request_close(0 if _arena._time > 0.0 else 1)
		return
	process_frame.connect(_watch)
	scene_changed.connect(_on_scene_changed)


func _track_window_size() -> void:
	_opening_window_size = root.size
	root.size_changed.connect(_on_window_size_changed)


func _on_window_size_changed() -> void:
	if not _reported and root.size != _opening_window_size:
		_window_resized = true


func _options() -> Dictionary:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	return options


func _prepare_profile(hero: StringName) -> bool:
	var candidate := "user://balance-playtest-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	for suffix: String in PROFILE_SUFFIXES:
		if FileAccess.file_exists(candidate + suffix) or DirAccess.dir_exists_absolute(candidate + suffix):
			return false
	_profile_path = candidate
	var profile := Profile.new()
	profile.load_from(_profile_path)
	if hero != Characters.MAUD and profile.unlock_character(hero) != OK:
		_clear_profile()
		return false
	return true


func _measured_arena() -> Node:
	var scene := MeasuredArena.new()
	scene.name = "Arena"
	return scene


func _watch() -> void:
	if _reported or not is_instance_valid(_arena) or current_scene != _arena:
		return
	var elapsed: float = _arena._time
	_last_observed = elapsed
	_emit_damage_windows(elapsed)
	_emit_dragon_window()
	if _measure_frames:
		var active: bool = not paused and not _arena._run_finished and (root.has_focus() or _launch_probe)
		_sample_frame(Time.get_ticks_usec(), elapsed, active, _arena._enemies.size(),
			_arena._shots.size() + _arena._enemy_director._bolts.size(), _arena._world._focus)
	var second := floori(elapsed)
	if second > _last_second:
		_last_second = second
		_report = _snapshot()
	if _next_checkpoint < CHECKPOINTS.size() and elapsed >= CHECKPOINTS[_next_checkpoint]:
		_emit("checkpoint", _snapshot())
		_next_checkpoint += 1
	# A failed write leaves the result screen open so the player can retry.
	# Do not close the log before the real settlement has been committed.
	if _arena._run_finished and _arena._journal.committed:
		_report = _snapshot()
		_report["status"] = "win" if _arena._settlement_won else "loss"
		var saved := Profile.new()
		saved.load_from(_profile_path)
		var persisted: bool = (FileAccess.file_exists(_profile_path)
			and saved.load_error == OK and not saved.recovered_from_backup
			and int(saved.career.get("total.kills", 0)) == _arena._kills
			and int(saved.career.get("total.wins", 0)) == int(_arena._settlement_won))
		_report["persisted"] = persisted
		if persisted:
			_report["dust_total"] = saved.lifetime_stardust
			_report["optional_boss_defeated"] = saved.achievement_progress(OPTIONAL_BOSS_RECORD) > 0
			var reward: Variant = _arena.get("_settlement_reward")
			if reward is Dictionary and not reward.is_empty():
				var breakdown: Dictionary = reward.duplicate()
				breakdown.erase(&"total")
				_report["dust_breakdown"] = breakdown
		_report_if_needed("settled")


func _snapshot() -> Dictionary:
	var evolved_weapons: Array[String] = []
	for id: StringName in _arena._build.weapons:
		if _arena._build.evolved(id):
			evolved_weapons.append(String(id))
	evolved_weapons.sort()
	return {
		"seconds": snappedf(_arena._time, 0.01), "hp": _arena._player.hp, "level": _arena._build.level,
		"kills": _arena._kills, "bosses": _arena._boss_kills, "gold_total": _arena._journal.values.get("max.gold", 0),
		"last_hit": _arena._journal.last_hit, "weapons": _arena._build.weapons.duplicate(),
		"evolved_weapons": evolved_weapons,
	}


func _emit_damage_windows(elapsed: float) -> void:
	while _next_damage_checkpoint < DAMAGE_CHECKPOINTS.size():
		var edge: int = DAMAGE_CHECKPOINTS[_next_damage_checkpoint]
		if elapsed < edge:
			return
		var totals: Vector3i = _arena.damage_windows.get(edge, Vector3i.ZERO)
		_emit("damage_window", {
			"from_seconds": edge - DAMAGE_WINDOW_SECONDS, "through_seconds": edge,
			"weapon_damage": totals.x, "hazard_damage": totals.y, "other_damage": totals.z,
		})
		_next_damage_checkpoint += 1


func _emit_dragon_window() -> void:
	if not _dragon_reported and not _arena.dragon_window.is_empty():
		_dragon_reported = true
		_emit("dragon_window", _arena.dragon_window)


func _sample_frame(now_usec: int, elapsed: float, active: bool, enemies: int, projectiles: int, chunk := Vector2i.ZERO) -> void:
	var window := floori(elapsed / FRAME_WINDOW_SECONDS)
	if window != _frame_window:
		_flush_frames()
		_frame_window = window
	if not active:
		_last_frame_usec = -1
		_slow_streak = 0
		return
	if _last_frame_usec >= 0 and now_usec > _last_frame_usec:
		var interval := now_usec - _last_frame_usec
		_frame_times.append(interval)
		if chunk != _last_frame_chunk:
			_crossing_times.append(interval)
			_crossing_over_budget += int(interval > FRAME_BUDGET_USEC)
		_frame_through = elapsed
		_peak_enemies = maxi(_peak_enemies, enemies)
		_peak_projectiles = maxi(_peak_projectiles, projectiles)
		if interval > FRAME_BUDGET_USEC:
			_over_budget += 1
			_slow_streak += 1
			_longest_streak = maxi(_longest_streak, _slow_streak)
		else:
			_slow_streak = 0
	_last_frame_usec = now_usec
	_last_frame_chunk = chunk


func _flush_frames() -> void:
	var samples := _frame_times.size()
	if samples > 0:
		_frame_times.sort()
		_crossing_times.sort()
		_emit("frame_pacing", {
			"from_seconds": _frame_window * FRAME_WINDOW_SECONDS, "through_seconds": snappedf(_frame_through, 0.01),
			"samples": samples, "p50_ms": _frame_percentile(_frame_times, 0.50), "p95_ms": _frame_percentile(_frame_times, 0.95),
			"p99_ms": _frame_percentile(_frame_times, 0.99), "max_ms": _frame_percentile(_frame_times, 1.0),
			"over_budget": _over_budget, "longest_over_budget_streak": _longest_streak,
			"peak_enemies": _peak_enemies, "peak_projectiles": _peak_projectiles,
			"crossing_samples": _crossing_times.size(), "crossing_over_budget": _crossing_over_budget,
			"crossing_p95_ms": _frame_percentile(_crossing_times, 0.95),
			"crossing_max_ms": _frame_percentile(_crossing_times, 1.0),
			"launch_probe": _launch_probe,
		})
	_frame_times.clear()
	_crossing_times.clear()
	_crossing_over_budget = 0
	_last_frame_usec = -1
	_over_budget = 0
	_slow_streak = 0
	_longest_streak = 0
	_peak_enemies = 0
	_peak_projectiles = 0


func _frame_percentile(times: PackedInt64Array, fraction: float) -> Variant:
	return null if times.is_empty() else times[ceili(times.size() * fraction) - 1] / 1000.0


func _on_scene_changed() -> void:
	_report_if_needed("left_case")
	root.get_node("DesktopShutdown").request_close()


func _on_close() -> void:
	_report_if_needed("closed")
	_clear_profile()


func _watch_close() -> void:
	if is_instance_valid(_arena) and _arena._run_finished and _arena._journal.committed:
		_watch()


func _report_if_needed(reason: String) -> void:
	if not _reported:
		_reported = true
		_flush_frames()
		_report["reason"] = reason
		_report["observed_seconds"] = snappedf(_last_observed, 0.01)
		_report["window_resized"] = _window_resized
		_emit("end", _report)


func _clear_profile() -> void:
	if _profile_path.is_empty():
		return
	for suffix: String in PROFILE_SUFFIXES:
		DirAccess.remove_absolute(_profile_path + suffix)


func _emit(event: String, metrics: Dictionary) -> void:
	print("PLAYTEST ", JSON.stringify({"event": event, "metrics": metrics}))
