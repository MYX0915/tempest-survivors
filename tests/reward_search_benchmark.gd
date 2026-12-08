extends SceneTree

const ARENA = preload("res://game/arena.tscn")
const COUNT := 64
const WALL := Vector3(160.0, 0.0, 160.0)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("FAIL: reward search benchmark requires --headless")
		quit(2)
		return
	var blocked := "--blocked" in OS.get_cmdline_user_args()
	var times: Array[float] = []
	var xp := 0
	var landing := ""
	var valid := true
	for i in range(6):
		var arena := ARENA.instantiate()
		arena.profile_path = "user://qa-loot-burst-%d.cfg" % OS.get_process_id()
		arena.run_seed_override = 71342
		root.add_child(arena)
		arena.set_physics_process(false)
		arena._world.follow(WALL)
		arena._player.position = WALL + Vector3.LEFT * 6.0
		var at := WALL if blocked else WALL + Vector3.LEFT * 4.0
		if blocked:
			arena._world.block(WALL + Vector3.UP * 0.65, Vector3(2.4, 1.3, 2.4), Color.WHITE, true)
		await physics_frame
		await physics_frame
		var enemies: Array[Node] = []
		for j in range(COUNT):
			enemies.append(arena._spawn(&"gargoyle", at + Vector3.BACK * (j % 8) * 0.02))
		var start := Time.get_ticks_usec()
		for enemy in enemies:
			arena._damage_enemy(enemy, 10000, true, &"meteor")
		if i > 0:
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		xp = 0
		var spots: Array[Vector4] = []
		for orb in arena._orbs:
			xp += int(orb.get_meta("xp"))
			spots.append(Vector4(orb.position.x, orb.position.y, orb.position.z, int(orb.get_meta("xp"))))
		for cell in arena._xp_cache._cells.values():
			for item: Vector4 in cell:
				spots.append(item)
		xp += arena._xp_cache.magnetize(arena._player.position).x
		var digest := var_to_bytes(spots).hex_encode().sha256_text()
		valid = valid and xp == COUNT * 8 and (landing.is_empty() or landing == digest)
		landing = digest
		arena.queue_free()
		await process_frame
	times.sort()
	print("LOOT_BURST blocked=%s deaths=%d median_ms=%.3f maximum_ms=%.3f xp=%d landing=%s" % [blocked, COUNT, times[2], times[4], xp, landing])
	quit(0 if valid else 1)
