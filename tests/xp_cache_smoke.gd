extends SceneTree

const ARENA := preload("res://game/arena.tscn")

class ScanArena extends "res://game/arena.gd":
	var slot_scans := 0

	func _distant_xp_slot(goal: Vector3, reach: float) -> int:
		slot_scans += 1
		return super._distant_xp_slot(goal, reach)

	func _blocked_xp_slot(goal: Vector3) -> int:
		slot_scans += 1
		return super._blocked_xp_slot(goal)

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := _fixture()
	await physics_frame
	var origin := Vector3(3.8, 0, 1.75)
	_fill(arena, origin)
	arena._player.position = Vector3(3.8, 0, 3.55)
	_check(arena._orbs.size() == arena.MAX_DROPS and not arena._xp_cache.is_empty(), "overflow keeps the renderer capped and parks the displaced XP")
	arena._tick_orbs(0.06)
	var restored: Node3D = arena._orbs.back()
	_check(restored.position.is_equal_approx(origin + Vector3.UP * 0.24) and restored.get_meta("xp") == 20, "recreated XP has its exact position and original value")
	_check(restored is Sprite3D and (restored as Sprite3D).frame == 2, "restored XP uses its original denomination's icon")
	_check(arena._build.total_xp == 0 and arena._orbs.size() == arena.MAX_DROPS, "wall still blocks attraction after replacing a distant gem")
	arena._player.position = origin
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 20, "walking to the parked gem grants it once")
	arena.free()
	paused = false
	arena = _fixture()
	_test_magnet(arena)
	arena.free()
	paused = false
	arena = _fixture()
	_test_protected_slots(arena)
	arena.free()
	await _test_blocked_slots()
	await _test_saturated_reward_batch()
	await _test_reward_batch_crosses_pickup_radius()
	await _test_pickup_reach_at_capacity()
	await _test_far_cache_skips_full_slots()
	await _test_pickup_reuse()
	await _test_coin_overflow_through_wall()
	await _test_drop_icons()
	await process_frame
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: distinct pickup icons, capped XP and gold retention, wall checks, and conserved magnet credit.")
	quit(0 if _failures.is_empty() else 1)


func _fixture() -> Node:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://xp-cache-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _fill(arena: Node, first: Vector3) -> void:
	for i in range(arena.MAX_DROPS):
		arena._drop_xp(Vector3(-41.0, 0, i * 0.02), 1)
	arena._drop_xp(first, 20)


func _test_magnet(arena: Node) -> void:
	_fill(arena, Vector3(35, 0, 0))
	arena._time = 1.0
	arena._economy.xp_bonus_until = 31.0
	arena._drop_field_item(arena._player.position, arena.MAGNET_FLOWER)
	arena._tick_field_items()
	_check(arena._build.total_xp == 40 and arena._xp_cache.is_empty(), "magnet collects cached XP with the active XP multiplier")
	var first: Node3D = arena._orbs[0]
	arena._drop_xp(Vector3(16, 0, 0), 5)
	_check(arena._orbs[0] == first and not arena._xp_cache.is_empty(), "saturation never cancels an in-flight gem")
	arena._tick_orbs(2.0)
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 360 and arena._orbs.is_empty(), "all live and cached XP stay conserved without duplicating credit")
	_check(arena._journal.values.get("total.magnet_far") == 161, "far cached and visible gems both count toward the achievement")
	arena._drop_field_item(arena._player.position, arena.MAGNET_FLOWER)
	arena._tick_field_items()
	_check(arena._build.total_xp == 370 and arena._xp_cache.is_empty(), "only a later magnet collects the gem dropped after the first")


func _test_protected_slots(arena: Node) -> void:
	var at: Vector3 = arena._player.position
	arena._drop_xp(at + Vector3.RIGHT, 20)
	var near: Node3D = arena._orbs[0]
	for i in range(arena.MAX_DROPS - 1):
		arena._drop_xp(at + Vector3(84.0, 0, i * 0.02), 1)
	var live: Array = arena._orbs.duplicate()
	arena._drop_xp(at + Vector3.LEFT * 42.0, 20)
	_check(arena._orbs == live and not near.is_queued_for_deletion(), "distant overflow allocates no replacement and cannot evict the oldest nearby gem")
	var incoming := at + Vector3.FORWARD
	arena._drop_xp(incoming, 5)
	_check(arena._orbs[0] == near and arena._orbs.back().position == incoming + Vector3.UP * 0.24, "nearby drop replaces distant visible XP, not existing reachable XP")
	_check(arena._orbs.back() == live.back(), "visible replacement reuses the just-parked farthest icon")
	_check(arena._orbs.size() == arena.MAX_DROPS and arena._xp_cache.magnetize(at).x == 21, "the distant drop and replaced distant slot are both conserved")


func _test_blocked_slots() -> void:
	var arena := _fixture()
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._world.block(origin + Vector3(0, 0.5, 0.5), Vector3(4, 1, 0.2), Color.WHITE, true)
	await physics_frame
	var blocked := origin + Vector3.BACK
	var reachable := origin + Vector3.FORWARD * 1.5
	arena._drop_xp(blocked, 1)
	var attracted: Node3D = arena._orbs[0]
	attracted.set_meta("magnetized", true)
	for i in range(arena.MAX_DROPS - 2):
		arena._drop_xp(blocked, 1)
	arena._drop_xp(origin + Vector3.LEFT, 1)
	var nearby: Node3D = arena._orbs.back()
	arena._drop_xp(origin, 5)
	_check(arena._orbs.back().get_meta("xp") == 5 and arena._orbs.has(nearby), "a reachable drop replaces a blocked slot, not already reachable XP")
	arena._xp_cache.bank(blocked, 5)
	arena._xp_cache.bank(reachable, 20)
	arena._tick_orbs(0.0)
	var restored := false
	for orb: Node3D in arena._orbs:
		if orb.get_meta("xp") == 20:
			restored = orb.position.is_equal_approx(reachable + Vector3.UP * 0.24)
	_check(restored and arena._build.total_xp == 5 and arena._orbs.size() == arena.MAX_DROPS - 1, "restoring accessible XP skips the nearer blocked cache entry")
	_check(arena._orbs.has(attracted) and attracted.has_meta("magnetized"), "a magnetized slot is protected even when a wall separates it from the player")
	_check(arena._xp_cache.magnetize(origin).x == 7, "parked blocked gems retain their value without cycling into visible slots")
	arena._player.position = reachable
	arena._tick_orbs(0.0)
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 25, "the restored gem grants its 20 XP exactly once")
	arena.free()
	paused = false
	await process_frame


func _test_saturated_reward_batch() -> void:
	var arena := ScanArena.new()
	arena.run_seed_override = 71342
	arena.profile_path = "user://xp-batch-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	var origin := Vector3(160, 0, 160)
	arena._world.follow(origin)
	arena._player.position = origin
	await physics_frame
	for i in range(arena.MAX_DROPS):
		arena._drop_xp(origin + Vector3.RIGHT, 1)
	var first: Node3D = arena._orbs[0]
	var enemy := arena._spawn(&"gargoyle", origin + Vector3.LEFT * 0.75)
	arena._drop_enemy_rewards(enemy)
	_check(arena.slot_scans == 2 and arena._orbs[0] == first, "one clear saturated scan covers the remaining XP from that defeat")
	_check(arena._xp_cache.magnetize(origin).x == 8, "all four gems retain their full value when the display is saturated")
	arena._world.block(origin + Vector3(0.5, 0.5, 0), Vector3(0.12, 1, 1.6), Color.WHITE, true)
	await physics_frame
	arena._drop_enemy_rewards(enemy)
	_check(arena._orbs.size() == arena.MAX_DROPS and arena._orbs.back().position.x < origin.x, "a later defeat rechecks visible slots after a wall appears")
	_check(arena._xp_cache.magnetize(origin).x == 4, "four displaced gems are preserved; all new reachable gems are visible")
	arena.free()
	paused = false
	await process_frame


func _test_reward_batch_crosses_pickup_radius() -> void:
	var arena := _fixture()
	var origin := Vector3(160, 0, 160)
	arena._world.follow(origin)
	arena._player.position = origin
	await physics_frame
	for i in range(arena.MAX_DROPS):
		arena._drop_xp(origin + Vector3.LEFT * 4.0, 1)
	var reach: float = arena._xp_pickup_reach()
	var enemy: Node3D = arena._spawn(&"gargoyle", origin + Vector3.RIGHT * (reach + 0.02))
	arena._drop_enemy_rewards(enemy)
	var visible_near := 0
	for gem: Node3D in arena._orbs:
		if gem.position.x > origin.x:
			visible_near += 1
	_check(visible_near == 1 and arena._orbs.size() == arena.MAX_DROPS, "the first out-of-range gem does not prevent a later in-range gem from replacing a distant slot")
	_check(arena._xp_cache.magnetize(origin).x == 8, "the out-of-range drops and the displaced gem retain their XP")
	arena.free()
	await process_frame


func _test_pickup_reach_at_capacity() -> void:
	var arena := _fixture()
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._world.block(origin + Vector3(0, 0.5, 0.35), Vector3(2, 1, 0.10), Color.WHITE, true)
	await physics_frame
	var reach: float = arena._xp_pickup_reach()
	var just_outside := origin + Vector3.RIGHT * (reach + 0.25)
	arena._drop_xp(just_outside, 1)
	for i in range(arena.MAX_DROPS - 1):
		arena._drop_xp(origin + Vector3.LEFT * 2.0, 1)
	var blocked := origin + Vector3.BACK * 0.42
	var reachable := origin + Vector3.FORWARD * 0.60
	_check(not arena._xp_path_open(blocked, origin + Vector3.UP * 0.24) and arena._xp_path_open(reachable, origin + Vector3.UP * 0.24), "fixture has one blocked cache entry and one accessible entry")
	arena._xp_cache.bank(blocked, 5)
	arena._xp_cache.bank(reachable, 20)
	arena._tick_orbs(0.125)
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 20, "full slots outside the real pickup radius cannot stall accessible XP")
	_check(arena._orbs.size() == arena.MAX_DROPS - 1 and arena._xp_cache.magnetize(origin).x == 6, "the visible gem is exchanged for reachable XP first, with both displaced and blocked XP retained")
	arena.free()
	paused = false
	await process_frame


func _test_far_cache_skips_full_slots() -> void:
	var arena := ScanArena.new()
	arena.run_seed_override = 71342
	arena.profile_path = "user://xp-scan-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	for i in range(arena.MAX_DROPS):
		arena._drop_xp(origin + Vector3.RIGHT * 1.2, 1)
	var earlier_chunk := Vector3(-96.1, 0, -96)
	arena._xp_cache.bank(earlier_chunk, 20)
	var before: Array = arena._orbs.duplicate()
	arena._restore_cached_xp(origin + Vector3.UP * 0.24, arena._xp_pickup_reach())
	_check(arena.slot_scans == 0 and arena._orbs == before, "distant cache data does not scan full visible slots or change their ordering")
	arena._time = arena.XP_CACHE_SCAN_INTERVAL
	arena._player.position = Vector3(-95.9, 0, -96)
	arena._restore_cached_xp(arena._player.position + Vector3.UP * 0.24, arena._xp_pickup_reach())
	_check(arena.slot_scans > 0 and arena._orbs.size() == arena.MAX_DROPS and arena._orbs.back().get_meta("xp") == 20, "returning restores reachable XP across a negative cache-cell boundary without exceeding the cap")
	_check(arena._xp_cache.magnetize(origin).x == 1, "the exchanged slot remains conserved")
	arena.free()
	await process_frame


func _test_pickup_reuse() -> void:
	var arena := _fixture()
	await physics_frame
	var at: Vector3 = arena._player.position
	arena._drop_xp(at, 1)
	var original: Node3D = arena._orbs[0]
	original.set_meta("magnetized", true)
	original.set_meta("magnet_far", true)
	arena._tick_orbs(0.0)
	_check(not original.visible and not original.is_queued_for_deletion(), "collected XP is hidden and retained, not queued for deletion")
	arena._drop_coins(at, 7)
	var coin: Node3D = arena._coin_drops[0]
	_check(coin == original and coin.visible and not coin.has_meta("xp") and not coin.has_meta("magnetized") and not coin.has_meta("magnet_far"), "coins can reuse an XP view without carrying magnetic or reward state")
	arena._tick_coins()
	arena._drop_xp(at, 5)
	var gem: Node3D = arena._orbs[0]
	_check(gem == coin and not gem.has_meta("coins") and (gem as Sprite3D).frame == 1, "a recycled coin becomes the right gem without keeping coin metadata")
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 6 and arena._coins == 7 and int(arena._journal.values.get("total.magnet_far", 0)) == 1, "recycling preserves valid rewards and never repeats magnet achievement credit")
	for i in range(arena.MAX_DROPS):
		arena._drop_coins(at + Vector3.RIGHT * (i + 4), 1)
	var first: Node3D = arena._coin_drops[0]
	arena._drop_coins(at, 9)
	_check(arena._coin_drops.size() == arena.MAX_DROPS, "coin overflow preserves the visible icon cap")
	arena._tick_coins()
	_check(arena._coin_drops.back() == first and first.position.slide(Vector3.UP) == at, "a local cached coin can reuse the first distant icon")
	arena._tick_coins()
	_check(arena._coins == 16, "only the nearby nine gold is credited")
	arena._player.position = at + Vector3.RIGHT * 4.0
	arena._time += 0.25
	arena._tick_coins()
	arena._tick_coins()
	_check(arena._coins == 17, "returning to the original position still grants the displaced gold once")
	arena.free()
	paused = false
	await process_frame


func _test_coin_overflow_through_wall() -> void:
	var arena := _fixture()
	var at := Vector3(-96.0, 0.0, -96.0)
	arena._world.follow(at)
	arena._player.position = at
	arena._world.block(at + Vector3(0.17, 0.65, 0.0), Vector3(0.12, 1.3, 1.6), Color.WHITE, true)
	await physics_frame
	var blocked := at + Vector3.RIGHT * 0.46
	var safe := at + Vector3.LEFT * 0.65
	_check(arena._wall_between(at, blocked) and not arena._wall_between(at, safe), "wall divides two drops inside coin pickup range")
	for i in range(arena.MAX_DROPS):
		arena._drop_coins(blocked, 1)
	arena._drop_coins(blocked, 9)
	arena._drop_coins(safe, 100)
	arena._tick_coins()
	arena._tick_coins()
	_check(arena._coins == 100, "reachable gold is still collected when all visible coins are on the blocked side")
	arena._world.follow(-at)
	arena._player.position = -at
	arena._time += 0.25
	arena._tick_coins()
	_check(arena._coins == 100, "streaming across the world cannot remotely credit cached gold")
	arena._world.follow(at)
	arena._world.block(at + Vector3(0.17, 0.65, 0.0), Vector3(0.12, 1.3, 1.6), Color.WHITE, true)
	arena._player.position = blocked
	arena._time += 0.25
	for i in range(3):
		arena._tick_coins()
	_check(arena._coins == 269 and arena._coin_drops.is_empty(), "returning after chunk unload retains all 160 old coins and both overflow values")
	_check(arena._journal.values.get("max.gold") == 269 and arena._free_pickup_icons.size() == arena.MAX_DROPS, "every coin is credited only once and the visible node pool stays capped")
	arena.free()
	await process_frame


func _test_drop_icons() -> void:
	var arena := _fixture()
	await physics_frame
	var origins := [Vector3(-3.3, 0, 4.15), Vector3(-1.10, 0, 4.15), Vector3(1.10, 0, 4.15), Vector3(3.30, 0, 4.15)]
	for i in range(3):
		arena._drop_xp(origins[i], [1, 5, 20][i])
	arena._drop_coins(origins[3], 7)
	var views: Array[Node3D] = arena._orbs.duplicate()
	views.append(arena._coin_drops[0])
	var icons: Array[Sprite3D] = []
	for i in range(4):
		var icon := views[i] as Sprite3D
		_check(icon != null and icon.frame == i and icon.hframes == 4 and icon.texture_filter == StandardMaterial3D.TEXTURE_FILTER_NEAREST, "each denomination and coins use a separate nearest-neighbor atlas cell")
		if icon != null:
			icons.append(icon)
	if icons.size() == 4:
		_check(icons.all(func(icon: Sprite3D) -> bool: return icon.texture == icons[0].texture), "XP and coins share one texture resource")
		await _capture_drop_icons(arena, icons)
	for i in range(3):
		arena._player.position = origins[i]
		arena._tick_orbs(0.0)
	arena._player.position = origins[3]
	arena._tick_coins()
	_check(arena._build.total_xp == 26 and arena._coins == 7 and arena._orbs.is_empty() and arena._coin_drops.is_empty(), "new icons preserve exact pickup values")
	arena.free()
	paused = false
	await process_frame


func _capture_drop_icons(arena: Node, icons: Array[Sprite3D]) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	var shown: Image = arena._world_view.get_texture().get_image()
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "saved pickup icon preview")
	for icon in icons:
		icon.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden: Image = arena._world_view.get_texture().get_image()
	var areas := PackedInt32Array()
	for icon in icons:
		icon.show()
		var center := Vector2i(arena._camera.unproject_position(icon.global_position))
		var changed := 0
		for y in range(center.y - 9, center.y + 10):
			for x in range(center.x - 9, center.x + 10):
				if not shown.get_pixel(x, y).is_equal_approx(hidden.get_pixel(x, y)):
					changed += 1
		areas.append(changed)
	_check(areas[0] > 5 and areas[0] < areas[1] and areas[1] < areas[2] and areas[3] > 10, "each pickup visibly renders and the three gems increase in size: %s" % str(areas))
	paused = false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
