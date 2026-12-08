extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Actor = preload("res://game/actor.gd")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Ruins = preload("res://game/ruins.gd")
const Storm = preload("res://game/storm.gd")

const SITE_CHUNK := Vector3(64, 0, 96)
const AWAY := Vector3(-128, 0, -128)
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_meteor(Biomes.WOODS, false)
	await _test_meteor(Biomes.FROST, false)
	await _test_meteor(Biomes.FROST, true)
	await _test_lightning()
	await _test_spell_bridge(false)
	await _test_spell_bridge(true)
	await _test_earth_surge()
	await _test_fire_tornado()
	if _failures == 0:
		print("PASS: streamed weather samples the same procedural lake, broken ice, tidal bay and lava without loading remote chunks.")
	root.get_node("DesktopShutdown").request_close(0 if _failures == 0 else 1)


func _fixture(biome: StringName) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.run_seed_override = 71342
	arena.profile_path = "user://qa-streamed-weather-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._storm.next_impact = INF
	arena._world.follow(SITE_CHUNK)
	arena._player.position = AWAY
	return arena


func _unload(arena: Node, at: Vector3) -> void:
	arena._world.follow(AWAY)
	_check(not arena._world.is_chunk_loaded(at), "the hazard's site is explicitly unloaded before activation")


func _test_meteor(biome: StringName, broken: bool) -> void:
	var arena := await _fixture(biome)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(SITE_CHUNK)
	var at := site.at
	var radius := site.radius
	if broken:
		arena._world.break_frontier_ice(Ruins.chunk_at(at))
	arena._build.perks.append(Build.STEAM_BURST)
	var wet := biome == Biomes.WOODS or broken
	_check(arena._is_water_at(at) == wet, "the original loaded site establishes the expected footing")
	var meteor: Node3D = arena._add_meteor(at)
	_unload(arena, at)
	var loaded_count: int = arena._world._chunks.size()
	var rng_state: int = arena._rng.state
	var remote: Ruins.FrontierSite = arena._world.frontier_site_at(at, true)
	_check(remote.at == at and remote.radius == radius and remote.broken == broken and remote.surface == null
		and arena._rng.state == rng_state, "remote geometry matches the loaded layout without a node or a battle RNG draw")
	arena._time = meteor.landing_at()
	arena._tick_storm(0.0)
	_check(meteor.has_landed() and arena._combos._clouds.size() == int(wet),
		"meteor keeps the streamed site's water state (%s, broken=%s)" % [biome, broken])
	_check(not arena._world.is_chunk_loaded(at) and arena._world._chunks.size() == loaded_count, "meteor does not reload the site")
	arena._world.follow(SITE_CHUNK)
	var returned: Ruins.FrontierSite = arena._world.frontier_site_at(at)
	_check(returned.at == at and returned.radius == radius and returned.broken == broken,
		"returning recreates the exact same site and preserves broken ice")
	arena.queue_free()
	await process_frame


func _test_lightning() -> void:
	var arena := await _fixture(Biomes.KING)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(SITE_CHUNK)
	var at := site.at + Vector3.RIGHT * (site.radius + 0.42)
	var foe: Actor = arena._spawn(&"troll", site.at)
	arena._build.perks.append(Build.WATER_NET)
	arena._time = 95.0
	arena._terrain.step(arena)
	_check(arena._is_water_at(at), "the loaded bay covers the shore while the tide is high")
	var bolt: Node3D = arena._add_lightning(at)
	_unload(arena, at)
	arena._time += 0.77
	arena._tick_storm(0.0)
	_check(bolt.has_struck() and foe.hp == foe.max_hp - 15 and foe.stun_time == 2.0,
		"the unloaded bay still conducts from its high-tide shore")
	_check(not arena._world.is_chunk_loaded(at), "lightning does not reload the site")
	arena.queue_free()
	await process_frame


func _test_spell_bridge(gap: bool) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(SITE_CHUNK)
	var far_bank := site.at + Vector3.RIGHT
	var closest_field := site.at + Vector3.LEFT * (site.radius + 1.0)
	var impact := closest_field + Vector3.LEFT * 28.8
	_check(Ruins.chunk_at(impact) != site.cell, "the bolt starts outside the unloaded lake's chunk")
	arena._build.perks.append(Build.WATER_NET)
	for i in range(10):
		if not gap or i != 4:
			arena._elemental._add_field(arena, impact + Vector3.RIGHT * (i * 3.2), 1.8, 3.0, 0, i + 100)
	var foe: Actor = arena._spawn(&"troll", far_bank)
	var bolt: Node3D = arena._add_lightning(impact)
	_unload(arena, far_bank)
	arena._time += 0.77
	arena._tick_storm(0.0)
	_check(bolt.has_struck() and foe.hp == foe.max_hp - (0 if gap else 15),
		"spell water reaches the unloaded lake only when its bridge is continuous (gap=%s)" % gap)
	_check(not arena._world.is_chunk_loaded(far_bank), "a water chain does not reload the far bank")
	arena.queue_free()
	await process_frame


func _test_earth_surge() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var at: Vector3 = arena._world.frontier_site_at(SITE_CHUNK).at
	var foe: Actor = arena._spawn(&"gargoyle", at)
	arena._build.perks.append(Build.EARTH_SURGE)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, at)
	_unload(arena, at)
	arena._time = quake.starts
	arena._tick_storm(0.0)
	_check(quake.spent_water_contacts != 0 and foe.stun_time == 1.5, "the unloaded lake still produces a geyser")
	_check(not arena._world.is_chunk_loaded(at), "earthquake does not reload the site")
	arena.queue_free()
	await process_frame


func _test_fire_tornado() -> void:
	var arena := await _fixture(Biomes.WASTES)
	var at: Vector3 = arena._world.frontier_site_at(SITE_CHUNK).at
	_check(arena._terrain.lava_at(at), "the original loaded site contains lava")
	arena._build.perks.append(Build.FIRE_TWISTER)
	arena._volumes.start(arena, Storm.TORNADO, at)
	var event: Variant = arena._volumes._twisters[0]
	_unload(arena, at)
	arena._time = event.starts
	arena._tick_storm(0.0)
	_check(event.fire and arena._volumes._scorches.size() == 1, "unloaded lava still ignites a tornado")
	_check(not arena._world.is_chunk_loaded(at), "the tornado does not reload the site")
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
