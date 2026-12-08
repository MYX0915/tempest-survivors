extends SceneTree

const Ruins = preload("res://game/ruins.gd")
const Biomes = preload("res://game/biomes.gd")
const ARENA := preload("res://game/arena.tscn")
const WARMUP := 12
const SAMPLES := 96
const MAX_CPU_CROSSINGS := 8192
const CPU_CHECKPOINT := 256
const FRAME_BUDGET_MS := 1000.0 / 60.0
var _cpu_only := false
var _cpu_crossings := SAMPLES


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_cpu_only = "--cpu-only" in OS.get_cmdline_user_args()
	if _cpu_only != (DisplayServer.get_name() == "headless"):
		printerr("Use --headless and --cpu-only together; graphical timing requires a window.")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--crossings="):
			continue
		var value := arg.trim_prefix("--crossings=")
		if not _cpu_only or not value.is_valid_int() or value.to_int() < 1 or value.to_int() > MAX_CPU_CROSSINGS:
			printerr("--crossings requires headless --cpu-only and an integer in 1..", MAX_CPU_CROSSINGS)
			quit(2)
			return
		_cpu_crossings = value.to_int()
	if not _cpu_only:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.render_loop_enabled = false
	var battle_view := "--battle-view" in OS.get_cmdline_user_args()
	var camera: Camera3D
	if not battle_view and not _cpu_only:
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 23.0
		root.add_child(camera)
		camera.make_current()
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-58, -25, 0)
		root.add_child(light)
	var bounded := true
	for biome: StringName in Biomes.ORDER:
		bounded = await _measure(biome, camera, battle_view) and bounded
	if battle_view and not _cpu_only:
		await create_timer(0.3).timeout
	quit(0 if bounded else 1)


func _measure(biome: StringName, camera: Camera3D, battle_view: bool) -> bool:
	var arena: Node
	var world: Ruins
	if battle_view:
		arena = ARENA.instantiate()
		arena.biome = biome
		arena.run_seed_override = 71342
		arena.profile_path = "user://frontier-benchmark-%d.cfg" % OS.get_process_id()
		root.add_child(arena)
		arena.set_physics_process(false)
		world = arena._world
	else:
		world = Ruins.new()
		world.configure(biome, 71342)
		root.add_child(world)
	if _cpu_only:
		return await _measure_cpu(biome, arena, world)
	var follow_ms: Array[float] = []
	var draw_ms: Array[float] = []
	var frame_ms: Array[float] = []
	var bounded := true
	var new_chunks := 0
	var peak_chunks := 0
	var over_budget := 0
	var previous := Time.get_ticks_usec()
	for step in range(1, WARMUP + SAMPLES + 1):
		await process_frame
		var key := Vector2i(step, floori(float(step) / 2.0))
		var focus := Vector3(key.x, 0, key.y) * Ruins.CHUNK_SIZE
		var before := world._chunks.keys()
		var start := Time.get_ticks_usec()
		var followed := world.follow(focus)
		var cost := (Time.get_ticks_usec() - start) / 1000.0
		if battle_view:
			arena._player.position = focus
			arena._update_camera(1.0)
			arena._update_hud()
		else:
			camera.position = focus + Vector3(0, 16, 13)
			camera.look_at(focus)
		var draw_start := Time.get_ticks_usec()
		RenderingServer.force_draw(true)
		var now := Time.get_ticks_usec()
		if step > WARMUP:
			follow_ms.append(cost)
			draw_ms.append((now - draw_start) / 1000.0)
			var elapsed := (now - previous) / 1000.0
			frame_ms.append(elapsed)
			over_budget += int(elapsed > FRAME_BUDGET_MS)
			var loaded := world._chunks.size()
			peak_chunks = maxi(peak_chunks, loaded)
			bounded = bounded and followed and loaded == 9 and world._focus == key
			for chunk in world._chunks:
				new_chunks += int(chunk not in before)
		previous = now
	follow_ms.sort()
	draw_ms.sort()
	frame_ms.sort()
	print("FRONTIER biome=%s crossings=%d chunks_built=%d peak_loaded=%d follow_p50_ms=%.3f follow_p95_ms=%.3f frame_p95_ms=%.3f" % [
		biome, SAMPLES, new_chunks, peak_chunks, _percentile(follow_ms, 0.50), _percentile(follow_ms, 0.95), _percentile(frame_ms, 0.95),
	])
	var render_size := Vector2i(root.size)
	if battle_view:
		render_size = arena._world_view.size
	print("FRONTIER_RENDER mode=%s biome=%s size=%dx%d draw_p95_ms=%.3f frame_over_budget=%d" % [
		"battle" if battle_view else "terrain", biome, render_size.x, render_size.y,
		_percentile(draw_ms, 0.95), over_budget,
	])
	if battle_view:
		arena.queue_free()
	else:
		world.queue_free()
	await process_frame
	return bounded and new_chunks == SAMPLES * 4


func _measure_cpu(biome: StringName, arena: Node, world: Ruins) -> bool:
	var stream_ms: Array[float] = []
	var update_ms: Array[float] = []
	var retired: Array[WeakRef] = []
	var retired_chunks := 0
	var peak := 0
	var caches := Vector3i.ZERO
	var valid := true
	for step in range(1, WARMUP + _cpu_crossings + 1):
		await process_frame
		valid = _retired_freed(retired) and valid
		retired.clear()
		var completed := step - WARMUP - 1
		if _cpu_crossings > SAMPLES and completed >= 0 and completed % CPU_CHECKPOINT == 0:
			_print_cpu_checkpoint(biome, completed, retired_chunks, world._chunks.size())
		var key := Vector2i(step, floori(float(step) / 2.0))
		var focus := Vector3(key.x, 0, key.y) * Ruins.CHUNK_SIZE
		var previous := world._chunks.duplicate()
		var start := Time.get_ticks_usec()
		var followed := world.follow(focus)
		var streamed := Time.get_ticks_usec()
		if arena != null:
			arena._player.position = focus
			arena._update_camera(1.0)
			arena._update_hud()
		var finished := Time.get_ticks_usec()
		if step == WARMUP:
			caches = _cache_sizes(world)
		if step <= WARMUP:
			continue
		stream_ms.append((streamed - start) / 1000.0)
		update_ms.append((finished - start) / 1000.0)
		peak = maxi(peak, world._chunks.size())
		valid = followed and world._focus == key and _loaded_sites_match(world) and _cache_sizes(world) == caches and valid
		for old in previous:
			if world._chunks.has(old):
				continue
			retired_chunks += 1
			valid = _track_retired(world, previous[old], retired) and valid
	await process_frame
	if _cpu_crossings > SAMPLES:
		_print_cpu_checkpoint(biome, _cpu_crossings, retired_chunks, world._chunks.size())
	# The walk alternates cardinal and diagonal crossings, retiring three then five chunks.
	var expected := _cpu_crossings * 4 - (_cpu_crossings % 2)
	valid = _retired_freed(retired) and retired_chunks == expected and valid
	if not valid:
		printerr("FAIL: frontier chunk, collider or resource lifetime invariant for ", biome)
	stream_ms.sort()
	update_ms.sort()
	print("FRONTIER_CPU mode=%s biome=%s crossings=%d chunks_retired=%d peak_loaded=%d meshes=%d materials=%d shapes=%d stream_p95_ms=%.3f update_p95_ms=%.3f" % [
		"battle" if arena != null else "terrain", biome, stream_ms.size(), retired_chunks, peak, caches.x, caches.y, caches.z,
		_percentile(stream_ms, 0.95), _percentile(update_ms, 0.95),
	])
	if arena != null:
		arena.queue_free()
	else:
		world.queue_free()
	await process_frame
	return valid


func _print_cpu_checkpoint(biome: StringName, crossings: int, retired: int, loaded: int) -> void:
	print("FRONTIER_CHECKPOINT biome=%s crossings=%d chunks_retired=%d loaded=%d nodes=%d" % [
		biome, crossings, retired, loaded, get_node_count(),
	])


func _loaded_sites_match(world: Ruins) -> bool:
	if world._chunks.size() != 9 or world._frontier_sites.size() != 9:
		return false
	for key in world._chunks:
		var gap := (key - world._focus).abs()
		if gap.x > 1 or gap.y > 1 or not world._frontier_sites.has(key):
			return false
	for key in world._frontier_altars:
		if not world._chunks.has(key) or world._frontier_altars[key].get_parent() != world._chunks[key]:
			return false
	return true


func _cache_sizes(world: Ruins) -> Vector3i:
	return Vector3i(world._frontier_box_meshes.size(), world._frontier_box_materials.size(), world._frontier_box_shapes.size())


func _track_retired(world: Ruins, chunk: Node3D, retired: Array[WeakRef]) -> bool:
	retired.append(weakref(chunk))
	var valid := chunk.get_parent() == null and chunk.is_queued_for_deletion()
	for view in chunk.get_children():
		if not view.has_meta("solid_size"):
			continue
		var point: Vector3 = view.position
		valid = not world.crowd_walls.contains(point) and not world.crowd_walls.blocks_ray(point + Vector3.UP * 8.0, point) and valid
		for child in view.get_children():
			if child is StaticBody3D:
				retired.append(weakref(child))
				valid = not child.is_inside_tree() and valid
	return valid


func _retired_freed(retired: Array[WeakRef]) -> bool:
	return retired.all(func(entry: WeakRef) -> bool: return entry.get_ref() == null)


func _percentile(samples: Array[float], quantile: float) -> float:
	return samples[ceili(quantile * samples.size()) - 1]
