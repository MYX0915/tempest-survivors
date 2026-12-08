extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Build = preload("res://game/run_build.gd")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var valid := true
	for evolved: bool in [false, true]:
		valid = await _check_fire(evolved) and valid
	quit(0 if valid else 1)


func _check_fire(evolved: bool) -> bool:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-fire-clock-%d-%d.cfg" % [OS.get_process_id(), int(evolved)]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var at := Vector3(160, 0, 160)
	arena._time = 42.0
	arena._build.weapons[Build.FIRE] = Build.WEAPON_CAP
	if evolved:
		arena._build.passives[Build.CORE] = Build.PASSIVES[Build.CORE][2]
	var target: Node = arena._spawn(&"troll", at)
	target.max_hp = 10000
	target.hp = 10000
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	arena._explode(arena._shots.back(), at)
	var zone: Node3D = arena._fire_zones[0]
	var after_impact: int = target.hp
	var tick_damage: int = zone.damage
	var duration: int = int(zone.duration)
	var checks := true
	for frame in range(duration * 60 + 1):
		arena._time = 42.0 + frame * STEP
		arena._tick_fire_zones()
		var expected_hp := after_impact - floori(frame / 60.0) * tick_damage
		if target.hp != expected_hp:
			printerr("FAIL: %ds fire at step %d expected hp=%d, got %d" % [duration, frame, expected_hp, target.hp])
			checks = false
			break
	if checks:
		checks = arena._fire_zones.is_empty() and not zone.visible
		if checks:
			print("PASS: %ds fire waits one full second after impact and ends after its last tick." % duration)
		else:
			printerr("FAIL: %ds zone not retired on time" % duration)
	arena.queue_free()
	await process_frame
	return checks
