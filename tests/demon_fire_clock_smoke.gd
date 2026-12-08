extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Demon = preload("res://game/bosses/scorch_demon.gd")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const STEP := 1.0 / 60
const START := 500.0
var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_patch(4, 8)
	await _test_patch(5, 9)
	await _test_patch(4, 8, true)
	await _test_landing_on_enemy_fire(false)
	await _test_landing_on_enemy_fire(true)
	if not _failed:
		print("PASS: demon ground fire stays for its full lifetime and hits only on actual battle time.")
	quit(1 if _failed else 0)


func _test_patch(duration: int, damage: int, wet := false) -> void:
	var arena := Arena.instantiate()
	arena.biome = Biomes.WASTES
	arena.profile_path = "user://qa-demon-fire-clock-%d-%d.cfg" % [OS.get_process_id(), duration]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._storm.next_impact = INF
	arena._time = START
	var demon := Demon.new()
	demon.setup(arena)
	arena._register_boss(demon, Vector3(50, 0, 50))
	var origin: Vector3 = arena._player.position
	arena._player.hp = 100
	if wet:
		arena._build.perks.append(Build.TOXIC_FUME)
		arena._time -= 1.0
		arena._add_acid(origin, true)
		arena._time = START
	demon._make_fire(origin, 1.15, float(duration), damage)
	var fire: Node = arena._boss_fires.front()
	arena._tick_storm(STEP)
	_check(arena._player.hp == 100 - damage, "entering a new %ds patch damages immediately" % duration)
	if wet:
		arena._player.hurt_time = 0.0
		arena._time = START + 1.0
		arena._tick_storm(STEP)
		_check(arena._player.hp == 100 - damage and arena._boss_fires.is_empty() and not fire.is_visible_in_tree(),
			"acid starting at the next hit extinguishes and hides the patch without dealing that hit")
		_check(arena._combos._clouds.size() == 1 and not arena._combos._clouds[0].steam, "the extinguished patch can create one toxic cloud")
		arena.queue_free()
		await process_frame
		return
	# The first boss-intro step is shorter. Keep advancing both the clock and the same late weather phase.
	for frame in range(1, duration * 60 + 2):
		var delta := STEP * 0.34 if frame == 1 else STEP
		arena._time += delta
		arena._player.hurt_time = 0.0
		arena._tick_storm(delta)
		if frame == 60:
			_check(arena._player.hp == 100 - damage, "%ds patch does not tick again before one second" % duration)
		if frame == 61:
			_check(arena._player.hp == 100 - damage * 2, "%ds patch deals the next hit on the following eligible step" % duration)
		if frame == duration * 60:
			_check(arena._boss_fires.has(fire) and fire.active_ring() != null, "%ds patch is still visible before its deadline" % duration)
	_check(arena._boss_fires.is_empty() and not fire.is_visible_in_tree(), "%ds patch hides and retires on the first expired frame" % duration)
	arena.queue_free()
	await process_frame


func _test_landing_on_enemy_fire(elite_trail: bool) -> void:
	var arena := Arena.instantiate()
	arena.biome = Biomes.WASTES
	arena.profile_path = "user://qa-enemy-fire-footing-%d-%d.cfg" % [OS.get_process_id(), int(elite_trail)]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._storm.next_impact = INF
	arena._time = START
	var origin := Vector3.ZERO
	var player: Node3D = arena._player
	player.position = origin
	player.lift_time = 0.5
	var damage := 9
	if elite_trail:
		var elite: Node3D = arena._spawn(&"skeleton", origin)
		arena._enemy_director.make_elite(arena, elite, &"flame")
		elite.elite_ready = arena._time
		player.position = origin + Vector3.RIGHT * 3.0
		arena._enemy_director.step(arena, elite, STEP)
		player.position = origin
		_check(arena._enemy_director._attacks.size() == 1, "a live flame elite leaves a real trail")
		damage = arena._enemy_director._attacks[0].damage
		arena._time = START + 1.0
		arena._enemy_director.advance_attacks(arena, STEP)
	else:
		var demon := Demon.new()
		demon.setup(arena)
		arena._register_boss(demon, Vector3(50, 0, 50))
		demon._make_fire(origin, 1.15, 5.0, damage)
		arena._tick_storm(STEP)
	_check(player.hp == 100, "enemy fire cannot hit a lifted player (elite=%s)" % elite_trail)
	player.advance(Vector3.ZERO, 0.0, 0.5)
	arena._time += 0.5
	if elite_trail:
		arena._enemy_director.advance_attacks(arena, STEP)
		_check(player.hp == 100, "landing in an elite trail still waits for its scheduled second tick")
		arena._time += 0.5
		arena._enemy_director.advance_attacks(arena, STEP)
		_check(arena._enemy_director._attacks.is_empty(), "an airborne miss does not extend the elite fire past its second tick")
	else:
		arena._tick_storm(STEP)
	_check(player.hp == 100 - damage, "landing into active enemy fire deals exactly one hit (elite=%s)" % elite_trail)
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
