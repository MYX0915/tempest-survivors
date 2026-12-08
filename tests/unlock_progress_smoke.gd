extends "res://tools/read_unlock_progress.gd"


func _initialize() -> void:
	var scratch := DirAccess.create_temp("tempest-unlock-audit")
	var path := scratch.get_current_dir().path_join("profile.cfg")
	var valid := _check_new_profile_path(path)
	var fixture := ConfigFile.new()
	fixture.set_value("progress", "stardust", 42)
	fixture.save(path)
	var profile := Profile.new()
	profile.load_from(path)
	var legacy := _snapshot(profile)
	valid = valid and legacy["recorded_combat_seconds"] == null and not legacy["all_unlocked"]
	valid = valid and legacy["game_version"] == ProjectSettings.get_setting("application/config/version")
	valid = valid and legacy["tracks"]["maps"] == _count(1, 4) and legacy["tracks"]["permanent_ranks"] == _count(0, 43)
	valid = valid and legacy["purchase_gap"] == {
		"map_cost": 6500, "permanent_rank_cost": 4700, "total_cost": 11200, "stardust_balance": 42,
		"claimable_stardust": 0, "stardust_to_earn": 11158,
	}
	valid = valid and _check_partial_cost(scratch.get_current_dir().path_join("partial.cfg"))

	_fill_catalog(fixture)
	fixture.set_value("career", "total.combat_seconds", 173225.5)
	fixture.save(path)
	var checksum := FileAccess.get_sha256(path)
	profile.load_from(path)
	var full := _snapshot(profile)
	valid = valid and full["all_unlocked"] and full["recorded_combat_seconds"] == 173225.5
	valid = valid and full["claimed_achievements"] == 1 and full["tracks"]["achievements"] == _count(120, 120)
	valid = valid and full["purchase_gap"]["total_cost"] == 0 and full["purchase_gap"]["stardust_to_earn"] == 0
	valid = valid and full["achievement_categories"]["击杀"] == {"locked": 0, "claimable": 29, "claimed": 1}
	valid = valid and _missing_empty(full["missing"])
	valid = valid and not checksum.is_empty() and FileAccess.get_sha256(path) == checksum and not FileAccess.file_exists(path + ".bak")

	fixture.set_value("hazard_kills", "flood", 99)
	fixture.save(path)
	profile.load_from(path)
	var short := _snapshot(profile)
	valid = valid and not short["all_unlocked"] and short["tracks"]["weather_masteries"] == _count(7, 8)
	valid = valid and short["missing"]["weather_masteries"] == [
		{"id": &"flood", "name": "洪水", "current": 99, "target": 100},
	]
	if valid:
		print("PASS: unlock audit counts progression, outstanding ranks, claimable dust and achievement states without writing.")
		quit()
	else:
		_fail("unexpected legacy, complete or incomplete unlock summary")


func _check_new_profile_path(path: String) -> bool:
	var directory := path.get_base_dir()
	var valid := _is_new_profile_path(path)
	valid = valid and not _is_new_profile_path(directory.path_join("missing/profile.cfg"))
	for suffix: String in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX, ".tmp", Profile.BACKUP_SUFFIX + ".tmp"]:
		var entry := path + suffix
		if DirAccess.make_dir_absolute(entry) != OK:
			return false
		valid = valid and not _is_new_profile_path(path)
		if DirAccess.remove_absolute(entry) != OK:
			return false
	return valid and _is_new_profile_path(path)


func _check_partial_cost(path: String) -> bool:
	var fixture := ConfigFile.new()
	fixture.set_value("progress", "stardust", 100)
	fixture.set_value("maps", "wastes", true)
	fixture.set_value("upgrades", "hp", 2)
	fixture.set_value("achievements", "first_blood", 1)
	fixture.set_value("achievements", "future", 1)
	fixture.set_value("career", "total.mob.skeleton", 4999)
	fixture.set_value("hazard_kills", "flood", 73)
	if fixture.save(path) != OK:
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	var profile := Profile.new()
	profile.load_from(path)
	var report := _snapshot(profile)
	return (report["purchase_gap"] == {
		"map_cost": 5500, "permanent_rank_cost": 4600, "total_cost": 10100, "stardust_balance": 100,
		"claimable_stardust": 10, "stardust_to_earn": 9990,
	} and report["achievement_categories"]["击杀"] == {"locked": 29, "claimable": 1, "claimed": 0}
		and report["achievement_categories"]["隐藏"] == {"locked": 15, "claimable": 0, "claimed": 0}
		and _check_missing_items(report["missing"])
		and bytes == FileAccess.get_file_as_bytes(path) and not FileAccess.file_exists(path + ".bak"))


func _missing_empty(missing: Dictionary) -> bool:
	for value: Variant in missing.values():
		if value is Array and not value.is_empty():
			return false
	return missing["undisclosed_bosses"] == 0 and not missing["true_ending"]


func _check_missing_items(missing: Dictionary) -> bool:
	var skeleton: Array = missing["visible_achievements"].filter(
		func(row: Dictionary) -> bool: return row["id"] == &"skeleton")
	var hp: Array = missing["permanent_ranks"].filter(
		func(row: Dictionary) -> bool: return row["id"] == &"hp")
	var serialized := JSON.stringify(missing)
	return (
		missing["maps"] == [&"frost", &"king"] and missing["bosses"].size() == 6
		and missing["undisclosed_bosses"] == 1 and missing["true_ending"]
		and missing["weapon_evolutions"].size() == 8 and missing["extra_skins"].size() == 6
		and missing["characters"].size() == 6 and missing["weather_masteries"].size() == 8
		and missing["weather_masteries"].back() == {"id": &"flood", "name": "洪水", "current": 73, "target": 100}
		and missing["visible_achievements"].size() == 103
		and skeleton == [{"id": &"skeleton", "title": "骷髅清理工", "category": "击杀", "current": 4999, "target": 5000}]
		and hp == [{"id": &"hp", "name": "生命", "current": 2, "target": 5, "cost": 300}]
		and not serialized.contains("first_blood") and not serialized.contains("future")
		and not serialized.contains("plague_witch") and not serialized.contains("女巫")
		and not serialized.contains("witch_cat") and not serialized.contains("隐藏")
	)


func _fill_catalog(data: ConfigFile) -> void:
	for id in Biomes.ORDER:
		data.set_value("maps", String(id), true)
	for id in Characters.ORDER:
		data.set_value("characters", String(id), true)
	for id: StringName in Meta.TRACKS:
		data.set_value("upgrades", String(id), Meta.max_rank(id))
	for id: StringName in Meta.CODEX:
		data.set_value("hazard_kills", String(id), Meta.KILL_GOAL)
	for id: StringName in Achievements.BOSS_NAMES:
		data.set_value("career", "seen.boss." + String(id), 1)
	for id: StringName in Achievements.BUILD.WEAPONS:
		data.set_value("career", "seen.evolution." + String(id), 1)
	for id in Achievements.ids():
		data.set_value("achievements", id, 1)
	data.set_value("achievements", "first_blood", 2)
	data.set_value("achievements", "future", 2)
	data.set_value("progress", "gareth_armor", true)
	data.set_value("progress", "true_ending", true)
