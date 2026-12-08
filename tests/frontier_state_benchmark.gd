extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const SITES := 512
const XP_AMOUNTS := [1, 5, 20]

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("FAIL: use --headless for the frontier state benchmark")
		quit(2)
		return
	var arena := Arena.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://frontier-state-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 21304
	root.add_child(arena)
	arena.set_physics_process(false)
	var points: Array[Vector3] = []
	var shards := 0
	var gold := 0
	for index in range(SITES):
		await physics_frame
		var at := _visit(arena, index)
		points.append(at)
		_leave_drops_and_break_ice(arena, at, index)
		shards += _xp(index)
		gold += _gold(index)
	_check(arena._world._broken_frontier_ice.size() == SITES, "each opened ice sheet has one persistent entry")
	_check(arena._orbs.size() == arena.MAX_DROPS and arena._coin_drops.size() == arena.MAX_DROPS,
		"the visible pools stay at capacity with drops from hundreds of unloaded chunks")
	var xp_cells: int = arena._xp_cache._cells.size()
	var coin_cells: int = arena._coin_cache._cells.size()
	_check(xp_cells == SITES - arena.MAX_DROPS and coin_cells == xp_cells, "overflow remains in separate spatial caches")
	var revisits := 0
	for index in range(SITES - 1, -1, -1):
		await physics_frame
		var at := _visit(arena, index)
		_check(at == points[index] and arena._is_water_at(at), "site %d recreates the same broken ice at the original coordinates" % index)
		_check(arena._world._chunks.size() == 9, "revisiting site %d keeps only the focus window" % index)
		_collect_site(arena, index)
		revisits += 1
	_check(arena._build.total_xp == shards and arena._coins == gold, "all original XP and gold are recovered exactly once")
	_check(arena._orbs.is_empty() and arena._xp_cache.is_empty() and arena._coin_drops.is_empty() and arena._coin_cache.is_empty(),
		"collection drains both caches and releases every visible drop")
	_check(arena._world._broken_frontier_ice.size() == SITES, "revisits do not duplicate or remove broken-ice records")
	_check(arena._free_pickup_icons.size() == arena.MAX_DROPS * 2, "only the original pooled pickup nodes remain")
	print("FRONTIER_STATE version=%s sites=%d revisits=%d xp=%d gold=%d xp_cells=%d coin_cells=%d loaded=%d pooled=%d" % [
		ProjectSettings.get_setting("application/config/version"), SITES, revisits, arena._build.total_xp,
		arena._coins, xp_cells, coin_cells, arena._world._chunks.size(), arena._free_pickup_icons.size(),
	])
	arena.queue_free()
	await process_frame
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: 512 persistent broken sheets and exact pooled and cached drops after streaming and return.")
	quit(0 if _failures.is_empty() else 1)


func _visit(arena: Node, index: int) -> Vector3:
	var sign_x := 1 if index % 2 == 0 else -1
	var cell := Vector2i(sign_x * (1024 + index * 4), -512 - index * 2)
	var center := Vector3(cell.x, 0, cell.y) * Ruins.CHUNK_SIZE
	arena._world.follow(center)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(center)
	arena._player.position = site.at
	return site.at


func _leave_drops_and_break_ice(arena: Node, at: Vector3, index: int) -> void:
	_check(not arena._is_water_at(at), "site %d starts intact" % index)
	arena._player.hp = arena._player.max_hp
	arena._player.hurt_time = 0.0
	arena._terrain.resolve_ice_footing(arena, 0.66)
	_check(arena._is_water_at(at), "ground pressure breaks site %d" % index)
	# Keep overflow outside local restoration range until returning to the site.
	arena._player.position = at + Vector3.RIGHT * 6.0
	arena._drop_xp(at, _xp(index))
	arena._drop_coins(at, _gold(index))


func _collect_site(arena: Node, index: int) -> void:
	var xp_before: int = arena._build.total_xp
	var gold_before: int = arena._coins
	arena._time += 0.5
	for _pass in range(3):
		arena._tick_coins()
		arena._tick_orbs(0.0)
	_check(arena._build.total_xp - xp_before == _xp(index), "site %d restores only its own XP" % index)
	_check(arena._coins - gold_before == _gold(index), "site %d restores only its own gold" % index)
	while not arena._build.choices.is_empty():
		arena._choose_upgrade(0)


func _xp(index: int) -> int:
	return XP_AMOUNTS[index % XP_AMOUNTS.size()]


func _gold(index: int) -> int:
	return 1 + index % 20


func _check(condition: bool, message: String) -> void:
	if not condition and _failures.size() < 20:
		_failures.append(message)
