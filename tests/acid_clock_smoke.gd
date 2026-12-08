extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Profile = preload("res://game/profile.gd")
const STEP := 1.0 / 60.0
const BORN := 500.0
const LAST_STEP := 22 * 60
var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_rain(false)
	await _check_rain(true)
	await _check_compass()
	await _check_compass_at_expiry(false)
	await _check_compass_at_expiry(true)
	await _check_presentation_on_upgrade(false)
	await _check_presentation_on_upgrade(true)
	for scenario: String in ["expiry", "touching", "overlap", "gap"]:
		await _check_survival_streak(scenario, false)
		await _check_survival_streak(scenario, true)
	if not _failed:
		print("PASS: acid warning, coverage, upgrade-frame presentation, and the deferred last damage tick follow the battle clock.")
	quit(1 if _failed else 0)


func _check_rain(local: bool) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-acid-clock-%d-%d.cfg" % [OS.get_process_id(), int(local)]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	arena._time = BORN
	arena._storm.next_impact = INF
	arena._ritual_index = 3
	var center := Vector3(3.8, 0, 2.6)
	arena._player.position = Vector3(3.8, 0, 3.46)
	arena._player.max_hp = 1000
	arena._player.hp = 1000
	var troll: Node = arena._spawn(&"troll", Vector3(3.8, 0, 1.76))
	_check(arena._wall_between(arena._player.position, troll.position), "the test targets are separated by a real wall")
	if local:
		arena._spawn_boss(Vector3(50, 0, 50))
		arena._boss.summon_acid.emit(center)
	else:
		arena._add_acid(center, false)
	var rain: Node = arena._rains.front()
	rain._ends = 22.0 # Base duration, without the character modifier.
	var starts: Array[float] = []
	var ticks: Array[float] = []
	var expired_during_tick: Array[bool] = []
	rain.began.connect(func(_rain: Node) -> void: starts.append(arena._time))
	rain.damage_tick.connect(func(_rain: Node) -> void:
		ticks.append(arena._time)
		expired_during_tick.append(not arena._in_active_acid(center)))
	var troll_before: int = troll.hp
	for frame in range(0 if local else 1, LAST_STEP + 1):
		arena._time = BORN + frame * STEP
		arena._tick_storm(STEP)
		if frame == 119:
			_check(starts.is_empty() and not rain.live, "acid local=%s is still harmless at step 119" % local)
		elif frame == 120:
			_check(starts == [502.0] and rain.active_left() == 20.0 and ticks.is_empty(), "acid local=%s begins after two full seconds" % local)
		elif frame == 180:
			_check(ticks == [503.0] and troll.hp < troll_before and arena._player.hp < 1000, "acid local=%s first tick hits both sides through the wall" % local)
		elif frame == LAST_STEP - 1:
			_check(ticks.size() == 19 and rain.active_left() > 0.0, "acid local=%s does not expire early" % local)
	_check(ticks.size() == 20 and ticks.back() == 522.0 and expired_during_tick.back()
		and arena._rains.is_empty() and not rain.is_visible_in_tree(), "acid local=%s stops coverage on the boundary but resolves its twentieth tick and hides" % local)
	arena.queue_free()
	await process_frame


func _check_compass() -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-compass-clock-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = BORN
	arena._economy.compasses = 1
	_check(arena._economy.use_compass(arena), "a compass in dry weather starts full-field acid")
	var rain: Node = arena._rains.front()
	var lifetime: float = rain.active_left()
	_check(rain.live and lifetime >= 20.0, "the compass skips only the warning")
	var hits: Array[float] = []
	rain.damage_tick.connect(func(_rain: Node) -> void: hits.append(arena._time))
	arena._time = BORN + 1.0 - STEP
	arena._advance_hazards(arena._rains, STEP)
	_check(hits.is_empty() and is_equal_approx(rain.active_left(), lifetime - 1.0 + STEP), "the warning does not return or consume time on the next update")
	arena._time = BORN + 1.0
	arena._advance_hazards(arena._rains, STEP)
	_check(hits == [BORN + 1.0], "compass acid first damages one second after activation")
	arena.queue_free()
	await process_frame


func _check_compass_at_expiry(has_warning: bool) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-compass-expiry-%d-%s.cfg" % [OS.get_process_id(), has_warning]
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = BORN
	arena._player.max_hp = 1000
	arena._player.hp = 1000
	var at: Vector3 = arena._player.position
	var expired: Node = arena._add_acid(at, false)
	expired._ends = 22.0
	var expiry := BORN + 22.0
	var hits: Array[float] = []
	expired.damage_tick.connect(func(_rain: Node) -> void: hits.append(arena._time))
	arena._time = expiry - STEP
	expired.advance(arena._time)
	var warning: Node
	if has_warning:
		warning = arena._add_acid(at, true)
	arena._time = expiry
	arena._prepare_acid()
	_check(expired.live and not arena._in_active_acid(at) and hits.size() == 19,
		"expired coverage ends before the pending twentieth tick")
	arena._economy.compasses = 1
	var used: bool = arena._economy.use_compass(arena)
	_check(used != has_warning and arena._economy.compasses == int(has_warning),
		"the compass starts fresh rain only without a covering warning (warning=%s)" % has_warning)
	_check(arena._journal.values.get("total.stop_rain", 0) == 0 and expired in arena._rains,
		"expired acid cannot count as stopped and stays for its last tick")
	arena._advance_hazards(arena._rains, STEP)
	_check(hits.size() == 20 and hits.back() == expiry and expired not in arena._rains,
		"the old rain deals its last tick exactly once even after a compass activation")
	if has_warning:
		_check(warning in arena._rains and warning.warning_left() > 0.0 and not arena._in_active_acid(at),
			"the original local warning remains intact")
	else:
		_check(arena._rains.size() == 1 and arena._in_active_acid(at),
			"fresh full-field acid is already active after the old zone retires")
	arena.queue_free()
	await process_frame


func _check_survival_streak(scenario: String, xp_pause: bool) -> void:
	const FRAME := 0.016
	const BOUNDARY := 100.0
	var arena := Arena.instantiate()
	var label := "%s, xp_pause=%s" % [scenario, xp_pause]
	arena.profile_path = "user://qa-acid-survival-%d-%s-%s.cfg" % [OS.get_process_id(), scenario, xp_pause]
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._time = BOUNDARY
	arena._player.hp = 1000
	arena._player.max_hp = 1000
	var at: Vector3 = arena._player.position
	var first: Node = arena._add_acid(at, true)
	var previous := 20.0 - (0.010 if scenario == "expiry" else FRAME)
	first.started_at = BOUNDARY - previous - first.WARNING
	var ends := BOUNDARY + (0.010 if scenario == "expiry" else 0.006)
	first._ends = ends - first.started_at
	first.advance(BOUNDARY)
	if scenario != "expiry":
		var next: Node = arena._add_acid(at, true)
		var start := ends + 0.004 if scenario == "gap" else (ends - 0.004 if scenario == "overlap" else ends)
		next.started_at = start - next.WARNING
	arena._journal._streaks["max.rain"] = previous
	arena._journal.values["max.rain"] = previous
	if xp_pause:
		arena._spawn_xp_orb(at, 5)
	arena._physics_process(FRAME)
	var expected := previous + 0.006 if scenario == "gap" else 20.0
	var result: float = arena._journal.values["max.rain"]
	_check(paused == xp_pause and absf(result - expected) < 0.000001,
		"only the real contiguous acid coverage contributes to the best streak: " + label)
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check((saved.achievement_states.get("acid", 0) == 1) == (scenario != "gap"),
		"exactly twenty continuous seconds are saved; a dry gap never qualifies: " + label)
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
	paused = false
	arena.queue_free()
	await process_frame


func _check_presentation_on_upgrade(expiring: bool) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-acid-upgrade-visuals-%d-%s.cfg" % [OS.get_process_id(), expiring]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._time = 10.0
	var center: Vector3 = arena._player.position
	var rain: Node = arena._add_acid(center, true)
	rain._ends = 22.0
	arena._time = (rain.expiry_at() if expiring else rain.activation_at()) - STEP * 0.5
	arena._tick_storm(STEP)
	var music: StringName = arena._sound._music.selection
	var ticks: Array[float] = []
	rain.damage_tick.connect(func(_rain: Node) -> void: ticks.append(arena._time))
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	_check(paused and arena._pending_weather_step > 0.0, "a real pickup pauses the step at the local rain boundary")
	_check(rain._drops != null and rain._drops.is_visible_in_tree() != expiring,
		"local rain particles follow coverage on the upgrade frame (expiry=%s)" % expiring)
	_check(arena._sound._air.selection == (Biomes.WOODS if expiring else &"rain") and arena._sound._music.selection == music,
		"weather changes ambience immediately without restarting music (expiry=%s)" % expiring)
	if expiring:
		_check(arena._sun.light_color.is_equal_approx(Color(Biomes.DATA[Biomes.WOODS]["sun"])),
			"expired local rain restores map lighting while the upgrade is open")
	_check(ticks.is_empty(), "weather presentation does not run deferred damage behind the upgrade")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(ticks.size() == int(expiring), "resuming processes the pending last tick at most once")
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
