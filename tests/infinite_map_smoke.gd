extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Ruins = preload("res://game/ruins.gd")
const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const DangerRing = preload("res://game/hazards/danger_ring.gd")
const Colossus = preload("res://game/bosses/earth_colossus.gd")
const Dragon = preload("res://game/bosses/storm_dragon.gd")
const Witch = preload("res://game/bosses/plague_witch.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 71342
	arena.profile_path = "user://infinite-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	await _test_crossing(arena)
	await _test_streaming(arena)
	_test_frontier_altars()
	_test_frontier_combat(arena)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await _capture(arena, args[0])
	_test_wave_clearance(arena)
	_test_summon_clearance(arena)
	arena.free()
	var wave_arena := ARENA.instantiate()
	wave_arena.run_seed_override = 71342
	wave_arena.profile_path = "user://infinite-wave-%d.cfg" % OS.get_process_id()
	root.add_child(wave_arena)
	wave_arena.set_physics_process(false)
	await _test_chest_wave_persists(wave_arena)
	wave_arena.free()
	await _test_unloaded_formation()
	await _test_far_frontier()
	await process_frame
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: unbounded travel, deterministic four-biome chunk streaming, frontier altar placement, collider unloading, formation clearance and weather.")
	quit(0 if _failures.is_empty() else 1)


func _test_crossing(arena: Node) -> void:
	arena._player.position = Vector3(14.0, 0, 5.5)
	for i in range(520):
		await physics_frame
		Input.action_press(&"move_east")
		arena._tick_player(1.0 / 60.0)
	Input.action_release(&"move_east")
	_check(arena._player.position.x > 49.0, "player input crosses both x=16 and x=48 without a boundary clamp (position %s)" % arena._player.position)
	_check(arena._world._focus == Vector2i(2, 0), "streaming follows actual movement")
	_check(arena._enemies.is_empty() and arena._kills == 0 and arena._orbs.is_empty(), "retiring distant enemies grants no kill or drops")
	_check(Ruins.chunk_at(Vector3(-16.01, 0, -48.01)) == Vector2i(-1, -2), "negative chunk boundaries use floor division")


func _test_chest_wave_persists(arena: Node) -> void:
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._world.follow(origin)
	var ordinary: Node3D = arena._spawn(&"skeleton", origin)
	arena._time = 360.0
	arena._enemy_director.spawn_waves(arena, 0)
	var elite: Node3D = null
	for enemy in arena._enemies:
		if enemy.wave_chest:
			elite = enemy
			break
	if not is_instance_valid(elite):
		_check(false, "the 6:00 chest elite spawns through the actual wave scheduler")
		return
	arena._damage_enemy(elite, 12)
	var hp: int = elite.hp
	_check(hp > 0 and hp < elite.max_hp, "the wave elite is wounded but not defeated before streaming")
	var serial: int = elite.combat_id()
	var point: Vector3 = elite.position
	var before: int = arena._boss_treasures.size()
	for direction in [Vector3.RIGHT, Vector3.LEFT]:
		var far: Vector3 = origin + direction * 160.0
		arena._player.position = far
		arena._world.follow(far)
		arena._retire_distant_enemies()
	_check(not arena._enemies.has(ordinary) and arena._world._chunks.size() == 9, "ordinary retirement and the chunk bound are unchanged")
	_check(arena._kills == 0 and arena._boss_treasures.size() == before, "leaving a wave does not award a free kill or chest")
	if not _same_chest_elite(arena, elite, serial, hp, point):
		return
	arena._player.position = origin
	arena._world.follow(origin)
	await physics_frame
	arena._retire_distant_enemies()
	if not _same_chest_elite(arena, elite, serial, hp, point):
		return
	arena._damage_enemy(elite, 10000)
	if arena._boss_treasures.size() != before + 1:
		_check(false, "defeating the retained elite produces its guaranteed chest")
		return
	_check(arena._kills == 1, "the retained elite only counts once")
	var chest: Node3D = arena._boss_treasures.back()
	arena._player.position = chest.position.slide(Vector3.UP)
	arena._tick_treasures()
	arena._tick_treasures()
	_check(arena._journal.values.get("total.chests", 0) == 1 and arena._boss_treasures.size() == before, "its chest is collectable once after returning")


func _same_chest_elite(arena: Node, elite: Node3D, serial: int, hp: int, point: Vector3) -> bool:
	var same: bool = arena._enemies.has(elite) and elite.wave_chest and elite.combat_id() == serial and elite.hp == hp and elite.position == point
	_check(same, "streaming preserves the same chest elite, wounds and position")
	return same


func _test_streaming(arena: Node) -> void:
	for biome in Biomes.ORDER:
		var world := Ruins.new()
		world.configure(biome, 19903)
		root.add_child(world)
		var key := Vector2i(12, -9)
		var position := Vector3(key.x * Ruins.CHUNK_SIZE, 0, key.y * Ruins.CHUNK_SIZE)
		world.follow(position)
		var first := _solid_positions(world._chunks[key])
		var first_assets: Array[Resource] = []
		var first_footprints: Array[Rect2] = []
		for view: Node3D in world._chunks[key].get_children():
			if view.has_meta("solid_size"):
				var size: Vector3 = view.get_meta("solid_size")
				var width := Vector2(size.x, size.z)
				var center := Vector2(view.position.x, view.position.z)
				first_footprints.append(Rect2(center - width * 0.5, width))
				if first_assets.is_empty():
					first_assets = _obstacle_resources(view as MeshInstance3D)
		var site := world.frontier_site_at(position)
		var site_mesh := site.surface.mesh
		var site_layout := Vector3(site.at.x, site.radius, site.at.z)
		_check(first.size() >= 2 and world._chunks.size() == 9, "%s streams nine nearby chunks with real obstacles" % biome)
		var obstacle := first[0]
		await physics_frame
		_check(world.crowd_walls.contains(obstacle) and _native_obstacle(world, obstacle), "%s indexes and instantiates real collision" % biome)
		world.follow(-position)
		await physics_frame
		_check(not world._chunks.has(key) and world._chunks.size() == 9, "%s discards distant chunks" % biome)
		_check(not world.crowd_walls.contains(obstacle) and not _native_obstacle(world, obstacle), "%s clears both static collision representations" % biome)
		var predicted := world.unloaded_frontier_footprints(position, 0.0, 0.0)
		_check(predicted == first_footprints and not world.is_chunk_loaded(position), "%s regenerates exact solid footprints without streaming a chunk" % biome)
		world.follow(position)
		_check(_solid_positions(world._chunks[key]) == first, "%s regenerates the same obstacle positions" % biome)
		site = world.frontier_site_at(position)
		_check(Vector3(site.at.x, site.radius, site.at.z) == site_layout, "%s a footprint query does not move or resize the procedural site" % biome)
		for view: Node3D in world._chunks[key].get_children():
			if view.has_meta("solid_size"):
				_check(_obstacle_resources(view as MeshInstance3D) == first_assets, "%s streamed obstacles reuse box mesh, material and collider shape" % biome)
		var adjacent := world.frontier_site_at(position + Vector3.RIGHT * Ruins.CHUNK_SIZE)
		var rendered_radius := (site.surface.mesh as CylinderMesh).top_radius * site.surface.scale.x
		_check(site.surface.mesh == site_mesh and adjacent.surface.mesh == site_mesh and is_equal_approx(rendered_radius, site.radius), "%s shared site mesh preserves each radius after reload" % biome)
		_check(site.surface.material_override != adjacent.surface.material_override, "%s site materials remain independent for state changes" % biome)
		world.free()
		await physics_frame
	_check(arena._world._chunks.size() <= 9, "arena retains at most nine streamed chunks")


func _test_frontier_altars() -> void:
	var point := Vector3(-320, 0, 320)
	for biome in Biomes.ORDER:
		var world := Ruins.new()
		world.configure(biome, 71342)
		root.add_child(world)
		world.follow(point)
		var first := world._frontier_altars.keys()
		_check(not first.is_empty() and first.size() < 9, "%s has altars in only some frontier chunks" % biome)
		var shared_mesh: Mesh
		var shared_material: Material
		for key: Vector2i in first:
			var marker: Node3D = world._frontier_altars[key]
			var ring := marker.get_child(1) as MeshInstance3D
			if shared_mesh == null:
				shared_mesh = ring.mesh
				shared_material = ring.material_override
			_check(ring.visible and ring.mesh == shared_mesh and ring.material_override == shared_material, "%s frontier altar projections share their immutable resources" % biome)
			var at := marker.position
			var site := world.frontier_site_at(at)
			_check(not site.contains(at, Ruins.FRONTIER_TIDE_EXTENSION + 1.4), "%s altar ring avoids a biome's site, including tide expansion" % biome)
			if site.hearth != null:
				_check(at.distance_to(site.hearth.position) > 3.0, "altar avoids the frontier brazier")
		world.follow(-point)
		_check(world._frontier_altars.size() <= 9, "the altar registry remains bounded after a long jump")
		for key: Vector2i in first:
			_check(not world._frontier_altars.has(key), "old altar is no longer registered")
		world.free()
	var hazard_ring := DangerRing.new()
	hazard_ring.configure(1.4, Color.RED)
	var second_hazard_ring := DangerRing.new()
	second_hazard_ring.configure(1.4, Color.RED)
	hazard_ring.set_tint(Color.BLUE)
	_check(second_hazard_ring.material_override.albedo_color == Color.RED, "mutable weather warnings keep independent tint resources")
	hazard_ring.free()
	second_hazard_ring.free()


func _solid_positions(chunk: Node3D) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for child: Node3D in chunk.get_children():
		if child.has_meta("solid_size"):
			positions.append(child.position)
	return positions


func _obstacle_resources(view: MeshInstance3D) -> Array[Resource]:
	var collider := view.get_child(0).get_child(0) as CollisionShape3D
	return [view.mesh, view.material_override, collider.shape]


func _native_obstacle(world: Node3D, at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4, at.slide(Vector3.UP), 1)
	return not world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _test_wave_clearance(arena: Node) -> void:
	var center := Vector3(-224, 0, 192)
	arena._world.block(center + Vector3(1.15, 0.5, 0.0), Vector3(0.50, 1.0, 0.6), Color.WHITE, true)
	var walls: Variant = arena._world.crowd_walls
	for choice in [[&"goblin", 6, 1.3], [&"bat", 4, 0.95]]:
		var count := int(choice[1])
		var spread := float(choice[2])
		_check(not walls.contains(center) and walls.contains(center + Vector3.RIGHT * spread), "a clear center can still produce an obstructed outer slot")
		var before: int = arena._enemies.size()
		var rng_before: int = arena._rng.state
		arena._spawn_wave(choice[0], center, count, spread)
		var wave: Array = arena._enemies.slice(before)
		_check(wave.size() == count and arena._rng.state == rng_before, "wave clearance preserves head count and random sequence")
		for i in range(wave.size()):
			_check(not walls.contains(wave[i].position) and wave[i].turn_side == (1 if i % 2 == 0 else -1), "wave members remain outside cover and keep their original flanking side")
		_check(wave[count / 2].position.is_equal_approx(center + Vector3.LEFT * spread), "unobstructed slot keeps the original spawn position")


func _test_summon_clearance(arena: Node) -> void:
	var center := Vector3(-224, 0, 227)
	var dragon := Dragon.new()
	dragon.setup(arena)
	var witch := Witch.new()
	witch.setup(arena)
	var colossus := Colossus.new()
	colossus.setup(arena)
	for boss in [dragon, witch, colossus]:
		arena.add_child(boss)
	var rat_offset := Vector3(cos(0.42), 0.0, sin(0.42)) * 1.45
	var groups := [
		[&"gargoyle", 6, Vector3.RIGHT * 1.4, 3, Vector3.LEFT * 1.4, arena._summon_gargoyles.bind(center)],
		[&"bat", 4, Vector3.RIGHT * 1.35, 2, Vector3.LEFT * 1.35, dragon._summon_bats],
		[&"plague_rat", 8, rat_offset, 4, -rat_offset, witch._summon_rats],
		[&"troll", 2, Vector3.LEFT * 1.4, 1, Vector3.RIGHT * 1.4, colossus.after_damage],
	]
	for i in range(groups.size()):
		var at := center + Vector3.BACK * (i * 10.0)
		if i > 0:
			[dragon, witch, colossus][i - 1].position = at
		var group: Array = groups[i]
		var blocked: Vector3 = group[2]
		_place_spawn_blocker(arena, at + blocked)
		var before: int = arena._enemies.size()
		var rng: int = arena._rng.state
		if i == 3:
			colossus.hp = 1500
		group[5].call()
		_check_reinforcements(arena, before, group[0], group[1], at + blocked * 0.5, group[3], at + group[4])
		_check(arena._rng.state == rng, "summon clearance does not draw random numbers")
	var split_at := center + Vector3.BACK * 40.0
	_place_spawn_blocker(arena, split_at + Vector3.RIGHT * 0.86)
	var before: int = arena._enemies.size()
	var parent: Node3D = arena._spawn(&"goblin", split_at)
	parent.elite = &"split"
	arena._damage_enemy(parent, parent.hp)
	var clear := Vector3(cos(TAU / 3.0), 0.0, sin(TAU / 3.0)) * 0.86
	_check_reinforcements(arena, before, &"skeleton", 3, split_at + Vector3.RIGHT * 0.43, 1, split_at + clear)


func _place_spawn_blocker(arena: Node, at: Vector3) -> void:
	arena._world.block(at + Vector3.UP * 0.6, Vector3(0.12, 1.2, 0.12), Color.WHITE, true)


func _check_reinforcements(arena: Node, before: int, kind: StringName, count: int, shifted: Vector3, clear_index: int, open: Vector3) -> void:
	var joined: Array = arena._enemies.slice(before)
	_check(joined.size() == count, "terrain does not change the reinforcement count: " + kind)
	if joined.size() != count:
		return
	_check(joined[0].position.is_equal_approx(shifted) and joined[clear_index].position.is_equal_approx(open), "only the blocked reinforcement slot changes: " + kind)
	for enemy: Node3D in joined:
		_check(enemy.kind == kind and not arena._world.crowd_walls.contains(enemy.position), "reinforcement starts on clear terrain: " + kind)


func _test_unloaded_formation() -> void:
	for biome: StringName in Biomes.ORDER:
		var arena := ARENA.instantiate()
		arena.biome = biome
		arena.run_seed_override = 71342
		arena.profile_path = "user://unloaded-formation-%s-%d.cfg" % [biome, OS.get_process_id()]
		root.add_child(arena)
		arena.set_physics_process(false)
		var world: Ruins = arena._world
		var site := Vector3(352, 0, -320)
		world.follow(site)
		var obstacle := _solid_positions(world._chunks[Ruins.chunk_at(site)])[0].slide(Vector3.UP)
		var center := obstacle + Vector3.LEFT * 1.4
		var clear_slots: Dictionary[int, Vector3] = {}
		for i in range(6):
			var angle := TAU * i / 6
			var point := center + Vector3(cos(angle), 0, sin(angle)) * 1.4
			if not world.crowd_walls.contains(point):
				clear_slots[i] = point
		_check(0 not in clear_slots and not clear_slots.is_empty(), "formation fixture includes both clear and blocked slots: " + biome)
		arena._player.position = site + Vector3.RIGHT * 128.0
		world.follow(arena._player.position)
		await physics_frame
		_check(not world.is_chunk_loaded(obstacle) and not world.crowd_walls.contains(obstacle), "summon begins after real collision has unloaded: " + biome)
		var before: int = arena._enemies.size()
		var rng: int = arena._rng.state
		arena._summon_gargoyles(center)
		var joined: Array = arena._enemies.slice(before)
		_check(joined.size() == 6 and arena._rng.state == rng and not world.is_chunk_loaded(obstacle) and world._chunks.size() <= 9, "summon keeps its size and does not change RNG or load distant terrain: " + biome)
		for i in clear_slots:
			_check(joined[i].position.is_equal_approx(clear_slots[i]), "an unoccupied unloaded slot retains its exact position: " + biome)
		world.follow(site)
		await physics_frame
		_check(world.crowd_walls.contains(obstacle) and _native_obstacle(world, obstacle), "returning restores the real obstacle: " + biome)
		for enemy: Node3D in joined:
			_check(not world.crowd_walls.contains(enemy.position) and not _native_obstacle(world, enemy.position), "no summoned enemy occupies the regenerated obstacle: " + biome)
		arena.free()


func _test_far_frontier() -> void:
	for biome: StringName in Biomes.ORDER:
		var arena := ARENA.instantiate()
		arena.biome = biome
		arena.run_seed_override = 71342
		arena.profile_path = "user://far-frontier-%s-%d.cfg" % [biome, OS.get_process_id()]
		root.add_child(arena)
		arena.set_physics_process(false)
		arena._build.weapons.clear()
		var world: Ruins = arena._world
		for direction: int in [1, -1]:
			var key := Vector2i(512, -383) * direction
			var center := Vector3(key.x, 0, key.y) * Ruins.CHUNK_SIZE
			world.follow(center)
			await physics_frame
			var solids := _solid_positions(world._chunks[key])
			_check(not solids.is_empty() and world._chunks.size() == 9, "far chunk streams its real terrain: %s/%s" % [biome, key])
			if solids.is_empty():
				continue
			_check(world.crowd_walls.contains(solids[0]) and _native_obstacle(world, solids[0]), "far terrain has both collision representations: %s/%s" % [biome, key])
			await _cross_far_boundary(arena, key, center, direction)
			var broken_at := Vector3.INF
			if biome == Biomes.FROST:
				var ice := world.frontier_site_at(center)
				if ice != null and not ice.broken and arena._terrain.break_ice_at(ice.at):
					broken_at = ice.at
				_check(broken_at.is_finite() and arena._is_water_at(broken_at), "far ice can fracture into conductive water")
			world.follow(-center)
			await physics_frame
			_check(not world._chunks.has(key) and not world.crowd_walls.contains(solids[0]) and not _native_obstacle(world, solids[0]),
				"far chunk retirement releases visible and collision data: %s/%s" % [biome, key])
			world.follow(center)
			await physics_frame
			_check(_solid_positions(world._chunks[key]) == solids and _native_obstacle(world, solids[0]) and world._chunks.size() == 9,
				"far chunk revisits restore the exact terrain and collider: %s/%s" % [biome, key])
			if broken_at.is_finite():
				var ice := world.frontier_site_at(center)
				_check(ice != null and ice.at == broken_at and ice.broken and arena._is_water_at(broken_at), "reloaded far ice remains broken and conductive")
			print("FAR_FRONTIER biome=%s chunk=%s world=%s loaded=%d broken_ice=%s" % [biome, key, center, world._chunks.size(), broken_at.is_finite()])
		arena.free()
		await physics_frame


func _cross_far_boundary(arena: Node, key: Vector2i, center: Vector3, direction: int) -> void:
	var world: Ruins = arena._world
	var east := Vector3.RIGHT * direction
	var left_edge := center + east * (Ruins.CHUNK_SIZE * 0.5 - 0.22)
	var start := Vector3.INF
	for z in range(-10, 11):
		var candidate := left_edge + Vector3.BACK * z
		if world.crowd_walls.clear_path(candidate, candidate + east * 1.4):
			start = candidate
			break
	_check(start.is_finite(), "far boundary has a clear path: %s/%s" % [arena.biome, key])
	if not start.is_finite():
		return
	arena._player.position = start
	var action := &"move_east" if direction == 1 else &"move_west"
	Input.action_press(action)
	for _step in range(14):
		await physics_frame
		arena._tick_player(1.0 / 60.0)
	Input.action_release(action)
	var at: Vector3 = arena._player.position
	var camera: Camera3D = arena._camera
	arena._update_camera(1.0)
	var projected := camera.unproject_position(arena._player.sprite.global_position)
	_check((at - start).dot(east) > 0.30 and world._focus == key + Vector2i(direction, 0),
		"real input crosses a far boundary: %s/%s" % [arena.biome, key])
	_check(world._chunks.size() == 9 and projected.distance_to(Vector2(240, 135)) < 25.0
		and arena._hud.player_silhouette.position == projected.round(),
		"far camera and player remain aligned without expanding the loaded grid: %s/%s" % [arena.biome, key])


func _test_frontier_combat(arena: Node) -> void:
	var focus := Vector3(96, 0, -64)
	arena._player.position = focus
	arena._world.follow(focus)
	for i in range(24):
		var at: Vector3 = arena._spawn_edge()
		_check(at.distance_to(focus) >= 11.99 and at.distance_to(focus) <= 15.01 and not arena._world.crowd_walls.contains(at), "enemy waves spawn near the player in open terrain")
	arena._world.block(focus + Vector3.RIGHT * 0.48 + Vector3.UP * 0.55, Vector3(0.14, 1.1, 0.8), Color("#696b56"), true)
	var foe: Node3D = arena._spawn(&"troll", focus + Vector3.RIGHT * 0.88)
	_check(arena._world.crowd_walls.blocks_ray(focus + Vector3.UP * 0.58, foe.position + Vector3.UP * 0.58), "frontier blocker cuts a normal attack ray")
	var bolt: Node3D = arena._add_lightning(focus)
	_check(bolt.position == focus, "lightning warns on distant coordinates instead of snapping to the starting area")
	arena._on_lightning(bolt.position)
	_check(arena._player.hp < arena._player.max_hp and foe.hp < foe.max_hp, "frontier lightning damages both sides through obstacles")
	arena._start_meteor_swarm(focus + Vector3.BACK * 4)
	_check(arena._meteors[0].position == focus + Vector3.BACK * 4, "meteor center stays in the frontier")
	arena._start_disaster(Storm.TORNADO)
	var tornado: Variant = arena._volumes._twisters[0]
	_check(tornado.at == focus, "tornado starts at the frontier player")
	arena._start_disaster(Storm.FLOOD)
	var flood: Variant = arena._volumes._floods[0]
	arena._time = flood.starts + 21.0
	arena._volumes.sync_flood_fronts(arena._time)
	var bank: Vector3 = focus + Vector3.RIGHT * flood.side * 15.0
	_check(arena._volumes.flooded(bank) and not arena._volumes.flooded(bank + Vector3.BACK * 32), "flood is constrained to the warned frontier bank")
	arena._time = 300.0
	arena._economy.advance(arena)
	var merchant: Node3D = arena._economy.merchant
	_check(is_instance_valid(merchant) and merchant.position.distance_to(focus) > 1.0 and merchant.position.distance_to(focus) <= 9.01, "frontier merchant selects a point within the full search range, not the old arena")


func _capture(arena: Node, path: String) -> void:
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(path) == OK, "saved rendered frontier preview")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
