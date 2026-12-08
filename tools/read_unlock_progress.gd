extends SceneTree

const Profile = preload("res://game/profile.gd")
const Achievements = preload("res://game/achievements.gd")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Meta = preload("res://game/meta_progression.gd")
const Storm = preload("res://game/storm.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var expect_new := args.size() == 2 and args[1] == "--expect-new"
	if args.is_empty() or (args.size() != 1 and not expect_new) or not args[0].begins_with("--profile="):
		_fail("expected --profile=/absolute/path/to/profile.cfg [--expect-new]")
		return
	var path := args[0].trim_prefix("--profile=")
	if not path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://"):
		_fail("profile must be an absolute filesystem path")
		return
	if expect_new:
		if DisplayServer.get_name() != "headless" or not _is_new_profile_path(path):
			_fail("new-profile baseline requires headless mode and an existing directory without save artifacts")
			return
		var baseline := _snapshot(Profile.new())
		baseline["snapshot_kind"] = "new_profile"
		print("UNLOCK_PROGRESS ", JSON.stringify(baseline))
		quit()
		return
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + Profile.BACKUP_SUFFIX):
		_fail("profile and backup are missing")
		return
	var profile := Profile.new()
	profile.load_from(path)
	if profile.load_error != OK:
		_fail("profile cannot be read")
		return
	print("UNLOCK_PROGRESS ", JSON.stringify(_snapshot(profile)))
	quit()


func _is_new_profile_path(path: String) -> bool:
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null or path.get_extension() != "cfg":
		return false
	for suffix: String in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX, ".tmp", Profile.BACKUP_SUFFIX + ".tmp"]:
		var entry := path.get_file() + suffix
		if directory.file_exists(entry) or directory.dir_exists(entry) or directory.is_link(entry):
			return false
	return true


func _snapshot(profile: Profile) -> Dictionary:
	var bought := 0
	var ranks := 0
	var rank_cost := 0
	var incomplete_tracks: Array[Dictionary] = []
	for id: StringName in Meta.TRACKS:
		var current := int(profile.upgrades.get(id, 0))
		var cap := Meta.max_rank(id)
		bought += current
		ranks += cap
		var cost := 0
		for rank in range(current, cap):
			cost += Meta.cost(id, rank)
		if current < cap:
			incomplete_tracks.append({"id": id, "name": Meta.TRACKS[id][0], "current": current, "target": cap, "cost": cost})
		rank_cost += cost
	var unmastered: Array[Dictionary] = []
	for id: StringName in Meta.CODEX:
		var kills := int(profile.hazard_kills.get(id, 0))
		if kills < Meta.KILL_GOAL:
			unmastered.append({"id": id, "name": Storm.NAMES[id], "current": kills, "target": Meta.KILL_GOAL})
	var tracks := {
		"maps": _count(profile.unlocked_maps.size(), Biomes.ORDER.size()),
		"permanent_ranks": _count(bought, ranks),
		"characters": _count(profile.unlocked_characters.size(), Characters.ORDER.size()),
		"weather_masteries": _count(Meta.CODEX.size() - unmastered.size(), Meta.CODEX.size()),
		"boss_codex": _count(profile.achievement_progress("collection.bosses"), Achievements.BOSS_NAMES.size()),
		"weapon_evolutions": _count(profile.achievement_progress("collection.evolutions"), Achievements.BUILD.WEAPONS.size()),
		"achievements": _count(profile.achievement_states.size(), Achievements.total()),
		"extra_skins": _count(profile.unlocked_skins.size(), Characters.SKINS.size()),
		"true_ending": _count(int(profile.true_ending), 1),
	}
	var complete := true
	for track: Dictionary in tracks.values():
		complete = complete and track["unlocked"] == track["total"]
	var achievement_report := _achievement_report(profile)
	var missing := _missing_rosters(profile)
	missing["permanent_ranks"] = incomplete_tracks
	missing["weather_masteries"] = unmastered
	missing["visible_achievements"] = achievement_report["locked"]
	return {
		"schema": 1,
		"game_version": String(ProjectSettings.get_setting("application/config/version")),
		"recorded_combat_seconds": profile.career.get("total.combat_seconds"),
		"tracks": tracks,
		"all_unlocked": complete,
		"claimed_achievements": profile.achievement_states.values().count(2),
		"achievement_categories": achievement_report["categories"],
		"missing": missing,
		"purchase_gap": _purchase_gap(profile, rank_cost, achievement_report["claimable_dust"]),
		"recovered_from_backup": profile.recovered_from_backup,
	}


func _missing_rosters(profile: Profile) -> Dictionary:
	var bosses: Array[StringName] = []
	var undisclosed := 0
	for id: StringName in Achievements.BOSS_NAMES:
		if profile.achievement_progress("seen.boss." + String(id)) > 0:
			continue
		if id == &"plague_witch":
			undisclosed += 1
		else:
			bosses.append(id)
	var evolutions: Array[StringName] = []
	for id: StringName in Achievements.BUILD.WEAPONS:
		if profile.achievement_progress("seen.evolution." + String(id)) <= 0:
			evolutions.append(id)
	return {
		"maps": Biomes.ORDER.filter(func(id: StringName) -> bool: return id not in profile.unlocked_maps),
		"characters": Characters.ORDER.filter(func(id: StringName) -> bool: return id not in profile.unlocked_characters),
		"bosses": bosses,
		"undisclosed_bosses": undisclosed,
		"weapon_evolutions": evolutions,
		"extra_skins": Characters.SKINS.keys().filter(func(id: StringName) -> bool: return id not in profile.unlocked_skins),
		"true_ending": not profile.true_ending,
	}


func _achievement_report(profile: Profile) -> Dictionary:
	var categories := {}
	var claimable_dust := 0
	var locked: Array[Dictionary] = []
	var pages := Achievements.pages()
	for i in range(pages.size()):
		var category: String = Achievements.CATEGORIES[i]
		var counts := {"locked": 0, "claimable": 0, "claimed": 0}
		for entry: Array in pages[i]:
			match profile.achievement_states.get(String(entry[0]), 0):
				1:
					counts["claimable"] += 1
					claimable_dust += int(entry[3])
				2:
					counts["claimed"] += 1
				_:
					counts["locked"] += 1
					var id: StringName = entry[0]
					if category != "隐藏" and id != &"boss_plague_witch":
						locked.append({"id": id, "title": entry[1], "category": category,
							"current": profile.achievement_progress(entry[4]), "target": entry[5]})
		categories[category] = counts
	return {"categories": categories, "claimable_dust": claimable_dust, "locked": locked}


func _purchase_gap(profile: Profile, rank_cost: int, claimable_dust: int) -> Dictionary:
	var maps := 0
	for id: StringName in Biomes.ORDER:
		if id not in profile.unlocked_maps:
			maps += int(Biomes.DATA[id]["price"])
	var total := maps + rank_cost
	return {
		"map_cost": maps,
		"permanent_rank_cost": rank_cost,
		"total_cost": total,
		"stardust_balance": profile.stardust,
		"claimable_stardust": claimable_dust,
		"stardust_to_earn": maxi(0, total - profile.stardust - claimable_dust),
	}


func _count(unlocked: int, total: int) -> Dictionary:
	return {"unlocked": unlocked, "total": total}


func _fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(2)
