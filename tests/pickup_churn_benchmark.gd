extends SceneTree

const NEARBY := 16
const WARMUP := 60
const SAMPLES := 240

class ChurnArena extends "res://game/arena.gd":
	var credited_xp := 0

	# Keep the benchmark in battle instead of opening thousands of upgrade cards.
	func _award_xp(amount: int) -> void:
		credited_xp += amount


class FarCacheArena extends ChurnArena:
	var wall_rays := 0

	func _wall_ray(a: Vector3, b: Vector3) -> bool:
		wall_rays += 1
		return super._wall_ray(a, b)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Pickup benchmark requires graphical rendering.")
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 120
	if "--far-cache-scan" in OS.get_cmdline_user_args():
		await _run_far_cache_scan()
		return
	var arena := ChurnArena.new()
	arena.profile_path = "user://pickup-benchmark-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._player.position = Vector3.ZERO
	for i in range(arena.MAX_DROPS - NEARBY):
		var at := Vector3(-4.2 + 0.54 * (i % 16), 0, -2.8 - floorf(i / 16.0) * 0.34)
		arena._drop_xp(at, 1)
		arena._drop_coins(at + Vector3.BACK * 0.15, 1)
	var ids := {}
	_spawn_batch(arena, ids)
	for node: Node3D in arena._orbs + arena._coin_drops:
		ids[node.get_instance_id()] = true
	var timings := PackedInt64Array()
	var valid := true
	for i in range(WARMUP + SAMPLES):
		await process_frame
		var start := Time.get_ticks_usec()
		arena._tick_orbs(0.0)
		arena._tick_coins()
		_spawn_batch(arena, ids)
		if i >= WARMUP:
			timings.append(Time.get_ticks_usec() - start)
		valid = valid and arena._orbs.size() == arena.MAX_DROPS and arena._coin_drops.size() == arena.MAX_DROPS
	var expected := (WARMUP + SAMPLES) * NEARBY
	valid = valid and arena.credited_xp == expected and arena._coins == expected
	timings.sort()
	print("PICKUPS visible_gems=%d visible_coins=%d collected_each=%d unique_icons=%d churn_p50_us=%d churn_p95_us=%d valid=%s" % [
		arena._orbs.size(), arena._coin_drops.size(), expected, ids.size(), timings[119], timings[227], valid,
	])
	arena.queue_free()
	await process_frame
	root.get_node("DesktopShutdown").request_close(0 if valid else 1)


func _run_far_cache_scan() -> void:
	var arena := FarCacheArena.new()
	arena.profile_path = "user://pickup-scan-benchmark-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var at := Vector3.ZERO
	arena._player.position = at
	for i in range(arena.MAX_DROPS):
		arena._drop_xp(Vector3(1.2, 0, (i % 16) * 0.03), 1)
	for i in range(1600):
		arena._xp_cache.bank(Vector3(-96 - i % 40, 0, 96 + i / 40.0), 1)
	var goal := at + Vector3.UP * 0.24
	var reach: float = arena._xp_pickup_reach()
	var samples := PackedInt64Array()
	var icons: Array = arena._orbs.duplicate()
	var baseline_rays := 0
	for i in range(WARMUP + SAMPLES):
		await process_frame
		arena._time = i
		if i == WARMUP:
			baseline_rays = arena.wall_rays
		var start := Time.get_ticks_usec()
		arena._restore_cached_xp(goal, reach)
		if i >= WARMUP:
			samples.append(Time.get_ticks_usec() - start)
	var valid := arena._orbs == icons and arena._xp_cache.magnetize(at).x == 1600 and arena.credited_xp == 0
	samples.sort()
	print("FAR_XP_CACHE visible_gems=%d cached_gems=1600 samples=%d wall_rays=%d scan_p95_us=%d valid=%s" % [
		arena._orbs.size(), samples.size(), arena.wall_rays - baseline_rays, samples[227], valid,
	])
	arena.queue_free()
	await process_frame
	root.get_node("DesktopShutdown").request_close(0 if valid else 1)


func _spawn_batch(arena: Node, ids: Dictionary) -> void:
	for i in range(NEARBY):
		var offset := Vector3((i % 4) * 0.05, 0, floorf(i / 4.0) * 0.05)
		arena._drop_xp(offset, 1)
		arena._drop_coins(offset, 1)
		ids[arena._orbs.back().get_instance_id()] = true
		ids[arena._coin_drops.back().get_instance_id()] = true
