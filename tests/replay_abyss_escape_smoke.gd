extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-abyss-escape-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	Expedition._pending = {"abyss": true}
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._drop_coins(origin + Vector3.RIGHT * 3.0, 100)
	var before := _choose_direction(false, false)
	arena._storm.next_impact = arena._time + 3.0
	var valid := _wants_guide()
	_guide_enabled = false
	valid = valid and not _wants_guide()
	_escape_after_clear = true
	valid = valid and arena.abyss and before == Vector3.RIGHT and _choose_direction(false, false) == before
	arena._time = 1300.0
	_next_sample = 1320
	arena._confirm_final_clear()
	_observe()
	valid = valid and _saw_abyss_clear and not arena._run_finished
	valid = valid and _pickup_target(origin, true) == origin and _choose_direction(false, false) == Vector3.LEFT
	arena._player.hp = 50
	arena._drop_field_item(origin + Vector3.BACK * 3.0, &"heal_potion")
	valid = valid and _choose_direction(false, false) == Vector3.BACK
	var expired := Actor.new()
	arena._enemy_director.charge_warnings.append(expired)
	expired.free()
	var wolf: Actor = arena._spawn(&"werewolf", origin)
	wolf.ai_mode = &"windup"
	wolf.aim_direction = Vector3.RIGHT
	var gargoyle: Actor = arena._spawn(&"gargoyle", origin)
	gargoyle.ai_mode = &"dive_windup"
	gargoyle.aim_direction = Vector3.RIGHT
	arena._enemy_director.charge_warnings.append(wolf)
	arena._enemy_director.charge_warnings.append(gargoyle)
	var charge_cost := _enemy_warning_cost(origin + Vector3.RIGHT)
	var dive_cost := _gargoyle_dive_cost(origin + Vector3.RIGHT)
	valid = valid and charge_cost > 0.0 and dive_cost > 0.0
	_starting_profile = Profile.new()
	_starting_profile.load_from(_profile_path)
	arena._hero.meta.configure({&"gold": 3}, {})
	arena._credit_coins(1000)
	arena._kills = 5000
	arena._time = arena.ABYSS_LIMIT
	arena._finish_run(false)
	var saved := Profile.new()
	saved.load_from(_profile_path)
	valid = valid and _abyss_bounty_matches(saved)
	arena.bounty_payment_calls += 1
	valid = valid and not _abyss_bounty_matches(saved)
	arena.bounty_payment_calls -= 1
	arena.bounty_paid_before_settlement = true
	valid = valid and not _abyss_bounty_matches(saved)
	arena.bounty_paid_before_settlement = false
	arena._abyss_bounty_paid -= 1
	valid = valid and not _abyss_bounty_matches(saved)
	arena._abyss_bounty_paid += 1
	saved.career["max.gold"] = 4999
	valid = valid and not _abyss_bounty_matches(saved)
	arena.queue_free()
	paused = false
	await process_frame
	_remove_replay_profile()
	if valid:
		print("PASS: Abyss escape reads live threats and its replay rejects duplicate, early or unpersisted bounty credit.")
	else:
		printerr("FAIL: unexpected Abyss post-clear controller")
	quit(0 if valid else 1)
