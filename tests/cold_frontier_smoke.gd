extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const CrowdWalls = preload("res://game/crowd_walls.gd")
const Storm = preload("res://game/storm.gd")
const Soundscape = preload("res://game/soundscape.gd")
const Profile = preload("res://game/profile.gd")

const FIELD := Vector3(-160, 0, 128)
var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 21304
	arena.profile_path = "user://cold-frontier-test-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._world.follow(FIELD)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var hearth: Vector3 = site.hearth.position.slide(Vector3.UP)
	_check(arena._terrain.closest_hearth(arena, hearth + Vector3.RIGHT * 2, arena.CAMPFIRE_AT) == hearth, "HUD chooses the nearest frontier hearth")
	await _test_overlapping_cold(arena, hearth)
	await _test_reachable_hearth(arena, site, hearth)
	arena._world.follow(-FIELD)
	_check(arena._world.frontier_site_at(hearth) == null, "unloaded chunks have no warmth source")
	arena._world.follow(FIELD)
	var returned: Ruins.FrontierSite = arena._world.frontier_site_at(hearth)
	_check(returned.hearth.position.slide(Vector3.UP) == hearth and returned != site, "same seed regenerates the same fire")
	arena.free()
	await process_frame
	await _test_hearth_entry_on_cold_tick()
	await _test_blizzard_combat_frame(false)
	await _test_blizzard_combat_frame(true)
	await _test_snow_survival_clock(false)
	await _test_snow_survival_clock(true)
	for message in _errors:
		printerr("FAIL: ", message)
	if _errors.is_empty():
		print("PASS: frontier hearth guidance, five-second warmth, enemy cold damage, and shared blizzard cadence.")
	quit(0 if _errors.is_empty() else 1)


func _test_snow_survival_clock(with_gap: bool) -> void:
	const STEP := 0.016
	var arena := ARENA.instantiate()
	arena.run_seed_override = 21304
	arena.profile_path = "user://cold-survival-%d-%s.cfg" % [OS.get_process_id(), with_gap]
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._time = 97.004
	var first: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	first.ends = 100.026
	arena._time = 97.030 if with_gap else 97.020
	var second: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	second.ends = 100.031
	arena._time = 100.0
	var expected_gain := 0.023 if with_gap else 0.027
	var previous := 180.0 - expected_gain
	arena._journal.values["max.snow"] = previous
	var label := "gap" if with_gap else "overlap"
	arena._spawn_xp_orb(arena._player.position, 5)
	arena._physics_process(STEP)
	_check(paused and absf(arena._journal.values["max.snow"] - previous - 0.012) < 0.000001,
		"XP pauses after counting only the first step's snow-covered fraction: " + label)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(arena._regional_weather._events.is_empty()
		and absf(arena._journal.values["max.snow"] - 180.0) < 0.000001,
		"the expiry step includes the final covered time, minus overlap and dry gaps: " + label)
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(saved.achievement_states.get("snow") == 1, "exactly 180 seconds unlocks and saves the achievement: " + label)
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
	paused = false
	arena.queue_free()
	await process_frame


func _test_overlapping_cold(arena: Node, hearth: Vector3) -> void:
	arena._player.position = hearth + Vector3.RIGHT * 2.45
	var foe: Node = arena._spawn(&"troll", hearth + Vector3.BACK * 2.1)
	var normal: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, hearth)
	arena._update_hud()
	_check(arena._hud._warmth.visible and arena._hud._warmth.text.contains("西 3 米"), "weather warning displays direction and distance before snow arrives")
	_check(arena._hud._blizzard_outlook.visible and "3 秒" in arena._hud.warning.text and not arena._hud._snow.visible and not arena._hud._field_mask.visible, "blue forecast and countdown do not start live snow or obscure the arena")
	_check(Soundscape.CUES[&"blizzard_warning"].get_length() > 1.50, "blizzard forecast has a dedicated wind cue")
	await _capture(arena, 1)
	arena._time = 0.5
	var boss_snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, hearth, true)
	_check(is_equal_approx(arena._regional_weather.blizzard_warning_left(arena._time), 2.5), "overlapping warning keeps the earliest onset")
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(not arena._hud._blizzard_outlook.visible and arena._hud._snow.visible and arena._hud._field_mask.visible, "first live blizzard replaces forecast despite a second pending source")
	_check(arena._hud._warmth.text.contains("11 秒后扣血") and arena._hud._warmth.text.contains("西 3 米"), "cold countdown leaves the hearth direction visible")
	await _capture(arena, 2)
	arena._time = 13.95
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(arena._player.hp == 100 and foe.hp == 300 and arena._regional_weather.blizzard_live(arena._time, true), "initial grace works while both storms are live")
	_check(arena._hud._warmth.text.contains("1 秒后扣血"), "overlap does not restart the shared grace countdown")
	arena._time = 14.5
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(arena._player.hp == 95 and foe.hp == 285, "overlap causes one cold tick, not two, against both factions")
	_check(arena._hud._warmth.text.contains("严寒 · 每秒扣血") and not arena._hud._warmth.text.contains("秒后"), "the first tick replaces the countdown with an active warning")
	arena._time = 14.55
	arena._player.position = hearth + Vector3.RIGHT * 0.9
	arena._terrain.refresh_warmth(arena)
	arena._update_hud()
	_check(arena._hud._warmth.text == "篝火余温 5 秒", "approaching a hearth displays its remaining warmth")
	await _capture(arena)
	arena._player.position = hearth + Vector3.RIGHT * 2.45
	arena._time = 15.0
	arena._regional_weather.advance(arena)
	_check(arena._player.hp == 95 and foe.hp == 270, "warmth travels with the player and does not protect enemies")
	normal.cancelled = true
	arena._time = 16.0
	arena._regional_weather.advance(arena)
	_check(arena._regional_weather.blizzard_live(arena._time, true) and arena._combos.snow_ended_at < 0, "one source ending neither clears boss snow nor triggers post-snow combos")
	arena._time = 20.0
	arena._regional_weather.advance(arena)
	_check(arena._player.hp == 90 and not arena._terrain.warm(arena._time), "cold resumes after the five-second warmth window")
	arena._update_hud()
	_check(arena._hud._warmth.text.contains("严寒 · 每秒扣血"), "expired warmth restores the active cold warning")
	boss_snow.cancelled = true
	arena._time = 20.2
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(arena._combos.snow_ended_at == 20.2 and not arena._hud._warmth.visible, "last snow source sets the actual end")
	arena._time = 30.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, hearth)
	arena._time = 33.0
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(arena._hud._warmth.text.contains("11 秒后扣血"), "a separate blizzard starts a fresh countdown")


func _test_reachable_hearth(arena: Node, site: Ruins.FrontierSite, hearth: Vector3) -> void:
	var origin := Vector3(960, 0, 960)
	var nearest := origin + Vector3.RIGHT * 3.0
	var open := origin + Vector3.BACK * 5.0
	site.hearth.position = nearest
	var wall_at := origin + Vector3(1.5, 1.0, 0)
	var wall_size := Vector3(0.3, 2.0, 2.0)
	var walls: CrowdWalls = arena._world.crowd_walls
	walls.add_box(wall_at, wall_size)
	_check(arena._terrain.closest_hearth(arena, origin, open) == open, "a slightly farther unobstructed hearth takes priority over a nearer one behind a wall")
	_check(arena._terrain.closest_hearth(arena, origin, origin + Vector3.BACK * 15.0) == nearest, "a long straight route does not replace a substantially closer hearth")
	var second_wall := origin + Vector3(0, 1.0, 2.0)
	walls.add_box(second_wall, Vector3(2.0, 2.0, 0.3))
	_check(arena._terrain.closest_hearth(arena, origin, open) == nearest, "both approaches blocked falls back to the nearest hearth")
	walls.remove_box(second_wall, Vector3(2.0, 2.0, 0.3))
	walls.remove_box(wall_at, wall_size)
	_check(arena._terrain.closest_hearth(arena, origin, open) == nearest, "the nearest hearth still wins when its approach is clear")
	arena._spawn_boss(nearest)
	var snow_maiden: Node = arena._boss
	snow_maiden._build_wall(origin)
	await physics_frame
	await physics_frame
	_check(walls.clear_path(origin, nearest) and arena._wall_between(origin, nearest), "the Snow Maiden wall reaches physics but not the static index")
	_check(arena._terrain.closest_hearth(arena, origin, open) == open, "the temporary ice wall also redirects guidance")
	var player: CharacterBody3D = arena._player
	player.position = origin
	var ice_wall: StaticBody3D = snow_maiden._wall
	ice_wall.position.z += 1.8
	await physics_frame
	await physics_frame
	_check(not arena._wall_between(origin, nearest) and player.test_move(player.global_transform, nearest - origin), "the ray clears the ice wall but the player clips its edge")
	var alternate := origin + Vector3.FORWARD * 5.0
	_check(arena._terrain.warmth_hint(arena, origin, alternate, arena._time) == "篝火 · 北 5 米", "the warning directs the player to the hearth that fits their body")
	_check(arena._terrain.closest_hearth(arena, origin, origin + Vector3.FORWARD * 15.0) == nearest, "a clipped approach keeps its bearing when no nearby alternate qualifies")
	ice_wall.position.z += 0.4
	await physics_frame
	await physics_frame
	_check(not player.test_move(player.global_transform, nearest - origin) and arena._terrain.closest_hearth(arena, origin, alternate) == nearest, "clearing the ice wall restores the closer hearth")
	_check(player.position == origin, "checking hearth approaches does not move the player")
	site.hearth.position = hearth + Vector3.UP * 0.04


func _test_hearth_entry_on_cold_tick() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 21304
	arena.profile_path = "user://cold-entry-test-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var hearth: Vector3 = arena.CAMPFIRE_AT.slide(Vector3.UP)
	var outside := hearth + Vector3.RIGHT * 1.48
	arena._player.position = outside
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._regional_weather.start(arena, Storm.BLIZZARD, hearth)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	arena._time = 14.0 - 1.0 / 60.0
	await process_frame
	Input.action_press(&"move_west")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(&"move_west")
	_check(arena._player.position.distance_to(hearth) < 1.45 and arena._regional_weather.cold_damage_left(arena._time) == 0.0, "real movement crosses into the fire on the first cold-damage frame")
	_check(arena._player.hp == 100 and is_equal_approx(arena._terrain._warm_until, arena._time + 5.0), "entering the fire refreshes warmth before the same-frame cold tick")
	_check(arena._hud._warmth.text == "篝火余温 5 秒", "the HUD acknowledges the entry frame")
	arena.free()
	await process_frame


func _test_blizzard_combat_frame(overlap: bool) -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 21304
	arena.profile_path = "user://cold-boundary-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	const STEP := 1.0 / 60.0
	var open := Vector3(192, 0, 192)
	arena._player.position = open
	arena._world.follow(open)
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._fire_cooldown = INF
	var clear_speed: float = arena._move_speed()
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, open)
	snow.ends = snow.starts + 30.0
	if overlap:
		arena._regional_weather.start(arena, Storm.BLIZZARD, open, true)
	var foe: Node = arena._spawn(&"troll", open + Vector3.BACK * 4.0)
	foe.stun_time = 120.0
	arena._time = snow.starts - STEP * 0.5
	arena._enemy_director.launch_bolt(arena, open + Vector3.LEFT * 0.15, Vector3.RIGHT, 12, Color.PURPLE)
	Input.action_press(&"move_east")
	arena._physics_process(STEP)
	Input.action_release(&"move_east")
	_check(is_equal_approx(arena._player.velocity.x, clear_speed * 0.8), "the first blizzard frame already slows real player movement")
	_check(arena._player.hp == 100 and arena._enemy_director._bolts.is_empty(), "the first blizzard frame blocks a normal enemy bolt")
	arena._time = snow.ends - 0.25
	arena._regional_weather.advance(arena)
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	arena._player.position = open
	foe.hp = 300
	arena._time = snow.ends - STEP * 0.5
	arena._enemy_director.launch_bolt(arena, open + Vector3.LEFT * 0.15, Vector3.RIGHT, 12, Color.PURPLE)
	Input.action_press(&"move_east")
	arena._physics_process(STEP)
	Input.action_release(&"move_east")
	_check(is_equal_approx(arena._player.velocity.x, clear_speed * (0.8 if overlap else 1.0)), "the expiry frame uses the movement speed of remaining weather")
	_check(arena._player.hp == (95 if overlap else 83) and foe.hp == 285, "the expiry frame keeps the last shared cold tick, and bolts resume only after all snow ends")
	arena.free()
	await process_frame


func _capture(arena: Node, slot := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame.save_png(args[slot]) == OK, "frontier warmth preview saved")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
