extends "res://tests/expedition_replay.gd"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-shadow-step-smoke-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	var profile := Profile.new()
	profile.load_from(_profile_path)
	_check(profile.unlock_character(Characters.VEYL) == OK, "isolated profile unlocks Veyl")
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.character = Characters.VEYL
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	var start := Vector3(-110, 0, -110)
	var player: Actor = arena._player
	player.position = start
	_direction = Vector3.RIGHT
	_check(_verify_roster(Characters.VEYL, false), "actual replay loadout is Veyl's")
	_check(_shadow_step_direction(false) == Vector3.ZERO, "a quiet frame does not spend the skill")
	arena._volumes.start(arena, Storm.TORNADO, start)
	# Block the first candidate; other directions still lead out of danger.
	arena._world.block(start + Vector3.LEFT, Vector3(0.25, 1.3, 1.0), Color.WHITE, true)
	await physics_frame
	_check(player.test_move(player.global_transform, Vector3.LEFT * CharacterTraits.SHADOW_STEP_DISTANCE), "a real wall blocks the west candidate")
	var escape := _shadow_step_direction(false)
	_check(not escape.is_zero_approx() and escape != Vector3.LEFT, "the controller selects a safer open landing")
	_dodge_with_shadow_step = true
	_frames = 1
	_drive("scout")
	_check(_held.has(&"shadow_step") and Input.is_action_pressed(&"shadow_step"), "policy sends the real skill input")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	_set_actions([])
	_check(player.position.distance_to(start) >= 2.9 and arena._hero.shadow_step_left(arena._time) > 5.9, "normal player logic moves Veyl and begins cooldown")
	_observe()
	_check(_last_shadow_step_ready_at > 0.0 and _shadow_step_direction(false) == Vector3.ZERO, "the replay records actual activation and respects cooldown")
	player.position = start
	arena._time = _last_shadow_step_ready_at + 0.01
	player.stun_time = 0.5
	_check(_shadow_step_direction(false) == Vector3.ZERO, "the policy does not activate while stunned")
	player.stun_time = 0.0
	_check(not _shadow_step_direction(false).is_zero_approx(), "the controller uses the skill again only after control ends")
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: replay shadow step uses actual input, safer landings, collision, cooldown and control.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
