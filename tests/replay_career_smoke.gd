extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	var scratch := DirAccess.create_temp("tempest-career-replay")
	var output := scratch.get_current_dir()
	var options := {"career-dir": output}
	var valid := _prepare_replay_profile(options, Biomes.WOODS, Characters.MAUD)
	valid = valid and not FileAccess.file_exists(_profile_path)
	var profile := Profile.new()
	profile.load_from(_profile_path)
	valid = valid and profile.credit_stardust(1200) == OK
	var before := FileAccess.get_sha256(_profile_path)
	valid = valid and _prepare_replay_profile(options, Biomes.WASTES, Characters.MAUD)
	valid = valid and _starting_profile.stardust == 200 and _starting_profile.lifetime_stardust == 1200
	valid = valid and Biomes.WASTES in _starting_profile.unlocked_maps and FileAccess.get_sha256(_profile_path) != before
	var bought := FileAccess.get_sha256(_profile_path)
	_remove_replay_profile()
	valid = valid and _prepare_replay_profile(options, Biomes.WASTES, Characters.MAUD)
	valid = valid and FileAccess.get_sha256(_profile_path) == bought and _starting_profile.stardust == 200
	valid = valid and profile.record_wastes_kills(0, {}, {"max.kills": 1}) == OK
	options["career-claim"] = "yes"
	options["career-buy"] = "hp,hp"
	valid = valid and _prepare_replay_profile(options, Biomes.WASTES, Characters.MAUD)
	valid = valid and _starting_profile.stardust == 110 and _starting_profile.lifetime_stardust == 1210
	valid = valid and _starting_profile.upgrades.get(Meta.HP, 0) == 2 and _starting_profile.achievement_states.get("first_blood", 0) == 2
	options.erase("career-buy")
	var claimed := FileAccess.get_sha256(_profile_path)
	valid = valid and _prepare_replay_profile(options, Biomes.WASTES, Characters.MAUD)
	valid = valid and _starting_profile.stardust == 110 and FileAccess.get_sha256(_profile_path) == claimed
	valid = valid and profile.settle_run(0, 1200, false, false) == OK
	valid = valid and profile.settle_run(0, 850, false, false, false, false, 0, {}, {}, "", 0, true) == OK
	options["mode"] = "abyss"
	valid = valid and _prepare_replay_profile(options, Biomes.WASTES, Characters.MAUD)
	valid = valid and _starting_mode_records == {"standard": 1200, "rush": 850}
	valid = valid and _mode_records_after("rush", 800) == {"standard": 1200, "rush": 850}
	valid = valid and _mode_records_after("abyss", 1800) == {"standard": 1200, "rush": 850, "abyss": 1800}
	valid = valid and _check_daily_route(options)
	valid = valid and await _check_mastery_settlement(output.path_join("mastery"))
	if valid:
		print("PASS: career replay verifies mastery last hits, keeps mode records, applies purchases once, and does not charge the daily map.")
	else:
		printerr("FAIL: invalid career replay profile or map purchase")
	quit(0 if valid else 1)


func _check_daily_route(options: Dictionary) -> bool:
	_daily_day = "2026-11-19"
	var valid := not _valid_daily_route(options)
	options.erase("mode")
	valid = valid and _valid_daily_route(options) and Daily.map_for(_daily_day) == Biomes.KING
	var checksum := FileAccess.get_sha256(_profile_path)
	valid = valid and _prepare_replay_profile(options, Biomes.KING, Characters.MAUD)
	valid = valid and not Biomes.KING in _starting_profile.unlocked_maps and FileAccess.get_sha256(_profile_path) == checksum
	_daily_day = "2026-02-29"
	valid = valid and not _valid_daily_route(options)
	_daily_day = "2100-02-29"
	valid = valid and not _valid_daily_route(options)
	_daily_day = "2026-04-31"
	valid = valid and not _valid_daily_route(options)
	_daily_day = "2024-02-29"
	valid = valid and _valid_daily_route(options)
	_daily_day = "2000-02-29"
	return valid and _valid_daily_route(options)


func _check_mastery_settlement(folder: String) -> bool:
	if DirAccess.make_dir_absolute(folder) != OK:
		return false
	var path := folder.path_join("qa-career-profile.cfg")
	var initial := Profile.new()
	initial.load_from(path)
	if initial.record_wastes_kills(0, {Storm.FLOOD: 99}, {"total.hazard": 99}) != OK:
		return false
	_daily_day = ""
	if not _prepare_replay_profile({"career-dir": folder}, Biomes.WOODS, Characters.MAUD):
		return false
	arena = ObservedArena.new()
	arena.trace_mastery = true
	arena.profile_path = path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var enemy: Actor = arena._spawn(&"skeleton", Vector3(4, 0, 4))
	arena._damage_enemy(enemy, 8, true, Storm.FLOOD)
	var valid: bool = arena.mastery_kills.is_empty()
	arena._damage_enemy(enemy, 20, true, Storm.FLOOD)
	arena._damage_enemy(enemy, 20, true, Storm.QUAKE)
	var normal: Actor = arena._spawn(&"skeleton", Vector3(5, 0, 4))
	arena._damage_enemy(normal, 20, false, &"", Build.ARCANE)
	valid = valid and arena.mastery_kills == {Storm.FLOOD: 1}
	arena._build.weapons[Build.ARCANE] = Build.WEAPON_CAP
	arena._build.passives[Build.TOME] = Build.PASSIVES[Build.TOME][2] - 1
	arena._build.choices.assign([Build.TOME])
	arena._choose_upgrade(0)
	valid = valid and arena.observed_evolutions == [Build.ARCANE]
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(path)
	valid = valid and _verify_saved_result(saved)
	valid = valid and saved.achievement_states.get("master_flood", 0) == 1
	valid = valid and saved.achievement_states.get("evo_arcane", 0) == 1
	arena.queue_free()
	await process_frame
	return valid
