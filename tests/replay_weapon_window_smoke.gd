extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	var midgame := await _check_window(WEAPON_PROBE_END)
	var terminal := await _check_window(TERMINAL_WINDOW_END)
	var valid := midgame and terminal
	if valid:
		print("PASS: per-weapon tracing measures actual HP loss, excludes hazards and false hits, and tracks equip time through pauses.")
	else:
		printerr("FAIL: unexpected weapon window")
	quit(0 if valid else 1)


func _check_window(through: int) -> bool:
	_profile_path = "user://replay-weapon-window-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.trace_weapon_damage = true
	arena.target_window_end = through
	_trace_weapon_stats = true
	_trace_at = -INF
	_trace_time.fill(0.0)
	_trace_equipped.clear()
	var at := Vector3(96, 0, 96)
	var troll: Actor = arena._spawn(&"troll", at)
	var skeleton: Actor = arena._spawn(&"skeleton", at)
	var statue: Actor = arena._spawn(&"gargoyle", at)
	statue.ai_mode = &"stone"
	skeleton.hp = 2
	arena._time = through - 60.01
	_trace_target_window(arena._time)
	arena._damage_enemy(troll, 6, false, &"", Build.ARCANE)
	arena._time = through - 60.0
	_trace_target_window(arena._time)
	arena._damage_enemy(skeleton, 100, false, &"", Build.ARCANE)
	arena._damage_enemy(troll, 11, true, Storm.THUNDER, Build.FIRE)
	arena._damage_enemy(statue, 99, false, &"", Build.ARCANE)
	arena._time = through - 50.0
	_trace_target_window(arena._time)
	arena._build.weapons[Build.FIRE] = 1
	# A card choice does not move the clock, but changes the next interval.
	_trace_target_window(arena._time)
	arena._damage_enemy(troll, 7, false, &"", Build.FIRE)
	arena._time = float(through)
	arena._damage_enemy(troll, 5, false, &"", Build.FIRE)
	_trace_target_window(arena._time)
	var valid: bool = arena.damage_windows[through] == Vector3i(9, 11, 0)
	valid = valid and arena.weapon_window_hits.size() == 2
	valid = valid and arena.weapon_window_hits.get(Build.ARCANE) == Vector2i(2, 1)
	valid = valid and arena.weapon_window_hits.get(Build.FIRE) == Vector2i(7, 1)
	valid = valid and _trace_equipped.get(Build.ARCANE) == 60.0 and _trace_equipped.get(Build.FIRE) == 50.0
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	return valid
