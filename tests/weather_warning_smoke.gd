extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")
const Director = preload("res://game/enemy_director.gd")
const GargoyleLord = preload("res://game/gargoyle_lord.gd")
const StormDragon = preload("res://game/bosses/storm_dragon.gd")
const ScorchDemon = preload("res://game/bosses/scorch_demon.gd")
const PlagueWitch = preload("res://game/bosses/plague_witch.gd")
const DangerRing = preload("res://game/hazards/danger_ring.gd")
const PixelFx = preload("res://game/fx.gd")
const FISSURE_ATLASES := [preload("res://assets/fx/quake.png"), preload("res://assets/fx/flame-pillar.png")]
const CAMPFIRE_ATLAS := preload("res://assets/fx/campfire.png")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-warning-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 80.0
	arena._update_hud()
	var label: Label = arena._hud._pending_weather
	_check(not label.visible, "clear weather shows no countdown row")
	arena._start_disaster(Storm.METEOR)
	arena._update_hud()
	_check(not label.visible and arena._hud.warning.text.contains("3 秒"), "one meteor warning uses only the main countdown")
	for kind: StringName in Storm.NAMES:
		if kind != Storm.METEOR:
			arena._start_disaster(kind)
	arena._update_hud()
	_check(label.visible and label.text.get_slice_count("\n") <= 3, "eight simultaneous warnings fit in at most three rows")
	_check(label.text.contains("全场酸雨 2秒"), "secondary warning row also identifies the acid scope")
	for kind: StringName in Storm.NAMES:
		var seconds := 3 if kind in [Storm.METEOR, Storm.BLIZZARD, Storm.FLOOD] else 2
		_check(label.text.contains("%s %d秒" % [Storm.NAMES[kind], seconds]), "pending countdown includes %s even during overlap" % kind)
	_check(arena._hud.warning.size.x == 200.0 and arena._hud._warning_fits(arena._hud.warning.text), "the summary stays between the player and currency panels")
	_check(arena._player.hp == 100, "drawing countdowns does not start or damage hazards")
	_check_countdown_layout(arena._hud)
	await _capture()
	arena._time = 81.20
	for meteor in arena._meteors:
		meteor.advance(meteor.started_at + meteor._age + 1.20)
	arena._update_hud()
	_check(label.text.contains("洪水 2秒") and label.text.contains("龙卷风 1秒"), "counts independently step down from actual event times")
	arena._time = 82.10
	for acid in arena._rains:
		acid.advance(acid.started_at + acid._age + 2.10)
	arena._update_hud()
	_check(label.text.contains("陨石雨 1秒") and label.text.contains("洪水 1秒"), "long warnings continue as short warnings expire")
	for name in ["地震", "熔岩裂隙", "龙卷风", "酸雨", "雷暴"]:
		_check(not label.text.contains(name), "expired warning is hidden: " + name)
	arena._regional_weather.start(arena, Storm.QUAKE, Vector3.ZERO)
	arena._update_hud()
	_check(label.text.contains("地震 2秒"), "another quake can be pending while the previous one has already started")
	arena._run_finished = true
	arena._update_hud()
	_check(not label.visible, "settlement hides pending warnings")
	arena.free()
	await process_frame
	await _test_overlapping_blizzard_countdowns()
	await _test_overlapping_thunder_countdowns()
	await _test_acid_timer()
	await _test_overlapping_acid_countdowns()
	await _test_local_acid_exposure()
	await _test_local_acid_rings()
	await _test_lightning_in_clear_and_snow()
	await _test_meteor_in_clear_and_snow()
	await _test_moving_disaster_outlines()
	await _test_fissure_outlines()
	await _test_warnings_above_fog()
	await _test_active_hazards_above_fog()
	await _test_rock_warnings()
	await _test_dive_warnings()
	await _test_regional_and_dragon_attacks()
	await _test_dragon_clear_weather()
	await _test_fire_and_poison_in_fog()
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: weather layout, localized acid presentation, warmth, pending and active hazards, enemy attacks above fog, and settlement cleanup.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_overlapping_blizzard_countdowns() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-snow-handoff-%d.cfg" % OS.get_process_id()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 480.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 483.25
	var first: RefCounted = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time = 484.50
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var label: Label = hud._pending_weather
	_check(label.visible and label.text.ends_with("暴风雪 2秒"), "an active blizzard still shows the earliest pending blizzard in the countdown row")
	_check(hud._snow.visible and hud._field_mask.visible and hud._warmth.visible, "the pending timer leaves active snow, low visibility and hearth guidance enabled")
	_check(not hud._blizzard_outlook.visible and hud.warning.text == "暴风雪 · 靠近篝火可取暖", "a follow-up warning does not replace the live blizzard status or tint")
	_check_countdown_layout(hud)
	first.cancelled = true
	arena._update_hud()
	_check(label.visible and label.text.ends_with("暴风雪 3秒"), "cancelling the first warning exposes the next scheduled one")
	arena._time = 487.50
	arena._update_hud()
	_check(not label.visible and hud._snow.visible, "the countdown disappears at onset without clearing active snow")
	arena._start_disaster(Storm.BLIZZARD)
	arena._run_finished = true
	arena._update_hud()
	_check(not label.visible and not hud._snow.visible, "settlement removes active and pending blizzard cues")
	arena.queue_free()
	await process_frame


func _test_overlapping_thunder_countdowns() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-thunder-overlap-%d.cfg" % OS.get_process_id()
	arena.biome = Biomes.KING
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._storm.next_impact = INF
	arena._time = 470.0
	arena._start_disaster(Storm.THUNDER, Vector3.RIGHT * 8.0, 472.0)
	var hud: CanvasLayer = arena._hud
	var label: Label = hud._pending_weather
	arena._update_hud()
	_check(hud._thunder_outlook.visible and not label.visible and hud.warning.text == "雷暴将至 · 首雷 2 秒",
		"a standalone thunder forecast uses the main warning")
	arena._time = 471.25
	arena._tick_storm(0.0)
	arena._time = 472.02
	arena._tick_storm(0.0)
	_check(arena._strikes[0].has_struck(), "fixture begins a real natural volley")
	arena._start_altar_disaster(Storm.THUNDER)
	arena._update_hud()
	_check(not hud._thunder_outlook.visible and hud.warning.text == "雷暴 · 离开落点和水洼",
		"a new thunder volley does not hide the existing live status or add a second forecast flash")
	_check(label.visible and label.text.ends_with("雷暴 2秒"), "the altar countdown is separate while the natural volley remains active")
	arena._time = 472.5
	arena._queue_extra_thunder(474.5)
	arena._time = 473.15
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(label.visible and label.text.ends_with("雷暴 1秒"), "only the next scheduled first bolt is listed")
	_check_countdown_layout(hud)
	arena._time = 473.26
	arena._tick_storm(0.0)
	var first_extra: Node = arena._strikes.back()
	arena._time = 473.74
	arena._tick_storm(0.0)
	var next_extra: Node = arena._strikes.back()
	_check(next_extra != first_extra and not first_extra.has_struck() and not next_extra.has_struck(),
		"both independent follow-up volleys publish real ground warnings before impact")
	arena._time = 474.1
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(first_extra.has_struck() and not next_extra.has_struck() and label.visible and label.text.ends_with("雷暴 1秒"),
		"the following volley countdown remains after the earlier first strike")
	arena._time = 474.6
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(next_extra.has_struck() and not label.visible and hud.warning.text == "雷暴 · 离开落点和水洼",
		"onset hides only the countdown, not ongoing thunder")
	arena._finish_run()
	_check(not label.visible and not hud._thunder_outlook.visible, "settlement removes the remaining thunder warnings")
	paused = false
	arena.queue_free()
	await process_frame


func _test_lightning_in_clear_and_snow() -> void:
	var arena := ARENA.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._player.position = Vector3.ZERO
	var wall := Vector3(2.1, 0.6, -0.9)
	arena._world.block(wall, Vector3(0.8, 1.2, 1.0), Color.DIM_GRAY, true)
	var first: Node3D = arena._add_lightning(Vector3(2.1, 0, -0.9))
	var second: Node3D = arena._add_lightning(Vector3(-1.6, 0, 0.4))
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer: Node2D = hud._lightning_warnings
	_check(not hud._field_mask.visible and layer.visible and layer.get_child_count() == 2, "clear weather uses the same two projected lightning warnings")
	_check(first.get_children().all(func(child: Node) -> bool: return not child is DangerRing), "hostile lightning never draws a second ring in the world viewport")
	if layer.get_child_count() == 2:
		var marker := layer.get_child(0) as Sprite2D
		var center: Vector3 = first.position + Vector3.UP * 0.034
		var camera: Camera3D = arena._camera
		var target_width := absf(camera.unproject_position(center + Vector3.RIGHT * first.RADIUS).x - camera.unproject_position(center).x) * 2.0
		_check(marker.position == camera.unproject_position(center).round() and absf(marker.scale.x * marker.texture.get_width() - target_width) <= 1.0, "the projected circle matches the impact center and radius even inside a wall")
	await _capture(12)
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	snow.starts = arena._time + 0.25
	arena._time = snow.starts
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(hud._field_mask.visible and layer.visible and layer.get_child_count() == 2, "snow retains the same single set of lightning markers")
	_check(hud._field_mask.get_index() < layer.get_index() and layer.get_index() < hud.player_silhouette.get_index(), "snow and the player render on opposite sides of the lightning layer")
	await _capture(13)
	arena._time = first.started_at + first.LEAD
	first.advance(arena._time)
	second.queue_free()
	arena._update_hud()
	_check(not layer.visible and arena._player.hp == 100, "striking or cancelling the last markers hides the layer without changing damage range")
	arena._add_lightning(Vector3.RIGHT * 0.45)
	arena._update_hud()
	_check(layer.visible and layer.get_child_count() == 2, "the next warning reuses an existing marker")
	arena._run_finished = true
	arena._update_hud()
	_check(not layer.visible, "settlement hides still-pending hostile lightning")
	arena.free()
	await process_frame


func _test_meteor_in_clear_and_snow() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://meteor-compositing-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var center := Vector3(3.0, 0, -1.5)
	arena._world.block(center + Vector3.UP * 0.8, Vector3(1.0, 1.6, 1.0), Color.DIM_GRAY, true)
	var burning: Node3D = arena._add_meteor(Vector3(-3.0, 0, 1.5))
	arena._time = burning.started_at + 3.01
	burning.advance(arena._time)
	var pending: Node3D = arena._add_meteor(center)
	var source: MeshInstance3D = pending.warning_ring(arena._time)
	var hud: CanvasLayer = arena._hud
	var camera: Camera3D = arena._camera
	arena._update_camera(1.0)
	arena._update_hud()
	_check(not hud._field_mask.visible and hud._ground_warnings.visible, "clear weather uses projected meteor rings")
	_check(source.layers == 0 and burning.active_ring(arena._time).layers == 0, "meteor rings cannot also draw in the world camera")
	_check(burning._wave != null and burning._wave.layers != 0, "meteor impact shock wave still draws in the world")
	if hud._ground_rings.get_child_count() == 1 and hud._ground_active_rings.get_child_count() == 1:
		var warning := hud._ground_rings.get_child(0) as Sprite2D
		var fire := hud._ground_active_rings.get_child(0) as Sprite2D
		var point := camera.unproject_position(source.global_position)
		var edge := camera.unproject_position(source.global_position + Vector3.RIGHT * pending.RADIUS)
		_check(warning.visible and warning.position == point.round() and absf(warning.scale.x * warning.texture.get_width() - absf(edge.x - point.x) * 2.0) <= 1.0, "meteor warning matches the locked damage circle inside a wall")
		_check(fire.visible and warning.modulate.a > fire.modulate.a, "a burning area is less prominent than a new impact")
		var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
		snow.starts = arena._time + 1.0
		arena._time = snow.starts
		arena._regional_weather.advance(arena)
		arena._update_hud()
		_check(hud._field_mask.visible and warning.is_visible_in_tree() and fire.is_visible_in_tree(), "the same meteor markers remain visible when blizzard starts")
		burning.extinguish()
		arena._update_hud()
		_check(not fire.visible and warning.is_visible_in_tree(), "extinguishing fire does not remove an unrelated impact warning")
	else:
		_check(false, "clear weather draws exactly one active fire and one pending impact marker")
	arena._finish_run()
	_check(not hud._ground_warnings.visible and source.layers == 0, "settlement leaves no meteor warning on either layer")
	paused = false
	arena.free()
	await process_frame


func _test_acid_timer() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-acid-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 360.0
	var local: Node = arena._add_acid(arena._player.position, true)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	_check(hud.warning.text == "将至 · 局部酸雨 2 秒" and not hud._full_rain_timer.visible, "local warning names its scope and has no field-wide timer")
	var full: Node = arena._add_acid(arena._player.position, false)
	arena._update_hud()
	_check(hud.warning.text == "将至 · 全场酸雨 2 秒", "a simultaneous full-field warning takes precedence over a localized one")
	local.advance(local.started_at + local._age + 2.0)
	full.advance(full.started_at + full._age + 2.0)
	arena._update_hud()
	_check(hud._full_rain_timer.visible and hud._full_rain_timer.text == "全场酸雨 · 余 23 秒", "full-field timer includes Maud's 15 percent duration trait")
	_check(arena._player.hp == 100, "the timer does not advance the damage schedule")
	arena._start_disaster(Storm.METEOR)
	full.advance(full.started_at + full._age + 1.1)
	arena._update_hud()
	_check(hud.warning.text.contains("陨石") and hud._full_rain_timer.text == "全场酸雨 · 余 22 秒", "meteor warning and live acid clock are independently visible")
	await _capture(1)
	full.queue_free()
	arena._update_hud()
	_check(not hud._full_rain_timer.visible and local.live, "an ended full-field event hides the timer even while a local event remains")
	var next: Node = arena._add_acid(arena._player.position, false)
	next.advance(next.started_at + next._age + 2.0)
	arena._update_hud()
	_check(hud._full_rain_timer.visible, "another storm starts a fresh timer")
	arena._run_finished = true
	arena._update_hud()
	_check(not hud._full_rain_timer.visible, "settlement hides the full-field timer")
	arena.free()
	await process_frame


func _test_overlapping_acid_countdowns() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-acid-overlap-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	var at: Vector3 = arena._player.position
	arena._time = 360.0
	var live_full: Node = arena._add_acid(at, false)
	arena._time = 362.0
	arena._prepare_acid()
	var local: Node = arena._add_acid(at, true, 1.6)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var label: Label = hud._pending_weather
	_check(hud.warning.text == "全场酸雨 · 火区熄灭" and not hud._acid_outlook.visible, "a local forecast does not hide the live full-field status or add a second forecast tint")
	_check(hud._full_rain_timer.visible and label.visible and label.text.ends_with("局部酸雨 2秒"), "remaining widespread rain and the upcoming local rain have independent timers")
	_check_countdown_layout(hud)
	arena._time = 363.20
	arena._prepare_acid()
	arena._player.position = at + Vector3.RIGHT * 2.4
	arena._update_hud()
	_check(not label.visible and hud._full_rain_timer.visible and _any_visible(hud._ground_rings), "leaving the local forecast hides only its text, not the area or live full-field timer")
	arena._player.position = at
	arena._update_hud()
	_check(label.visible and label.text.ends_with("局部酸雨 1秒") and is_equal_approx(local.activation_at(), 364.0), "re-entry reads the original local warning deadline")
	arena._time = 364.0
	arena._prepare_acid()
	arena._update_hud()
	_check(not label.visible and local.active_ring() != null and hud._full_rain_timer.visible, "onset retires only the completed warning")
	live_full.cancel()
	arena._add_acid(at, false)
	arena._update_hud()
	_check(hud.warning.text == "局部酸雨 · 离开紫色区域" and not hud._full_rain_timer.visible and label.visible
		and label.text.ends_with("全场酸雨 2秒"), "a later full-field warning keeps the current local rain status until it begins")
	arena._finish_run()
	_check(not label.visible and not hud._full_rain_timer.visible, "settlement retires pending and live acid timers")
	paused = false
	arena.queue_free()
	await process_frame


func _test_local_acid_exposure() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-local-acid-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 96.0
	arena._ambient_weather.advance(arena.biome, arena._time)
	var start: Vector3 = arena._player.position
	arena._update_storm_light()
	var daylight: Color = arena._sun.light_color
	var energy: float = arena._sun.light_energy
	var at := start + Vector3(3.8, 0, 0)
	var acid: Node3D = arena._add_acid(at, true, 1.6)
	var hud: CanvasLayer = arena._hud
	arena._update_storm_light()
	arena._update_hud()
	var ring: MeshInstance3D = acid.warning_ring()
	_check(not hud.warning.visible and not hud._acid_outlook.visible and hud._ground_warnings.visible and _any_visible(hud._ground_rings), "a nearby local forecast shows its ground ring but no screen-wide warning outside")
	_check(arena._sun.light_color.is_equal_approx(daylight) and is_equal_approx(arena._sun.light_energy, energy), "a remote local forecast leaves map lighting unchanged")
	await _capture(10)
	arena._player.position = at
	arena._update_storm_light()
	arena._update_hud()
	_check(hud.warning.text == "将至 · 局部酸雨 2 秒" and hud._acid_outlook.visible and not arena._sun.light_color.is_equal_approx(daylight), "entering the ring activates the existing forecast without restarting it")
	acid.advance(acid.started_at + acid._age + acid.WARNING)
	arena._update_hud()
	_check(hud.warning.text == "局部酸雨 · 离开紫色区域" and not hud._ambient_precipitation.visible, "live local acid replaces drizzle feedback only while inside")
	arena._player.position = start
	arena._update_storm_light()
	arena._update_hud()
	_check(not hud.warning.visible and hud._ambient_precipitation.visible and acid.active_ring() == ring and hud._ground_warnings.visible and _any_visible(hud._ground_active_rings), "leaving live acid restores drizzle and preserves the danger boundary")
	_check(arena._sun.light_color.is_equal_approx(daylight) and is_equal_approx(arena._sun.light_energy, energy), "leaving acid restores lighting immediately")
	_check(arena._has_disaster(Storm.ACID) and acid.contains(at) and not acid.contains(start), "presentation does not remove or move the current acid event")
	await _capture(11)
	arena._start_disaster(Storm.METEOR)
	arena._update_hud()
	_check(hud.warning.text == "陨石即将落地 · 3 秒" and not hud._pending_weather.visible, "remote acid does not turn a single meteor into a displayed overlap")
	arena.free()
	await process_frame


func _test_local_acid_rings() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://local-acid-rings-%d.cfg" % OS.get_process_id()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var center := Vector3(4.0, 0, -1.0)
	arena._world.block(center + Vector3.UP * 0.8, Vector3(1.0, 1.6, 1.0), Color.DIM_GRAY, true)
	var local: Node3D = arena._add_acid(center, true, 1.6)
	var global_rain: Node3D = arena._add_acid(Vector3.ZERO, false)
	var source: MeshInstance3D = local.warning_ring()
	var hud: CanvasLayer = arena._hud
	var camera: Camera3D = arena._camera
	arena._update_camera(1.0)
	arena._update_hud()
	_check(source.layers == 0, "local acid never draws a second world ring")
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and hud._ground_rings.get_child_count() == 1, "only local acid projects a ring in clear weather")
	if hud._ground_rings.get_child_count() == 1:
		var pending := hud._ground_rings.get_child(0) as Sprite2D
		var point := camera.unproject_position(source.global_position)
		var edge := camera.unproject_position(source.global_position + Vector3.RIGHT * local.radius)
		_check(pending.is_visible_in_tree() and pending.position == point.round() and absf(pending.scale.x * pending.texture.get_width() - absf(edge.x - point.x) * 2.0) <= 1.0, "local acid projects its exact fixed center and radius despite the wall")
		var alpha := pending.modulate.a
		var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
		arena._time = 3.0
		arena._regional_weather.advance(arena)
		arena._update_hud()
		_check(hud._field_mask.visible and pending.is_visible_in_tree() and hud._ground_rings.get_child_count() == 1, "snow keeps exactly the same local acid warning")
		local.advance(local.started_at + local._age + local.WARNING)
		global_rain.advance(global_rain.started_at + global_rain._age + global_rain.WARNING)
		snow.cancelled = true
		arena._regional_weather.advance(arena)
		arena._update_hud()
		_check(not hud._field_mask.visible and not pending.visible and hud._ground_active_rings.get_child_count() == 1, "only the active local acid boundary remains when the fog clears")
		if hud._ground_active_rings.get_child_count() == 1:
			var live := hud._ground_active_rings.get_child(0) as Sprite2D
			_check(live.is_visible_in_tree() and live.position == point.round() and live.modulate.a < alpha, "active local rain is less prominent without moving its boundary")
		_check(local._drops != null and local._drops.layers != 0, "rain particles still render in the world as before")
		local.advance(local.started_at + local._age + local.active_left() + 0.01)
		arena._update_hud()
		_check(not hud._ground_warnings.visible and global_rain.active_left() > 0.0, "the boundary expires while full-field acid stays active without a ring")
	var next: Node3D = arena._add_acid(center, true, 1.6)
	arena._finish_run()
	_check(not hud._ground_warnings.visible and next.warning_ring() == null and not next.is_visible_in_tree(),
		"settlement removes the pending local acid weather and its projected circle")
	paused = false
	arena.free()
	await process_frame


func _test_moving_disaster_outlines() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://moving-outlines-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var hud: CanvasLayer = arena._hud
	var camera: Camera3D = arena._camera
	var weather: Variant = arena._volumes
	weather.start(arena, Storm.TORNADO, Vector3(4, 0, -2))
	weather.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	var twister: Variant = weather._twisters[0]
	var flood: Variant = weather._floods[0]
	arena._update_camera(1.0)
	arena._update_hud()
	_check(twister.ring.layers == 0 and flood.front.layers == 0, "moving hazards have no duplicate world markers")
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and hud._ground_rings.get_child_count() == 1 and hud._ground_edges.get_child_count() == 1, "clear weather projects a tornado ring and one flood line")
	var start: Vector3 = twister.at
	arena._time = 4.0
	weather.advance(arena, 0.5)
	weather._leave_scorch(arena, start)
	var trail: Variant = weather._scorches[0]
	arena._update_hud()
	_check(twister.at != start and trail.ring.layers == 0 and trail.flame != null and trail.flame.visible and flood.surface.visible and flood.surface.layers != 0, "moving hazard boundaries do not replace the water surface or the fire trail effect")
	if hud._ground_active_rings.get_child_count() == 2 and hud._ground_edges.get_child_count() == 1:
		var suction := hud._ground_active_rings.get_child(0) as Sprite2D
		var fire := hud._ground_active_rings.get_child(1) as Sprite2D
		var waterline := hud._ground_edges.get_child(0) as Line2D
		_check(suction.is_visible_in_tree() and suction.modulate.a < 0.84 and suction.position == camera.unproject_position(twister.ring.position).round(), "active suction follows the moving center in a subdued color")
		_check(fire.is_visible_in_tree() and fire.position == camera.unproject_position(trail.ring.position).round(), "the former tornado position has its own fixed fire boundary")
		var edge: Vector3 = flood.front.position + Vector3.FORWARD * 15.5
		_check(waterline.is_visible_in_tree() and waterline.get_point_count() == 2 and waterline.points[0] == camera.unproject_position(edge).round(), "clear weather waterline uses the real advancing wet boundary")
		arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
		arena._time = 7.0
		arena._regional_weather.advance(arena)
		arena._update_hud()
		_check(hud._field_mask.visible and suction.is_visible_in_tree() and waterline.is_visible_in_tree(), "the same moving boundaries remain visible when fog begins")
	else:
		_check(false, "clear weather retains the two active boundaries and the flood line")
	arena._time = twister.ends
	weather.advance(arena, 0.0)
	arena._update_hud()
	_check(not _any_visible(hud._ground_active_rings) and _any_visible(hud._ground_edges), "expiring tornado and fire do not remove the still-live flood line")
	arena._finish_run()
	_check(not hud._ground_warnings.visible and flood.front.layers == 0, "settlement removes the moving hazard markings without a lingering world line")
	paused = false
	arena.free()
	await process_frame


func _test_fissure_outlines() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://fissure-outlines-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var hud: CanvasLayer = arena._hud
	var camera: Camera3D = arena._camera
	var regional: Variant = arena._regional_weather
	var quake: Variant = regional.start(arena, Storm.QUAKE, Vector3(-5, 0, -4), false, true)
	var magma: Variant = regional.start(arena, Storm.MAGMA, Vector3(5, 0, -3))
	var strip: MeshInstance3D = magma.lines[0]
	arena._update_camera(1.0)
	arena._update_hud()
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and hud._ground_edges.get_child_count() == 4, "clear weather shows the same four projected fissure outlines as fog")
	_check(quake.lines[0].layers == 0 and strip.layers == 0 and strip.get_child_count() == 1, "fissure geometry is projected once; magma keeps only its separate world glow")
	if hud._ground_edges.get_child_count() == 4 and strip.get_child_count() == 1:
		var warning := hud._ground_edges.get_child(3) as Line2D
		var glow := strip.get_child(0) as MeshInstance3D
		var bounds: Vector2 = strip.mesh.size * 0.5
		var corner := camera.unproject_position(strip.to_global(Vector3(-bounds.x, 0, -bounds.y))).round()
		_check(warning.is_visible_in_tree() and warning.points[0] == corner and glow.layers != 0, "the magma warning uses the same rotated bounds as damage and retains its bright seam")
		var alpha := warning.default_color.a
		arena._time = magma.starts
		regional.advance(arena)
		arena._update_hud()
		_check(not glow.visible and not warning.visible and hud._ground_active_edges.get_child_count() == 4, "eruption removes the glow and swaps warnings for subdued outlines")
		if hud._ground_active_edges.get_child_count() == 4:
			var live := hud._ground_active_edges.get_child(3) as Line2D
			_check(live.is_visible_in_tree() and live.points[0] == corner and live.default_color.a < alpha, "the same location remains marked with lower priority")
		var next: Variant = regional.start(arena, Storm.MAGMA, Vector3(6, 0, 3))
		var next_glow: MeshInstance3D = next.lines[0].get_child(0)
		var fx: Array[PixelFx] = []
		var campfire: PixelFx
		for child in arena.find_children("*", "Sprite3D", true, false):
			if child is PixelFx and child.texture is AtlasTexture:
				if child.texture.atlas in FISSURE_ATLASES and child.is_visible_in_tree():
					fx.append(child)
				elif child.texture.atlas == CAMPFIRE_ATLAS:
					campfire = child
		_check(fx.size() == 4 and arena._particles.active > 0, "three fissure eruptions, the magma pillar, and debris really exist on the settling frame")
		var impact: PixelFx = arena._fx_pool.take(arena.IMPACT_SHEET, arena._impact_data, 0.018, Vector3.ZERO)
		_check(impact != null and impact.is_visible_in_tree(), "a pooled combat effect is still active before settlement")
		arena._finish_run()
		_check(not next_glow.visible and not hud._ground_warnings.visible, "settlement retracts a still-brightening seam and live outlines at once")
		for sprite in fx:
			_check(not sprite.is_visible_in_tree() and sprite.is_queued_for_deletion(), "settlement retires the live eruption sprite before the next frame")
		_check(impact != null and not impact.is_visible_in_tree() and arena._fx_pool._active_visuals == 0, "settlement recycles pooled leftovers too")
		_check(arena._particles.active == 0 and arena._particles.multimesh.visible_instance_count == 0, "no battle debris remains frozen behind the settlement")
		_check(campfire != null and campfire.is_visible_in_tree() and not campfire.is_queued_for_deletion(), "settlement retains the decorative campfire")
		paused = false
	arena.free()
	await process_frame


func _test_warnings_above_fog() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-fog-%d.cfg" % OS.get_process_id()
	arena.biome = Biomes.FROST
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._player.position = Vector3(8, 0, 0)
	var camera: Camera3D = arena._camera
	var hud: CanvasLayer = arena._hud
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	arena._world.block(Vector3(4.0, 0.8, -2.0), Vector3(1.4, 1.6, 1.3), Color("#576261"), true)
	var meteor: Node3D = arena._add_meteor(Vector3(3.0, 0.0, -3.0))
	var acid: Node3D = arena._add_acid(Vector3(1.0, 0.0, 3.0), true, 2.5)
	arena._add_acid(Vector3.ZERO, false)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, Vector3(8.0, 0.0, -4.0))
	arena._regional_weather.start(arena, Storm.MAGMA, Vector3(10.5, 0.0, 1.0))
	arena._volumes.start(arena, Storm.TORNADO, Vector3(10.5, 0.0, 5.5))
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	arena._economy.compasses = 1
	arena._economy.xp_bonus_until = 24.0
	arena._update_camera(1.0)
	arena._update_hud()
	hud.set_merchant_hint("流浪商人 · 东 18 米")
	hud.set_foresight(Storm.BLIZZARD)
	_check_countdown_layout(hud)
	var silhouette: Sprite2D = hud.player_silhouette
	var pending: Label = hud._pending_weather
	var top_of_player := silhouette.position.y - silhouette.texture.get_height() * silhouette.scale.y * 0.5
	_check(hud._warmth.get_global_rect().end.y <= pending.position.y and pending.get_global_rect().end.y < top_of_player, "warmth and the three countdown rows stay above the player in the standard combat view")
	_check(hud._warmth.visible and hud._inventory.visible and not hud._inventory.get_global_rect().intersects(_label_ink_bounds(hud._warmth)), "weather advice and inventory appear simultaneously without overlap")
	_check(hud._warmth.text.contains("11 秒后扣血") and not hud._merchant_hint.get_global_rect().intersects(_label_ink_bounds(hud._warmth)), "cold countdown fits beside guidance and the merchant row during overlap")
	_check(hud._inventory.text.contains("气象罗盘") and hud._inventory.text.contains("双倍经验 21s") and hud._merchant_hint.get_global_rect().end.y <= hud._inventory.position.y, "right column keeps merchant, compass and XP bonus on separate rows")
	_check(hud._foresight_hint.visible and hud._foresight_hint.position.y > hud._inventory.get_global_rect().end.y, "foresight gets its own row below the inventory")
	_check(hud._field_mask.visible and hud._ground_warnings.visible, "ground shapes remain visible in heavy blizzard")
	_check(hud._field_mask.get_index() < hud._ground_warnings.get_index() and hud._ground_warnings.get_index() < hud.player_silhouette.get_index(), "weather cannot cover the marks and marks cannot cover the player")
	var ring_nodes: Node2D = hud._ground_rings
	var edges: Node2D = hud._ground_edges
	_check(ring_nodes.get_child_count() == 3 and edges.get_child_count() == 5, "meteor, local rain, twister, three quake strips, magma and flood boundary are drawn; full acid draws no circle")
	if ring_nodes.get_child_count() == 3 and edges.get_child_count() == 5:
		var rain_ring := ring_nodes.get_child(1) as Sprite2D
		var fissure := edges.get_child(0) as Line2D
		var flood := edges.get_child(4) as Line2D
		var mesh: MeshInstance3D = quake.lines[0]
		var size: Vector2 = mesh.mesh.size * 0.5
		_check(rain_ring.position == camera.unproject_position(acid.warning_ring().global_position).round(), "rain keeps its actual fixed center")
		_check(fissure.points[0] == camera.unproject_position(mesh.to_global(Vector3(-size.x, 0.0, -size.y))).round() and fissure.points[0] == fissure.points[4], "fissure outline uses the actual rotated hazard bounds")
		_check(flood.get_point_count() == 2 and flood.points[0] == camera.unproject_position(Vector3(15.5, 0.074, -15.5)).round(), "water line stays on the actual chunk edge")
	_check(arena._player.hp == 100, "compositing warnings does not inflict damage")
	await _capture(2)
	meteor.advance(meteor.started_at + meteor._age + 3.0)
	arena._rains.erase(acid)
	acid.queue_free()
	quake.cancelled = true
	arena._time = 5.1
	arena._update_hud()
	_check(not ring_nodes.get_child(0).visible and edges.get_child(0).visible and not edges.get_child(1).visible, "impact and cancellation remove expired copies while the flood keeps warning")
	arena._time = 12.0
	arena._volumes.advance(arena, 0.0)
	arena._update_hud()
	var waterline := edges.get_child(0) as Line2D
	var flood: Variant = arena._volumes._floods[0]
	var water_edge: float = flood.front.position.x
	_check(waterline.visible and water_edge < 15.5 and waterline.points[0] == camera.unproject_position(Vector3(water_edge, 0.074, -15.5)).round(), "live waterline follows the advancing flood above heavy snow")
	arena._player.position = Vector3(water_edge + 0.85, 0, 0)
	arena._update_camera(1.0)
	arena._update_hud()
	_check(hud._flood_hint.visible and _label_ink_bounds(hud._flood_hint).size.x < hud._flood_hint.size.x, "wet player gets a readable warning alongside other weather notices")
	await _capture(5)
	arena._player.position = Vector3(water_edge - 0.85, 0, 0)
	arena._update_hud()
	_check(not hud._flood_hint.visible, "wet warning clears at the dry side of the line")
	arena._time = flood.ends
	arena._volumes.advance(arena, 0.0)
	arena._update_hud()
	_check(not waterline.visible, "receding flood removes its projected boundary")
	arena._add_meteor(Vector3(3, 0, -3))
	arena._update_hud()
	_check(ring_nodes.get_child(0).visible and ring_nodes.get_child_count() == 3, "a new pending warning reuses an existing marker")
	arena._run_finished = true
	arena._update_hud()
	_check(not hud._field_mask.visible and not hud._ground_warnings.visible and not hud._flood_hint.visible, "result removes the weather mask and active weather previews")
	arena._run_finished = false
	snow.cancelled = true
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(hud._ground_warnings.visible and ring_nodes.get_child(0).visible and not _any_visible(edges), "clearing the fog keeps the arriving meteor and removes fog-only edge projections")
	arena.free()
	await process_frame


func _test_active_hazards_above_fog() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://weather-active-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	var center := Vector3(2.8, 0, -1.5)
	var storm_point := Vector3(-2.75, 0, 1.4)
	arena._world.block(Vector3(2.8, 0.8, -1.5), Vector3(1.0, 1.6, 1.0), Color("#576261"), true)
	var meteor: Node3D = arena._add_meteor(center)
	var rain: Node3D = arena._add_acid(storm_point, true, 1.45)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, Vector3(-3.0, 0.0, -3.0))
	var magma: Variant = arena._regional_weather.start(arena, Storm.MAGMA, Vector3(4.8, 0.0, 0.6))
	arena._volumes.start(arena, Storm.TORNADO, Vector3(3, 0, 2.75))
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var active_rings := hud.get("_ground_active_rings") as Node2D
	var active_edges := hud.get("_ground_active_edges") as Node2D
	if active_rings == null or active_edges == null:
		_check(false, "active hazard outlines have their own layer above fog")
		arena.free()
		await process_frame
		return
	_check(active_rings.get_child_count() == 0 and active_edges.get_child_count() == 0, "unresolved dangers appear only in the warning layer")
	var camera: Camera3D = arena._camera
	arena._time = 6.1
	rain.advance(rain.started_at + rain._age + 3.1)
	meteor.advance(meteor.started_at + meteor._age + 3.1)
	arena._regional_weather.advance(arena)
	arena._volumes.advance(arena, 0.5)
	arena._update_hud()
	_check(hud._ground_warnings.get_index() > hud._field_mask.get_index() and hud._ground_warnings.get_index() < hud.player_silhouette.get_index(), "active outlines stay above fog and behind the player")
	_check(active_rings.get_index() < hud._ground_rings.get_index() and active_edges.get_index() < hud._ground_edges.get_index(), "new warnings draw in front of active outlines")
	_check(not _any_visible(hud._ground_rings) and not _any_visible(hud._ground_edges), "active dangers do not keep their pre-impact warning")
	_check(active_rings.get_child_count() == 3 and active_edges.get_child_count() == 4, "fire, local rain, twister, quake and magma keep visible live boundaries")
	if active_rings.get_child_count() == 3 and active_edges.get_child_count() == 4:
		var fire_ring := active_rings.get_child(0) as Sprite2D
		var rain_ring := active_rings.get_child(1) as Sprite2D
		var twister_ring := active_rings.get_child(2) as Sprite2D
		var twister: Variant = arena._volumes._twisters[0]
		_check(fire_ring.visible and fire_ring.position == camera.unproject_position(center + Vector3.UP * 0.034).round(), "live meteor fire outline is visible over the wall at its damage center")
		_check(rain_ring.visible and rain_ring.position == camera.unproject_position(storm_point + Vector3.UP * 0.034).round(), "local acid rain retains fixed live geometry")
		_check(twister_ring.visible and twister.at != Vector3(3, 0, 2.75) and twister_ring.position == camera.unproject_position(twister.ring.position).round(), "active tornado ring follows the actual moving suction zone")
		_check((active_edges.get_child(0) as Line2D).visible and (active_edges.get_child(3) as Line2D).visible, "live fissure outlines survive heavy snow")
		await _capture(6)
		var pending_meteor: Node3D = arena._add_meteor(Vector3(-4.2, 0, 1.6))
		arena._update_hud()
		var warning := hud._ground_rings.get_child(0) as Sprite2D
		_check(warning.visible and fire_ring.visible and warning.modulate.a > fire_ring.modulate.a, "pending impact remains more prominent than the existing fire")
		pending_meteor.queue_free()
		arena._player.position = center + Vector3.RIGHT * 1.5
		var enemy: Node3D = arena._spawn(&"skeleton", center + Vector3.LEFT * 1.5)
		var hp: int = arena._player.hp
		_check(arena._wall_between(arena._player.position, enemy.position), "solid wall separates both sides of the meteor fire")
		meteor.advance(meteor.started_at + meteor._age + 0.91)
		_check(arena._player.hp < hp and enemy.hp < enemy.max_hp, "active meteor fire continues to hurt both sides of the wall")
		meteor.extinguish()
		rain.queue_free()
		quake.cancelled = true
		magma.cancelled = true
		arena._time = twister.ends
		arena._regional_weather.advance(arena)
		arena._volumes.advance(arena, 0.0)
		arena._update_hud()
		_check(not _any_visible(active_rings) and not _any_visible(active_edges), "extinguished, cancelled and expired zones leave no projected outlines")
	arena.free()
	await process_frame


func _any_visible(layer: Node2D) -> bool:
	for child: Node in layer.get_children():
		if (child as CanvasItem).visible:
			return true
	return false


func _test_rock_warnings() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://weather-rocks-%d.cfg" % OS.get_process_id()
	arena.biome = Biomes.KING
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 480.0
	arena._spawn_boss(Vector3(-4, 0, -2))
	var boss: Node3D = arena._boss
	boss._quake_at = INF
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 488.0
	arena._regional_weather.advance(arena)
	var locked := Vector3(2, 0, 2)
	arena._player.position = locked
	var troll: Node3D = arena._spawn(&"troll", Vector3(4, 0, 0))
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	boss.tick(0.0, arena._player.position)
	arena._boss_intro = 0.0
	arena._player.position = Vector3.ZERO
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var rings: Node2D = hud._ground_rings
	var camera: Camera3D = arena._camera
	_check(hud._field_mask.visible and hud._ground_warnings.visible and rings.get_child_count() == 2, "troll rock and colossus stomp are visible through real snow")
	_check(not hud._warmth.visible and hud.warning.text == "暴风雪 · 视野受限", "blizzard outside the frontier no longer promises hearth warmth")
	if rings.get_child_count() == 2:
		var rock := rings.get_child(0) as Sprite2D
		var stomp := rings.get_child(1) as Sprite2D
		_check(rock.position == camera.unproject_position(locked + Vector3.UP * 0.036).round(), "moving does not recenter the rock warning")
		_check(stomp.position == camera.unproject_position(boss.impact_warning(arena._time).global_position).round() and stomp.scale.x > rock.scale.x, "stomp shows its own larger radius")
	await _capture(3)
	var hp: int = arena._player.hp
	arena._damage_enemy(boss, 1500)
	arena._update_hud()
	_check(not rings.get_child(1).visible and rings.get_child(0).visible, "phase transition cancels stomp without cancelling a separate rock")
	arena._time = 490.0
	arena._enemy_director.advance_attacks(arena, 0.0)
	arena._update_hud()
	_check(not rings.get_child(0).visible and arena._player.hp == hp, "rock resolution removes its circle, and sidestep avoids damage")
	arena._time = boss._rock_at
	boss.tick(0.0, arena._player.position)
	arena._update_hud()
	_check(rings.get_child(0).visible and boss.impact_warning(arena._time) != null, "colossus phase two rock reuses a warning")
	var rock: Node3D = boss._rock
	arena._damage_enemy(boss, 3000)
	arena._update_hud()
	_check(rings.get_child(0).visible and not rock.has_live_source(), "boss death preserves the airborne rock's warning")
	arena._finish_run()
	_check(not rock.visible and rock.warning(arena._time) == null and arena._colossus_rocks.is_empty(), "run settlement cancels an airborne rock and its warning")
	paused = false
	arena.free()
	await process_frame


func _check_countdown_layout(hud: CanvasLayer) -> void:
	var label: Label = hud._pending_weather
	var ink := _label_ink_bounds(label)
	_check(ink.size.x <= label.size.x - 2, "all countdown text fits inside the fixed logical width")
	_check(ink.position.x >= hud._left_status_panel.get_global_rect().end.x + 4 and ink.end.x <= hud._coins.get_global_rect().position.x, "countdown glyphs stay clear of both status columns")


func _test_dive_warnings() -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 71342
	arena.profile_path = "user://weather-dive-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.recovery_ring.hide()
	arena._time = 480.0
	arena._spawn_boss(Vector3(-4.0, 0, -2.0))
	var lord: GargoyleLord = arena._boss
	arena._boss_intro = 0.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 484.0
	arena._regional_weather.advance(arena)
	var locked := Vector3(0.8, 0, -0.7)
	arena._player.position = locked
	var gargoyle: Node3D = arena._spawn(&"gargoyle", Vector3(3.8, 0, -1.4))
	lord.tick(4.0, locked)
	arena._tick_enemies(1.0 / 60.0)
	var end: Vector3 = gargoyle.position + gargoyle.aim_direction * Director.GARGOYLE_DIVE_SECONDS * Director.GARGOYLE_DIVE_SPEED
	arena._player.position = Vector3(0.8, 0, 1.8)
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var arrows: Node2D = hud._enemy_charge_warnings
	var rings: Node2D = hud._ground_rings
	var camera: Camera3D = arena._camera
	_check(hud._field_mask.visible and arrows.visible and hud._ground_warnings.visible, "both dive cues stay above the live blizzard")
	_check(hud._field_mask.get_index() < arrows.get_index() and arrows.get_index() < hud.player_silhouette.get_index(), "dive arrow does not cover the player")
	_check(arrows.get_child_count() == 1 and rings.get_child_count() == 1, "exactly one dive arrow and one landing ring")
	if arrows.get_child_count() == 1 and rings.get_child_count() == 1:
		var arrow := arrows.get_child(0) as Line2D
		var ring := rings.get_child(0) as Sprite2D
		_check(arrow.points[1] == camera.unproject_position(end).round(), "gargoyle arrow uses actual locked velocity and time")
		_check(ring.position == camera.unproject_position(locked + Vector3.UP * 0.035).round(), "lord dive ring stays on the locked target")
		await _capture(4)
		arena._time = 484.50
		arena._tick_enemies(1.0 / 60.0)
		lord.tick(1.16, arena._player.position)
		arena._update_hud()
		_check(gargoyle.ai_mode == &"dive" and not arrows.visible and ring.visible, "released ordinary dive hides arrow; lord still shows landing during flight")
		var step := 1.0 / Engine.physics_ticks_per_second
		var steps := ceili(maxf(0.0, lord._until - lord._clock) / step) + 1
		for _frame in range(steps):
			if lord.mode != GargoyleLord.DIVING:
				break
			lord.tick(step, arena._player.position)
		arena._update_hud()
		_check(not ring.visible and arena._player.hp == 100, "landing clears ring and sidestep prevents damage")
		lord._next_dive = lord._clock
		lord.tick(0.01, arena._player.position)
		arena._update_hud()
		_check(ring.visible, "next dive reuses the marker")
		arena._damage_enemy(lord, 1000)
		arena._update_hud()
		_check(not ring.visible, "half-HP transition cancels pending landing immediately")
	arena.free()
	await process_frame


func _test_regional_and_dragon_attacks() -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 71342
	arena.profile_path = "user://weather-charge-breath-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.recovery_ring.hide()
	arena._time = 900.0
	arena._tick_boss(0.0)
	arena._boss_intro = 0.0
	var lord: GargoyleLord = arena._active_bosses[0]
	var dragon: StormDragon = arena._active_bosses.back()
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 904.0
	arena._regional_weather.advance(arena)
	arena._player.position = Vector3.ZERO
	lord.position = Vector3(0, 0, 4)
	lord.hp = 1000
	lord.tick(0.0, arena._player.position)
	lord._next_acid = INF
	lord._clock = lord._next_charge
	lord.tick(0.01, arena._player.position)
	dragon.position = Vector3(-4, 0, 0)
	dragon._warn_dive(arena._player.position)
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var rings: Node2D = hud._ground_rings
	var edges: Node2D = hud._ground_edges
	var lord_layer: Node2D = hud._lord_charge
	if _check_attack_projection(rings, lord_layer, "lord charge and dragon dive both project through snow"):
		var dive := rings.get_child(0) as Sprite2D
		var charge := lord_layer.get_child(0) as Line2D
		var camera: Camera3D = arena._camera
		var charge_stripe := lord._charge_preview.get_child(0) as MeshInstance3D
		var locked_dive := dragon._dive_target
		var locked_charge := charge.points
		arena._player.position = Vector3(3.0, 0, 2.0)
		arena._update_hud()
		_check(dive.position == camera.unproject_position(locked_dive + Vector3.UP * 0.035).round(), "dragon dive cue retains its original target")
		_check(charge.get_point_count() == 2 and charge.points == locked_charge and charge.points[0] == camera.unproject_position(charge_stripe.to_global(Vector3(0, 0, -charge_stripe.mesh.size.y * 0.5))).round(), "lord charge cue follows its real locked trajectory")
		_check(not _any_visible(edges), "lord charge uses one foreground line, not a second ground projection")
		await _capture(7)
		lord.tick(lord.CHARGE_WINDUP + 0.01, arena._player.position)
		dragon.position = locked_dive
		arena._time = dragon._dive_arrive + 0.01
		dragon.tick(0.01, arena._player.position)
		arena._update_hud()
		_check(not dive.visible and not lord_layer.visible and arena._player.hp == 100, "launch and impact clear both cues; the sidestep avoids the dive")
		arena._damage_enemy(dragon, 2500)
		dragon.position = Vector3(-5, 0, 0)
		arena._player.position = Vector3.ZERO
		dragon._begin_beam(arena._player.position)
		arena._update_hud()
		var breath := edges.get_child(0) as Line2D
		_check(breath.visible and breath.get_point_count() == 5, "the windup outline traces the full beam rectangle")
		var expected_corner := dragon._beam.to_global(Vector3(-dragon.BEAM_WIDTH * 0.5, 0, -dragon.BEAM_LENGTH * 0.5))
		_check(breath.points[0] == camera.unproject_position(expected_corner).round() and arena._player.hp == 100, "breath bounds match the locked attack and do not damage before ignition")
		arena._time = dragon._beam_ignite + 0.01
		dragon._tick_beam(arena._player.position)
		arena._update_hud()
		var active: Node2D = hud._ground_active_edges
		_check(not breath.visible and _any_visible(active) and arena._player.hp == 55, "ignition replaces the warning with a live outline and does the original damage")
		await _capture(8)
		arena._damage_enemy(dragon, 2500)
		arena._update_hud()
		_check(not _any_visible(active), "boss death immediately clears the active outline")
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + ".bak")
	arena.free()
	await process_frame


func _test_dragon_clear_weather() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://dragon-clear-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var dragon := StormDragon.new()
	dragon.setup(arena)
	arena._register_boss(dragon, Vector3(-5, 0, 0))
	arena._player.position = Vector3.ZERO
	arena._update_camera(1.0)
	dragon._warn_dive(arena._player.position)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var camera: Camera3D = arena._camera
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and hud._ground_rings.get_child_count() == 1 and dragon._dive_marker.layers == 0, "clear weather draws exactly one projected dragon dive circle")
	dragon._clear_dive()
	dragon._begin_beam(arena._player.position)
	var beam := dragon._beam
	arena._update_hud()
	_check(beam.layers == 0 and hud._ground_edges.get_child_count() == 1 and not _any_visible(hud._ground_rings) and arena._player.hp == 100, "clear weather shows the real beam outline without the damaging light or a stale dive ring")
	if hud._ground_edges.get_child_count() == 1:
		var warning := hud._ground_edges.get_child(0) as Line2D
		var corner := beam.to_global(Vector3(-dragon.BEAM_WIDTH * 0.5, 0, -dragon.BEAM_LENGTH * 0.5))
		_check(warning.points[0] == camera.unproject_position(corner).round(), "clear-weather beam projects its locked damage rectangle")
		arena._time = dragon._beam_ignite
		dragon._tick_beam(arena._player.position)
		arena._update_hud()
		_check(beam.layers != 0 and not warning.visible and _any_visible(hud._ground_active_edges) and arena._player.hp == 55, "ignition retains the bright beam and swaps to a subdued outline")
		arena._finish_run()
		_check(not beam.visible and not hud._ground_warnings.visible, "settlement immediately retracts the live beam and its outline")
		paused = false
	arena.free()
	await process_frame


func _check_attack_projection(rings: Node2D, edges: Node2D, message: String) -> bool:
	var both := _any_visible(rings) and edges.visible and _any_visible(edges)
	_check(both, message)
	return both


func _test_fire_and_poison_in_fog() -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.WASTES
	arena.profile_path = "user://weather-fire-poison-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.recovery_ring.hide()
	arena._time = 1080.0
	arena._spawn_boss(Vector3(-3, 0, -1))
	var demon: ScorchDemon = arena._boss
	var witch := PlagueWitch.new()
	witch.setup(arena)
	arena._witch = witch
	arena._register_boss(witch, Vector3(-3, 0, 3))
	arena._boss_intro = 0.0
	arena._terrain._sandstorm = true
	var target := Vector3(0, 0, -1)
	var pool := Vector3(3, 0, -1.4)
	arena._player.position = target
	demon._begin_cone(target)
	demon._make_fire(Vector3(2, 0, 3.0), 1.15, 4.0, 8)
	witch._throw_bottle(pool)
	var bottle: Node = arena._poison_bottles[0]
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var sector := hud.get("_boss_sector") as Line2D
	var rings: Node2D = hud._ground_rings
	var active: Node2D = hud._ground_active_rings
	if sector == null or not _any_visible(rings) or not _any_visible(active):
		_check(false, "demon cone, fire patch and poison landing all show through dense weather")
		arena.free()
		await process_frame
		return
	var camera: Camera3D = arena._camera
	_check(hud._field_mask.visible and sector.visible and sector.points[0] == sector.points[-1] and sector.points[1] == camera.unproject_position(demon._cone.global_position + demon._heading.rotated(Vector3.UP, -demon.FLAME_HALF) * demon.FLAME_RANGE).round(), "cone traces the actual sector above sand and closes at its origin")
	var warning_ink := sector.default_color.a
	arena._player.position = pool
	arena._time += 1.0
	bottle.advance(arena)
	demon._tick_cone(arena._player.position)
	arena._damage_enemy(witch, 2000)
	witch._blink_behind(arena._player.position)
	arena._update_hud()
	_check(active.get_child_count() == 2 and sector.default_color.a < warning_ink, "detonation adds the live poison and ignition softens the cone without removing it")
	var poison := active.get_child(0) as Sprite2D
	var ambush := rings.get_child(0) as Sprite2D
	_check(poison.position == camera.unproject_position(pool + Vector3.UP * 0.034).round(), "the poison patch stays on the locked landing point")
	_check(ambush.visible and ambush.position == camera.unproject_position(witch._ambush.global_position).round() and arena._player.hp == 100, "the ambush ring stays visible in the witch's fog before impact")
	await _capture(9)
	arena._time += 1.0
	bottle.advance(arena)
	_check(arena._player.hp == 90, "poison still deals its original 10 damage on the first live tick")
	arena._player.position = Vector3(-2, 0, -4)
	demon._clear_cone()
	arena._damage_enemy(witch, 2000)
	var fire: Node = arena._boss_fires[0]
	arena._time = 1084.0
	fire.advance(arena)
	arena._update_hud()
	_check(not sector.visible and not ambush.visible and _any_visible(active), "death clears the ambush but not an already active poison patch")
	arena._time = 1091.0
	bottle.advance(arena)
	arena._update_hud()
	_check(not _any_visible(active), "expired fire and poison leave no projected copy")
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + ".bak")
	arena.free()
	await process_frame


func _label_ink_bounds(label: Label) -> Rect2:
	var span := 0.0
	var font := label.get_theme_font("font")
	for line in label.text.split("\n"):
		span = maxf(span, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)
	var at := label.get_global_rect().position
	return Rect2(at + Vector2((label.size.x - span) * 0.5, 0.0), Vector2(span, label.size.y))


func _capture(index := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= index or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[index]) == OK, "weather countdown screen capture saved")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
