extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const Build = preload("res://game/run_build.gd")
const Collapse = preload("res://game/hazards/ice_collapse.gd")
const DangerRing = preload("res://game/hazards/danger_ring.gd")

const FIELD := Vector3(-160, 0, 128)
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_collapse()
	await _test_lifted_enemy_at_impact(false)
	await _test_lifted_enemy_at_impact(true)
	await _test_off_step_snow_onset(false)
	await _test_off_step_snow_onset(true)
	await _test_cancel()
	await _test_settlement_cancels_regional_weather()
	await _test_collapse_settles_by_reflection(false)
	await _test_collapse_settles_by_reflection(true)
	for gap in [-0.005, 0.0, 0.005]:
		await _test_snow_handoff(gap)
	for handoff in [false, true]:
		for ends_after_strike in [-0.004, 0.0, 0.004]:
			await _test_locked_collapse_at_snow_end(handoff, ends_after_strike)
	for boundary in ["impact", "snow_end", "gap", "touching"]:
		await _test_warning_during_upgrade(boundary)
	await _test_no_double_break()
	await _test_no_double_break(false)
	await _test_step_off_at_deadline(true)
	await _test_step_off_at_deadline(false)
	await _test_footing_interrupted_by_quake(true)
	await _test_footing_interrupted_by_quake(false)
	await _test_lethal_footing()
	await _test_unloaded_ice(false)
	await _test_unloaded_ice(true)
	for message in _failures:
		printerr("FAIL: ", message)
	if _failures.is_empty():
		print("PASS: frost ice collapse warning, factions and cover, conductive pools, offscreen fracture, post-movement footing, and cancellation.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_collapse() -> void:
	var arena := await _fixture()
	var site: Variant = arena._world.frontier_site_at(FIELD)
	var center: Vector3 = site.at
	var ground: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	var flying: Node = arena._spawn(&"bat", center)
	var outside: Node = arena._spawn(&"troll", center + Vector3.RIGHT * 3.5)
	var wall := center + Vector3(0.5, 0.6, 0.0)
	arena._world.block(wall, Vector3(0.2, 1.2, 0.95), Color.WHITE, true)
	arena._crowd_static_rays = true
	_check(arena._wall_between(center, ground.position), "solid cover exists between player and monster")
	arena._player.position = center
	arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 3.0)
	_advance(arena, 6.99)
	var event: Collapse = arena._regional_weather.ice_collapse
	_check(event.warning_region() == Vector3.ZERO, "no collapse warning during the initial delay")
	_advance(arena, 7.0)
	_check(event.warning_region() == Vector3(center.x, center.z, site.radius), "both storms share a single warning aimed at the intact sheet")
	for child in arena.get_children():
		_check(not (child is DangerRing and Vector2(child.position.x, child.position.z) == Vector2(center.x, center.z)), "ice warning must not also draw in the world viewport")
	_check(not arena._is_water_at(center), "a locked ice warning does not make water early")
	arena._update_hud()
	_check(arena._hud._ice_warning.visible and arena._hud._ice_warning.get_index() > arena._hud._field_mask.get_index(), "projected warning stays above the blizzard fog")
	_check(arena._hud._ice_warning.get_index() < arena._hud.player_silhouette.get_index(), "the ice warning is under the player's body and outline")
	_check(arena._hud._pending_weather.visible and arena._hud._pending_weather.text.contains("冰崩 2秒"), "locked collapse gets its own actual countdown")
	await _capture(arena)
	await _test_rendered_ring_overlap(arena)
	arena._player.position = site.hearth.position.slide(Vector3.UP)
	arena._terrain.refresh_warmth(arena)
	arena._player.position = center
	_advance(arena, 8.59)
	arena._update_hud()
	_check(arena._player.hp == 100 and ground.hp == 300, "telegraph does not deal damage early")
	_check(arena._hud._pending_weather.visible and arena._hud._pending_weather.text.contains("冰崩 1秒"), "countdown follows the strike time")
	_advance(arena, 8.6)
	arena._update_hud()
	_check(arena._terrain.warm(arena._time) and arena._player.hp == 84, "warmth protects against cold ticks, not the mechanical collapse")
	_check(arena._journal.last_hit == &"ice_collapse" and arena._journal.damage_taken[&"ice_collapse"] == 16, "the journal distinguishes collapse from cold damage")
	_check(ground.hp == 268 and flying.hp == 15 and outside.hp == 300, "collapse hits ground enemies through cover but not flyers or enemies outside")
	_check(event.warning_region() == Vector3.ZERO and arena._is_water_at(center) and arena._ground_speed(center) == 0.6, "struck sheet becomes a real conductive slow-water pool")
	_check(not arena._hud._pending_weather.visible and not arena._hud._ice_warning.visible, "impact clears the countdown and ring in the same frame")
	var connected: RefCounted = arena._conductive_water_at(center)
	_check(connected.contains(ground.position), "lightning can conduct through the new water")
	arena._world.follow(-FIELD)
	arena._world.follow(FIELD)
	_check(arena._world.frontier_site_at(center).broken and arena._is_water_at(center), "collapse persists through chunk unload and reload")
	await _dispose(arena)


func _test_lifted_enemy_at_impact(lands: bool) -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	arena._update_camera(1.0)
	var target: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	var deadline: float = arena._regional_weather.ice_collapse._strike_at
	var elapsed := 1.0 if lands else 0.5
	arena._time = deadline - elapsed
	arena._build.weapons[Build.BONE] = Build.WEAPON_CAP
	arena._build.passives[Build.TATTOO] = 6
	_check(arena._elemental._cast_bone(arena) and target.lift_time == 1.0,
		"the evolved earth spell lifts the troll above the marked sheet")
	var spell_hp: int = target.hp
	target.advance(Vector3.ZERO, 0.0, elapsed)
	_advance(arena, deadline)
	_check(arena._is_water_at(center) and arena._player.hp == 84,
		"the sheet still collapses and hits the player while checking the troll's footing")
	_check(target.hp == spell_hp - (32 if lands else 0),
		"ice collapse only hits the lifted troll once it lands (landed at impact=%s)" % lands)
	await _dispose(arena)


func _test_off_step_snow_onset(first_sample_past_warning: bool) -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var scheduled: float = snow.starts + collapse.FIRST_DELAY
	if not first_sample_past_warning:
		_advance(arena, snow.starts + 0.01)
		_check(is_equal_approx(collapse._next_warning, scheduled), "ice-collapse delay uses snow onset, not the first physics sample")
		_advance(arena, scheduled - 0.001)
		_check(collapse.warning_region() == Vector3.ZERO, "no warning before four continuous seconds")
	var lock_at := scheduled + (0.01 if first_sample_past_warning else 0.0)
	_advance(arena, lock_at)
	_check(collapse.warning_region() != Vector3.ZERO and is_equal_approx(collapse.warning_left(lock_at), collapse.WARNING),
		"the warning appears on schedule or on the first later sample and receives its full lead")
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "locking a warning does not collapse ice early")
	await _dispose(arena)


func _test_rendered_ring_overlap(arena: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	var ring: Sprite2D = arena._hud._ice_warning
	var player: Sprite2D = arena._hud.player_silhouette
	var original := player.position
	# Place the real player sprite across a projected ice-circle edge.
	player.position = (ring.position + Vector2(ring.texture.get_width() * ring.scale.x * 0.5 - 2.0, 0.0)).round()
	var center := Vector2i(player.position)
	var both := await _logical_frame()
	var args := OS.get_cmdline_user_args()
	if args.size() > 3:
		_check(root.get_texture().get_image().save_png(args[3]) == OK, "rendered ice-ring overlap is saved at native output size")
	ring.hide()
	var player_only := await _logical_frame()
	player.hide()
	var background := await _logical_frame()
	ring.show()
	var ring_only := await _logical_frame()
	player.show()
	player.position = original
	var overlapping := 0
	var unobstructed := 0
	var ring_visible := 0
	for y in range(center.y - 20, center.y + 20):
		for x in range(center.x - 20, center.x + 20):
			var pixel := Vector2i(x, y)
			var bare := background.get_pixelv(pixel)
			var painted := player_only.get_pixelv(pixel)
			if ring_only.get_pixelv(pixel) == bare:
				continue
			if painted != bare:
				overlapping += 1
				unobstructed += int(both.get_pixelv(pixel) == painted)
			else:
				ring_visible += int(both.get_pixelv(pixel) == ring_only.get_pixelv(pixel))
	_check(overlapping >= 10 and unobstructed == overlapping, "ice-ring pixels never overwrite the outlined player (%d/%d)" % [unobstructed, overlapping])
	_check(ring_visible >= 10, "the warning is still visible outside the player's silhouette")
	print("ICE_LAYER overlap=%d player_preserved=%d exposed_ring=%d" % [overlapping, unobstructed, ring_visible])


func _logical_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(480, 270, Image.INTERPOLATE_NEAREST)
	return frame


func _test_snow_handoff(gap: float) -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	snow.ends = 33.0
	_advance(arena, snow.starts)
	arena._time = snow.ends - 3.0 + gap
	var next: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 31.8)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	_check(collapse.warning_region() != Vector3.ZERO, "the first storm has a pending ice warning")
	_advance(arena, 32.995)
	var before: int = arena._player.hp
	var deadline := collapse._strike_at
	_advance(arena, 33.01)
	arena._update_hud()
	_check(arena._player.hp == before - 5 and arena._regional_weather.blizzard_live(arena._time), "the last old cold tick is not lost and the second storm is already live")
	if gap > 0.0:
		_check(collapse.warning_region() == Vector3.ZERO and not arena._regional_weather._cold_damaging, "an actual gap clears the prior storm's ice warning and restarts cold grace")
		_check(is_equal_approx(arena._regional_weather._next_cold_tick, next.starts + 11.0) and is_equal_approx(arena._combos.snow_ended_at, snow.ends), "a separate storm times its first tick from its own onset")
		_check(is_equal_approx(collapse._next_warning, next.starts + collapse.FIRST_DELAY), "a separate storm times collapse grace from its own onset")
		_check(not arena._hud._ice_warning.visible and arena._hud._warmth.text.contains("严寒 11 秒后扣血"), "the HUD replaces the old ring with the new cold countdown")
		_advance(arena, deadline)
		_check(arena._player.hp == before - 5 and not arena._is_water_at(center), "the disconnected storm cannot land the old ice warning")
	else:
		_check(collapse._strike_at == deadline and arena._regional_weather._cold_damaging and arena._regional_weather._next_cold_tick == 34.0 and arena._combos.snow_ended_at < 0.0, "overlapping or exactly touching storms share the old warning and cold cadence")
		_advance(arena, deadline)
		_check(arena._player.hp == before - 21 and arena._is_water_at(center), "a continuous storm still collapses the locked ice sheet on time")
	await _dispose(arena)


func _test_locked_collapse_at_snow_end(handoff: bool, ends_after_strike: float) -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	var foe: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	_advance(arena, snow.starts)
	_advance(arena, 7.0)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var deadline := collapse._strike_at
	_check(deadline < INF, "a real sheet has a fully armed ice warning")
	snow.ends = deadline + ends_after_strike
	var next_start := INF
	if handoff:
		next_start = snow.ends + 0.003
		arena._time = next_start - 3.0
		arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, deadline - 0.008)
	_advance(arena, deadline + 0.008)
	var lands := ends_after_strike > 0.0
	_check(arena._is_water_at(center) == lands and arena._player.hp == (84 if lands else 100)
		and foe.hp == (268 if lands else 300),
		"only a locked strike before snowfall ends lands on both sides (handoff=%s, offset=%s)" % [handoff, ends_after_strike])
	_check(collapse.warning_region() == Vector3.ZERO and collapse._next_warning == next_start + collapse.FIRST_DELAY,
		"old warning retires and only a new snow segment restarts the scheduling grace")
	_advance(arena, deadline + 0.016)
	_check(foe.hp == (268 if lands else 300), "settling the crossed deadline cannot strike twice")
	await _dispose(arena)


func _test_cancel() -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	var event: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	arena._add_meteor(center + Vector3.RIGHT * 4.0)
	arena._update_hud()
	_check(arena._hud._pending_weather.text.contains("陨石雨 3秒") and arena._hud._pending_weather.text.contains("冰崩 2秒"), "ice countdown can share the warning row with an incoming meteor")
	await _capture(arena, 1)
	event.cancelled = true
	_advance(arena, 7.5)
	arena._update_hud()
	_check(not arena._hud._pending_weather.visible and not arena._hud._ice_warning.visible, "ending the snow removes both the countdown and ring")
	_check(arena._hud.warning.text == "陨石即将落地 · 3 秒", "cancelling ice does not suppress the unrelated meteor countdown")
	await _capture(arena, 2)
	_advance(arena, 8.7)
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "ending the last snow source cancels a pending collapse without damage")
	_check(arena._regional_weather.ice_collapse.warning_region() == Vector3.ZERO, "cancellation clears visual and danger data")
	await _dispose(arena)


func _test_warning_during_upgrade(boundary: String) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture()
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var deadline := collapse._strike_at
	var pause_at := deadline + 0.008 if boundary == "impact" else deadline - 0.40
	if boundary != "impact":
		snow.ends = pause_at - 0.008
	if boundary in ["gap", "touching"]:
		arena._time = snow.ends - 3.0 + (0.004 if boundary == "gap" else 0.0)
		arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, pause_at - STEP)
	arena._update_hud()
	_check(arena._hud._ice_warning.visible and arena._hud._pending_weather.text.contains("冰崩"),
		"the fixture first projects a real ice warning: " + boundary)
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	var preserve := boundary == "touching"
	_check(paused and arena._pending_weather_step > 0.0 and arena._player.hp == 100 and not arena._is_water_at(center),
		"picking up XP postpones only the actual collapse: " + boundary)
	_check(arena._hud._ice_warning.visible == preserve
		and (arena._hud._pending_weather.visible and arena._hud._pending_weather.text.contains("冰崩")) == preserve,
		"the ring and countdown share the same valid remaining warning during an upgrade: " + boundary)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	if boundary != "impact":
		_advance(arena, deadline + STEP)
	var lands := boundary in ["impact", "touching"]
	_check(arena._is_water_at(center) == lands and arena._player.hp == (84 if lands else 100),
		"resuming preserves the scheduled impact or cancellation: " + boundary)
	await _dispose(arena)


func _test_settlement_cancels_regional_weather() -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	var line: MeshInstance3D = quake.lines[0]
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var deadline := collapse._strike_at
	arena._update_hud()
	_check(deadline < INF and arena._hud._ice_warning.visible, "there is a live ice warning before settling")
	arena._confirm_final_clear(false)
	_check(arena._run_finished and not arena._hud._ice_warning.visible, "settlement immediately hides the projected collapse")
	_check(collapse.warning_region() == Vector3.ZERO and collapse._next_warning == INF, "settlement cancels locked and future ice collapses")
	_check(not arena._regional_weather.blizzard_live(arena._time) and not arena._regional_weather.has_ground_outlines()
		and line.is_queued_for_deletion(), "settlement retires regional weather and its ground geometry")
	arena._time = deadline + 3.0
	arena._tick_storm(3.0)
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "a cancelled warning cannot fracture the sheet")
	paused = false
	await _dispose(arena)


func _test_collapse_settles_by_reflection(abyss: bool) -> void:
	var arena := await _fixture()
	arena.abyss = abyss
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	arena._player.position = center
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Node = arena._final_boss
	boss.phase = 3
	boss.hp = 500
	var ground: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	var ground_hp: int = ground.hp
	arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 1203.0)
	_advance(arena, 1207.0)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	_check(collapse.warning_region().z > 0.0, "reflection fixture actually locks the collapse")
	_advance(arena, collapse._strike_at)
	_check(arena._final_cleared and arena._player.hp == 84 and arena._is_water_at(center),
		"the finishing ice collapse fractures the sheet and records the actual damage before reflection")
	if abyss:
		_check(not arena._run_finished and ground.hp == ground_hp - 32 and arena._regional_weather.blizzard_live(arena._time),
			"Abyss keeps the ongoing blizzard and resolves the other ground target")
	else:
		_check(arena._run_finished and arena._settlement_won and arena._journal.committed,
			"reflection settles and persists the standard win")
		_check(ground.hp == ground_hp and collapse._next_warning == INF and not arena._regional_weather.blizzard_live(arena._time),
			"settlement inside the collapse stops remaining damage and rescheduling")
	paused = false
	await _dispose(arena)


func _test_no_double_break(frontier := true) -> void:
	var arena := await _fixture()
	if not frontier:
		arena._world.follow(Vector3.ZERO)
	var near: Vector3 = arena._world.frontier_site_at(FIELD).at if frontier else Biomes.THIN_ICE[0]
	arena._player.position = near
	arena._regional_weather.start(arena, Storm.BLIZZARD, near)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var marked := collapse.warning_region()
	var center := Vector3(marked.x, 0.0, marked.y)
	_check(marked.z > 0.0 and Biomes.THIN_ICE.has(center) != frontier, "pressure test marks the intended region type")
	arena._player.position = center
	var cadence := collapse._next_warning
	arena._terrain.resolve_ice_footing(arena, 0.66)
	arena._update_hud()
	_check(arena._player.hp == 88, "ordinary pressure can break a warned sheet first")
	_check(collapse.warning_region() == Vector3.ZERO and not arena._hud._ice_warning.visible and not arena._hud._pending_weather.visible, "ordinary fracture immediately removes the locked warning")
	_check(collapse._next_warning == cadence, "cancelling a broken sheet does not begin a new collapse early")
	_advance(arena, 8.6)
	_check(arena._player.hp == 88 and arena._regional_weather.ice_collapse.warning_region() == Vector3.ZERO, "same sheet cannot collapse with damage twice")
	await _dispose(arena)


func _test_step_off_at_deadline(frontier: bool) -> void:
	var arena := await _fixture()
	if not frontier:
		arena._world.follow(Vector3.ZERO)
	var site: Variant = arena._world.frontier_site_at(FIELD) if frontier else null
	var center: Vector3 = site.at if frontier else Biomes.THIN_ICE[1]
	var radius: float = site.radius if frontier else Biomes.THIN_RADIUS
	var delta := 1.0 / 60.0
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	var shore := center + Vector3.RIGHT * (radius - 0.02)
	arena._player.position = shore
	if frontier:
		arena._terrain._frontier_ice_cell = site.cell
		arena._terrain._frontier_ice_stress = 0.64
	else:
		arena._terrain._thin_stress[1] = 0.64
	Input.action_press(&"move_east")
	arena._physics_process(delta)
	Input.action_release(&"move_east")
	var label := "frontier" if frontier else "authored"
	_check(not Biomes.circle_at(arena._player.position, center, radius), "%s fixture clears the edge in one real movement frame" % label)
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "%s ice stays intact when movement exits at the fracture deadline" % label)
	Input.action_press(&"move_west")
	arena._physics_process(delta)
	Input.action_release(&"move_west")
	var stress: float = arena._terrain._frontier_ice_stress if frontier else arena._terrain._thin_stress[1]
	_check(Biomes.circle_at(arena._player.position, center, radius) and is_equal_approx(stress, delta) and not arena._is_water_at(center), "%s reentry begins fresh stress on the landing frame" % label)
	for _frame in range(42):
		arena._physics_process(delta)
	_check(arena._player.hp == 88 and arena._is_water_at(center), "%s remaining on the ice still breaks it once and makes conductive water" % label)
	await _dispose(arena)


func _test_footing_interrupted_by_quake(frontier: bool) -> void:
	var arena := await _fixture()
	if not frontier:
		arena._world.follow(Vector3.ZERO)
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at if frontier else Biomes.THIN_ICE[1]
	var label := "frontier" if frontier else "authored"
	var delta := 1.0 / 60.0
	arena._player.position = center
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	arena._terrain.resolve_ice_footing(arena, 0.64)
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "%s sheet is still intact just short of the pressure limit" % label)
	_advance(arena, quake.starts)
	_check(arena._player.lift_time == 1.0, "the real quake lifts the player off the %s sheet without moving their ground projection" % label)
	arena._regional_weather.clear_battle_effects()
	for frame in range(60):
		arena._time += delta
		arena._tick_player(delta)
	_check(arena._player.lift_time <= 0.000001 and arena._player.hp == 100 and not arena._is_water_at(center), "%s ice remains intact through lift and landing" % label)
	for frame in range(37):
		arena._time += delta
		arena._tick_player(delta)
	_check(arena._player.hp == 100 and not arena._is_water_at(center), "%s no fracture before a fresh 0.65 seconds after landing" % label)
	for frame in range(3):
		arena._time += delta
		arena._tick_player(delta)
	_check(arena._player.hp == 88 and arena._is_water_at(center) and arena._journal.last_hit == &"thin_ice", "%s sustained pressure still breaks the sheet once and creates water" % label)
	await _dispose(arena)


func _test_lethal_footing() -> void:
	var arena := await _fixture()
	arena._world.follow(Vector3.ZERO)
	var center: Vector3 = Biomes.THIN_ICE[1]
	arena._player.position = center
	arena._player.hp = 12
	arena._terrain._thin_stress[1] = 0.64
	arena._spawn(&"troll", center + Vector3.RIGHT * 2.0)
	arena._physics_process(1.0 / 60.0)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"thin_ice" and arena._shots.is_empty(), "lethal pressure resolves before auto-casting")
	arena._physics_process(1.0 / 60.0)
	_check(arena._run_finished and not arena._settlement_won and arena._shots.is_empty(), "lethal footing settles as a loss without firing on the way down")
	paused = false
	await _dispose(arena)


func _test_unloaded_ice(cancel_snow: bool) -> void:
	var arena := await _fixture()
	var center: Vector3 = arena._world.frontier_site_at(FIELD).at
	var elite: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	elite.wave_chest = true
	arena._player.position = center
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	_advance(arena, 3.0)
	_advance(arena, 7.0)
	var collapse: Collapse = arena._regional_weather.ice_collapse
	var mark := collapse.warning_region()
	_check(mark.z > 0.0 and Vector2(mark.x, mark.y) == Vector2(center.x, center.z), "the warning locks the exact frontier sheet")
	arena._player.position = -FIELD
	arena._world.follow(arena._player.position)
	arena._retire_distant_enemies()
	await process_frame
	_check(arena._world.frontier_site_at(center) == null, "the warned chunk and its nodes are unloaded before impact")
	_check(not arena._terrain.break_ice_at(center), "ordinary foot pressure cannot fracture an unloaded sheet")
	_advance(arena, 8.59)
	_check(collapse.warning_region() == mark, "streaming alone cannot retarget or cancel the locked warning")
	snow.cancelled = cancel_snow
	_advance(arena, 8.6)
	_check(arena._world.frontier_site_at(center) == null and arena._player.hp == 100, "resolution does not reload the chunk or hurt the distant player")
	_check(arena._enemies.has(elite) and elite.hp == (300 if cancel_snow else 268), "collapse still hits a persistent ground elite but not if the snow ended")
	arena._world.follow(FIELD)
	var returned: Variant = arena._world.frontier_site_at(center)
	_check(returned.at == center and returned.broken == not cancel_snow and arena._is_water_at(center) == not cancel_snow, "returning observes only a completed collapse, even if its chunk was unloaded")
	if not cancel_snow:
		_check(arena._ground_speed(center) == 0.6 and arena._conductive_water_at(center).contains(center), "offscreen fracture restores both slow water and lightning conductivity")
		_check(not arena._terrain.break_ice_at(center), "a reloaded sheet cannot be broken twice")
	_check(collapse.warning_region() == Vector3.ZERO, "resolution or snow cancellation clears the old marker")
	await _dispose(arena)


func _advance(arena: Node, time: float) -> void:
	arena._time = time
	arena._regional_weather.advance(arena)


func _fixture() -> Node:
	var arena := SCENE.instantiate()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 21304
	arena.profile_path = "user://collapse-test-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._world.follow(FIELD)
	return arena


func _capture(arena: Node, slot := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame.save_png(args[slot]) == OK, "ice collapse preview saved")


func _dispose(arena: Node) -> void:
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
