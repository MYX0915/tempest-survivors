extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")
const FireZone = preload("res://game/spell_fire_zone.gd")
const DISTANT := Vector3(64, 0, 64)

var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://aftermath-smoke-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 8234
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._player.max_hp = 150
	arena._player.hp = 40
	_test_overlapping_rain(arena)
	_test_simultaneous_endings(arena)
	_test_grouped_strikes(arena)
	arena.free()
	await process_frame
	await _test_tornado_fire(false)
	await _test_tornado_fire(true)
	await _test_last_throw(false)
	await _test_last_throw(true)
	await _test_last_throw(true, true)
	await _test_thrown_enemy()
	await _test_meteor_thermal(false)
	await _test_meteor_thermal(true)
	await _test_ending_rain_with_toxin(false)
	await _test_ending_rain_with_toxin(true)
	await _test_meteor_steam()
	await _test_fissure_steam()
	await _test_spell_steam()
	for failure in _errors:
		printerr("FAIL: ", failure)
	if _errors.is_empty():
		print("PASS: aftermath recovery, fire trails, post-tornado throws, pending ice blasts, residual poison and steam, harmless forecasts, overlapping weather, health cap and no revival.")
	root.get_node("DesktopShutdown").request_close(0 if _errors.is_empty() else 1)


func _test_overlapping_rain(arena: Node) -> void:
	var first: Node3D = arena._add_acid(DISTANT, true)
	_advance(arena, 1.99)
	_check(arena._live_disaster_mask() == 0, "warning does not count as live weather")
	_advance(arena, 0.03)
	_check(first.live and Build.AFTERMATH in arena._build.eligible(), "weather may already be live when the perk is offered")
	arena._build.choices.assign([Build.AFTERMATH])
	arena._choose_upgrade(0)
	_check(arena._aftermath_live != 0 and Build.AFTERMATH not in arena._build.eligible(), "choosing the perk records current weather and removes its offer")
	var second: Node3D = arena._add_acid(DISTANT, true)
	_advance(arena, 2.02)
	_check(second.live, "the second rain overlaps the first")
	_advance(arena, first._ends - first._age + 0.05)
	_check(arena._player.hp == 40 and arena._rains.size() == 1, "one of two overlapping rains ending gives no heal")
	_advance(arena, second._ends - second._age + 0.05)
	_check(arena._player.hp == 70 and "恢复 30 生命" in arena._hud.evolution.text, "the last rain ending restores exactly 20% of max HP")
	_advance(arena, 0.1)
	_check(arena._player.hp == 70, "completed weather does not heal again")


func _test_simultaneous_endings(arena: Node) -> void:
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, DISTANT)
	arena._volumes.start(arena, Storm.TORNADO, DISTANT)
	arena._volumes._twisters[0].ends = fissure.ends
	_advance(arena, 2.05)
	_advance(arena, fissure.ends - arena._time + 0.05)
	_check(arena._player.hp == 130, "two different hazards ending together grant two separate heals")
	fissure = arena._regional_weather.start(arena, Storm.MAGMA, DISTANT)
	_advance(arena, 2.05)
	_advance(arena, fissure.ends - arena._time + 0.05)
	_check(arena._player.hp == 150, "healing is capped at max life")
	fissure = arena._regional_weather.start(arena, Storm.MAGMA, DISTANT)
	_advance(arena, 2.05)
	arena._player.hp = 0
	_advance(arena, fissure.ends - arena._time + 0.05)
	_check(arena._player.hp == 0, "aftermath cannot revive a defeated player")


func _advance(arena: Node, delta: float) -> void:
	arena._time += delta
	arena._tick_storm(delta)


func _test_grouped_strikes(arena: Node) -> void:
	arena._player.hp = 40
	var first: Node3D = arena._add_meteor(DISTANT)
	_advance(arena, 3.01)
	arena._add_meteor(DISTANT + Vector3.RIGHT * 5.0)
	_advance(arena, 3.01)
	_advance(arena, first._burn_ends - first._age + 0.05)
	_check(arena._player.hp == 40, "one crater expiring does not heal while another crater burns")
	_advance(arena, 3.10)
	_check(arena._player.hp == 70, "meteor group restores life once after its final crater")
	arena._start_disaster(Storm.THUNDER, DISTANT)
	for i in range(1050):
		_advance(arena, 1.0 / 60.0)
	_check(arena._player.hp == 70 and not arena._strikes.is_empty(), "thunder wave does not heal between bolts")
	for i in range(90):
		_advance(arena, 1.0 / 60.0)
	_check(arena._player.hp == 100 and arena._strikes.is_empty(), "thunder wave restores life once after its last strike")


func _wind_fixture(biome: StringName) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.profile_path = "user://after-wind-smoke-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 8234
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	for enemy in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._build.perks.append(Build.AFTERMATH)
	arena._player.max_hp = 150
	arena._player.hp = 40
	return arena


func _set_storm_time(arena: Node, now: float) -> void:
	arena._time = now
	arena._tick_storm(0.0)


func _test_tornado_fire(extinguish: bool) -> void:
	var arena := await _wind_fixture(Biomes.WASTES)
	arena._build.perks.append(Build.FIRE_TWISTER)
	if extinguish:
		arena._build.perks.erase(Build.AFTERMATH)
	var at := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	arena._volumes.start(arena, Storm.TORNADO, at)
	var wind: Variant = arena._volumes._twisters[0]
	wind.ends = 2.5
	_set_storm_time(arena, 2.0)
	_check(wind.fire and arena._volumes._scorches.size() == 1, "real fire tornado leaves an active trail")
	_set_storm_time(arena, 2.51)
	_check(not arena._volumes.has(Storm.TORNADO) and arena._player.hp == 40, "a damaging trail delays healing after the last wind ends")
	var ends := 4.3
	if extinguish:
		arena._build.choices.assign([Build.AFTERMATH])
		arena._choose_upgrade(0)
		_check(arena._aftermath_live != 0, "picking aftermath after the wind ends still records its burning trail")
		var rain: Node = arena._add_acid(at, true)
		rain.begin_now(arena._time)
		ends = 2.75
	# A warning without an active wind does not delay the previous hazard's end.
	arena._volumes.start(arena, Storm.TORNADO, DISTANT)
	_set_storm_time(arena, ends - 0.01 if not extinguish else ends)
	if not extinguish:
		_check(arena._player.hp == 40, "a trail still burning before its expiration cannot award recovery")
		_set_storm_time(arena, ends + 0.01)
	_check(arena._volumes._scorches.is_empty() and arena._player.hp == 70 and arena._volumes.warning_left(Storm.TORNADO, arena._time) > 0.0, "clearing the final fire trail heals once even if another wind is pending")
	_check(arena._hud.evolution.text.contains("恢复 30 生命"), "the final trail triggers the standard recovery feedback")
	_set_storm_time(arena, arena._time + 0.02)
	_check(arena._player.hp == 70, "trail cleanup never repeats its recovery")
	arena.free()
	await process_frame


func _test_last_throw(collision: bool, fatal := false) -> void:
	var arena := await _wind_fixture(Biomes.WOODS)
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var wind: Variant = arena._volumes._twisters[0]
	wind.ends = 2.25
	arena._player.position = Vector3.RIGHT
	_set_storm_time(arena, 2.0)
	_set_storm_time(arena, 2.25)
	var until: float = arena._player.wind_throw_until
	_check(until > arena._time and arena._player.hp == 40, "a flying player keeps the wind hazard live after deactivation")
	if collision:
		if fatal:
			arena._player.hp = 26
		var foe: Node = arena._spawn(&"troll", arena._player.position + Vector3.RIGHT * 0.3)
		_set_storm_time(arena, 2.35)
		var expected := 0 if fatal else 43
		_check(arena._player.wind_throw_until == 0.0 and arena._player.hp == expected and foe.hp == 270, "a collision deals damage before recovery and cannot revive the player")
		_set_storm_time(arena, until + 0.01)
		_check(arena._player.hp == expected, "the old throw deadline does not heal a second time")
	else:
		_set_storm_time(arena, until - 0.01)
		_check(arena._player.hp == 40, "recovery waits for the live throw window")
		_set_storm_time(arena, until + 0.01)
		_check(arena._player.hp == 70, "an expired throw grants exactly one recovery")
	arena.free()
	await process_frame


func _test_thrown_enemy() -> void:
	var arena := await _wind_fixture(Biomes.WOODS)
	arena._player.position = Vector3.ZERO
	var at := Vector3(9, 0, 0)
	var foe: Node = arena._spawn(&"troll", at + Vector3.RIGHT)
	arena._volumes.start(arena, Storm.TORNADO, at)
	arena._volumes._twisters[0].ends = 2.25
	_set_storm_time(arena, 2.0)
	_set_storm_time(arena, 2.25)
	_check(foe.wind_throw_until > arena._time and arena._player.wind_throw_until == 0.0 and arena._player.hp == 40, "damage from enemy throws is included even if the player was never grabbed")
	arena._damage_enemy(foe, 999)
	_set_storm_time(arena, 2.26)
	_check(arena._player.hp == 70, "death ends the last active throw without waiting for its stale upper bound")
	arena.free()
	await process_frame


func _test_meteor_thermal(fatal: bool) -> void:
	var arena := await _wind_fixture(Biomes.FROST)
	arena._build.perks.append(Build.THERMAL_SHOCK)
	var impact := Vector3(10, 0, 10)
	arena._player.position = impact + 2.25 * Vector3.RIGHT
	arena._player.hp = 25 if fatal else 40
	var initial_hp: int = arena._player.hp
	arena._add_acid(impact, true, 0.75)
	_advance(arena, 2.01)
	arena._combos.snow_ended_at = arena._time
	arena._add_meteor(impact)
	_advance(arena, 3.01)
	_advance(arena, 0.44)
	var pending: Array[MeshInstance3D] = []
	arena._combos.collect_thermal_warnings(arena._time, pending)
	_check(arena._meteors.is_empty() and pending.size() == 1, "acid clears the last meteor crater before its armed ice blast")
	_check(arena._player.hp == initial_hp, "aftermath must not heal while the ice warning can still cause damage")
	arena._add_meteor(DISTANT) # An unrelated, not-yet-landed meteor does not delay recovery.
	_advance(arena, 0.22)
	var expected := 0 if fatal else 43
	_check(arena._player.hp == expected, "ice damage resolves before recovery and cannot be survived by an early aftermath heal")
	_advance(arena, 0.1)
	_check(arena._player.hp == expected, "the completed blast does not heal a second time")
	arena.free()
	await process_frame


func _test_ending_rain_with_toxin(fatal: bool) -> void:
	var arena := await _wind_fixture(Biomes.WOODS)
	arena._build.perks.append(Build.TOXIC_FUME)
	var fire := FireZone.new()
	fire.configure(8.0, 15, arena._time)
	fire.position = arena._player.position
	arena.add_child(fire)
	arena._fire_zones.append(fire)
	arena._add_acid(arena._player.position, false)
	_advance(arena, 2.01)
	_check(arena._fire_zones.is_empty() and arena._combos._clouds.size() == 1, "real acid extinguishes the fire and leaves a damaging cloud")
	var initial := 27 if fatal else 40
	arena._player.hp = initial
	arena._economy.compasses = 1
	_check(arena._economy.use_compass(arena) and arena._rains.is_empty(), "the compass really stops the rain but not the residual cloud")
	_advance(arena, 0.0)
	_check(arena._player.hp == initial, "stopping rain cannot heal before residual poison is gone")
	_advance(arena, 2.0)
	_check(arena._player.hp == initial - 18, "the first two poison hits are resolved before the recovery")
	arena._add_acid(DISTANT, true)
	_advance(arena, 1.0)
	var expected := 0 if fatal else 43
	_check(arena._player.hp == expected and arena._combos._clouds.is_empty(), "the final poison hit resolves before healing; a fresh warning cannot postpone it")
	_advance(arena, 0.1)
	_check(arena._player.hp == expected, "the ended poison cloud cannot heal twice or revive the player")
	arena.free()
	await process_frame


func _test_meteor_steam() -> void:
	var arena := await _wind_fixture(Biomes.WOODS)
	arena._build.perks.append(Build.STEAM_BURST)
	var impact := DISTANT
	arena._add_acid(impact, true, 0.75)
	_advance(arena, 2.01)
	arena._add_meteor(impact)
	_advance(arena, 3.01)
	arena._player.position = impact + Vector3.RIGHT * 1.85
	arena._player.hp = 15
	_advance(arena, 0.45)
	_check(arena._meteors.is_empty() and arena._combos.steam_at(arena._player.position, arena._time), "the rain removes meteor fire but leaves steam")
	_check(arena._player.hp == 15, "meteor recovery waits for residual steam after the crater is gone")
	_advance(arena, 2.55)
	_check(arena._player.hp == 0, "a lethal final hit from meteor steam cannot be prevented by early recovery")
	arena.free()
	await process_frame


func _test_fissure_steam() -> void:
	var arena := await _wind_fixture(Biomes.WASTES)
	arena._build.perks.append(Build.STEAM_BURST)
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, DISTANT)
	_set_storm_time(arena, fissure.starts)
	_check(arena._combos._clouds.is_empty(), "the dry fissure does not create steam prematurely")
	var last_tick: float = floorf(fissure.ends - fissure.starts)
	for tick in range(1, int(last_tick)):
		_set_storm_time(arena, fissure.starts + tick)
	arena._time = fissure.starts + last_tick - 0.004
	arena._elemental._add_field(arena, fissure.lines[0].position, 1.2, 4.0, 0, 214)
	_set_storm_time(arena, fissure.ends - 0.1)
	_check(arena._combos._clouds.size() == 1, "real late water contact starts fissure steam")
	_set_storm_time(arena, fissure.ends + 0.01)
	_check(not arena._regional_weather.live_fissure(Storm.MAGMA) and arena._player.hp == 40, "the ended fissure does not heal while its steam still lives")
	_set_storm_time(arena, fissure.ends + 2.90)
	_check(arena._combos._clouds.is_empty() and arena._player.hp == 70, "the fissure and its steam end with one recovery")
	arena.free()
	await process_frame


func _test_spell_steam() -> void:
	var arena := await _wind_fixture(Biomes.WOODS)
	arena._build.perks.append(Build.STEAM_BURST)
	arena._build.weapons[Build.FIRE] = 1
	arena._elemental._add_field(arena, DISTANT, 1.2, 4.0, 0, 214)
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	arena._explode(arena._shots[0], DISTANT)
	_check(arena._combos._clouds.size() == 1 and arena._live_disaster_mask() == 0, "steam started solely by a fire spell is not a natural disaster")
	_advance(arena, 3.1)
	_check(arena._player.hp == 40, "spell-only steam does not grant aftermath recovery")
	arena.free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
