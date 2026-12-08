extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const ENTRY := 110.0
const STEP := 1.0 / 60.0

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_periodic_ticks()
	for offset: float in [-0.004, 0.0, 0.004]:
		await _test_recession(offset)
	await _test_recession(0.004, true)
	await _test_recession(0.004, false, true)
	await _test_flood_handoff(-0.002, 0.002)
	await _test_flood_handoff(0.002, 0.006)
	await _test_flood_handoff(0.0, 0.0)
	await _test_flood_handoff(0.002, -0.002)
	await _test_flood_handoff(-0.004, -0.002, false)
	await _test_flood_handoff(-0.004, -0.004, false)
	if not _failed:
		print("PASS: drowning ticks follow continuous exposure, including recession, dry gaps and overlapping flood handoffs.")
	quit(1 if _failed else 0)


func _test_periodic_ticks() -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-flood-clock-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = ENTRY - 10.0
	var bank := Vector3(14.7, 0, -10.0)
	arena._player.position = bank
	var ground: Node = arena._spawn(&"troll", bank + Vector3.BACK)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	var flood: RefCounted = arena._volumes._floods[0]
	flood.ends = ENTRY + 4.004
	var elapsed := 0.0
	var checkpoint := -1
	for frame in range(400):
		var delta := (STEP if frame % 2 == 0 else STEP * 0.34) if frame > 0 else 0.0
		elapsed += delta
		arena._time = ENTRY + elapsed
		arena._player.hurt_time = 0.0
		arena._volumes.advance(arena, delta)
		if elapsed >= 4.004:
			break
		var expected := floori(elapsed + 0.0001)
		if expected != checkpoint:
			checkpoint = expected
			_check_health(arena, ground, expected)
			arena._player.hurt_time = 0.0
			arena._volumes.advance(arena, 0.0)
			_check_health(arena, ground, expected)
	_check(checkpoint == 4, "fixture samples the fourth one-second deadline before the flood recedes")
	_check_health(arena, ground, 4)
	_check(arena._volumes._floods.is_empty() and not flood.front.visible, "recession clears water and its warning before any new damage")
	arena.queue_free()
	await process_frame


func _test_recession(offset: float, pause_for_upgrade := false, leave_water := false) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-flood-recession-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = ENTRY - 10.0
	var bank := Vector3(14.7, 0.0, -10.0)
	arena._player.position = bank
	var target: Node = arena._spawn(&"skeleton", bank + Vector3.BACK * 2.0)
	target.stun_time = 4.0
	arena._spawn_wait = INF
	arena._enemy_director.spawning = false
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	var flood: RefCounted = arena._volumes._floods[0]
	var damage_at := ENTRY + 1.0
	flood.ends = damage_at + offset
	arena._time = ENTRY
	arena._volumes.advance(arena, 0.0)
	arena._time = damage_at - 0.008
	arena._volumes.advance(arena, 0.0)
	if leave_water:
		arena._player.position = Vector3.ZERO
		target.position = Vector3.BACK * 2.0
	if pause_for_upgrade:
		arena._drop_xp(bank, 5)
		arena._advance_battle_step(0.016)
		_check(paused and arena._pending_weather_step > 0.0 and arena._player.hp == 100 and target.hp == 20,
			"upgrade pauses a pending flood tick")
		_check(not flood.front.visible, "receded water does not freeze on the upgrade screen")
		if not arena._build.choices.is_empty():
			arena._choose_upgrade(0)
		arena._physics_process(0.0)
	else:
		arena._time += 0.016
		arena._volumes.advance(arena, 0.016)
	var expected := Vector2i(96, 12) if offset > 0.0 and not leave_water else Vector2i(100, 20)
	var health := Vector2i(arena._player.hp, target.hp)
	_check(health == expected, "recession %d ms from deadline, paused=%s, left=%s: %s != %s"
		% [roundi(offset * 1000.0), pause_for_upgrade, leave_water, health, expected])
	_check(not flood.front.visible and arena._volumes._next_flood_player_hit == INF, "recession clears the active water and its clock")
	arena._volumes.advance(arena, 0.0)
	_check(Vector2i(arena._player.hp, target.hp) == health, "resuming weather cannot repeat the final damage")
	arena.queue_free()
	await process_frame


func _test_flood_handoff(recede_offset: float, arrive_offset: float, surviving := true) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-flood-handoff-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = ENTRY - 10.0
	var bank := Vector3(15.5, 0.0, -10.0)
	arena._player.position = bank
	var target: Node = arena._spawn(&"troll", bank + Vector3.BACK * 2.0)
	var deadline := ENTRY + 1.0
	for index in range(2):
		arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
	arena._volumes._floods[0].ends = deadline + recede_offset
	arena._volumes._floods[1].starts = deadline + arrive_offset
	if not surviving:
		arena._volumes._floods[1].ends = deadline + 0.004
	arena._time = ENTRY
	arena._volumes.advance(arena, 0.0)
	arena._time = deadline - 0.008
	arena._volumes.advance(arena, 0.0)
	arena._time = deadline + 0.008
	arena._volumes.advance(arena, 0.016)
	var gap := arrive_offset > recede_offset
	var ticks := int(not gap or recede_offset > 0.0)
	var next := deadline + 1.008 if gap else deadline + 1.0
	_check_health(arena, target, ticks)
	if surviving:
		_check(absf(arena._volumes._next_flood_player_hit - next) < 0.0001 and absf(target.flood_hit_at - next) < 0.0001,
			"water handoff receded=%d ms arrived=%d ms; a dry gap restarts both clocks"
			% [roundi(1000.0 * recede_offset), roundi(1000.0 * arrive_offset)])
		arena._player.hurt_time = 0.0
		arena._time = next - 0.002
		arena._volumes.advance(arena, 0.0)
		_check_health(arena, target, ticks)
		arena._time = next
		arena._volumes.advance(arena, 0.002)
		_check_health(arena, target, ticks + 1)
	else:
		_check(arena._volumes._next_flood_player_hit == INF, "when both waters recede the exposure is cleared")
	arena.queue_free()
	await process_frame


func _check_health(arena: Node, ground: Node, ticks: int) -> void:
	_check(arena._player.hp == 100 - ticks * 4 and ground.hp == 300 - ticks * 8,
		"after %d flood ticks: player %d, enemy %d" % [ticks, arena._player.hp, ground.hp])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
