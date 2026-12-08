extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Actor = preload("res://game/actor.gd")
const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const Storm = preload("res://game/storm.gd")
const Build = preload("res://game/run_build.gd")
const Meta = preload("res://game/meta_progression.gd")
const Profile = preload("res://game/profile.gd")
const Soundscape = preload("res://game/soundscape.gd")
const LightningArcs = preload("res://game/hazards/lightning_arcs.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const ConductiveWater = preload("res://game/hazards/conductive_water.gd")
const FxPool = preload("res://game/fx_pool.gd")
const SpellFireZone = preload("res://game/spell_fire_zone.gd")
const Volume = preload("res://game/hazards/volume_weather.gd")
const SnowMaiden = preload("res://game/bosses/snow_maiden.gd")

var failures: Array[String] = []
var previews: Array[Image] = []
var _path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_path = args[0]
	await _test_tornado()
	await _test_overlapping_tornado_escape()
	for whole_event_ends in [false, true]:
		await _test_escape_at_release(whole_event_ends, false)
		await _test_escape_at_release(whole_event_ends, true)
		await _test_release_presentation_on_upgrade(whole_event_ends, false)
	await _test_release_presentation_on_upgrade(true, true)
	await _test_overlapping_tornado_release(true)
	await _test_overlapping_tornado_release(false)
	for release in ["event", "link", "distance"]:
		await _test_release_frame_blocks_new_hold(release, false)
		await _test_release_frame_blocks_new_hold(release, true)
	await _test_last_throw_after_event()
	for vortex_expires: bool in [true, false]:
		for offset: float in [-0.004, 0.0, 0.004]:
			await _test_last_pull_tick(vortex_expires, offset)
	await _test_last_pull_tick(true, 0.004, true, true)
	await _test_last_pull_tick(false, 0.004, true, true)
	await _test_throw_wall_for_flyer(&"bat", false, false)
	await _test_throw_wall_for_flyer(&"gargoyle", true, false)
	await _test_throw_wall_for_flyer(&"bat", true, true)
	await _test_expired_flyer_throw()
	await _test_throw_does_not_reuse_prior_wall()
	await _test_revival_clears_tornado_capture()
	await _test_revival_clears_tornado_throw()
	await _test_fire_tornado(args[4] if args.size() > 4 else "")
	await _test_fire_trail_during_escape()
	for offset: float in [-0.004, 0.0, 0.004]:
		await _test_last_scorch_tick(offset)
	await _test_last_scorch_tick(0.004, true)
	await _test_last_scorch_tick(0.004, true, 0.002)
	await _test_last_scorch_tick(0.004, true, 0.004)
	await _test_last_scorch_tick(0.004, false, 0.006)
	await _test_last_scorch_tick(0.004, false, INF, true)
	await _test_last_scorch_tick(0.004, true, INF, false, true)
	await _test_tornado_loss_source(&"tornado_pull", "龙卷吸入")
	await _test_tornado_loss_source(&"fire_tornado_pull", "火龙卷吸入")
	await _test_tornado_loss_source(&"tornado_escape", "龙卷挣脱")
	await _test_tornado_loss_source(&"tornado_collision", "龙卷甩飞碰撞")
	await _test_tornado_loss_source(&"fire_tornado_trail", "火龙卷地火")
	await _test_acid_onset_priority()
	await _test_acid_onset_with_player_fire()
	await _test_acid_expiry_with_player_fire(false)
	await _test_acid_expiry_with_player_fire(true)
	await _test_flood_and_net()
	await _test_mixed_water_network(args[3] if args.size() > 3 else "")
	for offset: float in [-0.004, 0.0, 0.004]:
		await _test_lightning_at_water_expiry(offset, false)
		await _test_lightning_at_water_expiry(offset, true)
	await _test_lightning_at_water_expiry(-0.004, false, true)
	await _test_lightning_at_water_expiry(-0.004, true, true)
	await _test_lightning_at_water_onset(false)
	await _test_lightning_at_water_onset(true)
	await _test_spell_water_expiry_frame()
	await _test_channel_boundary()
	for frontier: bool in [false, true]:
		for rising: bool in [false, true]:
			for offset: float in [-0.004, 0.0, 0.004]:
				await _test_lightning_at_tide(frontier, rising, offset)
	await _test_lightning_at_tide(false, false, -0.004, true)
	_test_water_geometry()
	await _test_net_arc_pool()
	await _test_net_arc_hit_budget()
	await _test_player_flood_exposure()
	await _test_enemy_flood_exposure()
	await _test_flood_interrupted_by_lift()
	await _test_flood_retreat()
	await _test_flood_movement_frame()
	await _test_flood_survival_achievement()
	await _test_acid_timing_after_upgrade(false)
	await _test_acid_timing_after_upgrade(true)
	await _test_magma_exposure_at_upgrade_boundary(false)
	await _test_magma_exposure_at_upgrade_boundary(true)
	await _test_quake_presentation_at_upgrade()
	for kind in [Storm.TORNADO, Storm.FLOOD, Storm.QUAKE, Storm.MAGMA]:
		await _test_expired_regional_status(kind)
	await _test_timeline()
	await _test_natural_cadence()
	await _test_natural_rotation_after_skips()
	if not _path.is_empty() and previews.size() == 2:
		var sheet := Image.create_empty(960, 270, false, Image.FORMAT_RGBA8)
		sheet.blit_rect(previews[0], Rect2i(0, 0, 480, 270), Vector2i.ZERO)
		sheet.blit_rect(previews[1], Rect2i(0, 0, 480, 270), Vector2i(480, 0))
		sheet.resize(1920, 540, Image.INTERPOLATE_NEAREST)
		_check(sheet.save_png(_path) == OK, "hazard preview saved")
	for message in failures:
		printerr("FAIL: ", message)
	if failures.is_empty():
		print("PASS: tornado capture, throw and revival, shared flood exposure, per-event flood survival, water-net combo, timed overlaps, and hazard frequency.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_flood_survival_achievement() -> void:
	for scenario in ["tide", "overlap", "revival", "level-up"]:
		var biome := Biomes.KING if scenario == "tide" else Biomes.WOODS
		var arena := await _fixture(biome, 71342, "flood-achievement-" + scenario)
		arena._spawn_wait = 9999.0
		arena._goblin_at = 9999.0
		arena._enemy_director.spawning = false
		var expected := 30
		match scenario:
			"tide":
				arena._time = 89.99
				_advance_survival(arena, 119.98)
				_check(arena._journal.values.get("max.flood", 0.0) < 30.0, "the tide cannot qualify before 30 seconds")
				_advance_survival(arena, 120.01)
			"overlap":
				arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
				arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
				arena._volumes._floods[0].ends = 23.0
				arena._volumes._floods[1].starts = 15.0
				arena._volumes._floods[1].ends = 35.0
				_advance_survival(arena, 35.02)
				expected = 20
			"revival":
				arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
				arena._volumes._floods[0].ends = 33.0
				_advance_survival(arena, 21.0)
				arena._apply_field_item(arena.REVIVAL_CROSS)
				arena._player.hp = 0
				_check(not arena._resolve_downed_player() and arena._player.hp > 0, "the cross revives during the flood")
				_advance_survival(arena, 33.02)
				expected = 18
			"level-up":
				arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
				arena._volumes._floods[0].ends = 33.0
				_advance_survival(arena, 15.0)
				arena._spawn_xp_orb(arena._player.position, 5)
				arena._physics_process(1.0 / 60.0)
				_check(paused and not arena._build.choices.is_empty(), "a real XP pickup pauses the flood for an upgrade")
				arena._choose_upgrade(0)
				_advance_survival(arena, 33.02)
		arena._finish_run()
		var save := Profile.new()
		save.load_from(arena.profile_path)
		var seconds := save.achievement_progress("max.flood")
		_check(seconds == expected, "%s flood survival: expected %d seconds, got %d" % [scenario, expected, seconds])
		_check(save.achievement_states.has("flood") == (expected >= 30), "%s flood achievement has the expected state" % scenario)
		DirAccess.remove_absolute(arena.profile_path)
		DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
		paused = false
		arena.queue_free()
		await process_frame


func _advance_survival(arena: Node, through: float) -> void:
	while arena._time < through and not paused and not arena._run_finished and arena._player.hp > 0:
		arena._physics_process(1.0 / 60.0)


func _test_acid_timing_after_upgrade(lethal: bool) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, 71342, "acid-upgrade-clock")
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	var rain: Node = arena._add_acid(arena._player.position, false)
	# Set up the frame immediately before the first damage tick.
	arena._time = 100.0
	rain.started_at = arena._time - (rain.WARNING + 1.0 - STEP)
	rain.advance(arena._time)
	var initial_hp := 1 if lethal else 100
	arena._player.hp = initial_hp
	arena._spawn_xp_orb(arena._player.position, 5)
	arena._physics_process(STEP)
	var stopped_at: float = arena._time
	_check(paused and arena._player.hp == initial_hp, "XP pauses before an acid tick can damage the player")
	for i in range(60):
		arena._physics_process(STEP)
	_check(arena._time == stopped_at and arena._player.hp == initial_hp, "sitting in the upgrade menu runs no acid ticks")
	arena._choose_upgrade(1 if arena._build.choices[0] == Build.HEAL else 0)
	var hit_times: Array[float] = []
	rain.damage_tick.connect(func(_zone: Node) -> void: hit_times.append(arena._time))
	arena._physics_process(STEP)
	_check(hit_times.size() == 1 and is_equal_approx(hit_times[0], stopped_at), "the deferred acid tick settles at the original battle timestamp")
	var expected_age: float = rain.WARNING + 1.0 + (0.0 if lethal else STEP)
	_check(is_equal_approx(rain._age, expected_age), "the resumed step recovers the skipped weather interval exactly once")
	if lethal:
		_check(arena._time == stopped_at and arena._player.hp == 0 and not arena._run_finished, "lethal weather stops the next battle step")
		arena._physics_process(STEP)
		_check(arena._run_finished and not arena._settlement_won and arena._journal.committed, "normal downed resolution persists the loss")
		paused = false
		DirAccess.remove_absolute(arena.profile_path)
		DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
	arena.queue_free()
	await process_frame


func _test_magma_exposure_at_upgrade_boundary(activating: bool) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, 71342, "magma-upgrade-clock")
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._time = 100.0
	var at: Vector3 = arena._player.position
	var magma: Variant = arena._regional_weather.start(arena, Storm.MAGMA, at)
	var glow: MeshInstance3D = magma.warning_vein
	var boundary: float = magma.starts if activating else magma.ends
	if not activating:
		arena._time = magma.starts
		arena._regional_weather.advance(arena)
		magma.tick_at = boundary
	arena._time = boundary - STEP
	arena._journal.exposure(arena, STEP)
	var previous: float = arena._journal.values.get("max.lava", 0.0)
	_check(is_equal_approx(previous, 0.0 if activating else STEP),
		"only existing magma counts at the step before the upgrade")
	arena._spawn_xp_orb(at, 5)
	arena._physics_process(STEP)
	var expected := STEP if activating else 0.0
	var label := "magma onset" if activating else "magma expiry"
	_check(paused and is_equal_approx(arena._time, boundary) and arena._pending_weather_step > 0.0,
		"XP defers regional hazard upkeep at " + label)
	_check(is_equal_approx(arena._journal._streaks.get("max.lava", 0.0), expected),
		"exposure uses the battle clock rather than the pending hazard upkeep at " + label)
	_check(not is_instance_valid(glow) or not glow.is_visible_in_tree(), "the magma warning glow is gone on the upgrade frame")
	var hud: CanvasLayer = arena._hud
	_check(hud._ground_warnings.visible == activating and (not activating or hud._ground_active_edges.get_child(0).visible),
		"the upgrade frame shows the live fissure boundary only while magma is active")
	_check(arena._player.hp == 100, "presenting magma does not run a queued damage tick behind the menu")
	arena._physics_process(STEP)
	_check(is_equal_approx(arena._time, boundary)
		and is_equal_approx(arena._journal._streaks.get("max.lava", 0.0), expected),
		"leaving the upgrade open does not add exposure at " + label)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(is_equal_approx(arena._journal._streaks.get("max.lava", 0.0), 2.0 * STEP if activating else 0.0),
		"the deferred weather step does not recount exposure at " + label)
	_check(arena._player.hp == (100 if activating else 89), "the deferred step keeps the last scheduled burn exactly once")
	paused = false
	arena.queue_free()
	await process_frame


func _test_quake_presentation_at_upgrade() -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, 71342, "quake-upgrade-presentation")
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._time = 10.0
	var center: Vector3 = arena._player.position
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	var target: Actor = arena._spawn(&"troll", center + Vector3.RIGHT * 2.2)
	target.stun_time = 10.0
	arena._time = quake.starts - STEP * 0.5
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	_check(hud._ground_edges.get_child_count() == 3, "quake begins with three pre-eruption outlines")
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	_check(paused and not quake.live and target.hp == 300 and arena._player.lift_time == 0.0,
		"the upgrade still defers the actual eruption and damage")
	_check(hud._ground_active_edges.get_child_count() == 3 and not hud._ground_edges.get_child(0).visible,
		"the quake changes to subdued bounds on the same step as the upgrade")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(quake.live and not arena._enemies.has(target) and arena._player.lift_time > 0.9,
		"resuming runs the deferred eruption and its control before the next step")
	arena.queue_free()
	await process_frame


func _test_expired_regional_status(kind: StringName) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, 71342, "expired-regional-status")
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._storm.next_kind = Storm.BLIZZARD
	arena._time = 10.0
	var center: Vector3 = arena._player.position
	arena._start_disaster(kind, Vector3.RIGHT * 32.0)
	var event: Variant
	match kind:
		Storm.TORNADO: event = arena._volumes._twisters[0]
		Storm.FLOOD: event = arena._volumes._floods[0]
		_: event = arena._regional_weather._events[0]
	var label: String = Storm.NAMES[kind]
	arena._time = event.starts - STEP
	arena._update_hud()
	_check(arena._hud.warning.visible and arena._active_disaster_at(center) == kind,
		"a pending event still counts as a warning: " + label)
	arena._time = event.ends - STEP * 0.5
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._hud.warning.visible and arena._active_disaster_at(center) == kind,
		"the status is visible immediately before expiry: " + label)
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	_check(paused and arena._has_disaster(kind), "expiry upkeep is still pending behind the upgrade: " + label)
	_check(not arena._hud.warning.visible and arena._active_disaster_at(center) == &""
		and arena._sun.light_color.is_equal_approx(Color(Biomes.DATA[Biomes.WOODS]["sun"])),
		"an expired event cannot keep the warning or color of active weather: " + label)
	var elite: Actor = arena._spawn(&"troll", center + Vector3.LEFT * 5.0)
	arena._enemy_director.make_elite(arena, elite, &"resistant")
	_check(elite.immunity == Storm.BLIZZARD, "resistance falls back to the next natural warning instead of expired weather: " + label)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(not arena._has_disaster(kind), "resuming still removes the pending event once: " + label)
	arena.queue_free()
	await process_frame


func _test_tornado() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var foe: Actor = arena._spawn(&"troll", Vector3(1.5, 0, 0))
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var event: Variant = arena._volumes._twisters[0]
	event.angle = 0.0
	arena._time = 1.99
	arena._volumes.advance(arena, 0.0)
	arena._update_hud()
	_check(event.ring.material_override.no_depth_test and event.links.is_empty() and arena._player.hp == 100, "visible warning does not capture or damage")
	_check(not arena._hud._tornado_escape_hint.visible, "a warning alone does not tell the player to break a pull")
	_check(arena._particles.active == 6 and event.fx == null and foe.spell_push.is_zero_approx(), "the warning emits only ground dust without moving the enemy")
	if arena._particles.active == 6:
		var radial: Vector3 = (arena._particles._positions[0] - event.at).slide(Vector3.UP)
		var drift: Vector3 = arena._particles._velocities[0]
		_check(absf(radial.dot(drift)) < 0.001 and absf(radial.cross(drift).y) > 1.0 and drift.y < 0.2, "warning dust moves tangentially near the ground")
	await _capture_warning(arena)
	arena._time = 2.0
	arena._volumes.advance(arena, 0.0)
	_check(event.links.size() == 2 and foe.spell_push.length() > 6.0, "tornado pulls both factions after warning")
	_check(arena._particles.active == 11, "the active tornado switches to five lifted fragments per sample")
	if arena._particles.active == 11:
		var offset: Vector3 = arena._particles._positions[6] - event.at
		var velocity: Vector3 = arena._particles._velocities[6]
		_check(offset.slide(Vector3.UP).dot(velocity) < 0.0 and velocity.y > 0.0 and absf(offset.cross(velocity).y) > 1.0, "tornado debris moves up, tangentially and toward the center")
	arena._volumes.advance(arena, 0.0)
	_check(arena._particles.active == 11, "tornado does not emit debris every physics tick")
	arena._time = 3.0
	arena._volumes.advance(arena, 0.0)
	_check(arena._player.hp == 82 and foe.hp == 280, "tornado ticks 20 base damage against both factions")
	_check(foe.burning_until == 0.0, "an ordinary tornado does not ignite a troll")
	_check(arena._volumes.escape(arena) and arena._player.hp == 77 and arena._player.spell_push == Vector3.ZERO, "successful directional escape releases and costs five base damage")
	_check(not arena._volumes.escape(arena), "a second press does not charge additional damage")
	arena._player.position = Vector3(-8, 0, 0)
	foe.position = Vector3(8, 0, 0)
	arena._time = 3.1
	arena._volumes.advance(arena, 0.0)
	_check(foe.wind_throw_until > arena._time and foe.spell_push.length() > 10.0 and not event.links.has(foe.combat_id()), "a linked monster moved beyond even mastery range is released immediately")
	foe.position = Vector3(3.8, 0, 1.8)
	foe.spell_push = Vector3.BACK * 11.0
	for _i in range(8):
		foe.advance(Vector3.ZERO, 0.0, 1.0 / 60.0)
		if foe.get_slide_collision_count() > 0:
			break
	_check(foe.get_slide_collision_count() > 0, "thrown enemy reaches a real wall")
	arena._volumes.advance(arena, 0.0)
	_check(foe.hp == 250 and foe.wind_throw_until == 0.0, "throw against a real wall deals one 30-damage collision")
	arena._time = event.ends + 0.01
	arena._volumes.advance(arena, 0.0)
	_check(not arena._volumes.has(Storm.TORNADO), "expired tornado is removed")
	arena.queue_free()
	await process_frame


func _test_overlapping_tornado_escape() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var foe: Actor = arena._spawn(&"troll", Vector3.RIGHT * 1.5)
	Input.action_press(&"move_west")
	await physics_frame
	await physics_frame
	arena._start_disaster(Storm.TORNADO)
	arena._start_altar_disaster(Storm.TORNADO)
	arena._time = 2.0
	arena._volumes.advance(arena, 0.0)
	var player: Actor = arena._player
	var id := player.combat_id()
	var storms: Array = arena._volumes._twisters
	_check(storms.size() == 2 and storms.all(func(event: Variant) -> bool: return event.links.has(id)), "natural and altar tornadoes can both capture the player")
	arena._start_altar_disaster(Storm.MAGMA)
	arena._update_hud()
	var hud: Node = arena._hud
	_check(hud._tornado_escape_hint.visible and hud._pending_weather.visible and hud._pending_weather.text.contains("熔岩裂隙"), "the escape cue and an independent disaster countdown are visible together")
	await _capture_tornado_escape(arena)
	var hp := player.hp
	await process_frame
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	_check(player.hp == hp and storms.all(func(event: Variant) -> bool: return event.links.has(id)), "a direction already held before capture does not escape")
	Input.action_press(&"move_east")
	_check(Input.get_vector(&"move_west", &"move_east", &"move_north", &"move_south") == Vector2.ZERO, "opposite pressed directions cancel movement")
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(&"move_west")
	Input.action_release(&"move_east")
	_check(hp - player.hp == 5 and player.spell_push.is_zero_approx() and arena._journal.values.get("total.escapes", 0) == 1, "a new opposite direction escapes once even when the movement vector is zero")
	_check(storms.all(func(event: Variant) -> bool: return not event.links.has(id) and event.links.has(foe.combat_id())), "one escape clears both player links without touching an enemy's links")
	_check(not hud._tornado_escape_hint.visible and hud._pending_weather.visible, "escape removes its cue without changing the other countdown")
	arena._time = 2.25
	arena._volumes.advance(arena, 0.0)
	_check(player.spell_push.is_zero_approx() and not arena._volumes.escape(arena) and hp - player.hp == 5, "overlapping winds cannot reapply drag or charge another escape during protection")
	arena._hit_player_with_disaster(10, false, Storm.QUAKE)
	_check(player.hp < hp - 5, "escape protection does not make the player immune to other disasters")
	arena._time = player.wind_immune_until + 0.01
	arena._volumes.advance(arena, 0.0)
	_check(storms.all(func(event: Variant) -> bool: return event.links.has(id)) and player.spell_push.length() > 6.0, "remaining tornadoes can capture again after protection expires")
	hp = player.hp
	_joy_x(InputMap.action_get_deadzone(&"move_east") * 0.5)
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	_check(player.hp == hp and hud._tornado_escape_hint.visible, "left stick motion inside its deadzone does not escape")
	_joy_x(1.0)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	_joy_x(0.0)
	_check(hp - player.hp == 5 and not hud._tornado_escape_hint.visible and arena._journal.values.get("total.escapes") == 2, "moving the left stick into a new direction escapes once")
	arena.queue_free()
	await process_frame


func _test_escape_at_release(whole_event_ends: bool, other_hold: bool) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var volume: Volume = arena._volumes
	var player: Actor = arena._player
	var id := player.combat_id()
	arena._start_disaster(Storm.TORNADO)
	if other_hold:
		arena._start_altar_disaster(Storm.TORNADO)
	var ending: Variant = volume._twisters.front()
	arena._time = ending.starts
	volume.advance(arena, 0.0)
	_check(volume._twisters.all(func(event: Variant) -> bool: return event.links.has(id)),
		"every test vortex is holding the player before the release boundary")
	var deadline: float = ending.links[id].release_at
	if whole_event_ends:
		deadline -= 0.5
		ending.ends = deadline
	if other_hold:
		volume._twisters.back().links[id].release_at = deadline + 0.5
	var label := "event_expiry=%s, other_hold=%s" % [whole_event_ends, other_hold]
	arena._time = deadline
	var escaped := volume.escape(arena)
	_check(escaped == other_hold and player.hp == (95 if other_hold else 100)
		and arena._journal.values.get("total.escapes", 0) == int(other_hold),
		"only a remaining live hold can charge the escape cost and achievement: " + label)
	volume.advance(arena, 0.0)
	_check(not volume.holds(player) and (player.wind_throw_until > deadline) != other_hold,
		"an expired final hold throws normally instead of being cleared by late input: " + label)
	_check(is_equal_approx(player.wind_immune_until, deadline + volume.RECAPTURE_DELAY),
		"both paths retain the normal recapture protection: " + label)
	arena.queue_free()
	await process_frame


func _joy_x(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _test_release_presentation_on_upgrade(event_expires: bool, other_hold: bool) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, 71342, "tornado-upgrade-presentation")
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	var volume: Volume = arena._volumes
	var player: Actor = arena._player
	var id := player.combat_id()
	arena._start_disaster(Storm.TORNADO)
	if other_hold:
		arena._start_altar_disaster(Storm.TORNADO)
	var ending: Volume.Twister = volume._twisters.front()
	arena._time = ending.starts
	volume.advance(arena, 0.0)
	var deadline: float = arena._time + STEP * 0.5
	if event_expires:
		ending.ends = deadline
	else:
		ending.links[id].release_at = deadline
	var distant := player.position + Vector3(3.0, 0.0, -4.0)
	volume._leave_scorch(arena, distant)
	var expired: Volume.Scorch = volume._scorches.back()
	expired.until = deadline
	volume._leave_scorch(arena, distant + Vector3.RIGHT)
	var live: Volume.Scorch = volume._scorches.back()
	var flame := expired.flame
	_check(ending.fx.visible and flame != null and flame.visible and live.flame.visible and volume.holds(player),
		"fixture starts with a visible vortex, two trails and a live capture")
	arena._spawn_xp_orb(player.position, 5)
	arena._physics_process(STEP)
	var paused_at: float = arena._time
	_check(paused and arena._pending_weather_step > 0.0 and player.wind_throw_until <= paused_at,
		"XP pauses before the natural throw is resolved")
	_check(ending.fx.visible != event_expires and flame != null and not flame.visible and live.flame.visible,
		"the upgrade frame hides only expired tornado and fire trail visuals")
	_check(arena._hud._tornado_escape_hint.visible == other_hold,
		"the upgrade frame only shows an escape hint for a remaining live hold")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check((player.wind_throw_until > paused_at) != other_hold and not paused,
		"resume resolves the deferred release without throwing out of a surviving vortex")
	_check(volume._scorches.size() == 1 and flame in arena._fx_pool._available,
		"the expired flame returns to the effect pool once")
	arena.queue_free()
	await process_frame


func _test_overlapping_tornado_release(whole_event_ends: bool) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var player: Actor = arena._player
	var foe: Actor = arena._spawn(&"troll", Vector3.RIGHT * 0.55)
	arena._start_disaster(Storm.TORNADO)
	arena._start_altar_disaster(Storm.TORNADO)
	var continuing: Variant = arena._volumes._twisters[0]
	var ending: Variant = arena._volumes._twisters[1]
	arena._time = 2.0
	arena._volumes.advance(arena, 0.0)
	_check(continuing.links.size() == 2 and ending.links.size() == 2, "the two vortices both hold the player and the nearby monster")
	if whole_event_ends:
		ending.ends = 2.10
	else:
		ending.ends = 4.5
		for link: Variant in ending.links.values():
			link.release_at = 2.10
	arena._volumes.start(arena, Storm.TORNADO, player.position)
	var newcomer: Variant = arena._volumes._twisters.back()
	newcomer.starts = 2.10
	arena._time = 2.10
	arena._volumes.advance(arena, 0.0)
	_check(continuing.links.size() == 2 and player.wind_throw_until == 0.0 and foe.wind_throw_until == 0.0, "an event ending or an individual release does not start collisions while another vortex holds both actors")
	_check(newcomer.links.is_empty(), "a third vortex cannot capture during a release even if an established hold continues")
	var hp := player.hp
	var enemy_hp := foe.hp
	arena._time = 2.11
	arena._volumes.advance(arena, 0.0)
	_check(player.hp == hp and foe.hp == enemy_hp, "nearby actors do not take throw damage while still being pulled")
	_check(whole_event_ends or ending.links.is_empty(), "the vortex that released its links cannot capture either actor again on the next tick")
	_check(arena._volumes.escape(arena) and player.hp == hp - 5 and player.spell_push.is_zero_approx(), "player can still break the remaining hold for only the escape cost")
	player.position = Vector3.LEFT * 8.0
	arena._time = continuing.links[foe.combat_id()].release_at
	continuing.tick_at = INF
	arena._volumes.advance(arena, 0.0)
	_check(continuing.links.is_empty() and foe.wind_throw_until > arena._time and foe.spell_push.length() > 10.0, "the final timed release throws the remaining monster")
	_check(player.wind_throw_until == 0.0 and foe.hp == enemy_hp, "the escaped player is not thrown and the monster takes no damage until impact")
	var bystander: Actor = arena._spawn(&"troll", foe.position + Vector3.RIGHT * 0.3)
	arena._time += 0.01
	arena._volumes.advance(arena, 0.0)
	arena._volumes.advance(arena, 0.0)
	_check(foe.wind_throw_until == 0.0 and foe.hp == enemy_hp - 30 and bystander.hp == bystander.max_hp - 30, "a real contact after the last release damages both monsters once")
	arena.queue_free()
	await process_frame


func _test_release_frame_blocks_new_hold(release: String, incoming_first: bool) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var player: Actor = arena._player
	var foe: Actor = arena._spawn(&"troll", player.position + Vector3.RIGHT * 0.55)
	var far := player.position + Vector3.RIGHT * 8.0
	var volume: Variant = arena._volumes
	volume.start(arena, Storm.TORNADO, far if incoming_first else player.position)
	volume.start(arena, Storm.TORNADO, player.position if incoming_first else far)
	var incoming: Variant = volume._twisters[0 if incoming_first else 1]
	var ending: Variant = volume._twisters[1 if incoming_first else 0]
	arena._time = 2.0
	volume.advance(arena, 0.0)
	_check(ending.links.size() == 2 and incoming.links.is_empty(), "only the first in-range vortex has captured both actors")
	arena._time = 2.1
	match release:
		"event": ending.ends = arena._time
		"link":
			for link: Variant in ending.links.values():
				link.release_at = arena._time
		"distance":
			ending.at = player.position + Vector3.LEFT * 2.995
			ending.angle = PI
			ending.turn = 0.0
	incoming.at = player.position
	incoming.tick_at = arena._time
	var hp := player.hp
	var enemy_hp := foe.hp
	volume.advance(arena, 0.01)
	var label := "%s, incoming_first=%s" % [release, incoming_first]
	_check(not volume.holds(player) and not volume.holds(foe) and player.wind_throw_until > arena._time
		and foe.wind_throw_until > arena._time, "the last existing hold throws instead of recapturing on the same step: " + label)
	_check(incoming.links.is_empty() and player.hp == hp and foe.hp == enemy_hp,
		"the unestablished hold cannot deal a same-step pull tick: " + label)
	_check(is_equal_approx(player.wind_immune_until, 3.35) and is_equal_approx(foe.wind_immune_until, 3.35),
		"natural release grants full recapture protection: " + label)
	arena.queue_free()
	await process_frame


func _test_last_throw_after_event() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._player.position = Vector3(-8, 0, 0)
	var foe: Actor = arena._spawn(&"troll", Vector3(1.5, 0, 0))
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.ends - 0.1
	arena._volumes.advance(arena, 0.0)
	_check(event.links.has(foe.combat_id()), "the final tornado window can still capture an enemy")
	arena._time = event.ends
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes._twisters.is_empty() and foe.wind_throw_until > arena._time, "the last released enemy outlives the tornado")
	foe.position = Vector3(3.8, 0, 1.8)
	foe.spell_push = Vector3.BACK * 11.0
	for _i in range(8):
		foe.advance(Vector3.ZERO, 0.0, 1.0 / 60.0)
		if foe.get_slide_collision_count() > 0:
			break
	var hp := foe.hp
	arena._time += 0.25
	arena._volumes.advance(arena, 0.0)
	_check(foe.hp == hp - 30, "throw collision still resolves after the last tornado node has disappeared")
	arena._time += 0.30
	arena._volumes.advance(arena, 0.0)
	_check(foe.hp == hp - 30 and arena._time >= arena._volumes._throws_active_until, "the collision window expires without dealing damage again")
	arena.queue_free()
	await process_frame


func _test_last_pull_tick(vortex_expires: bool, offset: float, upgrade := false, fire := false) -> void:
	const HIT := 11.0
	var arena := await _fixture(Biomes.WOODS, 71342)
	var center: Vector3 = arena._player.position
	var volume: Volume = arena._volumes
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._build.weapons.clear()
	arena._time = 8.0
	volume.start(arena, Storm.TORNADO, center)
	var wind: Volume.Twister = volume._twisters[0]
	wind.fire = fire
	volume._scorch_tick = INF
	var foe: Actor = arena._spawn(&"troll", center + Vector3.RIGHT * 1.2)
	foe.stun_time = 10.0
	foe.ai_secondary = INF
	arena._time = wind.starts
	volume.advance(arena, 0.0)
	var was_captured: bool = volume.holds(arena._player) and volume.holds(foe)
	_check(was_captured and wind.tick_at == HIT, "the real vortex captures both factions before the first pulse")
	if vortex_expires:
		wind.ends = HIT + offset
	else:
		wind.links[arena._player.combat_id()].release_at = HIT + offset
		wind.links[foe.combat_id()].release_at = HIT + offset
	var late: Actor
	if vortex_expires:
		late = arena._spawn(&"troll", center + Vector3.RIGHT * 2.6)
		late.stun_time = 10.0
		late.ai_secondary = INF
	if upgrade:
		arena._spawn_xp_orb(center, 5)
	arena._time = HIT - 0.008
	arena._physics_process(0.016)
	if upgrade:
		_check(paused and arena._player.hp == 100 and foe.hp == 300 and wind.fx.visible != vortex_expires,
			"the real upgrade pauses pull damage without freezing an expired vortex's visuals")
		arena._choose_upgrade(0)
		arena._build.weapons.clear()
		arena._physics_process(0.0)
	var due := offset > 0.0
	var damage := 25 if fire else 20
	var actual := Vector2i(arena._player.hp, foe.hp)
	var expected := Vector2i(100 - roundi(damage * 0.9), 300 - damage) if due else Vector2i(100, 300)
	var tag := "event=%s offset=%s pause=%s fire=%s" % [vortex_expires, offset, upgrade, fire]
	_check(actual == expected and not volume.holds(arena._player) and arena._player.wind_throw_until > arena._time,
		"only a pull due before release damages both factions, then throws once (%s, actual=%s)" % [tag, actual])
	_check(not is_instance_valid(late) or (late.hp == 300 and late.spell_push == Vector3.ZERO),
		"an ending vortex cannot capture a newly present enemy: " + tag)
	# A repeat weather sample must not replay the pull. Separate the thrown actors first.
	arena._player.position = center + Vector3.LEFT * 6.0
	foe.position = center + Vector3.RIGHT * 6.0
	arena._tick_storm(0.0)
	_check(Vector2i(arena._player.hp, foe.hp) == actual, "the last pulse does not repeat: " + tag)
	arena.queue_free()
	paused = false
	await process_frame


func _test_throw_wall_for_flyer(kind: StringName, dense: bool, ice: bool) -> void:
	var arena := await _fixture(Biomes.FROST if ice else Biomes.WOODS, 71342)
	var wall := Vector3(4.0, 0.0, -8.0)
	var at := wall + Vector3.LEFT * 0.65
	if ice:
		var snow := SnowMaiden.new()
		snow.setup(arena)
		arena._register_boss(snow, wall + Vector3.RIGHT * 9.0)
		snow._build_wall(wall + Vector3.LEFT * 1.55)
		arena._boss_intro = 0.0
		snow.frozen_until = INF
		snow._wall_end = INF
	else:
		arena._world.block(wall + Vector3.UP * 0.75, Vector3(0.45, 1.5, 3.0), Color.WHITE, true)
	await physics_frame
	var flyer := _wind_fixture_actor(arena, kind, at)
	if dense:
		for i in range(40):
			var bystander: Actor = arena._spawn(&"skeleton", Vector3(-8, 0, 6) + Vector3.BACK * (i % 4))
			bystander.stun_time = 10.0
	var step := 1.0 / 60.0
	# Normal flight crosses the solid wall before any tornado is involved.
	for _i in range(9):
		flyer.advance(Vector3.RIGHT, 11.0, step)
	_check(flyer.position.x > wall.x + 0.4 and flyer.collision_mask == 0, "normal flight crosses without switching its mask")
	flyer.position = at
	_release_wind_actor(arena, flyer)
	var before := flyer.hp
	for _i in range(8):
		arena._physics_process(step)
	_check(flyer.hp == before - 30 and flyer.wind_throw_until == 0.0 and flyer.position.x < wall.x
		and flyer.collision_mask == 0, "a real throw hits its first wall once without changing flight (kind=%s dense=%s ice=%s)" % [kind, dense, ice])
	_check(arena._crowd_static_rays == (dense and not ice) and arena._crowd_ice_rays == (dense and ice), "fixture uses the expected crowd collision path")
	flyer.spell_push = Vector3.ZERO
	flyer.stun_time = 0.0
	for _i in range(9):
		flyer.advance(Vector3.RIGHT, 11.0, step)
	_check(flyer.position.x > wall.x + 0.4 and flyer.hp == before - 30, "normal flight resumes after impact, without duplicate damage")
	arena.queue_free()
	await process_frame


func _test_expired_flyer_throw() -> void:
	var arena := await _fixture(Biomes.WOODS, 71342)
	var wall := Vector3(4.0, 0.0, -8.0)
	arena._world.block(wall + Vector3.UP * 0.75, Vector3(0.45, 1.5, 3.0), Color.WHITE, true)
	await physics_frame
	var flyer := _wind_fixture_actor(arena, &"bat", wall + Vector3.LEFT * 0.65)
	_release_wind_actor(arena, flyer)
	var before := flyer.hp
	arena._time = flyer.wind_throw_until
	for _i in range(10):
		arena._physics_process(1.0 / 60.0)
	_check(flyer.position.x > wall.x + 0.4 and flyer.hp == before and flyer.wind_throw_until == 0.0,
		"an expired throw does not force a flying actor to collide while its residual push decays")
	arena.queue_free()
	await process_frame


func _test_throw_does_not_reuse_prior_wall() -> void:
	var arena := await _fixture(Biomes.WOODS, 71342)
	var wall := Vector3(4.0, 0.0, -8.0)
	arena._world.block(wall + Vector3.UP * 0.75, Vector3(0.45, 1.5, 3.0), Color.WHITE, true)
	await physics_frame
	var foe := _wind_fixture_actor(arena, &"troll", wall + Vector3.LEFT * 0.65)
	for _i in range(6):
		foe.advance(Vector3.RIGHT, 11.0, 1.0 / 60.0)
	_check(foe.get_slide_collision_count() > 0, "the solver still holds a real contact from ordinary movement")
	_release_wind_actor(arena, foe)
	var before := foe.hp
	arena._tick_storm(0.0)
	_check(foe.hp == before and foe.wind_throw_until > arena._time,
		"a new throw cannot deal collision damage before its own movement")
	arena.queue_free()
	await process_frame


func _wind_fixture_actor(arena: Node, kind: StringName, at: Vector3) -> Actor:
	arena._player.position = Vector3(-8, 0, -8)
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._build.weapons.clear()
	var flyer: Actor = arena._spawn(kind, at)
	flyer.max_hp = 100
	flyer.hp = 100
	return flyer


func _release_wind_actor(arena: Node, flyer: Actor) -> void:
	flyer.stun_time = 10.0
	arena._volumes.start(arena, Storm.TORNADO, flyer.position + Vector3.LEFT * 1.5)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.ends - 0.1
	arena._volumes.advance(arena, 0.0)
	_check(event.links.has(flyer.combat_id()), "the tornado catches a flying actor")
	arena._time = event.ends
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes._twisters.is_empty() and flyer.wind_throw_until > arena._time, "the natural release creates a throw after the vortex expires")


func _test_revival_clears_tornado_capture() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var player: Actor = arena._player
	player.position = Vector3.RIGHT
	player.hp = 1
	arena._has_revival = true
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.tick_at
	arena._volumes.advance(arena, 0.0)
	_check(player.hp == 0 and arena._volumes.holds(player), "a tornado can be lethal while its capture is active")

	var finished: bool = arena._resolve_downed_player()
	var revived_hp := roundi(player.max_hp * 0.5)
	arena._update_hud()
	_check(not finished and player.hp == revived_hp and player.spell_push.is_zero_approx(), "revival restores half health and ends forced movement")
	_check(not arena._volumes.holds(player) and not arena._hud._tornado_escape_hint.visible, "a pre-death capture and its escape hint end on revival")

	arena._time += 1.0
	arena._volumes.advance(arena, 0.0)
	_check(not arena._volumes.holds(player) and player.hp == revived_hp, "the live vortex does not immediately capture or damage a revived player")
	var before_hit := player.hp
	arena._hit_player_with_disaster(10, false, Storm.THUNDER)
	_check(player.hp < before_hit, "wind recapture protection does not shield against lightning")
	arena._time += 0.25
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes.holds(player), "the same vortex can capture the revived player after 1.25 seconds")
	arena.queue_free()
	await process_frame


func _test_revival_clears_tornado_throw() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var player: Actor = arena._player
	player.position = Vector3.RIGHT
	arena._has_revival = true
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.ends - 0.1
	arena._volumes.advance(arena, 0.0)
	arena._time = event.ends
	arena._volumes.advance(arena, 0.0)
	_check(player.wind_throw_until > arena._time and player.spell_push.length() > 10.0, "the dying vortex throws its captive")

	player.hp = 1
	arena._hit_player_with_disaster(10, false, Storm.THUNDER)
	_check(player.hp == 0, "a different hazard can be lethal during the throw")
	arena._resolve_downed_player()
	var foe: Actor = arena._spawn(&"troll", player.position + Vector3.RIGHT * 0.4)
	var revived_hp := player.hp
	var foe_hp := foe.hp
	arena._time += 0.1
	arena._volumes.advance(arena, 0.0)
	_check(player.hp == revived_hp and foe.hp == foe_hp and player.wind_throw_until == 0.0, "the previous life cannot produce a throw impact against either side")
	arena.queue_free()
	await process_frame


func _test_fire_tornado(trail_path: String) -> void:
	var arena := await _fixture(Biomes.WASTES)
	arena._build.perks.append(Build.FIRE_TWISTER)
	var lava := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	var foe: Actor = arena._spawn(&"troll", lava + Vector3.RIGHT * 1.6)
	arena._player.position = lava + Vector3.LEFT * 2.2
	arena._volumes.start(arena, Storm.TORNADO, lava)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = 2.0
	arena._volumes.advance(arena, 0.0)
	_check(event.fire and arena._volumes._scorches.size() == 1, "unlocked fusion reliably ignites tornado on lava")
	var patch: Variant = arena._volumes._scorches[0]
	var flame := patch.get("flame") as Sprite3D
	_check(flame != null and flame.visible and flame.global_position.slide(Vector3.UP) == lava, "the first fire trail has a visible PixelFX flame at its damage center")
	arena._update_hud()
	_check(arena._hud._combo_tint.visible and arena._hud._combo_tint.color.r > arena._hud._combo_tint.color.b, "nearby fire tornado gives the scene a warm cast")
	_check(arena._volumes.fire_glow_at(lava + Vector3.RIGHT * 11, arena._time) == 0.0 and arena._volumes.fire_glow_at(lava, event.ends) == 0.0, "orange cast falls off and expires")
	arena._time = 3.0
	event.at = lava + Vector3.RIGHT * 1.1
	arena._volumes.advance(arena, 0.0)
	_check(foe.hp == 275, "fire tornado deals 25 per second")
	_check(foe.burning_until == 8.0, "fire tornado ignites a troll on its damaging wind tick")
	arena._particles.advance(0.08)
	await _capture(arena)
	event.at = lava + Vector3.RIGHT * 4.0
	foe.position = lava
	arena._time = 4.01
	arena._volumes.advance(arena, 0.0)
	_check(foe.hp == 250, "trailing scorch damages a ground monster outside immediate wind")
	_check(is_equal_approx(foe.burning_until, 9.01), "a damaging fire trail refreshes the burn beyond the wind tick")
	if flame != null:
		_check(flame.visible and flame.global_position.slide(Vector3.UP) == lava, "the flame stays with the ground patch instead of following the wind")
		foe.position = lava + Vector3.BACK * 1.3
		foe.hit_flash_until = 0.0
		await _capture_fire_trail(arena, flame, trail_path)
	var acid: Node3D = arena._add_acid(lava, true)
	acid.begin_now(arena._time)
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes._scorches.is_empty(), "acid rain extinguishes a tornado trail")
	_check(not patch.ring.visible and flame != null and not flame.visible, "acid immediately removes both danger outline and trail flame")
	arena._time = 5.0
	arena._enemy_director.step(arena, foe, 1.0 / 60.0)
	_check(foe.hp == 250, "quenched trail stops new damage without restoring the troll's suppressed healing")
	var dry := lava + Vector3.RIGHT * 10.0
	arena._volumes._leave_scorch(arena, dry)
	var last: Variant = arena._volumes._scorches.back()
	var reused := last.get("flame") as Sprite3D
	_check(reused == flame and reused != null and reused.visible, "the next dry trail reuses the pooled flame")
	arena._time = last.until
	arena._volumes._tick_scorches(arena)
	_check(not last.ring.visible and reused != null and not reused.visible and arena._volumes._scorches.is_empty(), "a natural expiry clears the visuals as well")
	for i in range(FxPool.BACKGROUND_CAP):
		arena._volumes._leave_scorch(arena, dry + Vector3.RIGHT * (i + 4))
	arena._volumes._leave_scorch(arena, dry)
	var fallback: Variant = arena._volumes._scorches.back()
	foe.position = dry
	arena._volumes._tick_scorches(arena)
	_check(fallback.flame == null and fallback.ring.visible and foe.hp == 225, "background saturation omits the flame but keeps the warning and damage")
	arena.queue_free()
	await process_frame


func _test_last_scorch_tick(expiry_offset: float, upgrade := false, rain_offset := INF, lifted := false, settle := false) -> void:
	const HIT := 12.0
	var arena := await _fixture(Biomes.WOODS, 71342)
	var center: Vector3 = arena._player.position
	var volume: Volume = arena._volumes
	arena._storm.next_impact = INF
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._build.weapons.clear()
	arena._build.perks.append(Build.TOXIC_FUME)
	arena._time = HIT + expiry_offset - 2.3
	volume._leave_scorch(arena, center)
	volume._leave_scorch(arena, center + Vector3.RIGHT * 0.15)
	var ring := volume._scorches[0].ring
	var flame := volume._scorches[0].flame
	volume._scorch_tick = HIT
	if rain_offset != INF:
		arena._time = HIT + rain_offset - 2.0
		arena._add_acid(center, true)
	var enemy: Actor = arena._spawn(&"troll", center)
	enemy.stun_time = 5.0
	enemy.ai_secondary = INF
	if lifted:
		arena._player.lift_time = 1.0
	if upgrade:
		arena._spawn_xp_orb(center, 5)
	arena._time = HIT - 0.008
	arena._physics_process(0.016)
	if upgrade:
		_check(paused and not ring.visible and not flame.visible and arena._player.hp == 100 and enemy.hp == 300,
			"expired trail visuals disappear immediately while the real upgrade delays damage")
		if settle:
			arena._finish_run(false)
			arena._tick_storm(0.0)
		else:
			arena._choose_upgrade(0)
			arena._build.weapons.clear()
			arena._physics_process(0.0)
	var quenched := rain_offset < expiry_offset
	var burns := expiry_offset > 0.0 and not quenched and not settle
	var expected := Vector2i(77 if burns and not lifted else 100, 275 if burns else 300)
	var observed := Vector2i(arena._player.hp, enemy.hp)
	var label := "expiry=%s rain=%s upgrade=%s lifted=%s settle=%s" % [expiry_offset, rain_offset, upgrade, lifted, settle]
	_check(observed == expected and volume._scorches.is_empty(),
		"only the due tick in live ground fire counts once: %s, health=%s expected=%s spots=%d" % [label, observed, expected, volume._scorches.size()])
	var clouds: Array = arena._combos._clouds
	_check(clouds.size() == int(quenched), "only rain before fire expiry can produce poison: " + label)
	arena._tick_storm(0.0)
	_check(Vector2i(arena._player.hp, enemy.hp) == observed, "re-entering a step cannot replay the final fire pulse")
	arena.queue_free()
	paused = false
	await process_frame


func _test_fire_trail_during_escape() -> void:
	var arena := await _fixture(Biomes.WASTES)
	arena._build.perks.append(Build.FIRE_TWISTER)
	var center := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	var player: Actor = arena._player
	player.position = center + Vector3.RIGHT * 0.30
	var pulled: Actor = arena._spawn(&"troll", center + Vector3.BACK * 0.65)
	var released: Actor = arena._spawn(&"troll", center + Vector3.FORWARD * 0.65)
	arena._volumes.start(arena, Storm.TORNADO, center)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = 2.0
	arena._volumes._scorch_tick = 3.0
	arena._volumes.advance(arena, 0.0)
	_check(event.fire and arena._volumes._scorches.size() == 1 and arena._volumes.holds(player), "a real fire tornado captures the player and lays its first trail")
	# Keep the first burning ground patch; test its next tick, not new patches.
	event.next_trail = INF
	event.links[released.combat_id()].release_at = 2.85
	arena._time = 2.9
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes.escape(arena) and player.hp == 95, "escaping only charges the usual five base damage")
	_check(released.wind_throw_until > arena._time, "the second enemy is naturally released and cannot be recaptured yet")
	arena._time = 3.0
	arena._volumes.advance(arena, 0.0)
	_check(player.hp == 72 and not arena._volumes.holds(player) and player.spell_push == Vector3.ZERO, "escape protection blocks recapture but not the burning ground under the player")
	_check(pulled.hp == 275 and arena._volumes.holds(pulled), "the held enemy takes only the wind tick, not another fire trail hit")
	_check(released.hp == 275 and released.burning_until == 8.0 and not arena._volumes.holds(released), "a released ground enemy still takes one trail tick and ignites")
	arena.queue_free()
	await process_frame


func _test_tornado_loss_source(source: StringName, label: String) -> void:
	var fiery := source in [&"fire_tornado_pull", &"fire_tornado_trail"]
	var arena := await _fixture(Biomes.WASTES if fiery else Biomes.WOODS, 71342, "wind-loss-" + String(source))
	var at := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10)) if fiery else Vector3(96, 0, 96)
	var player: Actor = arena._player
	player.position = at + Vector3.RIGHT * (8.0 if source == &"fire_tornado_trail" else 0.45)
	player.hp = 1
	if fiery:
		arena._build.perks.append(Build.FIRE_TWISTER)
	arena._volumes.start(arena, Storm.TORNADO, at)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.tick_at if source in [&"tornado_pull", &"fire_tornado_pull"] else event.starts
	arena._volumes.advance(arena, 0.0)
	_check(event.fire == fiery, "the fixture uses the expected vortex")
	match source:
		&"tornado_escape":
			_check(arena._volumes.escape(arena), "the player breaks an actual wind hold")
		&"tornado_collision", &"fire_tornado_trail":
			event.ends = arena._time + 0.1
			arena._time = event.ends
			if source == &"fire_tornado_trail":
				_check(arena._volumes._scorches.size() == 1 and not arena._volumes.holds(player), "only a real lingering fire patch can hit the player")
				player.position = at
				arena._volumes._scorch_tick = arena._time
			arena._volumes.advance(arena, 0.0)
			if source == &"tornado_collision":
				_check(player.wind_throw_until > arena._time, "the expired vortex has actually thrown the player")
				var foe: Actor = arena._spawn(&"troll", player.position + Vector3.RIGHT * 0.45)
				arena._time += 0.02
				arena._volumes.advance(arena, 0.0)
				_check(foe.hp == 270, "wind collision still damages the touched enemy")
	_check(player.hp == 0 and arena._journal.values.get("total.hazard_hits", 0) == 1, "the lethal damage still counts once as a disaster hit")
	_check(arena._journal.last_hit == source and arena._journal.damage_taken.get(source, 0) == 1, "the last hit retains its exact tornado mechanism: " + String(source))
	var settled: bool = arena._resolve_downed_player()
	_check(settled and arena._hud._result_stats.text.contains("倒下原因 · " + label), "settlement explains the actual way the tornado dealt damage: " + label)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(arena.profile_path + suffix)
	paused = false
	arena.queue_free()
	await process_frame


func _capture_fire_trail(arena: Node, flame: Sprite3D, path: String) -> void:
	if path == "" or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	paused = true
	await RenderingServer.frame_post_draw
	var shown: Image = arena._world_view.get_texture().get_image()
	_check(root.get_texture().get_image().save_png(path) == OK, "standalone flame trail preview saves")
	flame.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden: Image = arena._world_view.get_texture().get_image()
	flame.show()
	paused = false
	var center := Vector2i(arena._camera.unproject_position(flame.global_position))
	var changed := 0
	for y in range(maxi(0, center.y - 55), mini(shown.get_height(), center.y + 8)):
		for x in range(maxi(0, center.x - 24), mini(shown.get_width(), center.x + 24)):
			if not shown.get_pixel(x, y).is_equal_approx(hidden.get_pixel(x, y)):
				changed += 1
	_check(changed > 45 and changed < 900, "fire trail changes only a small local patch (%d pixels)" % changed)


func _test_acid_onset_priority() -> void:
	var arena := await _fixture(Biomes.WASTES)
	arena._build.perks.append(Build.TOXIC_FUME)
	arena._player.position = Vector3.ZERO
	arena._time = 10.0
	var wind := Vector3(4.5, 0, 0)
	var dry := Vector3(-9.0, 0, 0)
	arena._volumes.start(arena, Storm.TORNADO, wind)
	var event: Variant = arena._volumes._twisters[0]
	event.fire = true
	event.tick_at = INF
	arena._volumes._leave_scorch(arena, Vector3.ZERO)
	arena._volumes._leave_scorch(arena, dry)
	var dry_target: Actor = arena._spawn(&"troll", dry)
	var rain: Node = arena._add_acid(Vector3.ZERO, true, 6.0)
	arena._time = 11.99
	arena._volumes._scorch_tick = 12.0
	arena._tick_storm(1.99)
	_check(not rain.live and arena._volumes._scorches.size() == 2 and arena._player.hp == 100, "warning alone does not quench either trail")
	arena._time = 12.0
	arena._tick_storm(0.01)
	_check(rain.live and arena._player.hp == 100 and dry_target.hp == dry_target.max_hp - 25, "rain onset prevents only the wet trail's damage on the shared tick")
	_check(arena._volumes._scorches.size() == 1 and arena._volumes._scorches[0].center == dry, "an ignited tornado leaves no fresh trail on the rainy frame")
	_check(arena._combos._clouds.size() == 1 and arena._combos._clouds[0].center == Vector3.ZERO, "only the existing extinguished trail generates toxin")
	arena._time = 13.0
	arena._tick_storm(1.0)
	_check(arena._player.hp == 89, "acid and toxin first damage exactly one second after onset")
	arena.queue_free()
	await process_frame


func _test_acid_onset_with_player_fire() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._build.perks.append(Build.TOXIC_FUME)
	arena._build.weapons.assign({Build.FIRE: 8})
	arena._fire_cooldown = INF
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	var wet := Vector3(96, 0, 96)
	var dry := wet + Vector3.RIGHT * 12.0
	var direct := wet + Vector3.BACK * 4.0
	var wet_enemy: Actor = arena._spawn(&"troll", wet)
	var dry_enemy: Actor = arena._spawn(&"troll", dry)
	var direct_enemy: Actor = arena._spawn(&"troll", direct)
	var rain: Node = arena._add_acid(wet, true, 6.0)
	rain.started_at = arena._time - (rain.WARNING - 0.005)
	rain.advance(arena._time)
	for at in [wet, dry]:
		var fire := SpellFireZone.new()
		fire.configure(2.0, 8, arena._time - (1.0 - 0.005))
		fire.position = at + Vector3.UP * 0.028
		arena.add_child(fire)
		arena._fire_zones.append(fire)
		_check(fire.advance(arena._time) == 0, "existing spell fire has not reached the pending tick")
	arena._spawn_shot(Build.FIRE, direct_enemy, Vector3.RIGHT)
	var shot: Variant = arena._shots.back()
	shot.view.position = direct + Vector3(-0.10, 0.57, 0.0)
	var impact: int = shot.damage
	_check(not rain.live and arena._fire_zones.size() == 2, "the acid warning does not destroy existing fire")
	arena._physics_process(1.0 / 60.0)
	_check(rain.live and wet_enemy.hp == wet_enemy.max_hp and wet_enemy.burning_until == 0.0, "rain starts before the wet spell fire can damage or ignite the target")
	_check(dry_enemy.hp == dry_enemy.max_hp - 8 and dry_enemy.burning_until > arena._time, "the dry spell fire still ticks once and ignites its target")
	_check(direct_enemy.hp == direct_enemy.max_hp - impact, "a new fireball still deals its direct explosion damage in the rain")
	_check(arena._fire_zones.size() == 1 and arena._fire_zones[0].position.slide(Vector3.UP) == dry, "the wet old fire disappears and the wet explosion leaves no new fire")
	_check(arena._combos._clouds.size() == 2, "the old wet fire and new wet explosion trigger distinct toxin clouds")
	_check(is_equal_approx(rain._age, 2.0 - 0.005 + 1.0 / 60.0), "starting acid early does not advance its lifetime twice")
	arena.queue_free()
	await process_frame


func _test_acid_expiry_with_player_fire(overlapping_rain: bool) -> void:
	var arena := await _fixture(Biomes.WASTES, 14)
	var delta := 1.0 / 60.0
	var center := Vector3(192, 0, 192)
	var impact := center + Vector3.BACK * 4.0
	arena._player.position = center + Vector3.LEFT * 8.0
	arena._build.perks.assign([Build.TOXIC_FUME, Build.STEAM_BURST])
	arena._build.weapons.assign({Build.FIRE: 8})
	arena._fire_cooldown = INF
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	var rain: Node = arena._add_acid(center, true, 6.0)
	rain.started_at = arena._time - (rain._ends - delta * 0.5)
	rain.advance(arena._time)
	if overlapping_rain:
		var other_rain: Node = arena._add_acid(center, true, 6.0)
		other_rain.started_at = arena._time - other_rain.WARNING
		other_rain.advance(arena._time)
	var cultist: Actor = arena._spawn(&"cultist", center)
	cultist.max_hp = 100
	cultist.hp = 3
	cultist.stun_time = 4.0
	var target: Actor = arena._spawn(&"troll", impact)
	target.stun_time = 4.0
	arena._spawn_shot(Build.FIRE, target, Vector3.RIGHT)
	var shot: Variant = arena._shots.back()
	shot.view.position = impact + Vector3(-0.10, 0.57, 0.0)
	var direct: int = shot.damage
	_check(arena._in_active_acid(impact) and not arena._is_water_at(impact), "the shot would combine with acid but not dry terrain before expiry")
	arena._physics_process(delta)
	if overlapping_rain:
		_check(arena._fire_zones.is_empty() and not arena._combos._clouds.is_empty(), "another live rain can still react with fire during expiry")
	else:
		_check(arena._fire_zones.size() == 1 and arena._combos._clouds.is_empty(), "a fireball on the expiry frame leaves fire and forms neither toxic fog nor steam")
	_check(target.hp == target.max_hp - direct - 9 and cultist.hp == 0 and arena._wet_cultist_kills == 1, "the last acid tick still damages both enemies and credits the cultist")
	_check(rain.is_queued_for_deletion() and arena._in_active_acid(impact) == overlapping_rain, "only the unexpired rain can stay active after the final tick")
	arena.queue_free()
	await process_frame


func _test_flood_and_net() -> void:
	var arena := await _fixture(Biomes.KING)
	arena._build.perks.append(Build.WATER_NET)
	arena._player.position = Vector3(14.35, 0, 0)
	var land: Actor = arena._spawn(&"troll", Vector3(13.4, 0, 5.0))
	var bat: Actor = arena._spawn(&"bat", Vector3(13.4, 0, -5.0))
	var dry: Actor = arena._spawn(&"skeleton", Vector3(0, 0, -4.0))
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
	var event: Variant = arena._volumes._floods[0]
	var front: Vector3 = event.front.position
	var base_alpha: float = event.front.material_override.albedo_color.a
	arena._time = 0.75
	arena._volumes.advance(arena, 0.0)
	_check(event.front.position == front and event.front.material_override.albedo_color.a > base_alpha and not event.surface.visible and arena._ground_speed(arena._player.position) == 1.0, "warning pulses without advancing the flood or slowing the player")
	_check(Soundscape.CUES[&"flood_warning"].get_length() > 2.50, "flood has a dedicated incoming water cue")
	arena._time = 2.99
	arena._volumes.advance(arena, 0.0)
	_check(event.front.material_override.no_depth_test and not arena._volumes.flooded(land.position), "shoreline warns for 3 seconds")
	var player_bank: Vector3 = arena._player.position
	arena._player.position = Vector3.ZERO
	_at_flood_time(arena, 17.0)
	arena._player.position = player_bank
	arena._time = 18.0
	arena._volumes.advance(arena, 0.0)
	_check(is_equal_approx(event.front.material_override.albedo_color.a, 0.91), "active flood returns the waterline to steady color")
	_check(is_equal_approx(event.width, 31.0 / 6.0) and arena._ground_speed(arena._player.position) == 0.6, "flood expands progressively and slows player 40 percent")
	_check(land.hp == 292 and bat.hp == 15 and dry.hp == 20 and arena._player.hp == 100, "wet land monsters take damage; fliers and dry monsters do not; first player exposure starts a grace second")
	var struck_bat := bat.position
	arena._update_camera(1.0)
	arena._on_lightning(arena._player.position)
	_check(arena._player.hp == 77 and arena._player.stun_time == 2.0 and land.hp == 277 and land.stun_time == 2.0, "water net conducts 15 damage and two-second stun across flooded ground")
	_check(dry.hp == 20, "dry target stays outside the electrical net")
	arena._update_hud()
	_check(arena._hud._combo_tint.visible and arena._hud._combo_tint.color.b > arena._hud._combo_tint.color.r, "water net lights up blue")
	var arcs: Node2D = arena._hud.water_net_arcs
	_check(arcs.visible and arcs.get_child_count() == 2 and arcs.get_index() > arena._hud._field_mask.get_index() and arcs.get_index() < arena._hud._ground_warnings.get_index(), "the two wet links appear above weather and below warnings")
	if arcs.get_child_count() == 2:
		var camera: Camera3D = arena._camera
		var endpoints: Array[Vector2] = []
		for line: Line2D in arcs.get_children():
			_check(line.visible and line.points.size() == 5 and line.points[0] == camera.unproject_position(arena._player.position + LightningArcs.SURFACE_HEIGHT).round(), "each arc starts at the strike and uses a pixel-aligned zigzag")
			endpoints.append(line.points[4])
		_check(endpoints.has(camera.unproject_position(land.position + LightningArcs.SURFACE_HEIGHT).round()) and endpoints.has(camera.unproject_position(struck_bat + LightningArcs.SURFACE_HEIGHT).round()), "arcs end at both wet strike positions, even when one target dies")
	await _capture(arena)
	await _capture_water_net(arena)
	arena._hud.flash_meteor(arena._time)
	arena._update_hud()
	_check(not arena._hud._combo_tint.visible and arena._hud._meteor_flash.visible, "water net and meteor flashes do not stack")
	arena._time += LightningArcs.SECONDS + 0.01
	arena._update_hud()
	_check(not arcs.visible, "water arcs expire in combat time")
	arena._time = 33.0
	arena._volumes.advance(arena, 0.0)
	_check(is_equal_approx(event.width, 31.0 / 3.0), "flood covers one third of the map after 30 seconds")
	arena._time = event.ends + 0.01
	arena._volumes.advance(arena, 0.0)
	_check(not arena._volumes.flooded(arena._player.position) and arena._ground_speed(arena._player.position) == 1.0, "flood recedes and releases movement penalty")
	arena.queue_free()
	await process_frame


func _test_mixed_water_network(preview_path: String) -> void:
	var arena := await _fixture(Biomes.WASTES)
	arena._build.perks.append(Build.WATER_NET)
	var flood_center := Vector3(32, 0, 0)
	arena._volumes.start(arena, Storm.FLOOD, flood_center, 1.0)
	arena._time = 18.0
	arena._volumes.advance(arena, 0.0)
	var flood: Variant = arena._volumes._floods[0]
	var inner: float = flood_center.x + arena._volumes.MAP_EDGE - flood.width
	var origin := Vector3(inner - 1.6, 0, 0)
	var far := Vector3(inner + 1.0, 0, 2.5)
	arena._elemental._add_field(arena, origin, 1.0, 10.0, 0, 100)
	arena._elemental._add_field(arena, Vector3(inner - 0.45, 0, 0), 0.55, 1.0, 0, 101)
	var wet: Actor = arena._spawn(&"troll", far)
	var dry: Actor = arena._spawn(&"troll", Vector3(inner - 0.1, 0, 3.5))
	arena._player.position = far + Vector3.BACK * 0.6
	arena._world.follow(arena._player.position)
	arena._update_camera(1.0)
	_check(not arena._volumes.flooded(origin) and arena._volumes.flooded(far), "the bolt and distant targets start in different kinds of water")
	arena._on_lightning(origin)
	_check(arena._player.hp == 86 and arena._player.stun_time == 2.0 and wet.hp == 285 and wet.stun_time == 2.0, "shared water carries a bolt from spell pools across the flood to both factions")
	_check(dry.hp == 300 and dry.stun_time == 0.0, "nearby dry ground does not conduct")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "captured the spell pools and flood conducting together")
	arena._player.position = origin
	arena._player.hp = 100
	arena._time = 18.5
	arena._on_lightning(far)
	_check(arena._player.hp == 86, "the connection conducts in both directions")
	arena._player.hp = 100
	arena._time = 19.0
	arena._on_lightning(far)
	_check(arena._player.hp == 100, "a bridge that expires on the strike frame cannot connect the flood to the surviving pool")
	arena._elemental.advance(arena, 0.0)
	_check(arena._elemental._fields.size() == 1, "updating fields removes only the expired bridge")
	arena.queue_free()
	await process_frame


func _test_lightning_at_water_expiry(offset: float, flood: bool, pause_for_upgrade := false) -> void:
	var arena := await _fixture(Biomes.WASTES, 14)
	const END := 30.0
	var impact := Vector3(46.0, 0.0, 0.0)
	var target: Actor = arena._spawn(&"skeleton", impact + Vector3.BACK * 2.5)
	arena._player.position = impact - Vector3.BACK * 2.5
	target.stun_time = 4.0
	if flood:
		arena._volumes.start(arena, Storm.FLOOD, Vector3(32, 0, 0), 1.0)
		arena._volumes._floods[0].ends = END
	else:
		arena._elemental._add_field(arena, impact, 3.5, END, 0, 100)
	arena._time = END - 0.008
	var bolt: Lightning = arena._add_lightning(impact, true, &"", END + offset - Lightning.LEAD)
	if pause_for_upgrade:
		arena._drop_xp(arena._player.position, 5)
		arena._advance_battle_step(0.016)
		_check(paused and arena._pending_weather_step > 0.0 and not bolt.has_struck(),
			"the upgrade pauses the pending bolt, not its scheduled impact time")
		if not arena._build.choices.is_empty():
			arena._choose_upgrade(0)
		arena._physics_process(0.0)
	else:
		arena._time = END + 0.008
		arena._elemental.advance(arena, 0.0)
		arena._tick_storm(0.016)
	_check(bolt.has_struck() and not arena._is_water_at(impact), "the water and warning are gone in the sampled frame")
	var label := "flood=%s, offset=%d ms, paused=%s" % [flood, roundi(offset * 1000.0), pause_for_upgrade]
	var expected_enemy := target.max_hp - (15 if offset < 0.0 else 0)
	var hit_health := Vector2i(arena._player.hp, target.hp)
	_check(hit_health == Vector2i(86 if offset < 0.0 else 100, expected_enemy),
		"only a bolt before expiry propagates (%s, player=%d, enemy=%d)" % [label, arena._player.hp, target.hp])
	arena._tick_storm(0.0)
	_check(Vector2i(arena._player.hp, target.hp) == hit_health, "a second update at the same time does not repeat the strike")
	arena.queue_free()
	await process_frame


func _test_lightning_at_water_onset(flood: bool) -> void:
	var arena := await _fixture(Biomes.WASTES, 14)
	const EDGE := 30.0
	var impact := Vector3(47.5 - Volume.MAX_FLOOD * (EDGE - 3.0) / 30.0, 0.0, 0.0)
	var target: Actor = arena._spawn(&"troll", impact + Vector3.BACK * 2.5)
	if flood:
		arena._volumes.start(arena, Storm.FLOOD, Vector3(32, 0, 0), 1.0)
	arena._time = EDGE - 0.008
	var bolt: Lightning = arena._add_lightning(impact, true, &"", EDGE - 0.004 - Lightning.LEAD)
	arena._time = EDGE + 0.008
	if not flood:
		arena._elemental._add_field(arena, impact, 3.5, 4.0, 0, 100)
	arena._elemental.advance(arena, 0.0)
	arena._tick_storm(0.016)
	_check(bolt.has_struck() and arena._is_water_at(impact), "the impact point is wet at the end of the sampled step")
	_check(target.hp == 300, "water that arrived only after impact cannot propagate a bolt (flood=%s)" % flood)
	arena.queue_free()
	await process_frame


func _test_spell_water_expiry_frame() -> void:
	var arena := await _fixture(Biomes.WOODS, 14)
	var delta := 1.0 / 60.0
	var dry := Vector3(128, 0, 128)
	var wet := dry + Vector3.RIGHT * 8.0
	arena._player.position = dry + Vector3.BACK * 3.0
	arena._world.follow(arena._player.position)
	_check(not arena._is_water_at(dry) and not arena._is_water_at(wet), "only the spell fields supply water at the seeded impact points")
	arena._build.weapons.clear()
	arena._build.weapons[Build.FIRE] = 1
	arena._build.perks.append(Build.STEAM_BURST)
	arena._fire_cooldown = INF
	arena._goblin_at = INF
	arena._spawn_wait = INF
	arena._enemy_director.spawning = false
	arena._elemental._add_field(arena, dry, 1.2, 1.0, 0, 100)
	arena._elemental._add_field(arena, wet, 1.2, 2.0, 0, 101)
	var expired_view: Node3D = arena._elemental._fields[0].view
	arena._time = arena._elemental._fields[0].until - delta
	for at in [dry, wet]:
		var target: Actor = arena._spawn(&"troll", at)
		target.stun_time = 5.0
		arena._spawn_shot(Build.FIRE, target, Vector3.RIGHT)
		arena._shots.back().view.position = at + Vector3(-0.10, 0.57, 0)
	_check(arena._is_water_at(dry) and arena._is_water_at(wet), "both pools are wet before the expiry frame")
	arena._physics_process(delta)
	var clouds: Array = arena._combos._clouds
	_check(arena._shots.is_empty() and clouds.size() == 1 and clouds[0].center == wet, "real fireball impacts on the expiry frame create steam only at the surviving pool")
	_check(not arena._is_water_at(dry) and not expired_view.visible and arena._is_water_at(wet), "expired water and its visual retire without affecting the second pool")
	arena.queue_free()
	await process_frame


func _test_channel_boundary() -> void:
	var arena := await _fixture(Biomes.KING)
	var end := Biomes.RIVER_DEPTH * 0.5
	var at := Vector3(Biomes.CHANNEL_X, 0, end - 2.0)
	var wet := Vector3(Biomes.CHANNEL_X, 0, end - 0.1)
	var dry := Vector3(Biomes.CHANNEL_X, 0, end + 0.1)
	var river: RefCounted = arena._conductive_water_at(at)
	_check(arena._terrain.natural_water_at(wet) and river.contains(wet), "the river conducts up to its end")
	_check(not arena._terrain.natural_water_at(dry) and not river.contains(dry), "the river has no rounded conductive cap on dry land")
	arena.queue_free()
	await process_frame


func _test_lightning_at_tide(frontier: bool, rising: bool, offset: float, upgrade := false) -> void:
	var arena := await _fixture(Biomes.KING, 14)
	var impact := Vector3(10.0, 0, -4.0)
	var downstream := Vector3(Biomes.CHANNEL_X, 0, 0)
	var bank: MeshInstance3D = arena._world.flooded_bank
	if frontier:
		arena._world.follow(Vector3(32, 0, 0))
		var site: Ruins.FrontierSite = arena._world.frontier_site_at(Vector3(32, 0, 0))
		impact = site.at + Vector3.RIGHT * (site.radius + Ruins.FRONTIER_TIDE_EXTENSION * 0.5)
		downstream = site.at
		bank = site.bank
	arena._player.position = downstream + Vector3.FORWARD
	arena._build.weapons.clear()
	arena._storm.next_impact = INF
	arena._goblin_at = INF
	arena._spawn_wait = INF
	arena._enemy_director.spawning = false
	arena._terrain._tick_at = INF
	arena._build.perks.append(Build.WATER_NET)
	var direct: Actor = arena._spawn(&"troll", impact)
	var chained: Actor = arena._spawn(&"troll", downstream)
	direct.stun_time = 1.0
	chained.stun_time = 1.0
	direct.ai_secondary = INF
	chained.ai_secondary = INF
	var boundary := 90.0 if rising else 120.0
	arena._time = boundary - 0.008
	var bolt: Lightning = arena._add_lightning(impact, true, &"", boundary + offset - Lightning.LEAD)
	if upgrade:
		arena._drop_xp(arena._player.position, 5)
	arena._advance_battle_step(0.016)
	if upgrade:
		_check(paused and not bolt.has_struck(), "real XP pickup defers the tide strike during upgrade")
		arena._choose_upgrade(0)
		arena._physics_process(0.0)
	var conducts := offset >= 0.0 if rising else offset < 0.0
	var expected := Vector2i(86, 285) if conducts else Vector2i(100, 300)
	var health := Vector2i(arena._player.hp, chained.hp)
	var label := "frontier=%s rising=%s offset=%s upgrade=%s" % [frontier, rising, offset, upgrade]
	_check(bolt.has_struck() and direct.hp == 275 and health == expected,
		"tidal lightning uses the shoreline at impact, without changing direct damage: %s HP=%s" % [label, health])
	_check(arena._is_water_at(impact) == rising and bank.visible == rising, "physical tide and its bank already reflect the new state: " + label)
	_check((arena._player.stun_time > 0.0) == conducts, "only a conducting tide stuns the remote player: " + label)
	arena._tick_storm(0.0)
	_check(Vector2i(arena._player.hp, chained.hp) == health, "same time cannot repeat tide damage: " + label)
	arena.queue_free()
	paused = false
	await process_frame


func _test_water_geometry() -> void:
	var water := ConductiveWater.new()
	var boxes: Array[Rect2] = [Rect2(0, 0, 2, 2), Rect2(2, 0.5, 3, 2), Rect2(5.05, 0.5, 2, 2)]
	var pools: Array[Vector3] = [Vector3(-0.4, -0.4, 0.5)]
	water.connect_at(Vector3(1, 0, 1), pools, boxes)
	_check(water.contains(Vector3(4.9, 0, 1)), "joined rectangular bodies conduct across their seam")
	_check(not water.contains(Vector3(5.2, 0, 1)), "even a narrow dry gap stops the connection")
	_check(not water.contains(Vector3(-0.4, 0, -0.4)), "diagonal corner distances do not turn a dry gap into water")


func _test_net_arc_pool() -> void:
	var arena := await _fixture(Biomes.KING)
	var arcs: Node2D = arena._hud.water_net_arcs
	var targets := PackedVector3Array()
	for i in range(1, 24):
		targets.append(Vector3(i * 0.15, 0, -2))
	arcs.emit_strike(Vector3.ZERO, targets, 1.0)
	_check(arcs.get_child_count() == LightningArcs.MAX_PER_STRIKE, "a large current cannot draw unbounded arcs per strike")
	arcs.emit_strike(Vector3.ZERO, targets, 1.04)
	arcs.emit_strike(Vector3.ZERO, targets, 1.08)
	_check(arcs.get_child_count() == LightningArcs.MAX_VISIBLE, "overlapping bolts reuse the oldest visual slots")
	arcs.project(arena._camera, 1.34, true)
	var live := 0
	for line: Line2D in arcs.get_children():
		live += int(line.visible)
	_check(live == LightningArcs.MAX_VISIBLE, "the surviving two strikes expire independently of the overwritten strike")
	arcs.project(arena._camera, 1.37, true)
	live = 0
	for line: Line2D in arcs.get_children():
		live += int(line.visible)
	_check(live == LightningArcs.MAX_PER_STRIKE, "expired arcs leave newer arcs visible")
	arcs.project(arena._camera, 1.38, false)
	_check(not arcs.visible, "settlement suppresses even unexpired arcs")
	arena.queue_free()
	await process_frame


func _test_net_arc_hit_budget() -> void:
	var arena := await _fixture(Biomes.KING)
	arena._player.position = Vector3.ZERO
	arena._build.perks.append(Build.WATER_NET)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
	arena._time = 18.0
	arena._volumes.advance(arena, 0.0)
	var origin := Vector3(14.35, 0, 0)
	var targets: Array[Actor] = []
	for i in range(12):
		targets.append(arena._spawn(&"troll", Vector3(13.4, 0, 2.0 + i * 0.22)))
	var immune: Actor = arena._spawn(&"troll", Vector3(13.4, 0, 5.0))
	immune.immunity = Storm.THUNDER
	arena._on_lightning(origin)
	var arcs: Node2D = arena._hud.water_net_arcs
	_check(arcs.get_child_count() == LightningArcs.MAX_PER_STRIKE, "a crowded real strike limits its visible branches")
	for target in targets:
		_check(target.hp == 285 and target.stun_time == 2.0, "all twelve conductive targets take their damage and stun despite the visual cap")
	_check(immune.hp == 300 and immune.stun_time == 0.0, "an immune wet target is not hit")
	for arc: LightningArcs.Arc in arcs.get_children():
		_check(arc.target != immune.position, "the immune target is not shown as a branch")
	arena.queue_free()
	await process_frame


func _test_player_flood_exposure() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var bank := Vector3(14.7, 0, 0)
	arena._player.position = bank
	arena._world.block(Vector3(14.1, 0.5, 0), Vector3(0.35, 1, 3), Color.WHITE, true)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	_at_flood_time(arena, 2.99)
	_check(arena._player.hp == 100 and not arena._volumes.flooded(bank), "flood forecast neither slows nor hurts")
	_at_flood_time(arena, 6.0)
	_at_flood_time(arena, 6.98)
	_check(arena._volumes.flooded(bank) and arena._player.hp == 100, "rising water gives a full second to leave")
	_at_flood_time(arena, 7.0)
	_at_flood_time(arena, 7.02)
	_check(arena._player.hp == 96 and arena._journal.values.get("total.hazard_hits") == 1, "walls do not stop flood damage and overlapping floods do not multiply its ticks")
	var shelter := Node3D.new()
	shelter.position = bank
	arena.add_child(shelter)
	arena._terrain._shelter = shelter
	arena._terrain._shelter_start = 7.1
	_at_flood_time(arena, 8.0)
	_at_flood_time(arena, 9.0)
	_check(arena._player.hp == 96, "active shelter blocks flood damage")
	_at_flood_time(arena, 10.2)
	_check(arena._player.hp == 92, "flood can hurt again when the shelter expires")
	arena._player.position = Vector3.ZERO
	_at_flood_time(arena, 11.2)
	_check(arena._player.hp == 92 and arena._ground_speed(Vector3.ZERO) == 1.0, "reaching dry land immediately stops damage and slowdown")
	arena._player.position = bank
	_at_flood_time(arena, 11.5)
	_check(arena._player.hp == 92, "returning to water starts a new grace second")
	_at_flood_time(arena, 12.5)
	_check(arena._player.hp == 88, "continuous immersion after reentry damages again")
	_at_flood_time(arena, 40.0)
	_check(arena._player.hp == 88 and not arena._volumes.flooded(bank), "recession clears exposure before another tick")
	arena.queue_free()
	await process_frame


func _test_enemy_flood_exposure() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var bank := Vector3(14.7, 0, 0)
	arena._world.block(Vector3(14.1, 0.5, 0), Vector3(0.35, 1, 3), Color.WHITE, true)
	var ground: Actor = arena._spawn(&"troll", bank)
	var flying: Actor = arena._spawn(&"bat", bank + Vector3.BACK)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	arena._time = 0.5
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	_at_flood_time(arena, 6.0)
	_at_flood_time(arena, 6.98)
	_check(ground.hp == 300, "an enemy begins a single exposure clock when water reaches it")
	_at_flood_time(arena, 7.0)
	_at_flood_time(arena, 7.5)
	_check(ground.hp == 292 and flying.hp == 15, "staggered floods count one hit despite cover, and do not harm fliers")
	_at_flood_time(arena, 8.0)
	_check(ground.hp == 284, "overlap does not delay or duplicate the next second")
	arena._volumes._floods[0].ends = 8.4
	_at_flood_time(arena, 8.4)
	_at_flood_time(arena, 9.0)
	_check(ground.hp == 276 and arena._volumes._floods.size() == 1, "one receding flood does not reset ongoing exposure to the other")
	ground.position = Vector3.ZERO
	_at_flood_time(arena, 9.5)
	ground.position = bank
	_at_flood_time(arena, 9.75)
	_at_flood_time(arena, 10.5)
	_check(ground.hp == 276, "brief dry ground resets enemy exposure and stops damage")
	_at_flood_time(arena, 10.75)
	_check(ground.hp == 268, "enemy drowning resumes only after a complete new second")
	arena._damage_enemy(ground, 1000)
	await process_frame
	var replacement: Actor = arena._spawn(&"troll", bank)
	_check(replacement == ground, "the next troll reuses the actor that had a running flood clock")
	_at_flood_time(arena, 11.0)
	_at_flood_time(arena, 11.75)
	_check(replacement.hp == 300, "a reused actor does not inherit its previous flood deadline")
	_at_flood_time(arena, 12.0)
	_check(replacement.hp == 292, "the new lifetime has its own first drowning tick")
	arena.queue_free()
	await process_frame


func _test_flood_interrupted_by_lift() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var bank := Vector3(14.7, 0, -3.0)
	var player: Actor = arena._player
	player.position = bank
	var ground: Actor = arena._spawn(&"troll", bank + Vector3.BACK * 5.0)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	arena._time = 5.0
	arena._regional_weather.start(arena, Storm.QUAKE, bank)
	_at_flood_time(arena, 6.0)
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._hud._flood_hint.visible and player.hp == 100 and ground.hp == 300, "both feet-down actors start the flood clock without taking immediate damage")
	arena._time = 7.0
	arena._build.weapons[Build.BONE] = Build.WEAPON_CAP
	arena._build.passives[Build.TATTOO] = 6
	_check(arena._elemental._cast_bone(arena) and ground.lift_time == 1.0, "the evolved earth spell lifts the ground enemy")
	var spell_hp := ground.hp
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(player.lift_time == 1.0 and arena._volumes.flooded(player.position), "the scheduled earthquake launches the player at the drowning deadline while the water remains")
	_check(player.hp == 100 and ground.hp == spell_hp and not arena._hud._flood_hint.visible, "airborne actors do not drown and the player stops seeing the wading hint")
	arena._regional_weather.clear_battle_effects()
	player.advance(Vector3.ZERO, 0.0, 1.0)
	ground.advance(Vector3.ZERO, 0.0, 1.0)
	_at_flood_time(arena, 8.0)
	arena._update_hud()
	_at_flood_time(arena, 8.99)
	_check(player.hp == 100 and ground.hp == spell_hp and arena._hud._flood_hint.visible, "landing restores the hint and starts a fresh full second for both actors")
	_at_flood_time(arena, 9.0)
	_check(player.hp == 96 and ground.hp == spell_hp - 8, "only continuous wading after landing resumes normal flood damage")
	arena.queue_free()
	await process_frame


func _at_flood_time(arena: Node, time: float) -> void:
	arena._time = time
	arena._volumes.advance(arena, 0.0)


func _test_flood_retreat() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._player.position = Vector3(14.7, 0, -12)
	arena._spawn_wait = INF
	arena._enemy_director.spawning = false
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	_at_flood_time(arena, 6.0)
	_check(arena._volumes.flooded(arena._player.position), "fixture starts just inside the advancing waterline")
	await process_frame
	Input.action_press(&"move_west")
	arena.set_physics_process(true)
	for _i in range(45):
		await physics_frame
	Input.action_release(&"move_west")
	for _i in range(25):
		await physics_frame
	arena.set_physics_process(false)
	_check(arena._time > 7.0 and not arena._volumes.flooded(arena._player.position) and arena._player.hp == 100, "normal movement crosses the waterline before the first damage tick")
	arena.queue_free()
	await process_frame


func _test_flood_movement_frame() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var delta := 1.0 / 60.0
	arena._spawn_wait = INF
	arena._enemy_director.spawning = false
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	var flood: Variant = arena._volumes._floods[0]
	_at_flood_time(arena, 6.0 - delta)
	var bank := Vector3(flood.front.position.x - arena._volumes.MAX_FLOOD * delta / 60.0, 0, -12)
	arena._player.position = bank
	_check(not arena._volumes.flooded(bank), "the player starts just ahead of the old waterline")
	Input.action_press(&"move_south")
	arena._physics_process(delta)
	Input.action_release(&"move_south")
	_check(arena._volumes.flooded(bank) and is_equal_approx(arena._player.velocity.z, arena.MAGE_SPEED * 0.6), "the first newly wet movement frame uses flood speed")
	arena._player.position = bank
	_at_flood_time(arena, flood.ends - delta * 0.5)
	var hp: int = arena._player.hp
	Input.action_press(&"move_south")
	arena._physics_process(delta)
	Input.action_release(&"move_south")
	_check(not arena._volumes.flooded(bank) and is_equal_approx(arena._player.velocity.z, arena.MAGE_SPEED), "the first dry movement frame restores normal speed")
	_check(arena._player.hp == hp and arena._volumes._next_flood_player_hit == INF and not flood.front.visible and not flood.surface.visible, "recession hides the visual water and discards its damage exposure immediately")
	arena.queue_free()
	await process_frame


func _test_timeline() -> void:
	var arena := await _fixture(Biomes.FROST)
	arena._storm.next_impact = 9999.0
	arena._time = 599.9
	arena._tick_storm(0.0)
	_check(not arena._companion_started and not arena._has_disaster(Storm.TORNADO), "no early overlap")
	arena._time = 600.0
	arena._tick_storm(0.0)
	_check(arena._has_disaster(Storm.BLIZZARD) and arena._has_disaster(Storm.TORNADO), "10:00 creates two concurrent hazards")
	_check(arena._storm.next_impact == 9999.0, "the 10:00 overlap does not reset the natural schedule")
	arena._time = 897.0
	arena._storm.next_kind = Storm.METEOR
	arena._storm.next_impact = 900.0
	arena._tick_storm(0.0)
	_check(arena._has_disaster(Storm.METEOR) and arena._storm.next_impact == 940.0, "the 15:00 landing starts the 40-second bracket even though it warns before 15:00")
	arena._time = 1020.0
	arena._storm.next_impact = 9999.0
	arena._tick_storm(0.0)
	_check(arena._has_disaster(Storm.METEOR) and arena._has_disaster(Storm.THUNDER) and arena._has_disaster(Storm.TORNADO), "17:00 starts meteor, thunder and tornado together")
	_check(arena._storm.next_impact == 9999.0, "the 17:00 overlap does not reset the natural schedule")
	arena._update_hud()
	_check(arena._hud.warning.text.contains("天灾叠加"), "HUD exposes overlap")
	arena.queue_free()
	await process_frame


func _test_natural_cadence() -> void:
	var arena := await _fixture(Biomes.KING)
	for timing: Vector2 in [Vector2(180, 90), Vector2(299, 90), Vector2(300, 70), Vector2(599, 70), Vector2(600, 55), Vector2(899, 55), Vector2(900, 40), Vector2(1199, 40), Vector2(1200, 30)]:
		_check(_next_natural_impact(arena, timing.x) == timing.x + timing.y, "base cadence follows the landing bracket at %.0fs" % timing.x)
	arena._build.perks.append(Build.STORM_CALLER)
	_check(is_equal_approx(_next_natural_impact(arena, 900.0), 900.0 + 40.0 / 1.30), "Storm Caller applies its own frequency multiplier")
	arena._hero.meta.configure({Meta.FREQUENCY: 2}, {})
	_check(is_equal_approx(_next_natural_impact(arena, 1200.0), 1200.0 + 30.0 / (1.30 * 1.20)), "run perk and permanent frequency upgrades still stack")
	arena.queue_free()
	await process_frame


func _test_natural_rotation_after_skips() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var storm: Storm = arena._storm
	storm.configure([Storm.METEOR], [Storm.METEOR, Storm.ACID])
	_next_natural_impact(arena, 180.0)
	var first_count: int = arena._meteors.size()
	_check(first_count > 0 and storm._last_kind == Storm.METEOR and storm._streak == 1, "the first emitted natural meteor is counted")
	storm.guide_offset = Vector3.RIGHT * 5.0
	_check(_next_natural_impact(arena, 270.0) == 360.0 and arena._meteors.size() == first_count, "a blocked slot advances the clock without duplicating the active meteors")
	_check(storm._last_kind == Storm.METEOR and storm._streak == 1 and storm.guide_offset == Vector3.RIGHT * 5.0, "a suppressed same-kind slot does not inflate the actual streak or spend guidance")
	for meteor in arena._meteors:
		meteor.queue_free()
	arena._meteors.clear()
	_next_natural_impact(arena, 360.0)
	_check(not arena._meteors.is_empty() and storm.next_kind == Storm.ACID and storm._streak == 2, "the second actual meteor forces the other forecast")
	arena._start_altar_disaster(Storm.ACID)
	var blocked_impact := storm.next_impact
	arena._time = blocked_impact - storm.warning_lead()
	arena._start_scheduled_disaster()
	_check(arena._rains.size() == 1 and storm.next_impact > blocked_impact, "the existing altar rain blocks a duplicate natural rain")
	_check(storm._last_kind == Storm.METEOR and storm._streak == 2 and storm.next_kind == Storm.ACID, "a suppressed different kind does not reset the streak or permit a third actual meteor")
	var obstruction: Node = arena._rains.pop_back()
	obstruction.queue_free()
	arena._time = storm.next_impact - storm.warning_lead()
	arena._start_scheduled_disaster()
	_check(arena._rains.size() == 1 and storm._last_kind == Storm.ACID and storm._streak == 1, "a natural warning really issued for the other kind resets the streak")
	arena.queue_free()
	await process_frame


func _next_natural_impact(arena: Node, at: float) -> float:
	arena._storm.next_kind = Storm.METEOR
	arena._storm.next_impact = at
	arena._time = at - arena._storm.warning_lead()
	arena._start_scheduled_disaster()
	return arena._storm.next_impact


func _fixture(id: StringName, world_seed := 0, tag := "test-run") -> Node:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://%s-%d.cfg" % [tag, OS.get_process_id()]
	arena.biome = id
	arena.run_seed_override = world_seed
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	for enemy: Actor in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._rng.seed = 314
	return arena


func _capture(arena: Node) -> void:
	if _path.is_empty():
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await create_timer(0.22).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(480, 270, Image.INTERPOLATE_NEAREST)
	image.convert(Image.FORMAT_RGBA8)
	previews.append(image)
	await physics_frame


func _capture_warning(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if _path.is_empty() or args.size() < 2:
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(args[1]) == OK, "tornado forecast preview was saved")


func _capture_tornado_escape(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if _path.is_empty() or args.size() < 6 or args[5].is_empty():
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[5]) == OK, "tornado escape preview was saved")


func _capture_water_net(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if _path.is_empty() or args.size() < 3:
		return
	arena._update_hud()
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[2]) == OK, "water net preview was saved")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
