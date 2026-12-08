extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const Build = preload("res://game/run_build.gd")
const Biomes = preload("res://game/biomes.gd")

var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_meteors()
	await _test_forecast_layer()
	await _test_thunder()
	await _test_locked_thunder_crossed_deadline()
	await _test_locked_thunder_overlap()
	await _test_guide_feedback()
	await _test_first_guide_outlook()
	_test_guide_cooldown_boundary()
	await _test_guide_crosses_warning_lock(-0.004, false)
	await _test_guide_crosses_warning_lock(0.0, false)
	await _test_guide_crosses_warning_lock(0.004, false)
	await _test_guide_crosses_warning_lock(0.004, true)
	await _test_guide_crosses_warning_lock(0.004, true, true)
	await _test_guide_confirmation_while_charging()
	await _test_global_acid_with_rite()
	for kind: StringName in [Storm.QUAKE, Storm.MAGMA, Storm.TORNADO, Storm.FLOOD, Storm.ACID, Storm.BLIZZARD]:
		await _test_other(kind)
	for failure in _errors:
		printerr("FAIL: ", failure)
	if _errors.is_empty():
		print("PASS: foresight leads by three seconds, honors guidance, hands off exact marks for local hazards, and labels global disasters.")
	root.get_node("DesktopShutdown").request_close(0 if _errors.is_empty() else 1)


func _test_meteors() -> void:
	var arena := _fixture(Storm.METEOR)
	arena._time = 173.98
	arena._tick_storm(0.0)
	_check(arena._foresight == null and arena._meteors.is_empty(), "no preview before the three-second head start")
	arena._time = 174.0
	arena._tick_storm(0.0)
	var mark: Node3D = arena._foresight
	_check(mark != null and mark.get_child_count() == 3 and arena._meteors.is_empty(), "forecast exposes all three meteors without instantiating damage")
	if mark == null:
		await _cleanup(arena)
		return
	var recorded: Array[Vector3] = mark.meteor_offsets.duplicate()
	arena._player.position = Vector3(7, 0, 4)
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	arena._time = 175.0
	arena._tick_storm(0.0)
	arena._update_camera(1.0)
	arena._update_hud()
	_check(mark.position == Vector3.RIGHT * 5.0 and arena._hud._foresight_hint.visible, "moving the player does not move a forecast; guiding does")
	var hud: CanvasLayer = arena._hud
	_check(hud._forecast_ground.is_visible_in_tree() and hud._forecast_rings.get_child_count() == recorded.size(), "clear weather projects every meteor preview on the forecast layer")
	if hud._forecast_rings.get_child_count() == recorded.size():
		var sprite := hud._forecast_rings.get_child(0) as Sprite2D
		var source := mark.get_child(0) as MeshInstance3D
		_check(source.layers == 0 and sprite.position == arena._camera.unproject_position(source.global_position).round(), "the guided ring uses its projected center without a world copy")
	await _capture()
	arena._time = 177.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._foresight == null and not mark.visible and arena._storm.guide_offset.is_zero_approx(), "regular warning replaces the preview and spends guidance once")
	_check(not hud._forecast_ground.is_visible_in_tree() and hud._ground_rings.get_child_count() == recorded.size(), "formal meteor rings replace the preview in the same update")
	_check(arena._meteors.size() == recorded.size(), "meteor handoff preserves pattern size")
	for i in range(mini(arena._meteors.size(), recorded.size())):
		_check(arena._meteors[i].position.is_equal_approx(recorded[i] + Vector3.RIGHT * 5), "every meteor matches its displayed forecast")
	await _cleanup(arena)


func _test_forecast_layer() -> void:
	var arena := _fixture(Storm.MAGMA)
	var hud: CanvasLayer = arena._hud
	var layer := hud.get("_forecast_ground") as Node2D
	arena._time = 170.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 175.0
	arena._tick_storm(0.0)
	arena._update_camera(1.0)
	arena._update_hud()
	var source: MeshInstance3D = arena._foresight.get_child(0)
	_check(source.layers == 0, "the early fissure does not add a second world mark")
	_check(hud._field_mask.visible and layer != null and layer.is_visible_in_tree(), "the three-second preview remains visible during an unrelated blizzard")
	if layer != null:
		var edges: Node2D = layer.get_child(1)
		if edges.get_child_count() == 1:
			var edge := edges.get_child(0) as Line2D
			var camera: Camera3D = arena._camera
			var half_size: Vector2 = source.mesh.size * 0.5
			var corner := Vector3(-half_size.x, 0, -half_size.y)
			_check(edge.points[0] == camera.unproject_position(source.to_global(corner)).round() and layer.get_index() < hud._ground_edges.get_index(), "the preview matches the fissure outline underneath regular warnings")
			arena._storm.guide_offset = Vector3.RIGHT * 5
			arena._time = 176.0
			arena._tick_storm(0.0)
			arena._update_hud()
			var guided := edge.points
			_check(guided[0] == camera.unproject_position(source.to_global(corner)).round(), "guiding moves the projected preview with the locked geometry")
			arena._time = 178.0
			arena._tick_storm(0.0)
			arena._update_hud()
			_check(not layer.visible and hud._ground_edges.get_child_count() == 1 and (hud._ground_edges.get_child(0) as Line2D).points == guided, "the exact same outline hands off from turquoise to the real warning")
		else:
			_check(false, "one prospective fissure creates exactly one outline")
	await _cleanup(arena)


func _test_thunder() -> void:
	var arena := _fixture(Storm.THUNDER)
	arena._time = 175.0
	arena._tick_storm(0.0)
	var mark: Node3D = arena._foresight
	_check(mark != null and arena._strikes.is_empty() and arena._bolts_left == 0, "first bolt is previewed without starting the wave")
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	arena._time = 177.99
	arena._tick_storm(0.0)
	var position: Vector3 = mark.position if mark != null else Vector3(999, 0, 0)
	arena._player.position += Vector3.LEFT * 8.0
	arena._update_camera(1.0)
	arena._time = 178.0
	arena._tick_storm(0.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer: Node2D = hud._lightning_warnings
	_check(not hud._forecast_ground.is_visible_in_tree() and layer.visible and layer.get_child_count() == 1, "the teal preview becomes one formal warning as soon as the first target locks")
	_check(arena._strikes.is_empty() and arena._player.hp == 100, "the visible lock does not spawn or apply the bolt early")
	var marker := (layer.get_child(0) as Sprite2D) if layer.get_child_count() == 1 else null
	var point: Vector2 = arena._camera.unproject_position(position + Vector3.UP * 0.034).round()
	if marker != null:
		_check(marker.position == point, "the new warning retains the guided forecast center")
	var target: Node = arena._spawn(&"troll", position)
	var hp: int = target.hp
	arena._time = 179.25
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._strikes.size() == 1 and arena._strikes[0].position.is_equal_approx(position), "first bolt uses the previewed lock even after player movement")
	if marker != null:
		_check(layer.get_child_count() == 1 and layer.get_child(0) == marker and marker.position == point, "spawning the first bolt reuses the existing warning rather than drawing a duplicate")
	arena._time = 179.999
	arena._tick_storm(0.0)
	_check(target.hp == hp, "the first bolt cannot hit before the already advertised time")
	arena._time = 180.0
	arena._tick_storm(0.76)
	arena._update_hud()
	_check(target.hp < hp and not layer.visible, "the first bolt hits on the advertised time even if its sprite was spawned a step late")
	await _cleanup(arena)


func _test_locked_thunder_crossed_deadline() -> void:
	var arena := _fixture(Storm.THUNDER)
	arena._time = 175.0
	arena._tick_storm(0.0)
	arena._time = 178.0
	arena._tick_storm(0.0)
	var target: Node = arena._spawn(&"troll", arena._thunder_locked_point)
	var hp: int = target.hp
	arena._time = 180.003
	arena._tick_storm(0.0)
	_check(arena._strikes.size() == 1 and arena._strikes[0].has_struck() and target.hp < hp,
		"a sample that crosses both the sprite start and the advertised deadline resolves the locked strike immediately")
	hp = target.hp
	arena._tick_storm(0.0)
	_check(target.hp == hp, "settling an overdue locked first bolt does not strike twice")
	await _cleanup(arena)


func _test_locked_thunder_overlap() -> void:
	var arena := _fixture(Storm.THUNDER)
	arena._time = 175.0
	arena._tick_storm(0.0)
	arena._time = 178.0
	arena._tick_storm(0.0)
	var other: Node3D = arena._add_lightning(arena._thunder_locked_point + Vector3.RIGHT * 5.0)
	arena._update_camera(1.0)
	arena._update_hud()
	var layer: Node2D = arena._hud._lightning_warnings
	_check(layer.is_visible_in_tree() and layer.get_child_count() == 2 and (layer.get_child(0) as Sprite2D).position != (layer.get_child(1) as Sprite2D).position, "a separate strike does not erase or relock the pending first thunderbolt")
	other.advance(other.started_at + other.LEAD)
	arena._update_hud()
	_check(layer.visible and (layer.get_child(0) as Sprite2D).visible and not (layer.get_child(1) as Sprite2D).visible, "only the independent strike warning clears when it hits")
	arena._queue_extra_thunder(arena._time + 2.0)
	_check(arena._thunder_locked and arena._bolts_left > 0 and arena._extra_thunder.size() == 1,
		"natural and independent volleys are both scheduled before settlement")
	arena._finish_run()
	_check(not layer.visible and arena._strikes.is_empty() and not other.is_visible_in_tree(),
		"settlement hides both the independent lightning and the pending lock")
	_check(not arena._thunder_locked and arena._bolts_left == 0 and arena._extra_thunder.is_empty(),
		"settlement retires the pending volley without spawning its locked bolt")
	paused = false
	await _cleanup(arena)


func _test_guide_feedback() -> void:
	var arena := _fixture(Storm.ACID)
	var storm: Storm = arena._storm
	storm.guide_offset = Vector3(1.0, 0.0, -1.0).normalized() * Storm.GUIDE_DISTANCE
	storm.guide_ready_at = 205.0
	var offset := storm.guide_offset
	arena._time = 177.0
	arena._update_hud()
	var guide: Label = arena._hud.guide
	_check(guide.text == "待偏移 东北 5 米 · 28s", "guide shows the queued diagonal direction and fixed distance")
	arena._start_scheduled_disaster()
	arena._update_hud()
	_check(storm.guide_offset == offset and guide.text.begins_with("待偏移"), "full acid does not consume guidance or show a false success")
	storm.next_kind = Storm.METEOR
	arena._start_disaster(Storm.METEOR)
	arena._start_scheduled_disaster()
	_check(storm.guide_offset == offset and arena._journal.values.get("total.guides", 0) == 0, "suppressed duplicate meteor does not consume or count a guide")
	for meteor in arena._meteors:
		meteor.queue_free()
	arena._meteors.clear()
	storm.next_kind = Storm.METEOR
	arena._time = 180.0
	arena._start_scheduled_disaster()
	arena._update_hud()
	_check(storm.guide_offset.is_zero_approx() and guide.text == "已偏移 东北 5 米" and arena._journal.values.get("total.guides", 0) == 1, "a real targeted alert spends one guide and confirms its direction")
	await _capture(1)
	arena._time = 182.51
	arena._update_hud()
	_check(guide.text == "引导冷却 23s", "confirmation returns to the existing cooldown feedback")
	await _cleanup(arena)


func _test_first_guide_outlook() -> void:
	var arena := _fixture(Storm.METEOR, Biomes.WOODS)
	var storm: Storm = arena._storm
	var hint := arena._hud.get("_guide_outlook") as Label
	if hint == null:
		_check(false, "first forecast has a dedicated guidance tutorial")
		await _cleanup(arena)
		return
	arena._time = 149.99
	arena._update_hud()
	_check(not hint.visible, "guidance tutorial does not add visual noise before the first outlook")
	arena._time = 150.0
	arena._update_hud()
	_check(hint.visible and hint.text.contains("空格 / RT") and hint.text.contains("27秒"), "the meteor outlook teaches the actual input and time until the first lock")
	_check(arena._meteors.is_empty() and arena._player.hp == 100, "tutorial and forecast create neither a marker nor damage")
	var font := hint.get_theme_font("font")
	for line in hint.text.split("\n"):
		_check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x <= hint.size.x, "the instruction fits the central weather lane")
	await _capture(2)
	storm.next_kind = Storm.THUNDER
	arena._update_hud()
	_check(hint.text.contains("28秒"), "thunder uses its own two-second warning lead")
	storm.next_kind = Storm.METEOR
	arena._time = 176.0
	arena._update_hud()
	_check(hint.text.contains("后续"), "a new charge that cannot finish before lock is explicitly deferred")
	storm.charge(0.7, 176.0, true, Vector3.RIGHT)
	arena._update_hud()
	_check(hint.text.contains("蓄力中"), "a partial charge which can still finish is not deferred")
	storm.charge(0.8, 176.0, true, Vector3.RIGHT)
	arena._update_hud()
	_check(hint.text.contains("已蓄力") and storm.guide_offset == Vector3.RIGHT * 5.0, "ready charge supersedes the generic input instruction")
	arena._time = 177.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(hint.text.contains("已预警") and hint.text.contains("后续") and arena._meteors[0].position == Vector3.RIGHT * 5.0, "the lock transition is explained and respects the actual five-meter shift")
	arena._time = 180.0
	arena._update_hud()
	_check(not hint.visible, "the first guidance lesson leaves the screen at impact")
	arena._run_finished = true
	arena._update_hud()
	_check(not hint.visible, "settlement hides the guidance lesson")
	await _cleanup(arena)
	var frost := _fixture(Storm.BLIZZARD, Biomes.FROST)
	frost._time = 150.0
	frost._update_hud()
	var snow_hint: Label = frost._hud._guide_outlook
	_check(snow_hint.visible and snow_hint.text.contains("不可偏移") and snow_hint.text.contains("后续"), "global blizzard teaches that a prepared charge is saved for a later localized disaster")
	await _capture(3)
	var forecast: Label = frost._hud.warning
	var guide: Label = frost._hud.guide
	frost._storm.guide_offset = Vector3.RIGHT * 5.0
	_check(forecast.visible and guide.visible, "first-storm information is visible during play")
	frost._finish_run()
	_check(not forecast.visible and not guide.visible and not snow_hint.visible,
		"early settlement hides the forecast and guidance even before the first disaster")
	_check(frost._storm.guide_offset == Vector3.RIGHT * 5.0, "cancelling the status display does not spend a prepared guide")
	await _cleanup(frost)


func _test_guide_cooldown_boundary() -> void:
	const DELTA := 0.016
	var boundary := Storm.new()
	boundary.guide_ready_at = 100.0
	boundary.charge(DELTA, boundary.guide_ready_at, true, Vector3.RIGHT)
	_check(boundary.guide_charge == 0.0, "a held input gains no charge in a step ending at cooldown expiry")
	for offset: float in [-0.004, 0.0, 0.004]:
		var storm := Storm.new()
		var lock_at := storm.warning_at()
		var completion := lock_at + offset
		var ready := completion - Storm.GUIDE_SECONDS
		storm.guide_ready_at = ready
		var time := ready + DELTA / 2.0
		storm.charge(DELTA, time, true, Vector3.RIGHT)
		_check(is_equal_approx(storm.guide_charge, DELTA / 2.0), "a cooldown crossing only credits the ready part of the step")
		while time + DELTA < lock_at + DELTA / 2.0:
			time += DELTA
			storm.charge(DELTA, time, true, Vector3.RIGHT)
		var end := lock_at + DELTA / 2.0
		storm.charge(end - time, end, true, Vector3.RIGHT)
		_check(absf(storm.guide_ready_at - (completion + Storm.GUIDE_COOLDOWN)) < Storm.CLOCK_EPSILON,
			"the new cooldown starts at actual completion, not the end of the step: %s ms" % roundi(offset * 1000.0))
		var shift := Vector3.RIGHT * Storm.GUIDE_DISTANCE
		_check(storm.take_offset(end) == (shift if offset <= 0.0 else Vector3.ZERO)
			and storm.guide_offset == (Vector3.ZERO if offset <= 0.0 else shift),
			"held input across cooldown only shifts the warning if a full charge finished on time: %s ms" % roundi(offset * 1000.0))


func _test_guide_crosses_warning_lock(offset: float, had_earlier_guide: bool, pause_for_upgrade := false) -> void:
	var arena := _fixture(Storm.METEOR, Biomes.WOODS)
	var storm: Storm = arena._storm
	const LOCK := Storm.FIRST_IMPACT - Storm.PREVIEW_SECONDS
	const DELTA := 0.016
	var new_shift := Vector3.RIGHT * Storm.GUIDE_DISTANCE
	var earlier := Vector3.BACK * Storm.GUIDE_DISTANCE if had_earlier_guide else Vector3.ZERO
	arena._time = LOCK - DELTA / 2.0
	storm.guide_offset = earlier
	arena._tick_storm(0.0)
	var center: Vector3 = arena._foresight.anchor
	# A real movement/weapon step and its weather stage both cross the scheduled warning.
	arena._move_direction = Vector3.RIGHT
	storm.guide_charge = Storm.GUIDE_SECONDS - (LOCK + offset - arena._time)
	if pause_for_upgrade:
		arena._drop_xp(arena._player.position, 5)
	Input.action_press(&"guide")
	arena._advance_battle_step(DELTA)
	Input.action_release(&"guide")
	if pause_for_upgrade:
		_check(paused and arena._pending_weather_step > 0.0 and arena._meteors.is_empty(),
			"an XP pickup defers weather until after upgrading without discarding the guide")
		if not arena._build.choices.is_empty():
			arena._choose_upgrade(0)
		arena._physics_process(0.0)
		_check(not paused and arena._pending_weather_step == 0.0, "the paused warning settles once on resume")
	var current_shift := new_shift if offset <= 0.0 else earlier
	var tag := "(completion=%s ms, earlier=%s, paused=%s)" % [roundi(offset * 1000.0), had_earlier_guide, pause_for_upgrade]
	_check(not arena._meteors.is_empty() and arena._meteors[0].position.is_equal_approx(center + current_shift),
		"a newly finished guide only shifts a warning it completed in time for " + tag)
	_check(storm.guide_offset == (Vector3.ZERO if offset <= 0.0 else new_shift),
		"a late guide remains queued, even if a prior one was spent " + tag)
	_check(arena._journal.values.get("total.guide_charges", 0) == 1 and arena._journal.values.get("total.guides", 0) == int(not current_shift.is_zero_approx()),
		"completion and application are each counted at their own boundary " + tag)
	var guide: Label = arena._hud.guide
	arena._update_hud()
	if current_shift.is_zero_approx():
		_check(guide.text.begins_with("待偏移 东 5 米"), "only a queued direction is visible without an applied guide " + tag)
	else:
		var bearing := Biomes.bearing_text(current_shift, Storm.GUIDE_DISTANCE)
		_check(guide.text == "已偏移 " + bearing, "the warning confirms the direction it actually used " + tag)
	if had_earlier_guide:
		arena._time += 2.499
		arena._update_hud()
		_check(guide.text == "已偏移 南 5 米", "the applied direction remains visible until the confirmation expires " + tag)
		arena._time += 0.002
		arena._update_hud()
		_check(guide.text.begins_with("待偏移 东 5 米"), "the later direction returns after confirmation without being spent " + tag)
	if offset > 0.0:
		for meteor in arena._meteors:
			meteor.queue_free()
		arena._meteors.clear()
		storm.next_kind = Storm.METEOR
		arena._time = storm.next_impact - Storm.PREVIEW_SECONDS
		arena._tick_storm(0.0)
		_check(not arena._meteors.is_empty() and arena._meteors[0].position.is_equal_approx(arena._player.position + new_shift)
			and storm.guide_offset.is_zero_approx(), "the queued guide applies to the next eligible warning " + tag)
	await _cleanup(arena)


func _test_guide_confirmation_while_charging() -> void:
	var arena := _fixture(Storm.METEOR, Biomes.WOODS)
	var storm: Storm = arena._storm
	arena._time = storm.warning_at() - 0.008
	storm.guide_offset = Vector3.BACK * Storm.GUIDE_DISTANCE
	storm.guide_charge = 0.9
	Input.action_press(&"guide")
	arena._advance_battle_step(0.016)
	Input.action_release(&"guide")
	_check(storm.guide_charge > 0.9 and storm.guide_offset == Vector3.ZERO,
		"applying a prepared shift does not interrupt a new charge still in progress")
	_check(arena._hud.guide.text == "已偏移 南 5 米", "an ongoing charge cannot hide confirmation of the applied shift")
	await _cleanup(arena)


func _test_global_acid_with_rite() -> void:
	var arena := _fixture(Storm.ACID, Biomes.WOODS)
	arena._storm.next_impact = 366.0
	arena._time = 360.0
	arena._tick_storm(0.0)
	var rite: Node3D = arena._ritual_rain
	arena._player.position = Vector3.RIGHT * 11.0
	arena._time = 362.0
	arena._tick_storm(2.0)
	arena._update_hud()
	_check(rite != null and rite.live and not rite.contains(arena._player.position), "the local rite is live but does not cover the player")
	_check(arena._foresight != null and arena._foresight.kind == Storm.ACID and arena._hud._foresight_hint.visible, "a local rite does not suppress the preview of scheduled whole-arena acid")
	arena._time = 364.0
	arena._tick_storm(2.0)
	arena._update_hud()
	_check(arena._rains.size() == 2 and arena._foresight == null and arena._hud.warning.text.contains("全场酸雨"), "whole-arena acid warns on schedule while the local rite keeps running")
	if arena._rains.size() != 2:
		await _cleanup(arena)
		return
	var global_rain: Node3D = arena._rains.back()
	_check(global_rain.radius < 0.0 and not global_rain.live and arena._natural_slot_busy(Storm.ACID), "an existing whole-arena warning reserves the global slot")
	arena._time = 366.0
	arena._tick_storm(2.0)
	arena._time = 367.0
	arena._tick_storm(1.0)
	arena._update_hud()
	_check(global_rain.live and rite.live and arena._player.hp == 98, "global acid hits the player outside the ritual without replacing it")
	_check(arena._hud._full_rain_timer.visible, "active global rain has its own countdown")
	arena._storm.next_kind = Storm.ACID
	arena._storm.next_impact = 370.0
	arena._tick_storm(0.0)
	_check(arena._foresight == null, "an existing global acid effect prevents a duplicate preview")
	arena._time = 368.0
	arena._tick_storm(1.0)
	_check(arena._rains.size() == 2, "a duplicate scheduled whole-arena rain is still suppressed")
	await _cleanup(arena)


func _test_other(kind: StringName) -> void:
	var arena := _fixture(kind)
	var warned_at: float = arena._storm.next_impact - arena._storm.warning_lead()
	arena._time = warned_at - 3.0
	arena._tick_storm(0.0)
	var mark: Node3D = arena._foresight
	_check(mark != null and not arena._has_disaster(kind), "forecast has no live hazard: %s" % kind)
	if mark == null:
		await _cleanup(arena)
		return
	var points: Array[Vector3] = []
	for node: Node3D in mark.get_children():
		points.append(node.global_position.slide(Vector3.UP))
	arena._update_camera(1.0)
	arena._update_hud()
	var layer := arena._hud.get("_forecast_ground") as Node2D
	if layer != null:
		_check(layer.is_visible_in_tree() == not points.is_empty(), "only localized hazards have a ground preview")
		if kind == Storm.FLOOD:
			var edge := layer.get_child(1).get_child(0) as Line2D
			_check(edge.get_point_count() == 2, "the flood forecast previews a waterline rather than an extra band")
	arena._player.position = Vector3(45, 0, 45)
	arena._time = warned_at
	arena._tick_storm(0.0)
	_check(arena._foresight == null and arena._has_disaster(kind), "normal alert takes over: %s" % kind)
	match kind:
		Storm.QUAKE, Storm.MAGMA:
			var event: Variant = arena._regional_weather._events[0]
			_check(event.lines.size() == points.size(), "all planned fissures are shown")
			for i in range(mini(event.lines.size(), points.size())):
				_check(event.lines[i].position.slide(Vector3.UP).is_equal_approx(points[i]), "each fissure matches its forecast")
		Storm.TORNADO:
			_check(points.size() == 1 and arena._volumes._twisters[0].at == points[0], "tornado starts at its forecast center")
		Storm.FLOOD:
			_check(points.size() == 1 and arena._volumes._floods[0].front.position.slide(Vector3.UP) == points[0], "flood starts at the forecast chunk and side")
		_:
			_check(points.is_empty(), "global rain and snow do not invent a localized danger mark")
	await _cleanup(arena)


func _fixture(kind: StringName, biome := Biomes.KING) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.run_seed_override = 24601
	arena.profile_path = "user://foresight-smoke-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._storm.next_kind = kind
	arena._build.choices.assign([Build.FORESIGHT])
	arena._choose_upgrade(0)
	return arena


func _capture(index := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= index or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(args[index]) == OK, "forecasts are rendered in the real viewport")


func _cleanup(arena: Node) -> void:
	arena.free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
