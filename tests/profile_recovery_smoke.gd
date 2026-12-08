extends SceneTree

const Profile = preload("res://game/profile.gd")
const Meta = preload("res://game/meta_progression.gd")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")
const Lobby = preload("res://game/expedition_menu.tscn")
const Arena = preload("res://game/arena.tscn")

var _directory: DirAccess
var _path: String
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_directory = DirAccess.create_temp("tempest-profile-test")
	_path = _directory.get_current_dir().path_join("profile.cfg")
	_test_legacy_upgrade()
	_test_partial_snapshot()
	_test_malformed_fields()
	_test_daily_extensions()
	await _test_catalog_extensions(false)
	await _test_catalog_extensions(true)
	await _test_restore()
	await _test_refuse_damaged()
	_test_interrupted_write()
	await _test_backup_refresh_failure()
	await _test_lobby_recovery_on_purchase()
	_test_missing_backup_after_migration()
	for msg in _failures:
		printerr("FAIL: ", msg)
	if _failures.is_empty():
		print("PASS: legacy progress, catalog-compatible snapshots, checksum recovery, recovery during settlement, preservation of damaged files, and failed writes.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_legacy_upgrade() -> void:
	var data := ConfigFile.new()
	data.set_value("progress", "stardust", 2300)
	data.set_value("progress", "legacy_note", "保留进度节的扩展字段")
	data.set_value("maps", String(Biomes.WASTES), true)
	data.set_value("characters", "roland", true)
	data.set_value("upgrades", String(Meta.HP), 2)
	data.set_value("hazard_kills", String(Storm.ACID), 77)
	data.set_value("career", "total.kills", 138)
	data.set_value("achievements", "first_blood", 2)
	data.set_value("daily", "2026-11-22", {"won": false, "seconds": 530, "kills": 291})
	data.set_value("unknown_legacy_section", "opaque", "保留字段")
	_check(data.save(_path) == OK, "write a legacy save without the new backup")
	var profile := _load()
	_check(profile.load_error == OK and not profile.recovered_from_backup and not profile.backup_needs_refresh and profile.stardust == 2300, "an old profile still loads normally without a backup warning")
	_check(profile.credit_stardust(25) == OK and FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "first successful write creates an identical backup")
	_check(data.load(_path + Profile.BACKUP_SUFFIX) == OK and data.get_value("unknown_legacy_section", "opaque") == "保留字段", "backup preserves UTF-8 fields not used by this build")
	_check(data.get_value("progress", "legacy_note", "") == "保留进度节的扩展字段", "recognized sections also preserve unread optional fields")


func _test_partial_snapshot() -> void:
	var original := _path
	_path = _directory.get_current_dir().path_join("partial.cfg")
	_check(_load().credit_stardust(42, &"roland") == OK, "write full progress with a character reward")
	var saved := FileAccess.get_file_as_string(_path)
	var cut_at := saved.find("\n[characters]")
	_check(cut_at > 0, "fixture includes trailing sections that can be lost")
	var partial := saved.left(cut_at)
	_write(_path, partial)
	var parsed := ConfigFile.new()
	_check(parsed.load(_path) == OK and parsed.has_section("progress") and not parsed.has_section("characters"), "truncated snapshot is syntactically valid but missing a character")
	var loaded := _load()
	_check(loaded.recovered_from_backup and loaded.stardust == 42 and &"roland" in loaded.unlocked_characters, "checksum catches a valid-looking truncation and restores all fields")
	_write(_path, saved.replace("stardust=42", "stardust=12"))
	_check(parsed.load(_path) == OK and parsed.get_value("progress", "stardust", 0) == 12, "altered value remains valid config")
	loaded = _load()
	_check(loaded.recovered_from_backup and loaded.stardust == 42, "checksum catches altered values without any parser error")
	_write(_path, saved.replace("sha256=", "unknown="))
	_check(_load().recovered_from_backup, "unrecognized checksum format cannot fall back to legacy parsing")
	_write(_path + Profile.BACKUP_SUFFIX, partial)
	loaded = _load()
	_check(loaded.load_error == ERR_FILE_CORRUPT and loaded.credit_stardust(1) == ERR_FILE_CORRUPT, "two invalid checksums block all writes")
	_check(FileAccess.get_file_as_string(_path + Profile.BACKUP_SUFFIX) == partial, "invalid backup is not overwritten")
	_path = original


func _test_malformed_fields() -> void:
	var original := _path
	_path = _directory.get_current_dir().path_join("schema.cfg")
	var healthy := _load()
	_check(healthy.settle_run(73, 101, false, false, false, false, 0, {}, {"total.kills": 11.0}, "2026-11-22", 11) == OK, "write a baseline with career and a daily record")
	var backup := _path + Profile.BACKUP_SUFFIX
	var cases := [
		["progress", "stardust", "73", true],
		["career", "total.kills", [11], false],
		["career", "total.combat_seconds", {"seconds": 101}, true],
		["career", "total.mob.demon_ember", "one", true],
		["career", "max.gold", "wrong type", false],
		["career", "seen.boss.gargoyle_lord", {"count": 1}, true],
		["career", "seen.evolution.arcane", "yes", true],
		["career", "seen.map.woods", [], false],
		["career", "seen.hero.maud", true, false],
		["daily", "2026-11-22", "not a record", true],
		["daily", "2026-11-22", {"won": false, "seconds": 101}, true],
		["daily", "2026-11-22", {"won": false, "seconds": 101, "kills": 11, "elapsed_cs": 10200}, true],
		["daily", "2026-02-29", {"won": false, "seconds": 101, "kills": 11}, true],
		["upgrades", "hp", {"level": 2}, false],
		["maps", String(Biomes.FROST), "false", true],
		["achievements", "first_blood", 1.5, false],
		["achievements", "first_blood", 3, true],
	]
	for entry in cases:
		var data := ConfigFile.new()
		_check(data.load(backup) == OK, "load the clean fixture backup")
		data.set_value(entry[0], entry[1], entry[2])
		var body := data.encode_to_text()
		var file := Profile.SHA256_HEADER + body.sha256_text() + "\n" + body if entry[3] else body
		_write(_path, file)
		var restored := _load()
		_check(restored.recovered_from_backup and restored.stardust == 73 and restored.daily_results.get("2026-11-22", {}) == {"won": false, "seconds": 101, "kills": 11}, "bad %s/%s falls back despite valid text" % [entry[0], entry[1]])
		_check(FileAccess.get_file_as_string(_path) == file, "loading does not rewrite malformed progress")
	var bad := "[daily]\n2026-11-22=\"not a record\"\n"
	_write(_path, bad)
	_write(backup, bad)
	var rejected := _load()
	_check(rejected.load_error == ERR_FILE_CORRUPT and rejected.credit_stardust(1) == ERR_FILE_CORRUPT, "two invalid schemas reject the transaction")
	_check(FileAccess.get_file_as_string(_path) == bad and FileAccess.get_file_as_string(backup) == bad, "both malformed files are preserved")
	_path = original


func _test_daily_extensions() -> void:
	var original := _path
	_path = _directory.get_current_dir().path_join("daily-extensions.cfg")
	const DAY := "2024-02-29"
	var data := ConfigFile.new()
	data.set_value("progress", "stardust", 73)
	data.set_value("daily", "format_revision", 2)
	data.set_value("daily", "presentation", {"note": "扩展数据", "labels": ["测试"]})
	data.set_value("daily", DAY, {"won": false, "seconds": 42, "kills": 2, "route": "保留"})
	var body := data.encode_to_text()
	_write(_path, Profile.SHA256_HEADER + body.sha256_text() + "\n" + body)
	var snapshot := FileAccess.get_file_as_bytes(_path)
	var profile := _load()
	_check(profile.load_error == OK and profile.stardust == 73 and not profile.recovered_from_backup, "a checked daily snapshot accepts unread extensions")
	_check(profile.daily_results.keys() == [DAY], "daily results expose only actual dated records")
	_check(profile.settle_run(20, 43, false, false, false, false, 0, {}, {}, "2026-02-29", 3) == ERR_INVALID_PARAMETER, "an impossible date cannot receive rewards or write progress")
	_check(FileAccess.get_file_as_bytes(_path) == snapshot and not FileAccess.file_exists(_path + Profile.BACKUP_SUFFIX), "rejected dates do not touch either snapshot")
	_check(profile.settle_run(20, 43, false, false, false, false, 0, {}, {}, DAY, 3, false, 4325) == OK, "a valid leap day can update the result")
	var reloaded := _load()
	_check(reloaded.load_error == OK and reloaded.stardust == 93 and reloaded.daily_results.get(DAY) == {"won": false, "seconds": 43, "kills": 3, "elapsed_cs": 4325, "route": "保留"}, "the daily best retains unread fields and reloads its actual centiseconds")
	var backup := ConfigFile.new()
	_check(backup.load(_path + Profile.BACKUP_SUFFIX) == OK, "updated daily snapshot has a readable backup")
	_check(backup.get_value("daily", "format_revision", 0) == 2 and backup.get_value("daily", "presentation", {}) == {"note": "扩展数据", "labels": ["测试"]}, "unread daily extensions survive a real update")
	_check(FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "both snapshots keep the new result and extensions")
	_path = original


func _test_catalog_extensions(typed_extras: bool) -> void:
	var original := _path
	_path = _directory.get_current_dir().path_join("catalog-%s.cfg" % str(typed_extras))
	var data := ConfigFile.new()
	data.set_value("progress", "stardust", 500)
	data.set_value("achievements", "first_blood", 1)
	data.set_value("achievements", "novice", 0)
	data.set_value("achievements", "future_reward", 1)
	data.set_value("career", "seen.boss.gargoyle_lord", 1)
	data.set_value("hazard_kills", String(Storm.ACID), 100)
	for n in range(8):
		data.set_value("career", "seen.boss.future_%d" % n, 1)
		data.set_value("career", "seen.evolution.future_%d" % n, 1)
		data.set_value("hazard_kills", "future_%d" % n, 100)
	var extras := {
		"achievements": {"reward_metadata": {"season": 2}},
		"upgrades": {"future_trait": {"rank": 1}},
		"characters": {"future_hero": ["locked"]},
		"maps": {"future_map": "locked"},
		"hazard_kills": {"future_snapshot": {"count": 100}},
		"career": {
			"total.future_expedition": {"runs": [4, 15]},
			"max.future_rift": {"biome": "new"},
			"total.mob.future_beast": [12, 18],
			"seen.boss.future_catalog": {"season": 2, "wins": [4, 15]},
			"seen.evolution.future_sigil": {"rank": 3},
			"seen.map.future_gate": "open",
			"seen.hero.future_scout": ["recorded"],
		},
	}
	if typed_extras:
		for section in extras:
			for key in extras[section]:
				data.set_value(section, key, extras[section][key])
	var body := data.encode_to_text()
	_write(_path, Profile.SHA256_HEADER + body.sha256_text() + "\n" + body)
	var profile := _load()
	_check(profile.load_error == OK and profile.stardust == 500 and not profile.recovered_from_backup, "valid forward-compatible fields do not cause recovery")
	_check(profile.achievement_progress("collection.bosses") == 1 and profile.achievement_progress("collection.hazards") == 1 and profile.achievement_progress("collection.evolutions") == 0, "future catalog IDs do not inflate this version's codices")
	_check(profile.achievement_progress("collection.completion") == 1 and profile.achievement_states.size() == 1, "only known unlocked achievements count toward completion")
	var lobby := Lobby.instantiate()
	lobby.profile_path = _path
	root.add_child(lobby)
	lobby._open_achievements()
	_check(lobby._achievements._heading.text.contains("1/120") and lobby._achievements._claim.text.ends_with("×1"), "the lobby shows only the known progress and available reward")
	_check(profile.claim_achievements() == 10 and profile.stardust == 510, "claiming rewards ignores future achievement IDs")
	_check(not profile.achievement_states.has("all_bosses") and not profile.achievement_states.has("all_hazards") and not profile.achievement_states.has("all_evolution"), "unknown entries cannot unlock catalog completion rewards during save")
	var saved := ConfigFile.new()
	_check(saved.load(_path + Profile.BACKUP_SUFFIX) == OK and saved.get_value("achievements", "future_reward", 0) == 1 and saved.get_value("career", "seen.boss.future_0", 0) == 1, "unknown entries survive both transactions and backup")
	_check(FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "forward-compatible entries are in both confirmed snapshots")
	if typed_extras:
		for section in extras:
			for key in extras[section]:
				_check(saved.has_section_key(section, key) and saved.get_value(section, key) == extras[section][key], "an unread typed value survives in " + section)
		_check(profile.settle_run(5, 60, false, false, true, false, 0, {}, {"seen.boss.gargoyle_lord": 1, "seen.map.woods": 1, "seen.hero.maud": 1}) == OK, "settlement may update current records alongside unread collection data")
		var after_settlement := _load()
		_check(after_settlement.stardust == 515 and after_settlement.achievement_progress("collection.won_maps") == 1
			and after_settlement.achievement_progress("collection.won_heroes") == 1, "only eligible current records contribute to collection counts after a real reload")
		_check(saved.load(_path) == OK
			and FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "settlement produces matching snapshots")
		for key in extras["career"]:
			_check(saved.get_value("career", key, null) == extras["career"][key], "settlement preserves original extension " + key)
	lobby.queue_free()
	await process_frame
	_path = original


func _test_restore() -> void:
	var backup := _path + Profile.BACKUP_SUFFIX
	DirAccess.remove_absolute(_path)
	var profile := _load()
	_check(profile.recovered_from_backup and profile.stardust == 2325, "missing main loads the last known save")
	_write(_path, "[unrelated]\nnote=\"placeholder\"\n")
	var damaged := FileAccess.get_file_as_bytes(_path)
	_write(_path + ".tmp", "[progress]\nstardust=1\n")
	var lobby := Lobby.instantiate()
	lobby.profile_path = _path
	root.add_child(lobby)
	_check(lobby._hint.text.contains("已从备用存档恢复") and lobby._wallet.text.contains("2325"), "a fresh lobby displays recovery without reset")
	await _capture()
	lobby.queue_free()
	await process_frame
	var arena := Arena.instantiate()
	arena.profile_path = _path
	root.add_child(arena)
	arena.set_physics_process(false)
	profile = arena._profile
	_check(profile.recovered_from_backup and profile.upgrades[Meta.HP] == 2 and profile.hazard_kills[Storm.ACID] == 77, "arena uses recovered upgrades and disaster counters")
	arena._time = 60.0
	arena._kills = 10
	arena._finish_run()
	profile = _load()
	_check(not profile.recovered_from_backup and profile.stardust == 2331 and profile.unlocked_maps.has(Biomes.WASTES) and &"roland" in profile.unlocked_characters, "real settlement rebuilds the main file and keeps unlocks")
	_check(profile.achievement_states.get("first_blood") == 2 and int(profile.daily_results.get("2026-11-22", {}).get("seconds", 0)) == 530, "recovery keeps claim state and daily record")
	_check(FileAccess.get_file_as_bytes(_path + Profile.DAMAGED_SUFFIX) == damaged, "damaged main is preserved untouched")
	_check(FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(backup) and not FileAccess.file_exists(_path + ".tmp"), "stale staging data is not mistaken for a save")
	arena.queue_free()
	paused = false
	await process_frame


func _test_refuse_damaged() -> void:
	var original := _path
	_path = _directory.get_current_dir().path_join("unreadable.cfg")
	_write(_path, "")
	_write(_path + Profile.BACKUP_SUFFIX, "[unrelated]\nother=true\n")
	var profile := _load()
	_check(profile.load_error == ERR_FILE_CORRUPT and not profile.recovered_from_backup, "empty and unrelated files are not accepted as a new profile")
	_check(profile.credit_stardust(50) == ERR_FILE_CORRUPT and FileAccess.get_file_as_string(_path).is_empty(), "transactions do not replace unreadable save files")
	var lobby := Lobby.instantiate()
	lobby.profile_path = _path
	root.add_child(lobby)
	lobby._select(0)
	lobby._open_daily()
	_check(not lobby._changing_scene and not lobby._daily.visible and lobby._hint.text.contains("均不可读"), "lobby blocks new progress instead of silently playing on a blank profile")
	lobby.queue_free()
	await process_frame
	_path = original


func _test_interrupted_write() -> void:
	var original := FileAccess.get_file_as_bytes(_path)
	var backup := _path + Profile.BACKUP_SUFFIX
	var profile := _load()
	_check(DirAccess.make_dir_absolute(_path + ".tmp") == OK, "create a deterministic write obstruction")
	_check(profile.credit_stardust(300) != OK and profile.stardust == 2331, "a failed commit leaves visible progress intact")
	_check(FileAccess.get_file_as_bytes(_path) == original and FileAccess.get_file_as_bytes(backup) == original, "failed write alters neither confirmed snapshot")
	DirAccess.remove_absolute(_path + ".tmp")


func _test_backup_refresh_failure() -> void:
	var backup := _path + Profile.BACKUP_SUFFIX
	var retained := FileAccess.get_file_as_bytes(backup)
	var profile := _load()
	_check(DirAccess.make_dir_absolute(backup + ".tmp") == OK, "obstruct backup refresh only")
	_check(profile.credit_stardust(5) == OK and _load().stardust == 2336, "confirmed main write is not rolled back by a backup write error")
	_check(FileAccess.get_file_as_bytes(backup) == retained, "the earlier known backup survives a failed refresh")
	_check(profile.get("backup_needs_refresh") == true and _load().get("backup_needs_refresh") == true, "a stale backup stays detectable after reopening the profile")
	var arena := Arena.instantiate()
	arena.profile_path = _path
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = 60.0
	arena._finish_run()
	_check(arena._journal.committed and _load().stardust == 2341, "real settlement awards dust once even when only its backup cannot write")
	_check(arena._hud._result_award.text.contains("获得 5") and arena._hud._result_award.text.contains("备用存档未更新"), "the result distinguishes a successful main save from its stale backup")
	arena.free()
	paused = false
	var lobby := Lobby.instantiate()
	lobby.profile_path = _path
	root.add_child(lobby)
	var warning := lobby.get("_backup_warning") as Label
	_check(warning != null and warning.visible and warning.text.contains("备用存档未更新"), "the lobby still warns after reopening a healthy main with an old backup")
	if warning != null:
		_check(warning.position.y + warning.get_minimum_size().y <= 20.0, "the backup warning fits above the lobby title")
	DirAccess.remove_absolute(backup + ".tmp")
	lobby._title_seconds = 299.0
	lobby._process(1.0)
	var reloaded := _load()
	_check(lobby._title_recorded and reloaded.achievement_states.get("idle_title", 0) == 1 and reloaded.stardust == 2341, "earning the title achievement does not change the balance")
	_check(FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(backup), "earning the title achievement refreshes both files")
	_check(not reloaded.backup_needs_refresh and (warning == null or not warning.visible), "a refreshed backup clears the persistent warning")
	lobby.free()
	await process_frame


func _test_lobby_recovery_on_purchase() -> void:
	var path := _directory.get_current_dir().path_join("lobby-rebuild.cfg")
	var save := Profile.new()
	save.load_from(path)
	_check(save.credit_stardust(1000) == OK, "create an isolated progress snapshot for the lobby purchase")
	var damaged := "[progress]\nstardust=\"broken\"\n"
	_write(path, damaged)
	var lobby := Lobby.instantiate()
	lobby.profile_path = path
	root.add_child(lobby)
	_check(lobby._hint.text.contains("已从备用存档恢复"), "the lobby tells the player it loaded the buyer's backup")
	lobby._open_meta()
	var price := Meta.cost(Meta.HP, 0)
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "obstruct the first rebuild attempt")
	lobby._meta_menu.handle_key(KEY_1)
	_check(lobby._hint.text.contains("已从备用存档恢复") and lobby._profile.stardust == 1000, "a refused rebuild keeps the recovery notice and does not charge for growth")
	DirAccess.remove_absolute(path + ".tmp")
	lobby._meta_menu.handle_key(KEY_1)
	lobby._close_meta()
	save.load_from(path)
	_check(save.upgrades[Meta.HP] == 1 and save.stardust == 1000 - price and not save.recovered_from_backup, "the successful purchase rebuilds the primary and charges once")
	_check(FileAccess.get_file_as_string(path + Profile.DAMAGED_SUFFIX) == damaged and FileAccess.get_file_as_bytes(path) == FileAccess.get_file_as_bytes(path + Profile.BACKUP_SUFFIX), "the original is kept and the purchased rank is present in both snapshots")
	_check(not lobby._hint.text.contains("已从备用存档恢复") and not lobby._backup_warning.visible, "closing the purchase panel no longer shows a stale recovery warning")
	lobby.free()
	await process_frame


func _test_missing_backup_after_migration() -> void:
	var migrated := _directory.get_current_dir().path_join("missing-backup.cfg")
	var profile := Profile.new()
	profile.load_from(migrated)
	_check(not profile.backup_needs_refresh, "a new unplayed profile has nothing to back up")
	_check(profile.credit_stardust(42) == OK, "create a primary and backup with checksums")
	_check(DirAccess.remove_absolute(migrated + Profile.BACKUP_SUFFIX) == OK, "remove only the test backup")
	profile.load_from(migrated)
	_check(profile.load_error == OK and profile.backup_needs_refresh and profile.stardust == 42, "a checksummed primary with a missing backup is still playable, with a warning")


func _load() -> Profile:
	var profile := Profile.new()
	profile.load_from(_path)
	return profile


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "saved recovery lobby preview")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
