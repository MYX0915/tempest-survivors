extends "res://tests/expedition_replay.gd"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-merchant-smoke-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	_starting_profile = Profile.new()
	_starting_profile.load_from(_profile_path)
	for i in range(4):
		_check(_starting_profile.record_revival() == OK, "seeds the isolated four-revival boundary")
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = 300.0
	arena._economy.advance(arena)
	var merchant: Node3D = arena._economy.merchant
	arena._coins = 199
	_merchant_policy = "xp"
	var origin: Vector3 = arena._player.position
	_check(_shop_action() == &"pause" and _merchant_target(origin, origin) == origin, "does not chase an unaffordable potion")
	arena._coins = 200
	_merchant_policy = "seek"
	_check(_shop_action() == &"pause" and _merchant_target(origin, origin) == origin, "the healing-only policy ignores XP stock")
	_merchant_policy = "xp"
	_check(_shop_action() == &"shop_1" and _merchant_target(origin, origin) == merchant.position, "seeks an accessible merchant at 200 coins")
	arena._player.hp = 50
	_check(_shop_action() == &"shop_0", "prioritizes healing at half health")
	arena._player.hp = 75
	arena._player.position = merchant.position
	var opened: bool = arena._interact_with_landmark()
	_check(opened and arena._shop.visible, "opens the real shop menu")
	await process_frame
	_drive("scout")
	_check(Input.is_action_pressed(&"shop_1"), "presses the regular potion purchase action")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	_set_actions([])
	_check(arena._coins == 0 and arena._economy.xp_bonus_until == 330.0, "normal transaction charges gold and starts the 30 s bonus")
	_check(arena._journal.values.get("total.purchases") == 1, "actual purchase recorded once")
	_observe()
	arena._award_xp(1)
	_check(_last_xp_purchase_until == 330.0 and arena._build.total_xp == 2, "purchase observed from actual bonus and collected XP doubled")
	arena._coins = 200
	_check(_shop_action() == &"pause", "does not buy during existing bonus")
	arena._time = 330.0
	arena._award_xp(1)
	_check(arena._build.total_xp == 3 and _shop_action() == &"shop_1", "normal XP and restocking resume at expiry")
	await _test_revival_route()
	arena._close_shop()
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	if _failures.is_empty():
		print("PASS: merchant policies respect prices, purchase input, XP expiry and the fifth-revival unlock.")
	for failure in _failures:
		printerr("FAIL: ", failure)
	quit(0 if _failures.is_empty() else 1)


func _test_revival_route() -> void:
	_merchant_policy = "revival"
	arena._coins = 799
	_check(_shop_action() == &"pause", "reserves gold rather than buying other goods on the revival route")
	arena._coins = 800
	_check(_shop_action() == &"shop_5", "an affordable cross uses its ordinary shop action")
	await process_frame
	_drive("scout")
	_check(Input.is_action_pressed(&"shop_5"), "presses the real revival purchase action")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	_set_actions([])
	_check(arena._coins == 0 and arena._has_revival and _verify_career_revival(arena._profile),
		"buying the cross charges 800 and does not count as using it")
	arena._close_shop()
	arena._player.hurt_time = 0.0
	arena._hurt_player(300)
	arena._resolve_downed_player()
	var restored := Profile.new()
	restored.load_from(_profile_path)
	_check(arena._player.hp == 50 and arena._revival_used and restored.revivals == 5
		and _verify_career_revival(restored), "normal revival restores half health and persists Gareth")
	arena._coins = 800
	_check(_shop_action() == &"pause", "does not buy another cross after reviving")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
