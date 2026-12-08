extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const WARMUP := 60
const SAMPLES := 240
const COUNT := 500
const CENTER := Vector3(-96, 0, -96)
const BATTLE_TIME := 10.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("FAIL: run the meteor evasion CPU benchmark with --headless")
		quit(2)
		return
	var arena := ARENA.instantiate()
	arena.profile_path = "user://meteor-evasion-benchmark-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._player.position = CENTER + Vector3(32, 0, -34)
	_add_meteors(arena)
	var expected := PackedVector3Array()
	var targets := 0
	for i in range(COUNT):
		var point := CENTER + Vector3(i % 25 * 1.32 - 14.0, 0, floorf(i / 25.0) * 1.36 - 13.0)
		if i == 1:
			# The east rim of the first meteor lies on a negative-coordinate cell boundary.
			point = CENTER + Vector3(-8.0, 0.0, -8.0)
		var enemy: Node3D = arena._spawn(&"skeleton", point)
		if i % 9 == 0:
			enemy.immunity = Storm.METEOR
		var outcome: Vector3 = arena._disaster_escape(enemy)
		expected.append(outcome)
		targets += int(not outcome.is_zero_approx())
	await physics_frame
	var samples := PackedInt64Array()
	var matched := true
	for iteration in range(WARMUP + SAMPLES):
		var started := Time.get_ticks_usec()
		arena._tick_enemies(0.0)
		var micros := Time.get_ticks_usec() - started
		if iteration >= WARMUP:
			samples.append(micros)
		if iteration == 0 or iteration == WARMUP + SAMPLES - 1:
			matched = matched and _matches(arena, expected)
	samples.sort()
	var meteor_count: int = arena._meteors.size()
	var valid: bool = matched and targets > 20 and targets < COUNT and arena._enemies.size() == COUNT and meteor_count == 24
	valid = valid and _check_transitions(arena, expected[1])
	print("METEOR_EVASION version=%s enemies=%d meteors=%d evaders=%d samples=%d enemy_phase_p50_us=%d enemy_phase_p95_us=%d valid=%s" % [
		ProjectSettings.get_setting("application/config/version"), arena._enemies.size(), meteor_count,
		targets, samples.size(), samples[119], samples[227], valid,
	])
	arena.queue_free()
	await process_frame
	root.get_node("DesktopShutdown").request_close(0 if valid else 1)


func _add_meteors(arena: Node) -> void:
	for i in range(24):
		var at := CENTER + Vector3(i % 6 * 3.8 - 10.0, 0, floorf(i / 6.0) * 5.0 - 8.0)
		var age: float = [2.30, 3.01, 3.01, 0.0][i % 4]
		arena._time = BATTLE_TIME - age
		var meteor: Node3D = arena._add_meteor(at)
		meteor.advance(BATTLE_TIME)
		if i % 4 == 2:
			meteor.extinguish()
	arena._time = BATTLE_TIME


func _matches(arena: Node, expected: PackedVector3Array) -> bool:
	for i in range(expected.size()):
		var actor: Node = arena._enemies[i]
		if expected[i].is_zero_approx():
			if actor.ai_mode == &"evade":
				return false
		elif actor.ai_mode != &"evade" or not actor.aim_direction.is_equal_approx(expected[i]):
			return false
	return true


func _check_transitions(arena: Node, initial: Vector3) -> bool:
	var probe: Node3D = arena._enemies[1]
	arena._meteors.front().queue_free()
	arena._time = BATTLE_TIME + 0.26
	arena._tick_enemies(0.0)
	var switched: bool = probe.ai_mode == &"evade" and probe.aim_direction.is_equal_approx(Vector3.LEFT)
	arena._meteors[1].extinguish()
	arena._time = BATTLE_TIME + 0.52
	arena._tick_enemies(0.0)
	var cooled: bool = probe.ai_mode == &"pursuit"
	var rim: Node3D = arena._add_meteor(Vector3.RIGHT * 2.0)
	probe.position = Vector3(-0.00000005, 0.0, 0.0)
	arena._time = rim.started_at + 2.30
	arena._tick_enemies(0.0)
	var rounded_rim: bool = probe.ai_mode == &"evade" and probe.aim_direction.is_equal_approx(Vector3.LEFT)
	return initial.is_equal_approx(Vector3.RIGHT) and switched and cooled and rounded_rim
