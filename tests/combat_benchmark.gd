extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const SnowMaiden = preload("res://game/bosses/snow_maiden.gd")
const PHYSICS_DELTA := 1.0 / 60.0
const FRAME_BUDGET_MS := PHYSICS_DELTA * 1000.0
const WARMUP := 60
const FRAMES := 240
const CROSSING_EVERY := 12
const FRONTIER_BOUNDARY := Vector3(48, 0, 96)
const KINDS: Array[StringName] = [&"skeleton", &"goblin", &"bat", &"werewolf", &"cultist", &"gargoyle", &"troll"]

var arena: Node
var rng := RandomNumberGenerator.new()
var frames: Array[float] = []
var cpu: Array[float] = []
var cpu_only := false
var linear := false
var local_hits_only := false
var tornado := false
var flood := false
var frontier := &""
var snow_wall_mode := &""
var _snow: SnowMaiden
var _active_ice_samples := 0
var _ice_guard_samples := 0
var _active_tornado_samples := 0
var _tornado_capture_samples := 0
var _both_floods_active_samples := 0
var _flood_exposure_samples := 0
var _load_center := Vector3.ZERO
var _crossing_totals: Array[float] = []
var _crossing_updates: Array[float] = []
var _sampled_new_chunks := 0
var stages: Array = [[], [], [], [], [], [], [], []]
var sustained := true
var drawn := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	cpu_only = "--cpu-only" in args
	linear = "--linear" in args
	local_hits_only = "--local-hits" in args
	tornado = "--tornado" in args
	flood = "--flood" in args
	for arg in args:
		if arg.begins_with("--snow-wall="):
			snow_wall_mode = StringName(arg.trim_prefix("--snow-wall="))
		if arg.begins_with("--frontier="):
			frontier = StringName(arg.trim_prefix("--frontier="))
			if frontier not in Biomes.ORDER:
				printerr("Unknown frontier biome: ", frontier)
				quit(2)
				return
	var split_elites := "--split-elites" in args
	var summon_elites := "--summon-elites" in args
	if snow_wall_mode != &"" and (snow_wall_mode not in [&"active", &"control"] or frontier != Biomes.FROST or linear):
		printerr("--snow-wall=active|control requires --frontier=frost and the normal crowd settings.")
		quit(2)
		return
	if cpu_only != (DisplayServer.get_name() == "headless"):
		printerr("Use --headless and --cpu-only together; the graphical benchmark requires a window.")
		quit(2)
		return
	if not cpu_only:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.render_loop_enabled = false
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		RenderingServer.frame_post_draw.connect(_record_draw)
		Engine.max_fps = 120
	rng.seed = 0x71a9fa
	arena = ARENA.instantiate()
	arena.profile_path = "user://benchmark-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 0x91247
	if frontier != &"":
		arena.biome = frontier
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.crowd_motion_enabled = not linear
	arena._rng.seed = 0x91247
	arena._loot_rng.seed = 0x44257
	for enemy in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	await physics_frame
	if frontier != &"":
		_load_center = FRONTIER_BOUNDARY
		_update_frontier(0)
	for i in range(500 if snow_wall_mode == &"" else 499):
		var point := Vector3(float(i % 25 - 12) * 0.95, 0, (floorf(i / 25.0) - 9.5) * 0.72)
		var enemy: Node = arena._spawn(KINDS[i % KINDS.size()], _load_center + point)
		if summon_elites and i < 8:
			arena._enemy_director.make_elite(arena, enemy, &"summon")
		elif split_elites and i % 35 < KINDS.size():
			arena._enemy_director.make_elite(arena, enemy, &"split")
		enemy.max_hp = 1000000
		enemy.hp = 1000000
	if snow_wall_mode != &"":
		_snow = SnowMaiden.new()
		_snow.setup(arena)
		arena._register_boss(_snow, _load_center + Vector3(5.0, 0.0, 2.0))
		_snow.max_hp = 1000000
		_snow.hp = 1000000
	arena._player.hp = 100000
	if tornado:
		arena._volumes.start(arena, Storm.TORNADO, _load_center + Vector3(5, 0, -2))
		arena._volumes._twisters.back().starts = arena._time
	if flood:
		for _i in range(2):
			arena._volumes.start(arena, Storm.FLOOD, _load_center, 1.0)
			var water: Variant = arena._volumes._floods.back()
			water.starts = arena._time - 30.0
			# Align the fully risen bands with the dense central crowd.
			water.origin.x = _load_center.x - 7.0
	arena._update_camera(1.0)
	var version: String = ProjectSettings.get_setting("application/config/version")
	if cpu_only:
		print("CPU_ENV version=%s platform=%s display=headless" % [version, OS.get_name()])
	else:
		print("BENCH_ENV version=%s platform=%s window=%dx%d world=%dx%d adapter=%s" % [
			version, OS.get_name(), root.size.x, root.size.y,
			arena._world_view.size.x, arena._world_view.size.y, RenderingServer.get_video_adapter_name(),
		])
	await _measure_load()
	_report_load(args, split_elites, summon_elites)
	arena.queue_free()
	await process_frame
	if not cpu_only:
		await create_timer(0.25).timeout
	var expected_draws := 0 if cpu_only else WARMUP + FRAMES
	quit(0 if sustained and drawn == expected_draws else 1)


func _measure_load() -> void:
	var previous := Time.get_ticks_usec()
	for frame in range(WARMUP + FRAMES):
		await process_frame
		if frame == WARMUP - 2 and snow_wall_mode == &"active":
			_snow._build_wall(_load_center)
			await physics_frame
		var started := Time.get_ticks_usec()
		var crossed := frontier != &"" and _update_frontier(frame)
		var crossing_cost := (Time.get_ticks_usec() - started) / 1000.0
		var split := _tick_load()
		if frontier != &"":
			arena._update_hud()
		var cost := (Time.get_ticks_usec() - started) / 1000.0
		if not cpu_only:
			RenderingServer.force_draw(true)
		var now := Time.get_ticks_usec()
		if frame >= WARMUP:
			var elapsed := (now - previous) / 1000.0
			if not cpu_only:
				frames.append(elapsed)
			if crossed:
				_crossing_totals.append(cost if cpu_only else elapsed)
				_crossing_updates.append(crossing_cost)
			cpu.append(cost)
			for i in range(stages.size()):
				stages[i].append(split[i])
			if _snow != null:
				_active_ice_samples += int(is_instance_valid(_snow._wall) and _snow._wall.visible
					and _snow._wall.collision_layer == 1 and arena._time < _snow._wall_end)
				_ice_guard_samples += int(arena._crowd_ice_rays)
			_sample_weather_load()
			sustained = sustained and arena._enemies.size() == 500 and _visible_count() == 500 and arena._shots.size() + arena._enemy_director._bolts.size() == 200 and arena._particles.active == 2000
		previous = now


func _sample_weather_load() -> void:
	if tornado and arena._volumes._twisters.size() == 1:
		var wind: Variant = arena._volumes._twisters[0]
		if arena._time >= wind.starts and arena._time < wind.ends and is_instance_valid(wind.fx):
			_active_tornado_samples += 1
			_tornado_capture_samples += int(not wind.links.is_empty())
	if not flood:
		return
	var active := 0
	for water in arena._volumes._floods:
		active += int(water.width > 0.0)
	if active == 2 and arena._volumes._floods.size() == 2:
		_both_floods_active_samples += 1
	for actor in arena._enemies:
		if actor.flood_sample == arena._volumes._flood_sample:
			_flood_exposure_samples += 1
			break


func _report_load(args: PackedStringArray, split_elites: bool, summon_elites: bool) -> void:
	if _snow != null:
		var expected := FRAMES if snow_wall_mode == &"active" else 0
		sustained = sustained and _active_ice_samples == expected and _ice_guard_samples == expected
		print("ICE_WALL mode=%s active_samples=%d guarded_samples=%d expected=%d" % [
			snow_wall_mode, _active_ice_samples, _ice_guard_samples, expected,
		])
	if frontier != &"":
		sustained = _report_crossings() and sustained
	if tornado:
		print("TORNADO_LOAD active_samples=%d capture_samples=%d expected=%d" % [
			_active_tornado_samples, _tornado_capture_samples, FRAMES,
		])
		sustained = sustained and _active_tornado_samples == FRAMES and _tornado_capture_samples > 0
	if flood:
		var submerged := 0
		for actor in arena._enemies:
			submerged += int(actor.flood_sample >= 0)
		print("FLOOD_LOAD overlaps=%d exposed_enemy_lifetimes=%d active_samples=%d exposure_samples=%d expected=%d" % [
			arena._volumes._floods.size(), submerged, _both_floods_active_samples, _flood_exposure_samples, FRAMES,
		])
		sustained = sustained and _both_floods_active_samples == FRAMES and _flood_exposure_samples == FRAMES
	cpu.sort()
	var mode := ("linear" if linear else "grid") + ("-local" if local_hits_only else "") + ("-tornado" if tornado else "") + ("-flood" if flood else "") + ("-split" if split_elites else "") + ("-summon" if summon_elites else "")
	var projectiles: int = arena._shots.size() + arena._enemy_director._bolts.size()
	if cpu_only:
		print("CPU_PERF mode=%s enemies=%d frustum_enemies=%d projectiles=%d particles=%d samples=%d scripted_p50_ms=%.3f scripted_p95_ms=%.3f scripted_p99_ms=%.3f" % [
			mode, arena._enemies.size(), _visible_count(), projectiles, arena._particles.active,
			cpu.size(), _percentile(cpu, 0.50), _percentile(cpu, 0.95), _percentile(cpu, 0.99),
		])
	else:
		_write_snapshot(args)
		_report_pacing()
		frames.sort()
		print("PERF mode=%s enemies=%d visible=%d projectiles=%d particles=%d frames=%d frame_p50_ms=%.3f frame_p95_ms=%.3f frame_p99_ms=%.3f scripted_p95_ms=%.3f" % [
			mode, arena._enemies.size(), _visible_count(), projectiles, arena._particles.active,
			FRAMES, _percentile(frames, 0.50), _percentile(frames, 0.95), _percentile(frames, 0.99), _percentile(cpu, 0.95),
		])
		print("RENDER frames_drawn=%d" % drawn)
	for samples in stages:
		samples.sort()
	print("STAGES enemies_p95_ms=%.3f grid_queries_p95_ms=%.3f player_shots_p95_ms=%.3f hostile_shots_p95_ms=%.3f refill_p95_ms=%.3f particles_p95_ms=%.3f batch_p95_ms=%.3f volume_p95_ms=%.3f sustained=%s" % [
		_percentile(stages[0], 0.95), _percentile(stages[1], 0.95), _percentile(stages[2], 0.95), _percentile(stages[3], 0.95), _percentile(stages[4], 0.95), _percentile(stages[5], 0.95), _percentile(stages[6], 0.95), _percentile(stages[7], 0.95), sustained,
	])


func _record_draw() -> void:
	drawn += 1


func _update_frontier(frame: int) -> bool:
	if frame % CROSSING_EVERY != 0:
		return false
	@warning_ignore("integer_division")
	var side := -1.0 if (frame / CROSSING_EVERY) % 2 == 0 else 1.0
	arena._player.position = _load_center + Vector3.RIGHT * (0.16 * side)
	var before: Array = arena._world._chunks.keys()
	var changed: bool = arena._world.follow(arena._player.position)
	if changed:
		arena._update_camera(1.0)
		var focus: Vector2i = arena._world._focus
		sustained = sustained and focus == Ruins.chunk_at(arena._player.position) and arena._world._chunks.size() == 9
		if frame >= WARMUP:
			for key in arena._world._chunks:
				_sampled_new_chunks += int(key not in before)
	return changed


func _report_crossings() -> bool:
	var expected := floori(float(FRAMES) / CROSSING_EVERY)
	if _crossing_totals.is_empty():
		return false
	_crossing_totals.sort()
	_crossing_updates.sort()
	if cpu_only:
		print("CPU_FRONTIER biome=%s crossings=%d expected=%d chunks_built=%d crossing_update_p95_ms=%.3f crossing_scripted_p95_ms=%.3f" % [
			frontier, _crossing_totals.size(), expected, _sampled_new_chunks,
			_percentile(_crossing_updates, 0.95), _percentile(_crossing_totals, 0.95),
		])
		return _crossing_totals.size() == expected and _sampled_new_chunks == 3 * expected
	var over := 0
	for elapsed in _crossing_totals:
		over += int(elapsed > FRAME_BUDGET_MS)
	print("FRONTIER_COMBAT biome=%s crossings=%d expected=%d chunks_built=%d crossing_update_p95_ms=%.3f crossing_frame_p95_ms=%.3f crossing_frame_max_ms=%.3f crossing_over_budget=%d" % [
		frontier, _crossing_totals.size(), expected, _sampled_new_chunks, _percentile(_crossing_updates, 0.95),
		_percentile(_crossing_totals, 0.95), _crossing_totals.back(), over,
	])
	return _crossing_totals.size() == expected and _sampled_new_chunks == 3 * expected


func _report_pacing() -> void:
	var over := 0
	var consecutive := 0
	var longest := 0
	for elapsed in frames:
		if elapsed > FRAME_BUDGET_MS:
			over += 1
			consecutive += 1
			longest = maxi(longest, consecutive)
		else:
			consecutive = 0
	print("PACING budget_ms=%.3f samples=%d over_budget=%d longest_streak=%d" % [FRAME_BUDGET_MS, frames.size(), over, longest])


func _visible_count() -> int:
	var visible := 0
	for actor in arena._enemies:
		visible += int(arena._camera.is_position_in_frustum(actor.position + Vector3.UP * 0.62))
	return visible


func _tick_load() -> Array[float]:
	var started := Time.get_ticks_usec()
	arena._time += PHYSICS_DELTA
	arena._tick_enemies(PHYSICS_DELTA)
	for actor in arena._enemies:
		var at: Vector3 = actor.position - _load_center
		# Retain edge cases in view for every measured frame in this fixture.
		if absf(at.x) > 12.8 or absf(at.z) > 7.25 or absf(at.y) > 1.0:
			actor.position = _load_center + Vector3(clampf(at.x, -12.8, 12.8), 0.0, clampf(at.z, -7.25, 7.25))
	var enemy_end := Time.get_ticks_usec()
	if not linear:
		arena._enemy_grid.rebuild(arena._enemies)
	if not local_hits_only:
		for _query in range(14):
			arena._nearest_enemy(arena._player.position, 8.2, true)
	var query_end := Time.get_ticks_usec()
	arena._tick_shots(PHYSICS_DELTA, not local_hits_only)
	var ally_end := Time.get_ticks_usec()
	arena._enemy_director.advance_attacks(arena, PHYSICS_DELTA)
	var hostile_end := Time.get_ticks_usec()
	while arena._shots.size() + arena._enemy_director._bolts.size() < 200:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		arena._spawn_shot(Build.ARCANE, null, direction)
	var missile_end := Time.get_ticks_usec()
	if tornado or flood:
		arena._volumes.advance(arena, PHYSICS_DELTA)
	var volume_end := Time.get_ticks_usec()
	arena._particles.advance(PHYSICS_DELTA)
	while arena._particles.active < 2000:
		var at := _load_center + Vector3(rng.randf_range(-12.0, 12.0), 0.30, rng.randf_range(-6.0, 6.0))
		arena._particles.burst(at, Color("#d2a6f5"), 16, rng.randf_range(0.28, 0.7))
	var particles_end := Time.get_ticks_usec()
	arena._sync_crowd_visuals()
	return [(enemy_end - started) / 1000.0, (query_end - enemy_end) / 1000.0, (ally_end - query_end) / 1000.0, (hostile_end - ally_end) / 1000.0, (missile_end - hostile_end) / 1000.0, (particles_end - volume_end) / 1000.0, (Time.get_ticks_usec() - particles_end) / 1000.0, (volume_end - missile_end) / 1000.0]


func _percentile(values: Array, quantile: float) -> float:
	return values[clampi(ceili(values.size() * quantile) - 1, 0, values.size() - 1)]


func _write_snapshot(args: PackedStringArray) -> void:
	for arg in args:
		if arg.ends_with(".png"):
			var image := root.get_texture().get_image()
			image.resize(1440, 810, Image.INTERPOLATE_NEAREST)
			image.save_png(arg)
