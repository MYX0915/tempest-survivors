extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Actor = preload("res://game/actor.gd")
const ActorRef = preload("res://game/actor_ref.gd")
const Snow = preload("res://game/bosses/snow_maiden.gd")
const Build = preload("res://game/run_build.gd")
const CrowdWalls = preload("res://game/crowd_walls.gd")
const SpellFireZone = preload("res://game/spell_fire_zone.gd")

class CountingGrid extends "res://game/enemy_grid.gd":
	var rebuilds := 0

	func rebuild(enemies: Array[Actor]) -> void:
		rebuilds += 1
		super.rebuild(enemies)

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://perf-smoke-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	_test_grid(arena)
	_test_tree_refit(arena)
	_test_deferred_grid(arena)
	_test_visual_batch(arena)
	await _test_crowd_walls(arena)
	_test_wall_cell_boundaries()
	_test_local_cover(arena)
	_test_short_hit_cells(arena)
	_test_short_hit_center_first(arena)
	_test_short_hit_parity(arena)
	_test_short_hit_stack(arena)
	await _test_pool(arena)
	_test_projectiles(arena)
	_test_particles(arena)
	arena.queue_free()
	await process_frame
	await _test_deferred_impact_grid()
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: indexed targets and static rays agree with native queries, dense movement respects walls and ice fallback, actor and projectile pools isolate lifetimes, particles are capped at 2000.")
	quit(0 if failures.is_empty() else 1)


func _test_grid(arena: Node) -> void:
	for i in range(70):
		var at := Vector3((i % 14 - 7) * 1.7, 0, (i / 14.0 - 2) * 2.6)
		arena._spawn(&"skeleton", at)
	var samples := [Vector3.ZERO, Vector3(-7.1, 0, 3.26), Vector3(3.83, 0, -2.42), Vector3(-16, 0, -14)]
	for at: Vector3 in samples:
		arena._enemy_grid.ready = false
		var linear: Node = arena._nearest_enemy(at, 9.0, true)
		arena._enemy_grid.rebuild(arena._enemies)
		var indexed: Node = arena._nearest_enemy(at, 9.0, true)
		_check(indexed == linear, "grid and linear agree with wall checks at %s" % at)
	_check(arena._enemies_near(Vector3.ZERO, 0.44).size() < 18, "small queries do not scan full crowd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9513
	for i in range(160):
		var at := Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14))
		var radius := 0.44 if i % 2 == 0 else 8.2
		arena._enemy_grid.ready = false
		var expected: Node = arena._nearest_enemy(at, radius)
		arena._enemy_grid.ready = true
		_check(arena._nearest_enemy(at, radius) == expected, "dense hit and homing searches match linear results")
	arena._enemy_grid.ready = false


func _test_visual_batch(arena: Node) -> void:
	arena._sync_crowd_visuals()
	var band: Variant = arena._crowd_visuals._bands[arena._enemies[0].sprite.texture]
	_check(band.view.multimesh.visible_instance_count == arena._enemies.size(), "dense crowd is drawn through shared sprite instances")
	_check(not arena._enemies[0].sprite.visible, "dense logical actor does not draw a duplicate Sprite3D")
	arena.crowd_motion_enabled = false
	arena._sync_crowd_visuals()
	_check(band.view.multimesh.visible_instance_count == 0 and arena._enemies[0].sprite.visible, "native sprite remains available below batch mode")
	arena.crowd_motion_enabled = true


func _test_tree_refit(arena: Node) -> void:
	var grid: Variant = arena._enemy_grid
	var actor: Node3D = arena._enemies[0]
	var original := actor.position
	grid.ready = false
	# Ensure a fresh topology so the next rebuild is a refit, not a periodic split.
	var small: Array[Actor] = []
	grid.rebuild(small)
	grid.rebuild(arena._enemies)
	_check(grid._tree == null and not grid._tree_ready, "snapshot creation does not split the target tree")
	_check(arena._enemies_near(original, 0.44).has(actor) and grid._tree == null, "a radius-only query builds its buckets without a target tree")
	arena._nearest_enemy(original, 8.2, true)
	var tree: Variant = grid._tree
	var distant := Vector3(90, 0, 55)
	actor.position = distant + Vector3.RIGHT * 0.125
	grid.rebuild(arena._enemies)
	arena._crowd_static_rays = true
	_check(arena._nearest_enemy(distant, 0.44) == actor and not grid._tree_ready, "short hits see the new position without touching the stale tree bounds")
	arena._crowd_static_rays = false
	_check(arena._nearest_enemy(distant, 0.44) == actor and grid._tree == tree and grid._tree_ready, "native fallback refits on demand and follows actors outside their old bounds")
	_check(not grid._cells_ready, "nearest-only work does not build the radius grid")
	_check(not arena._enemies_near(original, 0.44).has(actor) and arena._enemies_near(distant, 0.44).has(actor), "radius queries track cell transitions during refit")
	_check(grid._cells_ready, "first radius query publishes its cell index")
	for i in range(grid.MAX_REFITS):
		grid.rebuild(arena._enemies)
	_check(not grid._tree_ready and grid._tree == tree, "unused snapshots do not refit even after topology ages out")
	arena._nearest_enemy(distant, 8.2, true)
	_check(grid._tree != tree, "periodic split refreshes an intact but potentially inefficient topology")
	tree = grid._tree
	actor.position = original
	var added: Node3D = arena._spawn(&"skeleton", distant + Vector3.LEFT * 0.125)
	grid.rebuild(arena._enemies)
	_check(arena._nearest_enemy(distant, 0.44) == added and grid._tree != tree, "membership change replaces the old topology at the next query")
	arena._enemies.erase(added)
	added.queue_free()
	grid.ready = false


func _test_deferred_grid(arena: Node) -> void:
	arena._player.cooldown = 2.0
	arena._enemy_grid_pending = true
	arena._tick_player(0.0)
	_check(arena._enemy_grid_pending and not arena._enemy_grid.ready, "cooldown-only player phase avoids building a query grid")
	arena._nearest_enemy(Vector3.ZERO, 8.2, true)
	_check(not arena._enemy_grid_pending and arena._enemy_grid.ready, "first cast query builds the dense grid on demand")
	var built: Variant = arena._enemy_grid._tree
	arena._enemies_near(Vector3.ZERO, 2.0)
	_check(arena._enemy_grid._tree == built, "subsequent queries reuse the same snapshot")
	arena._enemy_grid.ready = false


func _test_deferred_impact_grid() -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 71342
	arena.profile_path = "user://impact-grid-%d.cfg" % OS.get_process_id()
	var grid := CountingGrid.new()
	arena._enemy_grid = grid
	root.add_child(arena)
	arena.set_physics_process(false)
	for i in range(48):
		var angle := TAU * i / 48.0
		arena._spawn(&"skeleton", Vector3(cos(angle), 0, sin(angle)) * 7.0)
	await physics_frame
	arena._player.cooldown = 10.0
	arena._physics_process(1.0 / 60.0)
	_check(grid.rebuilds == 0 and not arena._enemy_grid_pending, "unqueried post-movement phase skips all index work")
	var target: Actor = arena._enemies[0]
	arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	arena._physics_process(1.0 / 60.0)
	_check(grid.rebuilds == 1 and target.grid_position == target.position, "the first homing query builds one snapshot from post-movement positions")
	_check(not grid.ready and not arena._enemy_grid_pending, "no post-movement snapshot crosses the impact phase boundary")
	arena._remove_shot(0)
	var fire := SpellFireZone.new()
	fire.position = target.position
	fire.configure(2.0, 2, arena._time)
	arena.add_child(fire)
	arena._fire_zones.append(fire)
	arena._physics_process(1.0 / 60.0)
	_check(grid.rebuilds == 1, "a lingering zone between damage ticks does not build the grid")
	arena._time = fire.started_at + 1.0 - 1.0 / 60.0
	var before_hp := target.hp
	arena._physics_process(1.0 / 60.0)
	_check(grid.rebuilds == 2 and target.hp < before_hp, "a fire tick without projectiles builds one fresh area-query snapshot")
	arena.free()
	await process_frame


func _test_crowd_walls(arena: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42163
	for i in range(320):
		var a := Vector3(rng.randf_range(-14, 14), rng.randf_range(0.2, 1.5), rng.randf_range(-14, 14))
		var b := Vector3(rng.randf_range(-14, 14), rng.randf_range(0.2, 1.5), rng.randf_range(-14, 14))
		if i >= 160:
			b = a + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.9, 0.9))
		var native: Dictionary = arena._physics_wall_hit(a, b)
		var indexed: Vector3 = arena._world.crowd_walls.first_ray_hit(a, b)
		_check(arena._world.crowd_walls.blocks_ray(a, b) == not native.is_empty(), "indexed box ray matches native collision")
		_check(not indexed.is_finite() if native.is_empty() else indexed.distance_to(native.position) < 0.003, "first indexed contact matches nearest native contact")
	var actor: Node = arena._spawn(&"skeleton", Vector3(3.8, 0.0, 1.25))
	actor.crowd_walls = arena._world.crowd_walls
	for _i in range(50):
		actor.advance(Vector3.BACK, 4.7, 1.0 / 60.0)
	_check(actor.position.z > 1.4 and actor.position.z < 2.15, "ordinary pursuit cannot cross the ruin wall")
	actor.ai_mode = &"charge"
	_check(not actor.uses_crowd_motion(), "charge keeps native contacts")
	var snow := Snow.new()
	snow.setup(arena)
	arena._register_boss(snow, Vector3(1.0, 0.0, -2.0))
	snow._build_wall(Vector3(-0.5, 0.0, -0.5))
	await physics_frame
	arena._tick_enemies(0.0)
	_check(not arena._crowd_static_rays and actor.crowd_ice_bounds.has_area(), "an active ice wall publishes bounds for dense movement")
	_test_ice_motion(arena, snow._wall, actor.crowd_ice_bounds)
	_test_ice_ray_bounds(arena, snow._wall)
	_test_ice_hit_cells(arena, snow._wall)
	snow.expire_wall(snow._wall_end)
	arena._tick_enemies(0.0)
	_check(arena._crowd_static_rays and not arena._crowd_ice_rays and not actor.crowd_ice_bounds.has_area(),
		"static fast path resumes after the ice wall expires")
	arena._crowd_static_rays = false


func _test_ice_motion(arena: Node, wall: StaticBody3D, bounds: Rect2) -> void:
	var center := wall.global_position.slide(Vector3.UP)
	var toward := wall.global_basis.z
	var along := wall.global_basis.x
	var native := arena._spawn(&"skeleton", center) as Actor
	var indexed := arena._spawn(&"skeleton", center) as Actor
	indexed.crowd_walls = arena._world.crowd_walls
	indexed.crowd_ice_bounds = bounds
	const STEP := 1.0 / 60.0
	var ice_hits := 0
	for offset in [-1.5, -0.9, 0.0, 0.9, 1.5]:
		for gap in [0.39, 0.49, 0.54, 2.0, 8.0]:
			var at := center + along * float(offset) - toward * float(gap)
			native.position = at
			indexed.position = at
			native.advance(toward, 8.4, STEP)
			indexed.advance(toward, 8.4, STEP)
			ice_hits += int(native.get_slide_collision_count() > 0)
			_check(indexed.position.distance_to(native.position) < 0.00002,
				"locally selected movement matches native motion on the rotated wall and in open terrain")
	_check(ice_hits >= 5, "the movement fixture really contacts the rotated wall")
	var near_ruin := Vector3(3.8, 0, 1.65)
	native.position = near_ruin
	indexed.position = near_ruin
	for _step in range(12):
		native.advance(Vector3.BACK, 4.7, STEP)
		indexed.advance(Vector3.BACK, 4.7, STEP)
		_check(indexed.position.distance_to(native.position) < 0.00002,
			"nearby static terrain still uses native contacts while ice is active")
	_check(native.position.z < near_ruin.z + 0.65, "the movement fixture really meets the static ruin")
	for enemy in [native, indexed]:
		arena._enemies.erase(enemy)
		enemy.free()


func _test_ice_ray_bounds(arena: Node, wall: StaticBody3D) -> void:
	var center := wall.global_position
	var axis := wall.global_basis.z
	var edge := wall.global_basis.x * (Snow.ICE_WALL_SIZE.x * 0.5 - 0.002)
	for point in [center, center + edge, center - edge]:
		var a: Vector3 = point - axis * 0.5
		var b: Vector3 = point + axis * 0.5
		var native: Dictionary = arena._physics_wall_hit(a, b)
		_check(native.get("collider") == wall and not arena._outside_ice_ray_bounds(a, b), "rotated center and edges retain native ice collision")
		_check(arena._wall_contact(a, b).is_equal_approx(native.get("position", Vector3.ZERO)) and arena._wall_ray(a, b), "ice blocks both contact and boolean queries")
	var rng := RandomNumberGenerator.new()
	rng.seed = 48302
	var outside := 0
	var inside := 0
	for i in range(360):
		var a := center + Vector3(rng.randf_range(-10, 10), rng.randf_range(-0.5, 1.5), rng.randf_range(-10, 10))
		var b := a + Vector3(rng.randf_range(-2, 2), rng.randf_range(-0.1, 0.1), rng.randf_range(-2, 2))
		if i % 6 == 0:
			b = center + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
		var misses_ice: bool = arena._outside_ice_ray_bounds(a, b)
		outside += int(misses_ice)
		inside += int(not misses_ice)
		var native: Dictionary = arena._physics_wall_hit(a, b)
		var contact: Vector3 = arena._wall_contact(a, b)
		_check(not misses_ice or native.get("collider") != wall, "accepted static ray cannot hit the ice wall")
		_check(arena._wall_ray(a, b) == (not native.is_empty()), "ice broad phase preserves native boolean results")
		_check(not contact.is_finite() if native.is_empty() else contact.distance_to(native.position) < 0.003, "ice broad phase preserves nearest native contact")
	_check(outside > 150 and inside > 50, "test covers both static and native ray routes")


func _test_ice_hit_cells(arena: Node, wall: StaticBody3D) -> void:
	var axis := wall.global_basis.z
	var center := wall.global_position.slide(Vector3.UP)
	var at := center - axis * 0.20
	var blocked := arena._spawn(&"skeleton", center + axis * 0.20) as Actor
	var first := arena._spawn(&"skeleton", at + wall.global_basis.x * 0.43) as Actor
	var second := arena._spawn(&"skeleton", first.position) as Actor
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._crowd_ice_rays and arena._wall_between(at, blocked.position) and not arena._wall_between(at, first.position),
		"the closer target is behind the actual ice wall; the parallel candidates are exposed")
	_check(arena._nearest_enemy(at, 0.44) == first, "ice-wall short hits skip the closer blocked enemy and retain tie order")
	_check(not arena._enemy_grid._local_cover, "a short query that can reach ice keeps individual ray checks")
	_check(not arena._enemy_grid._hit_cells.is_empty() and not arena._enemy_grid._tree_ready,
		"an active ice wall keeps short candidate queries in the fine buckets")
	first.hp = 0
	_check(arena._nearest_enemy(at, 0.44) == second, "the same ice-wall snapshot skips a freshly defeated candidate")
	second.hp = 0
	_check(arena._nearest_enemy(at, 0.44) == null, "short-hit buckets never let a projectile bypass the rotated ice wall")
	var away := center + axis * 8.0
	var remote := arena._spawn(&"skeleton", away) as Actor
	var far_origin := away - axis * 0.2
	arena._enemy_grid.rebuild(arena._enemies)
	arena._crowd_ice_rays = false
	var far_expected: Actor = arena._nearest_enemy(far_origin, 0.44)
	arena._crowd_ice_rays = true
	_check(far_expected == remote and arena._nearest_enemy(far_origin, 0.44) == far_expected and arena._enemy_grid._local_cover,
		"a short query wholly separated from ice uses local static cover and matches native targeting")
	var edge: Vector3 = arena._ice_ray_bounds.end
	_check(not arena._short_cover_clear_of_ice(edge + Vector3.RIGHT * 0.44, 0.44),
		"a short query touching the expanded ice bounds stays conservative")
	var rng := RandomNumberGenerator.new()
	rng.seed = 54641
	for i in range(120):
		var near := arena._enemies[rng.randi_range(0, arena._enemies.size() - 1)] as Actor
		var origin := near.position + Vector3(rng.randf_range(-0.50, 0.50), 0.0, rng.randf_range(-0.50, 0.50))
		arena._crowd_ice_rays = false
		var expected: Actor = arena._nearest_enemy(origin, 0.44)
		arena._crowd_ice_rays = true
		_check(arena._nearest_enemy(origin, 0.44) == expected, "ice-aware short candidates agree with the tree and native rays")
	for actor in [blocked, first, second, remote]:
		arena._enemies.erase(actor)
		actor.queue_free()
	arena._enemy_grid.ready = false


func _test_wall_cell_boundaries() -> void:
	var walls := CrowdWalls.new()
	var center := Vector3(-1.0, 0.5, -1.0)
	var size := Vector3(0.2, 1.0, 0.2)
	var start := center + Vector3.LEFT * 0.4
	var end := center + Vector3.RIGHT * 0.4
	walls.add_box(center, size)
	_check(walls.blocks_ray(start, end), "same negative cell still blocks a ray across the collider")
	_check(not walls.blocks_ray(center, end) and not walls.blocks_ray(start + Vector3.UP, end + Vector3.UP), "same-cell rays preserve inside-body and vertical rules")
	_check(walls.first_ray_hit(start, end).is_equal_approx(center + Vector3.LEFT * 0.1), "same-cell projectile contacts the near face in a negative cell")
	_check(not walls.first_ray_hit(center, end).is_finite() and not walls.first_ray_hit(start + Vector3.UP, end + Vector3.UP).is_finite(), "same-cell projectile ignores its containing wall and rays above the wall")
	_check(not walls.clear_path(start + Vector3.BACK * 0.2, end + Vector3.BACK * 0.2), "same-cell steering retains horizontal clearance")
	_check(walls.clear_path(start + Vector3.BACK * 0.4, end + Vector3.BACK * 0.4), "same-cell steering permits a line outside clearance")
	var boxes: Array[AABB] = []
	walls.gather_local_ray_boxes(start, 0.45, boxes)
	_check(boxes.size() == 1, "same-cell gather finds the wall")
	_check(walls.blocks_ray(start, Vector3(0.6, start.y, start.z)), "cross-cell ray still visits the starting cell")
	walls.remove_box(center, size)
	walls.gather_local_ray_boxes(start, 0.45, boxes)
	_check(boxes.is_empty() and not walls.blocks_ray(start, end) and walls.clear_path(start, end), "fast paths immediately observe streamed wall removal")
	_check(not walls.first_ray_hit(start, end).is_finite(), "same-cell projectile sees the empty cell immediately after wall removal")
	var boundary := center + Vector3.LEFT
	walls.add_box(boundary, size)
	walls.gather_local_ray_boxes(boundary + Vector3.LEFT * 0.4, 0.75, boxes)
	_check(boxes.size() == 1, "multi-cell gather reports a wall indexed on both sides of the boundary only once")
	var back := boundary + Vector3.RIGHT * 0.6
	walls.add_box(back, size)
	var ray_from := boundary + Vector3.RIGHT
	var ray_to := boundary + Vector3.LEFT
	_check(walls.first_ray_hit(ray_from, ray_to).is_equal_approx(back + Vector3.RIGHT * 0.1), "reverse ray across cells chooses the closest face regardless of cell or insertion order")
	walls.remove_box(back, size)
	_check(walls.first_ray_hit(ray_from, ray_to).is_equal_approx(boundary + Vector3.RIGHT * 0.1), "removing the near wall exposes the next hit immediately")


func _test_local_cover(arena: Node) -> void:
	var sample := Vector3(19.91, 0, 5.5)
	var blocked: Node = arena._spawn(&"skeleton", Vector3(20.13, 0, 5.5))
	var first: Node = arena._spawn(&"skeleton", sample + Vector3.BACK * 0.35)
	var second: Node = arena._spawn(&"skeleton", first.position)
	var wall_at := Vector3(20.0, 0.5, 5.5)
	var size := Vector3(0.05, 1.0, 0.2)
	arena._world.block(wall_at, size, Color.WHITE, true)
	arena._crowd_static_rays = true
	_check(arena._wall_between(sample, blocked.position), "test wall blocks a ray across a spatial cell boundary")
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._nearest_enemy(sample, 0.44) == first, "short hit skips covered target and preserves tie order")
	first.hp = 0
	_check(arena._nearest_enemy(sample, 0.44) == second, "same-frame query stops selecting the defeated target")
	arena._world.crowd_walls.remove_box(wall_at, size)
	_check(arena._nearest_enemy(sample, 0.44) == blocked, "next query sees removal of streamed cover")
	arena._crowd_static_rays = false


func _test_short_hit_cells(arena: Node) -> void:
	var at := Vector3(-81.0, 0.0, 81.0)
	var first: Node = arena._spawn(&"skeleton", at + Vector3.RIGHT * 0.125)
	var second: Node = arena._spawn(&"skeleton", at + Vector3.LEFT * 0.125)
	var at_limit: Node = arena._spawn(&"skeleton", at + Vector3.BACK * 0.5)
	arena._spawn(&"bat", at + Vector3.UP * 0.75)
	arena._enemy_grid.rebuild(arena._enemies)
	arena._crowd_static_rays = true
	_check(arena._nearest_enemy(at, 0.5) == first, "equal distances across negative cell boundaries preserve spawn order")
	first.hp = 0
	_check(arena._nearest_enemy(at, 0.5) == second, "same snapshot advances to the live candidate in the other cell")
	second.hp = 0
	_check(arena._nearest_enemy(at, 0.5) == null, "short hit keeps a strict radius and measures height")
	_check(arena._nearest_enemy(at + Vector3.BACK * 0.01, 0.5) == at_limit, "short hit finds a target just inside the boundary")
	var moved := at + Vector3.BACK * 8.0
	at_limit.position = moved
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._nearest_enemy(moved, 0.5) == at_limit and arena._nearest_enemy(at + Vector3.BACK * 0.01, 0.5) == null, "hit cells refresh across snapshot refits without retaining the old cell")
	arena._crowd_static_rays = false


func _test_short_hit_center_first(arena: Node) -> void:
	var at := Vector3(24576.0625, 0.0, -24575.875)
	var earlier: Actor = arena._spawn(&"skeleton", at + Vector3.LEFT * 0.25)
	var center: Actor = arena._spawn(&"skeleton", at + Vector3.RIGHT * 0.25)
	var corner: Actor = arena._spawn(&"skeleton", at + Vector3(-0.25, 0.0, -0.25))
	arena._enemy_grid.rebuild(arena._enemies)
	arena._crowd_static_rays = true
	_check(arena._nearest_enemy(at, 0.44) == earlier, "checking the center first still chooses an earlier equidistant target from a neighboring cell")
	earlier.hp = 0
	_check(arena._nearest_enemy(at, 0.44) == center, "the center remains selectable after the tie winner dies")
	center.hp = 0
	_check(arena._nearest_enemy(at, 0.44) == corner, "the diagonal bucket remains in range when one axis alone cannot decide")
	_check(arena._nearest_enemy(at, 0.32) == null, "diagonal corner candidates still use the strict spherical radius")
	arena._crowd_static_rays = false


func _test_short_hit_stack(arena: Node) -> void:
	arena._crowd_static_rays = true
	var stack := Vector3(-93.375, 0.0, 90.375)
	var stacked: Array[Actor] = []
	for i in range(24):
		stacked.append(arena._spawn(&"skeleton", stack))
	arena._enemy_grid.rebuild(arena._enemies)
	for actor in stacked:
		_check(arena._nearest_enemy(stack, 0.44) == actor, "overlapping targets retain spawn order as earlier targets are defeated")
		actor.hp = 0
	_check(arena._nearest_enemy(stack, 0.44) == null, "entire cell can become inactive without reindexing")
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._nearest_enemy(stack, 0.44) == null, "shrinking the snapshot leaves no stale hit candidates")
	arena._crowd_static_rays = false


func _test_short_hit_parity(arena: Node) -> void:
	arena._enemy_grid.rebuild(arena._enemies)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52749
	for i in range(160):
		var actor: Actor = arena._enemies[rng.randi_range(0, arena._enemies.size() - 1)]
		var at := actor.position + Vector3(rng.randf_range(-0.55, 0.55), 0.0, rng.randf_range(-0.55, 0.55))
		arena._crowd_static_rays = false
		var expected: Node = arena._nearest_enemy(at, 0.44)
		arena._crowd_static_rays = true
		_check(arena._nearest_enemy(at, 0.44) == expected, "short hit cells agree with spatial tree and native wall ray")
	arena._crowd_static_rays = false


func _test_pool(arena: Node) -> void:
	var enemy: Node = arena._spawn(&"troll", Vector3(4, 0, 5))
	var original_id: int = enemy.combat_id()
	var old := ActorRef.new(enemy)
	enemy.curse_time = 10.0
	enemy.ai_mode = &"stone"
	enemy.elite = &"swift"
	enemy.ai_mode = &"pursuit"
	arena._damage_enemy(enemy, 10000)
	_check(enemy.hp == 0 and not enemy.visible and old.get_ref() == null, "defeat parks an actor immediately")
	await process_frame
	var inst: Node = arena._spawn(&"troll", Vector3(6, 0, 5))
	_check(enemy == inst and inst.combat_id() != original_id and old.get_ref() == null, "a reused node has a new combat identity")
	_check(inst.curse_time == 0.0 and inst.elite == &"" and inst.hp == 300 and inst.visible, "reuse clears previous effects and elite status")


func _test_projectiles(arena: Node) -> void:
	arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	var view: Node = arena._shots[0].view
	arena._remove_shot(0)
	arena._spawn_shot(Build.ARCANE, null, Vector3.LEFT)
	_check(arena._shots[0].view == view and arena._shots[0].remaining == 1.35, "friendly projectile reuses sprite with fresh lifetime")
	for i in range(250):
		arena._enemy_director.launch_bolt(arena, Vector3(5, 0, 4), Vector3.RIGHT, 1, Color.WHITE)
	_check(arena._enemy_director._bolts.size() + arena._shots.size() == 200, "friendly and hostile projectiles share the 200 budget")
	var hostile: Node = arena._enemy_director._bolts[0].view
	arena._enemy_director._recycle_bolt(0)
	arena._enemy_director.launch_bolt(arena, Vector3(8, 0, 4), Vector3.LEFT, 3, Color.RED)
	_check(arena._enemy_director._bolts.back().view == hostile and hostile.visible, "hostile projectile reuses visible mesh")
	arena._show_spell_impact(Vector3.ZERO, Vector3.FORWARD)
	var effect: Node = arena._fx_pool.get_child(arena._fx_pool.get_child_count() - 1)
	effect.seek(100.0)
	_check(not effect.visible and not effect.is_processing(), "expired impact sprite is removed from simulation for reuse")


func _test_particles(arena: Node) -> void:
	arena._particles.advance(1.0)
	var visual_limit: int = arena._particles.CAPACITY - arena._particles.COMBAT_RESERVE
	arena._particles.burst(Vector3.ZERO, Color.WHITE, visual_limit - 2)
	arena._particles.trail(Vector3.ZERO, Color.GREEN)
	arena._particles.sparkle(Vector3.ZERO)
	arena._particles.trail(Vector3.ZERO, Color.GREEN)
	arena._particles.debris(Vector3.ZERO, Vector3.UP, Color.BROWN, 0.4)
	_check(arena._particles.active == visual_limit, "pickup visuals and weather debris do not consume combat particle reserve")
	arena._particles.burst(Vector3.ZERO, Color.WHITE, 2200)
	_check(arena._particles.active == 2000 and arena._particles.multimesh.visible_instance_count == 2000, "shared batch enforces capacity")
	arena._particles.advance(1.0)
	_check(arena._particles.active == 0 and arena._particles.multimesh.visible_instance_count == 0, "expired particles return every slot")


func _check(value: bool, title: String) -> void:
	if not value:
		failures.append(title)
