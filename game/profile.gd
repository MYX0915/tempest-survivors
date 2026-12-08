extends RefCounted

const Achievements = preload("res://game/achievements.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Meta = preload("res://game/meta_progression.gd")
const Characters = preload("res://game/characters.gd")
const Biomes = preload("res://game/biomes.gd")

const DEFAULT_PATH := "user://profile.cfg"
const SECTION := "progress"
const STARDUST := "stardust"
const BACKUP_SUFFIX := ".bak"
const DAMAGED_SUFFIX := ".damaged"
const CHECKSUM_PREFIX := "; tempest-profile-"
const SHA256_HEADER := CHECKSUM_PREFIX + "sha256="
const PROFILE_SECTIONS := [SECTION, "career", "achievements", "daily", "upgrades", "hazard_kills", "characters", "maps"]
const PROGRESS_COUNTS := [STARDUST, "lifetime_stardust", "wastes_kills", "revivals", "best_rush_seconds", "best_abyss_seconds", "best_standard_seconds"]
const PROGRESS_FLAGS := ["true_ending", "gareth_armor"]
# Current journal fields that are not referenced directly by an achievement.
const CAREER_EXTRA_COUNTS := [
	"total.combat_seconds", "total.damage_hits", "total.guide_charges", "total.guides",
	"total.mob.demon_ember", "total.mob.snow_mirage", "total.mob.plague_rat", "total.mob.wrath_element",
]
static var _career_count_keys: Dictionary[String, bool] = {}

class DeferredRewards:
	var boss_dust := 0
	var revivals := 0
	var characters: Array[StringName] = []

	func clear() -> void:
		boss_dust = 0
		revivals = 0
		characters.clear()

var stardust := 0
var upgrades: Dictionary = {}
var hazard_kills: Dictionary = {}
var career: Dictionary = {}
var achievement_states: Dictionary = {}
var unlocked_skins: Array[StringName] = []
var daily_results: Dictionary = {}
var lifetime_stardust := 0
var wastes_kills := 0
var revivals := 0
var unlocked_maps: Array[StringName] = [Biomes.WOODS]
var unlocked_characters: Array[StringName] = [&"maud"]
var true_ending := false
var gareth_armor := false
var recovered_from_backup := false
var backup_needs_refresh := false
var load_error: Error = OK
var _path: String


func load_from(path: String = DEFAULT_PATH) -> void:
	_path = path
	backup_needs_refresh = false
	stardust = 0
	upgrades.clear()
	hazard_kills.clear()
	career.clear()
	achievement_states.clear()
	unlocked_skins.clear()
	daily_results.clear()
	lifetime_stardust = 0
	wastes_kills = 0
	revivals = 0
	true_ending = false
	gareth_armor = false
	unlocked_maps.assign([Biomes.WOODS])
	unlocked_characters.assign([&"maud"])
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result == OK:
		_read(data)
		backup_needs_refresh = not recovered_from_backup and _backup_is_stale()
	elif result != ERR_FILE_NOT_FOUND:
		push_warning("Cannot load profile: %s" % error_string(result))


func credit_stardust(amount: int, character_reward: StringName = &"") -> Error:
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	_add_stardust(data, amount)
	if character_reward in Characters.ORDER:
		_grant(data, character_reward)
	return _save(data)


func settle_run(amount: int, seconds: int, abyss: bool, final_cleared: bool, won := false, clean_healing := false, new_wastes_kills := 0, new_hazard_kills: Dictionary = {}, journal: Dictionary = {}, daily_day := "", kills := 0, rush := false, daily_centiseconds := -1, deferred: DeferredRewards = null) -> Error:
	if not daily_day.is_empty() and not Daily.is_valid_day(daily_day):
		return ERR_INVALID_PARAMETER
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	_add_stardust(data, amount)
	# The settlement amount already includes unpaid boss dust.
	_apply_deferred_unlocks(data, deferred)
	_add_wastes_kills(data, new_wastes_kills)
	_add_hazard_kills(data, new_hazard_kills)
	if won and clean_healing:
		_grant(data, Characters.VEYL)
	if daily_day.is_empty():
		var key := "best_rush_seconds" if rush else ("best_abyss_seconds" if abyss else "best_standard_seconds")
		data.set_value(SECTION, key, maxi(seconds, int(data.get_value(SECTION, key, 0))))
	_merge_journal(data, journal)
	if daily_day != "":
		_record_daily(data, daily_day, won, seconds, kills, daily_centiseconds)
	if final_cleared:
		data.set_value(SECTION, "true_ending", true)
		data.set_value(SECTION, "gareth_armor", true)
	return _save(data)


func _record_daily(data: ConfigFile, day: String, won: bool, seconds: int, kills: int, elapsed_cs: int) -> void:
	var candidate := {"won": won, "seconds": seconds, "kills": kills}
	if elapsed_cs >= seconds * 100 and elapsed_cs < (seconds + 1) * 100:
		candidate["elapsed_cs"] = elapsed_cs
	var previous: Dictionary = data.get_value("daily", day, {})
	if not Daily.better(candidate, previous):
		return
	# Keep unrelated fields from the existing record, but never retain stale timing precision.
	previous.merge(candidate, true)
	if not candidate.has("elapsed_cs"):
		previous.erase("elapsed_cs")
	data.set_value("daily", day, previous)


func unlock_character(id: StringName) -> Error:
	if id not in Characters.ORDER:
		return ERR_INVALID_PARAMETER
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	_grant(data, id)
	return _save(data)


func buy_upgrade(id: StringName) -> Error:
	if not Meta.TRACKS.has(id):
		return ERR_INVALID_PARAMETER
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	var key := String(id)
	var rank := clampi(int(data.get_value("upgrades", key, 0)), 0, Meta.max_rank(id))
	var price := Meta.cost(id, rank)
	var balance := maxi(0, int(data.get_value(SECTION, STARDUST, 0)))
	if price == 0 or balance < price:
		_read(data)
		return ERR_UNAVAILABLE
	if not data.has_section_key(SECTION, "lifetime_stardust"):
		data.set_value(SECTION, "lifetime_stardust", balance)
	data.set_value(SECTION, STARDUST, balance - price)
	data.set_value("upgrades", key, rank + 1)
	return _save(data)


func record_wastes_kills(amount: int, new_hazard_kills: Dictionary = {}, journal: Dictionary = {}, deferred: DeferredRewards = null) -> Error:
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	if deferred != null and deferred.boss_dust > 0:
		_add_stardust(data, deferred.boss_dust)
	_apply_deferred_unlocks(data, deferred)
	_add_wastes_kills(data, amount)
	_add_hazard_kills(data, new_hazard_kills)
	_merge_journal(data, journal)
	return _save(data)


func claim_achievements() -> int:
	var data := ConfigFile.new()
	if _load_data(data) != OK:
		return -1
	var dust := 0
	for page in Achievements.pages():
		for entry in page:
			var id := String(entry[0])
			if int(data.get_value("achievements", id, 0)) == 1:
				dust += int(entry[3])
				data.set_value("achievements", id, 2)
	if dust == 0:
		_read(data)
		return 0
	_add_stardust(data, dust)
	return dust if _save(data) == OK else -1


func valid_skin(hero: StringName, skin: StringName) -> bool:
	return skin in unlocked_skins and Characters.SKINS[skin][0] == hero


func achievement_progress(key: String) -> int:
	var collections := {"characters": unlocked_characters.size(), "maps": unlocked_maps.size(), "skins": unlocked_skins.size()}
	for id: StringName in Meta.TRACKS:
		collections["max_tracks"] = int(collections.get("max_tracks", 0)) + int(upgrades.get(id, 0) >= Meta.max_rank(id))
	collections["completion"] = achievement_states.size() - int(achievement_states.has(String(Achievements.COMPLETION)))
	return _achievement_value(key, career, hazard_kills, collections)


func _merge_journal(data: ConfigFile, journal: Dictionary) -> void:
	for key: String in journal:
		var previous := float(data.get_value("career", key, 0.0))
		var value := float(journal[key])
		data.set_value("career", key, previous + value if key.begins_with("total.") else maxf(previous, value))


func _achievement_value(key: String, stats: Dictionary, hazards: Dictionary, collections: Dictionary) -> int:
	match key:
		"collection.bosses": return _roster_count(stats, "seen.boss.", Achievements.BOSS_NAMES.keys())
		"collection.won_maps": return _roster_count(stats, "seen.map.", Biomes.ORDER)
		"collection.won_heroes": return _roster_count(stats, "seen.hero.", Characters.ORDER)
		"collection.evolutions": return _roster_count(stats, "seen.evolution.", Achievements.BUILD.WEAPONS.keys())
		"collection.hazards":
			var count := 0
			for kind: StringName in Meta.CODEX:
				count += int(hazards.get(String(kind), 0) >= Meta.KILL_GOAL)
			return count
	if key.begins_with("collection."):
		return int(collections.get(key.trim_prefix("collection."), 0))
	if key.begins_with("hazard."):
		return int(hazards.get(StringName(key.trim_prefix("hazard.")), 0))
	return int(floorf(float(stats.get(key, 0.0)) + 0.00001))


func _roster_count(stats: Dictionary, prefix: String, ids: Array) -> int:
	var count := 0
	for id: StringName in ids:
		count += int(stats.get(prefix + String(id), 0) > 0)
	return count


func _evaluate_achievements(data: ConfigFile) -> void:
	var stats := _section(data, "career")
	var hazards := _section(data, "hazard_kills")
	var collections := {"characters": 1, "maps": 1, "max_tracks": 0}
	for id in Characters.ORDER:
		if id != Characters.MAUD and data.get_value("characters", String(id), false):
			collections["characters"] += 1
	for map in Biomes.ORDER:
		if map != Biomes.WOODS and data.get_value("maps", String(map), false):
			collections["maps"] += 1
	for id: StringName in Meta.TRACKS:
		if int(data.get_value("upgrades", String(id), 0)) >= Meta.max_rank(id):
			collections["max_tracks"] += 1
	var before_final := 0
	var total_before_final := 0
	for page in Achievements.pages():
		for entry in page:
			var id := String(entry[0])
			if entry[0] == Achievements.COMPLETION:
				continue
			total_before_final += 1
			if id == "skin_set":
				continue
			if int(data.get_value("achievements", id, 0)) == 0 and _achievement_value(entry[4], stats, hazards, collections) >= int(entry[5]):
				data.set_value("achievements", id, 1)
			before_final += int(data.get_value("achievements", id, 0) > 0)
	if _owned_skins(data).size() >= 5 and int(data.get_value("achievements", "skin_set", 0)) == 0:
		data.set_value("achievements", "skin_set", 1)
	before_final += int(data.get_value("achievements", "skin_set", 0) > 0)
	var final_id := String(Achievements.COMPLETION)
	if before_final == total_before_final and int(data.get_value("achievements", final_id, 0)) == 0:
		data.set_value("achievements", final_id, 1)


func _owned_skins(data: ConfigFile) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in Characters.SKINS:
		var source: StringName = Characters.SKINS[id][3]
		if source == &"" and data.get_value(SECTION, "gareth_armor", false):
			result.append(id)
		elif source != &"" and int(data.get_value("achievements", String(source), 0)) > 0:
			result.append(id)
	return result


func _section(data: ConfigFile, section: String) -> Dictionary:
	var result := {}
	if data.has_section(section):
		for key in data.get_section_keys(section):
			result[key] = data.get_value(section, key)
	return result


func _add_hazard_kills(data: ConfigFile, counts: Dictionary) -> void:
	for kind: StringName in Meta.CODEX:
		var amount := maxi(0, int(counts.get(kind, 0)))
		if amount > 0:
			var key := String(kind)
			data.set_value("hazard_kills", key, maxi(0, int(data.get_value("hazard_kills", key, 0))) + amount)


func _add_wastes_kills(data: ConfigFile, amount: int) -> void:
	var total := maxi(0, int(data.get_value(SECTION, "wastes_kills", 0))) + maxi(0, amount)
	data.set_value(SECTION, "wastes_kills", total)
	if total >= 5000:
		_grant(data, Characters.KANE)


func record_revival() -> Error:
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	_add_revivals(data, 1)
	return _save(data)


func _apply_deferred_unlocks(data: ConfigFile, deferred: DeferredRewards) -> void:
	if deferred == null:
		return
	if deferred.revivals > 0:
		_add_revivals(data, deferred.revivals)
	for id in deferred.characters:
		if id in Characters.ORDER:
			_grant(data, id)


func _add_revivals(data: ConfigFile, amount: int) -> void:
	var count := maxi(0, int(data.get_value(SECTION, "revivals", 0))) + amount
	data.set_value(SECTION, "revivals", count)
	if count >= 5:
		_grant(data, Characters.GARETH)


func _add_stardust(data: ConfigFile, amount: int) -> void:
	var previous := maxi(0, int(data.get_value(SECTION, STARDUST, 0)))
	var earned := maxi(0, int(data.get_value(SECTION, "lifetime_stardust", previous))) + maxi(0, amount)
	data.set_value(SECTION, STARDUST, previous + maxi(0, amount))
	data.set_value(SECTION, "lifetime_stardust", earned)
	if earned >= 5000:
		_grant(data, Characters.NYSSA)


func _grant(data: ConfigFile, id: StringName) -> void:
	data.set_value("characters", String(id), true)


func unlock_map(id: StringName) -> Error:
	if not Biomes.DATA.has(id):
		return ERR_INVALID_PARAMETER
	var data := ConfigFile.new()
	var result := _load_data(data)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		return result
	if id == Biomes.WOODS or data.get_value("maps", id, false):
		_read(data)
		return OK
	var balance := int(data.get_value(SECTION, STARDUST, 0))
	var cost := int(Biomes.DATA[id]["price"])
	if balance < cost:
		return ERR_UNAVAILABLE
	if not data.has_section_key(SECTION, "lifetime_stardust"):
		data.set_value(SECTION, "lifetime_stardust", balance)
	data.set_value(SECTION, STARDUST, balance - cost)
	data.set_value("maps", id, true)
	return _save(data)


func _read(data: ConfigFile) -> void:
	career = _section(data, "career")
	achievement_states.clear()
	for id: String in Achievements.ids():
		var state := int(data.get_value("achievements", id, 0))
		if state > 0:
			achievement_states[id] = state
	unlocked_skins = _owned_skins(data)
	daily_results.clear()
	if data.has_section("daily"):
		for key in data.get_section_keys("daily"):
			if Daily.is_date_key(key):
				daily_results[key] = data.get_value("daily", key)
	stardust = maxi(0, int(data.get_value(SECTION, STARDUST, 0)))
	lifetime_stardust = maxi(0, int(data.get_value(SECTION, "lifetime_stardust", stardust)))
	for id: StringName in Meta.TRACKS:
		upgrades[id] = clampi(int(data.get_value("upgrades", String(id), 0)), 0, Meta.max_rank(id))
	for kind: StringName in Meta.CODEX:
		hazard_kills[kind] = maxi(0, int(data.get_value("hazard_kills", String(kind), 0)))
	wastes_kills = maxi(0, int(data.get_value(SECTION, "wastes_kills", 0)))
	revivals = maxi(0, int(data.get_value(SECTION, "revivals", 0)))
	true_ending = bool(data.get_value(SECTION, "true_ending", false))
	gareth_armor = bool(data.get_value(SECTION, "gareth_armor", false))
	unlocked_characters.assign([&"maud"])
	for id in Characters.ORDER:
		if id != Characters.MAUD and data.get_value("characters", String(id), false) == true:
			unlocked_characters.append(id)
	if lifetime_stardust >= 5000 and Characters.NYSSA not in unlocked_characters:
		unlocked_characters.append(Characters.NYSSA)
	if wastes_kills >= 5000 and Characters.KANE not in unlocked_characters:
		unlocked_characters.append(Characters.KANE)
	if revivals >= 5 and Characters.GARETH not in unlocked_characters:
		unlocked_characters.append(Characters.GARETH)
	unlocked_maps.assign([Biomes.WOODS])
	for id in Biomes.ORDER:
		if id != Biomes.WOODS and data.get_value("maps", id, false):
			unlocked_maps.append(id)


func _load_snapshot(path: String, data: ConfigFile) -> Error:
	data.clear()
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_OPEN
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	if bytes.size() != size:
		return ERR_FILE_CANT_READ
	var body := bytes.get_string_from_utf8()
	if body.to_utf8_buffer() != bytes:
		return ERR_FILE_CORRUPT
	if body.begins_with(CHECKSUM_PREFIX):
		var end := body.find("\n")
		if not body.begins_with(SHA256_HEADER) or end != SHA256_HEADER.length() + 64:
			return ERR_FILE_CORRUPT
		var checksum := body.substr(SHA256_HEADER.length(), 64)
		body = body.substr(end + 1)
		if body.sha256_text() != checksum:
			return ERR_FILE_CORRUPT
	var result := data.parse(body)
	if result != OK:
		return result
	for section in PROFILE_SECTIONS:
		if data.has_section(section) and not data.get_section_keys(section).is_empty():
			return OK if _snapshot_fields_valid(data) else ERR_FILE_CORRUPT
	return ERR_FILE_CORRUPT


func _snapshot_fields_valid(data: ConfigFile) -> bool:
	for key: String in PROGRESS_COUNTS:
		if not _whole_number(data.get_value(SECTION, key, 0)):
			return false
	for key: String in PROGRESS_FLAGS:
		if not data.get_value(SECTION, key, false) is bool:
			return false
	# Validate catalog entries read by this build; leave unknown entries in the snapshot.
	for id: StringName in Meta.TRACKS:
		if not _whole_number(data.get_value("upgrades", String(id), 0)):
			return false
	for id: StringName in Meta.CODEX:
		if not _whole_number(data.get_value("hazard_kills", String(id), 0)):
			return false
	for id: String in Achievements.ids():
		var state: Variant = data.get_value("achievements", id, 0)
		if not _whole_number(state) or state < 0 or state > 2:
			return false
	for id: StringName in Characters.ORDER:
		if not data.get_value("characters", String(id), false) is bool:
			return false
	for id: StringName in Biomes.ORDER:
		if not data.get_value("maps", String(id), false) is bool:
			return false
	if data.has_section("career"):
		var count_keys := _known_career_counts()
		for key in data.get_section_keys("career"):
			if count_keys.has(key) and not _finite_number(data.get_value("career", key)):
				return false
		# Only IDs from current collections are read or written as numeric discovery flags.
		if not (_seen_fields_valid(data, "seen.boss.", Achievements.BOSS_NAMES.keys())
			and _seen_fields_valid(data, "seen.evolution.", Achievements.BUILD.WEAPONS.keys())
			and _seen_fields_valid(data, "seen.map.", Biomes.ORDER)
			and _seen_fields_valid(data, "seen.hero.", Characters.ORDER)):
			return false
	if data.has_section("daily"):
		for key in data.get_section_keys("daily"):
			if Daily.is_date_key(key) and (not Daily.is_valid_day(key) or not _valid_daily_record(data.get_value("daily", key))):
				return false
	return true


static func _known_career_counts() -> Dictionary[String, bool]:
	if _career_count_keys.is_empty():
		for key: String in CAREER_EXTRA_COUNTS:
			_career_count_keys[key] = true
		for id: StringName in Achievements.BOSS_NAMES:
			_career_count_keys["total.mob." + String(id)] = true
		for page in Achievements.pages():
			for row in page:
				var key: String = row[4]
				if key.begins_with("total.") or key.begins_with("max."):
					_career_count_keys[key] = true
		_career_count_keys.make_read_only()
	return _career_count_keys


func _seen_fields_valid(data: ConfigFile, prefix: String, ids: Array) -> bool:
	for id: StringName in ids:
		if not _finite_number(data.get_value("career", prefix + String(id), 0)):
			return false
	return true


func _valid_daily_record(value: Variant) -> bool:
	if not value is Dictionary or not value.get("won") is bool:
		return false
	for field in ["seconds", "kills"]:
		var count: Variant = value.get(field)
		if not _whole_number(count) or count < 0:
			return false
	if value.has("elapsed_cs"):
		var elapsed: Variant = value["elapsed_cs"]
		if not _whole_number(elapsed) or elapsed < value["seconds"] * 100.0 or elapsed >= (value["seconds"] + 1) * 100.0:
			return false
	return true


func _finite_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


func _whole_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


func _load_data(data: ConfigFile) -> Error:
	recovered_from_backup = false
	load_error = OK
	var primary := _load_snapshot(_path, data)
	if primary == OK:
		return OK
	var backup := _load_snapshot(_path + BACKUP_SUFFIX, data)
	if backup == OK:
		recovered_from_backup = true
		return OK
	data.clear()
	if primary == ERR_FILE_NOT_FOUND and backup == ERR_FILE_NOT_FOUND:
		return ERR_FILE_NOT_FOUND
	load_error = backup if primary == ERR_FILE_NOT_FOUND else primary
	return load_error


func _backup_is_stale() -> bool:
	var primary := FileAccess.open(_path, FileAccess.READ)
	if primary == null or not primary.get_line().begins_with(SHA256_HEADER):
		# A legacy save without a backup is valid until its next write.
		return false
	primary.close()
	var backup := _path + BACKUP_SUFFIX
	return not FileAccess.file_exists(backup) or FileAccess.get_sha256(_path) != FileAccess.get_sha256(backup)


func _save(data: ConfigFile) -> Error:
	if recovered_from_backup and FileAccess.file_exists(_path) and not FileAccess.file_exists(_path + DAMAGED_SUFFIX):
		var archived := DirAccess.copy_absolute(_path, _path + DAMAGED_SUFFIX)
		if archived != OK:
			return archived
	_evaluate_achievements(data)
	var body := data.encode_to_text()
	# The header is a ConfigFile comment, so older builds can still read the snapshot.
	var snapshot := (SHA256_HEADER + body.sha256_text() + "\n" + body).to_utf8_buffer()
	var result := _write_snapshot(snapshot, _path)
	if result != OK:
		return result
	_read(data)
	recovered_from_backup = false
	var backup_error := _write_snapshot(snapshot, _path + BACKUP_SUFFIX)
	backup_needs_refresh = backup_error != OK
	if backup_needs_refresh:
		push_warning("Could not refresh the profile backup: %s" % error_string(backup_error))
	return OK


func _write_snapshot(snapshot: PackedByteArray, path: String) -> Error:
	var temporary := path + ".tmp"
	if DirAccess.dir_exists_absolute(path) or DirAccess.dir_exists_absolute(temporary):
		return ERR_FILE_CANT_WRITE
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_buffer(snapshot)
	file.close()
	if not written or FileAccess.get_file_as_bytes(temporary) != snapshot:
		DirAccess.remove_absolute(temporary)
		return ERR_FILE_CANT_WRITE
	var result := DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result
