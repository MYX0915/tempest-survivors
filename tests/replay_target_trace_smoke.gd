extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-target-trace-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var at := Vector3(96, 0, 96)
	arena._player.position = at
	arena._world.block(at + Vector3(1.5, 0.5, 0), Vector3(0.2, 1.0, 1.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	var screened: Actor = arena._spawn(&"troll", at + Vector3.RIGHT * 3.0)
	var statue: Actor = arena._spawn(&"gargoyle", at + Vector3.LEFT)
	statue.ai_mode = &"stone"
	var distant: Actor = arena._spawn(&"troll", at + Vector3.BACK * 9.0)
	var valid := _ranged_target_state() == TargetState.COVERED and arena._spell_target(at, TRACE_RANGE) == null
	distant.position = at + Vector3.BACK * 4.0
	valid = valid and _ranged_target_state() == TargetState.OPEN
	arena._build.perks.append(Build.STEAM_BURST)
	var steam: bool = arena._combos._try_cloud(arena, at + Vector3.BACK * 2.0, true)
	valid = valid and steam and _ranged_target_state() == TargetState.COVERED
	arena._time = 539.99
	_trace_target_window(539.99)
	arena._time = 549.0
	_trace_target_window(arena._time)
	distant.position += Vector3.BACK * 9.0
	arena._time = 549.01
	_trace_target_window(arena._time)
	screened.position = at + Vector3.RIGHT * 12.0
	arena._time = 555.0
	_trace_target_window(arena._time)
	_trace_target_window(arena._time)
	_trace_target_window(600.01)
	_trace_target_window(601.0)
	valid = valid and is_equal_approx(_trace_time[TargetState.OPEN], 9.01)
	valid = valid and is_equal_approx(_trace_time[TargetState.COVERED], 5.99)
	valid = valid and is_equal_approx(_trace_time[TargetState.EMPTY], 45.0)
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	if valid:
		print("PASS: ranged trace separates cover, steam, invulnerability and range, clips boundaries and skips frozen time.")
	else:
		printerr("FAIL: unexpected target states or window durations: ", _trace_time)
	quit(0 if valid else 1)
