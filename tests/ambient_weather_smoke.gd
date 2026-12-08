extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Ambient = preload("res://game/ambient_weather.gd")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Characters = preload("res://game/characters.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_cycle()
	_test_storm_charge()
	await _test_drizzle()
	await _test_rain_achievements()
	await _test_exposure_on_upgrade_frame()
	await _test_rain_walk_after_revival()
	await _test_flurry()
	await _test_dust()
	await _test_low_cloud()
	for message in _failures:
		printerr("FAIL: ", message)
	if _failures.is_empty():
		print("PASS: ambient weather cycle, benign rain/snow/dust, rain reactions, compass, uninterrupted rain achievements, and hazard priority.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_cycle() -> void:
	for biome: StringName in Biomes.ORDER:
		var weather := Ambient.new()
		weather.advance(biome, 0.0)
		_check(weather.kind == Ambient.CLEAR and weather.shade == 0.0, "%s starts clear" % biome)
		weather.advance(biome, 62.0)
		_check(weather.kind == Ambient.CLOUDY and weather.shade > 0.0 and weather.shade < 1.0, "%s fades into cloud" % biome)
		weather.advance(biome, 96.0)
		_check(weather.kind == Ambient.LOCAL_WEATHER[biome], "%s displays its local weather" % biome)
		var strongest := weather.shade - 1.0 if biome == Biomes.KING else weather.precipitation
		weather.advance(biome, 128.0)
		var fading := weather.shade - 1.0 if biome == Biomes.KING else weather.precipitation
		_check(fading > 0.0 and fading < strongest, "%s local weather fades before ending" % biome)
		weather.advance(biome, 145.0)
		_check(weather.kind == Ambient.CLEAR and weather.shade == 0.0, "%s clears before the first disaster outlook" % biome)
		weather.advance(biome, 96.0 + Ambient.CYCLE)
		_check(weather.kind == Ambient.LOCAL_WEATHER[biome], "%s cycles from battle time" % biome)


func _test_storm_charge() -> void:
	var storm := Storm.new()
	_check(is_equal_approx(storm.buildup(90.0), 0.5), "first natural disaster fills over three minutes")
	storm.take_offset(180.0, 1.0, false)
	_check(storm.buildup(177.0) == 1.0 and storm.buildup(180.0) == 0.0, "locked forecast fills until planned impact, not the start of warning")
	_check(is_equal_approx(storm.buildup(225.0), 0.5), "second charge measures the scheduled interval")


func _test_drizzle() -> void:
	var arena := await _fixture(Biomes.WOODS)
	await _at_time(arena, 96.0)
	var hud: CanvasLayer = arena._hud
	_check(hud._ambient_label.text == "基础天气 · 细雨" and hud._ambient_precipitation.visible and not hud._rain.visible, "normal rain is shown separately from acid")
	_check(hud._drizzle_frames[0].region.size.y < hud._rain_frames[0].region.size.y, "drizzle omits the atlas ground-level splash band")
	_check(hud._storm_charge.visible and is_equal_approx(hud._storm_charge.value, arena._time / Storm.FIRST_IMPACT), "HUD uses natural timing, not the current ambient phase")
	_check(not hud._ambient_label.get_rect().intersects(hud._storm_charge_label.get_rect()) and not hud._storm_charge_label.get_rect().intersects(hud._storm_charge.get_rect()), "weather status and charge label and bar have separate rows")
	_check(not hud._field_mask.visible and arena._player.hp == 100 and arena._active_disaster_at(arena._player.position) == &"", "drizzle is not a hazardous rain")
	_check(arena._sound._air.selection == &"rain" and arena._storm.next_impact == Storm.FIRST_IMPACT, "drizzle uses the rain ambience without scheduling a disaster")
	await _capture(0)
	arena._hero.select(Characters.NYSSA)
	_check(is_equal_approx(arena._hero.attack_scale(arena, Build.WATER), 1.8), "Nyssa gains normal rain attack bonus")
	arena._build.perks.append(Build.STEAM_BURST)
	_check(not arena._is_water_at(Vector3.ZERO) and arena._combos.touched_fire_and_water(arena, Vector3.ZERO), "fire can create steam in drizzle away from puddles")
	_check(not arena._acid_extinguishes_fire(Vector3.ZERO) and not arena._in_active_acid(Vector3.ZERO), "drizzle does not extinguish fire as acid or produce toxic fume")
	arena._economy.compasses = 1
	_check(arena._economy.use_compass(arena) and not arena._rain_at(Vector3.ZERO) and arena._rains.is_empty(), "compass stops current natural drizzle instead of starting acid")
	_check(arena._journal.values.get("total.stop_rain", 0) == 0, "stopping plain drizzle does not count as stopping acid")
	await _at_time(arena, 111.0)
	_check(arena._ambient_weather.kind == Ambient.CLOUDY and not arena._rain_at(Vector3.ZERO), "natural rain stays cleared for its current window")
	arena._storm.next_impact = 9999.0
	await _at_time(arena, Ambient.CYCLE + 96.0)
	_check(arena._rain_at(Vector3.ZERO), "next natural rain window is not suppressed")
	var acid: Node = arena._add_acid(Vector3.ZERO, false)
	acid.advance(acid.started_at + acid._age + acid.WARNING + 0.01)
	arena._update_hud()
	_check(hud._rain.visible and not hud._ambient_precipitation.visible, "active acid replaces neutral rain particles")
	await _capture(1)
	arena._economy.compasses = 1
	_check(arena._economy.use_compass(arena) and arena._journal.values.get("total.stop_rain", 0) == 1 and arena._rains.is_empty(), "a compass stopping actual acid counts once even with simultaneous drizzle")
	arena._run_finished = true
	arena._update_hud()
	_check(not hud._ambient_label.visible and not hud._ambient_precipitation.visible and not hud._storm_charge.visible, "settlement hides ambient HUD")
	arena.free()
	await process_frame


func _test_rain_achievements() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._player.position = Vector3(96, 0, 96)
	_walk_in_rain(arena, 96, 108)
	_check(arena._journal.values.get("max.rain_walk", 0.0) == 12.0 and arena._journal.values.get("max.rain", 0.0) == 0.0, "walking in drizzle advances only the moving rain achievement")
	arena._journal.cast(arena._time)
	_check(arena._journal._streaks.get("max.rain_walk", -1.0) == 0.0, "casting interrupts the rain walk")
	_walk_in_rain(arena, 108, 113)
	arena._player.advance(Vector3.ZERO, 0.0, 1.0 / 60.0)
	arena._journal.exposure(arena, 1.0)
	_check(arena._journal._streaks.get("max.rain_walk", -1.0) == 0.0, "standing still interrupts the rain walk")
	_walk_in_rain(arena, 128, 131)
	_check(arena._journal._streaks.get("max.rain_walk", -1.0) == 0.0, "the streak breaks on the first dry moment")
	_walk_in_rain(arena, 295, 335)
	var acid: Node3D = arena._add_acid(arena._player.position, true)
	acid.advance(acid.started_at + acid._age + acid.WARNING)
	_walk_in_rain(arena, 335, 355, acid)
	_check(arena._journal.values.get("max.rain_walk", 0.0) == 60.0 and arena._journal.values.get("max.rain", 0.0) == 20.0, "drizzle and live acid connect across the changeover without double counting their overlap")
	arena._player.position += Vector3.RIGHT * 10.0
	_walk_in_rain(arena, 355, 356)
	_check(arena._journal._streaks.get("max.rain_walk", -1.0) == 0.0, "local rain stops counting outside its boundary")
	arena._finish_run()
	var profile := Profile.new()
	profile.load_from(arena.profile_path)
	_check(profile.achievement_states.get("rain_walk", 0) == 1 and profile.achievement_progress("max.rain_walk") == 60, "the sixty-second rain walk persists and unlocks its reward")
	paused = false
	arena.free()
	await process_frame


func _test_exposure_on_upgrade_frame() -> void:
	const STEP := 1.0 / 60.0
	var scratch := DirAccess.create_temp("tempest-upgrade-exposure")
	var arena := await _fixture(Biomes.WOODS, scratch.get_current_dir().path_join("profile.cfg"))
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._time = 140.0
	arena._player.position = arena.CAMPFIRE_AT.slide(Vector3.UP)
	arena._journal._continuous("max.camp", true, 30.0 - STEP)
	arena._journal._continuous("max.rain_walk", true, 60.0 - STEP)
	arena._spawn_xp_orb(arena._player.position, 5)
	arena._physics_process(STEP)
	_check(paused and arena._build.level == 2 and not arena._build.choices.is_empty(), "real pickup reaches the upgrade pause")
	_check(is_equal_approx(arena._journal.values.get("max.camp", 0.0), 30.0), "the pickup frame completes thirty seconds by the campfire")
	_check(arena._journal._streaks.get("max.rain_walk", -1.0) == 0.0, "the same dry, stationary frame still breaks a rain walk")
	var clock: float = arena._time
	var camp: float = arena._journal.values.get("max.camp", 0.0)
	for i in range(60):
		arena._physics_process(STEP)
	_check(arena._time == clock and arena._journal.values.get("max.camp", 0.0) == camp, "the menu does not add exposure or advance the clock")
	arena._choose_upgrade(0)
	arena._finish_run()
	var save := Profile.new()
	save.load_from(arena.profile_path)
	_check(save.achievement_states.get("camp", 0) == 1 and not save.achievement_states.has("rain_walk"), "only the completed streak is unlocked on disk")
	paused = false
	arena.free()
	await process_frame


func _test_rain_walk_after_revival() -> void:
	var scratch := DirAccess.create_temp("tempest-revival-rain")
	var arena := await _fixture(Biomes.WOODS, scratch.get_current_dir().path_join("profile.cfg"))
	arena._player.position = Vector3(96, 0, 96)
	_walk_in_rain(arena, 295, 335)
	_check(arena._journal.values.get("max.rain_walk", 0.0) == 40.0, "forty uninterrupted seconds are recorded before the fall")
	var troll: Node = arena._spawn(&"troll", arena._player.position + Vector3.RIGHT * 4.0)
	arena._journal.troll_follow(troll, true, 20.0)
	arena._journal.combo("蒸汽爆")
	arena._apply_field_item(arena.REVIVAL_CROSS)
	arena._hit_player_with_disaster(1000, false, Storm.THUNDER)
	_check(arena._player.hp == 0 and not arena._resolve_downed_player() and arena._player.hp == 50, "the cross really revives the fallen player")
	arena._use_healing_potion()
	arena._journal.combo("蒸汽爆")
	_check(arena._journal.values.get("max.combos", 0) == 1, "revival cannot make an already-seen combo count again")
	arena._journal.troll_follow(troll, true, 10.0)
	_check(troll.troll_follow_seconds == 10.0 and arena._journal.values.get("max.troll_friend", 0.0) == 20.0, "revival breaks the same troll's pursuit without erasing the earlier best")
	var acid: Node3D = arena._add_acid(arena._player.position, true)
	acid.advance(acid.started_at + acid._age + acid.WARNING)
	_walk_in_rain(arena, 335, 355, acid)
	_check(arena._player.hp > 0 and arena._journal._streaks.get("max.rain_walk") == 20.0, "the rain walk starts a new streak after revival")
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(saved.achievement_progress("max.rain_walk") == 40 and not saved.achievement_states.has("rain_walk"), "two segments do not unlock rain walk; the earlier personal best stays saved")
	_check(saved.achievement_progress("max.troll_friend") == 20 and not saved.achievement_states.has("troll_friend"), "separate pursuits cannot unlock troll friend")
	paused = false
	arena.free()
	await process_frame


func _walk_in_rain(arena: Node, start: int, end: int, acid: Node3D = null) -> void:
	if acid != null:
		acid.started_at = float(start) - acid.WARNING
	for at in range(start, end):
		arena._time = float(at)
		arena._ambient_weather.advance(arena.biome, arena._time)
		arena._player.advance(Vector3.LEFT if at % 2 == 0 else Vector3.RIGHT, 5.0, 1.0 / 60.0)
		arena._journal.track_acid_survival(arena, float(at), float(at + 1))
		arena._journal.exposure(arena, 1.0)
		if acid != null:
			acid.advance(acid.started_at + acid._age + 1.0)


func _test_flurry() -> void:
	var arena := await _fixture(Biomes.FROST)
	await _at_time(arena, 96.0)
	var hud: CanvasLayer = arena._hud
	_check(hud._ambient_label.text == "基础天气 · 飘雪" and hud._ambient_precipitation.visible and not hud._snow.visible, "gentle snow has a distinct layer")
	_check(not hud._field_mask.visible and not hud._warmth.visible and is_equal_approx(arena._move_speed(), arena.MAGE_SPEED), "gentle snow does not impair vision or movement or require warmth")
	await _capture(2)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	await _at_time(arena, 100.0)
	_check(hud._snow.visible and hud._field_mask.visible and hud._warmth.visible and not hud._ambient_precipitation.visible, "heavy blizzard retains its existing overlay; no doubled particles")
	_check(hud._ambient_precipitation.get_index() < hud._ground_warnings.get_index(), "ambient layer cannot cover disaster marks")
	arena.free()
	await process_frame


func _test_dust() -> void:
	var arena := await _fixture(Biomes.WASTES)
	await _at_time(arena, 96.0)
	var hud: CanvasLayer = arena._hud
	_check(hud._ambient_label.text == "基础天气 · 扬尘" and hud._ambient_precipitation.visible and not hud._field_mask.visible, "ordinary dust does not use the sandstorm mask")
	await _capture(3)
	await _at_time(arena, 124.0)
	_check(arena._terrain.sandstorm() and hud._field_mask.visible and not hud._ambient_precipitation.visible, "real sandstorm keeps priority and its original timing")
	arena.free()
	await process_frame


func _test_low_cloud() -> void:
	var arena := await _fixture(Biomes.KING)
	await _at_time(arena, 70.0)
	var cloudy_light: float = arena._sun.light_energy
	await _at_time(arena, 96.0)
	var hud: CanvasLayer = arena._hud
	_check(hud._ambient_label.text == "基础天气 · 低云" and arena._sun.light_energy < cloudy_light, "low clouds dim the ruins beyond the standard cloud phase")
	_check(not hud._ambient_precipitation.visible and not hud._field_mask.visible and not arena._rain_at(Vector3.ZERO), "low clouds do not grant rain bonuses or block vision")
	await _capture(4)
	arena.free()
	await process_frame


func _at_time(arena: Node, elapsed: float) -> void:
	arena._time = elapsed
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)


func _fixture(biome: StringName, save_path := "") -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.profile_path = "user://ambient-weather-%d.cfg" % OS.get_process_id() if save_path.is_empty() else save_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	await process_frame
	return arena


func _capture(index: int) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= index or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[index]) == OK, "saved ambient weather proof")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
