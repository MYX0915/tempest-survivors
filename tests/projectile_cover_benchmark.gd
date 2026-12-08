extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const SAMPLES := 30
const QUERIES := 4096
const START := Vector3(159.88, 0.57, 160.0)
const STEP := Vector3(11.5 / 60.0, 0.0, 0.0)
const WALL := Vector3(160.0, 0.5, 160.0)
const SIZE := Vector3(0.10, 1.0, 1.8)
const SINGLE_CELL_WALL := Vector3(161.0, 0.5, 165.0)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://projectile-cover-benchmark-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.block(WALL, SIZE, Color.WHITE, true)
	arena._world.block(SINGLE_CELL_WALL, SIZE, Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._crowd_static_rays = true
	var covered := _measure(arena, START, true, WALL.x - SIZE.x * 0.5)
	var clear := _measure(arena, START + Vector3.BACK * 1.25, false)
	var same_hit := _measure(arena, Vector3(160.88, 0.57, 165.0), true, SINGLE_CELL_WALL.x - SIZE.x * 0.5)
	var same_clear := _measure(arena, Vector3(160.88, 0.57, 169.0), false)
	var valid := covered.is_finite() and clear.is_finite() and same_hit.is_finite() and same_clear.is_finite()
	print("SHOT_COVER samples=%d queries_per_sample=%d hit_p50_us=%.3f hit_p95_us=%.3f miss_p50_us=%.3f miss_p95_us=%.3f same_cell_hit_p95_us=%.3f same_cell_miss_p95_us=%.3f valid=%s" % [
		SAMPLES, QUERIES, covered.x, covered.y, clear.x, clear.y, same_hit.y, same_clear.y, valid,
	])
	arena.free()
	quit(0 if valid else 1)


func _measure(arena: Node, at: Vector3, expect_hit: bool, expected_x := 0.0) -> Vector2:
	var samples := PackedFloat64Array()
	var to := at + STEP
	for sample in range(-4, SAMPLES):
		var hits := 0
		var checksum := 0.0
		var start := Time.get_ticks_usec()
		for i in range(QUERIES):
			var offset := Vector3.BACK * (float(i % 16) * 0.0125)
			var point: Vector3 = arena._wall_contact(at + offset, to + offset)
			if point.is_finite():
				hits += 1
				checksum += point.x - expected_x
		var us := float(Time.get_ticks_usec() - start) / QUERIES
		if hits != (QUERIES if expect_hit else 0) or absf(checksum) > 0.001 * QUERIES:
			return Vector2.INF
		if sample >= 0:
			samples.append(us)
	samples.sort()
	return Vector2(samples[14], samples[28])
