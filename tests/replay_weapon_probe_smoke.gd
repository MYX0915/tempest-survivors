extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-weapon-probe-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var build: Build = arena._build
	build.weapons[Build.CURSE] = 3
	build.passives[Build.TOME] = 2
	_weapon_probe = "ranks"
	arena._time = 539.99
	_apply_weapon_probe()
	var valid := not _weapon_probe_applied and build.weapons[Build.CURSE] == 3
	arena._time = 540.0
	build.choices.append(Build.ARCANE)
	_apply_weapon_probe()
	valid = valid and not _weapon_probe_applied and build.weapons[Build.ARCANE] == 1
	build.choices.clear()
	_apply_weapon_probe()
	valid = valid and _weapon_probe_applied and build.weapons.size() == 2 and build.weapons.values() == [8, 8]
	_weapon_probe_applied = false
	_weapon_probe = "full"
	_apply_weapon_probe()
	valid = valid and build.weapons.size() == 6 and Build.CURSE in build.weapons and build.weapons.values().all(func(rank: int) -> bool: return rank == 8)
	valid = valid and build.passives.size() == 1 and build.passives[Build.TOME] == 2 and build.level == 1 and build.total_xp == 0
	build.weapons[Build.ARCANE] = 7
	_apply_weapon_probe()
	valid = valid and build.weapons[Build.ARCANE] == 7
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	if valid:
		print("PASS: the timed weapon probe preserves natural play until 9:00, waits for pending cards, and applies once without changing player progression.")
	else:
		printerr("FAIL: unexpected timed weapon probe")
	quit(0 if valid else 1)
