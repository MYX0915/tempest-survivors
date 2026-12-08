extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Demon = preload("res://game/bosses/scorch_demon.gd")
const STEP := 1.0 / 60
const STARTED_AT := 500.0
const LAND_STEP := 180
const END_STEP := 480

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _case(false)
	await _case(true)
	await _case(true, true)
	await _presentation_on_upgrade(false)
	await _presentation_on_upgrade(true)
	await _ground_contact()
	await _impact_lifts_player()
	if not _failed:
		print("PASS: natural and summoned meteors land after 3 seconds and retain all five burn ticks without early expiry; impact lifts the player until the knockback ends.")
	quit(1 if _failed else 0)


func _case(summoned: bool, mixed_step := false) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-meteor-clock-%d-%d.cfg" % [OS.get_process_id(), int(summoned)]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = STARTED_AT
	var at := Vector3(104, 0, 104)
	if summoned:
		var demon := Demon.new()
		demon.setup(arena)
		arena._register_boss(demon, Vector3(-104, 0, -104))
		demon._summon_meteors(at)
		_check(arena._meteors.size() == 5, "the demon still summons five meteors")
	else:
		arena._add_meteor(at)
	var meteor: Node = arena._meteors.front()
	# Use the unmodified five-second burn duration in both paths.
	meteor._burn_ends = 8.0
	var impacts: Array[float] = []
	var burns: Array[float] = []
	meteor.impact_at.connect(func(_point: Vector3) -> void: impacts.append(arena._time))
	meteor.burn_at.connect(func(_point: Vector3) -> void: burns.append(arena._time))
	var last_step := LAND_STEP + 1 if mixed_step else END_STEP
	for step in range(0 if summoned else 1, last_step + 1):
		var slow_offset := -STEP * 0.66 if mixed_step and step >= 15 else 0.0
		arena._time = STARTED_AT + step * STEP + slow_offset
		arena._advance_hazards(arena._meteors, STEP * 0.34 if mixed_step and step == 15 else STEP)
		if mixed_step:
			if step == LAND_STEP:
				_check(impacts.is_empty(), "a short intro step cannot spend the rest of the warning early")
			elif step == LAND_STEP + 1:
				_check(impacts == [arena._time], "the first frame after the full warning lands the summoned meteor once")
			continue
		if step == LAND_STEP - 1:
			_check(not meteor.has_landed() and meteor.warning_ring(arena._time) != null, "meteor summon=%s still warns at step 179" % summoned)
		elif step == LAND_STEP:
			_check(impacts == [503.0] and meteor.active_ring(arena._time) != null, "meteor summon=%s lands and starts burning on step 180" % summoned)
		elif step == END_STEP - 1:
			_check(burns == [504.0, 505.0, 506.0, 507.0] and meteor.active_ring(arena._time) != null, "meteor summon=%s is burning before the last tick" % summoned)
	if not mixed_step:
		_check(burns == [504.0, 505.0, 506.0, 507.0, 508.0] and meteor.is_queued_for_deletion()
			and not meteor.is_visible_in_tree(), "meteor summon=%s has its fifth tick and hides at the 8 second boundary" % summoned)
	arena.queue_free()
	await process_frame


func _ground_contact() -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-meteor-footing-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = STARTED_AT
	var center := Vector3.ZERO
	arena._player.position = center + Vector3.LEFT * 5.0
	var meteor: Node3D = arena._add_meteor(center)
	arena._time = STARTED_AT + 3.0
	meteor.advance(arena._time)
	_check(meteor.has_landed() and meteor.is_burning(), "the meteor has left real ground fire")
	var behind_wall := Vector3.RIGHT * 1.06
	arena._world.block(Vector3(0.5, 0.6, 0), Vector3(0.3, 1.2, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	_check(arena._wall_between(center, behind_wall), "the ground targets are separated from the impact by a solid wall")
	arena._player.position = behind_wall
	var ground: Node3D = arena._spawn(&"troll", behind_wall + Vector3.BACK * 0.5)
	var flyer: Node3D = arena._spawn(&"bat", center)
	var ground_hp: int = ground.hp
	var flyer_hp: int = flyer.hp
	arena._player.lift_time = 0.25
	arena._time = STARTED_AT + 4.0
	meteor.advance(arena._time)
	_check(arena._player.hp == 100 and flyer.hp == flyer_hp - 8, "a lifted player skips the afterfire tick without changing the flyer damage")
	_check(ground.hp == ground_hp - 8 and ground.burning_until > arena._time, "the same afterfire tick burns grounded monsters through the wall")
	arena._player.advance(Vector3.ZERO, 0.0, 0.25)
	arena._time = STARTED_AT + 5.0
	meteor.advance(arena._time)
	_check(arena._player.hp == 93 and ground.hp == ground_hp - 16 and flyer.hp == flyer_hp - 16, "on landing the player takes the next ground-fire tick through the wall")
	var direct: Node3D = arena._add_meteor(center)
	arena._player.lift_time = 0.25
	arena._time += 3.0
	direct.advance(arena._time)
	_check(arena._player.hp == 66 and not arena._enemies.has(flyer), "meteor impact still hits the lifted player through the wall and can kill a flyer")
	_check(is_equal_approx(arena._player.lift_time, 0.25), "a meteor impact cannot shorten an existing longer lift")
	arena.queue_free()
	await process_frame


func _presentation_on_upgrade(burn_expiry: bool) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-meteor-upgrade-%d-%s.cfg" % [OS.get_process_id(), burn_expiry]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = 10.0
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	var center: Vector3 = arena._player.position
	var meteor: Node3D = arena._add_meteor(center)
	meteor._burn_ends = 8.0
	var deadline := 18.0 if burn_expiry else 13.0
	arena._time = deadline - STEP * 0.5
	if burn_expiry:
		arena._player.position = center + Vector3.LEFT * 4.0
	meteor.advance(arena._time)
	arena._player.position = center
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	_check(hud._ground_warnings.visible and (arena._meteor_countdown > 0) != burn_expiry, "the appropriate ring is visible before the boundary")
	var impacts: Array[float] = []
	var burns: Array[float] = []
	meteor.impact_at.connect(func(_point: Vector3) -> void: impacts.append(arena._time))
	meteor.burn_at.connect(func(_point: Vector3) -> void: burns.append(arena._time))
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	var pause_at: float = arena._time
	_check(paused and arena._pending_weather_step > 0.0 and arena._player.hp == 100 and impacts.is_empty() and burns.is_empty(),
		"the upgrade pauses before the scheduled impact or final burn")
	_check(not hud._ground_warnings.visible and arena._meteor_countdown == 0,
		"the expired meteor ring and count disappear while the upgrade is open (burn expiry=%s)" % burn_expiry)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(impacts == ([] if burn_expiry else [pause_at]) and burns == ([pause_at] if burn_expiry else []),
		"resume settles only the original impact or last burn once")
	_check(arena._player.hp == (93 if burn_expiry else 73) and hud._ground_warnings.visible != burn_expiry,
		"last damage is preserved and only fresh afterfire shows its ring")
	arena.queue_free()
	await process_frame


func _impact_lifts_player() -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-impact-lift-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var center := Vector3.ZERO
	arena._player.position = center + Vector3.LEFT * 5.0
	arena._time = STARTED_AT
	var old_fire: Node3D = arena._add_meteor(center)
	arena._time += 3.0
	old_fire.advance(arena._time)
	arena._time = STARTED_AT + 1.0
	var impact: Node3D = arena._add_meteor(center)
	arena._time = STARTED_AT + 4.0
	arena._player.position = center + Vector3.RIGHT * 0.5
	impact.advance(arena._time)
	_check(arena._player.hp == 73 and not arena._is_grounded(arena._player), "real meteor contact knocks the player off the ground")
	old_fire.advance(arena._time)
	_check(arena._player.hp == 73, "afterfire from an earlier meteor cannot hit during the airborne impact step")
	for step in range(12):
		await physics_frame
		arena._tick_player(STEP)
		if step == 10:
			_check(not arena._is_grounded(arena._player), "the eleventh physics step remains airborne")
	_check(arena._is_grounded(arena._player) and arena._knockback_time == 0.0, "the twelfth step ends the 0.20 second lift and displacement together")
	arena._player.position = center + Vector3.RIGHT * 0.5
	arena._time = STARTED_AT + 5.0
	old_fire.advance(arena._time)
	_check(arena._player.hp == 66, "the old fire can damage the player again after landing")
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
