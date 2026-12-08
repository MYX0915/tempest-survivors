extends SceneTree

const Profile = preload("res://game/profile.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Biomes = preload("res://game/biomes.gd")

const ARENA := "res://game/arena.tscn"
const PROFILE_NAME := "qa-fresh-onboarding.cfg"
const MAX_RUN_FRAMES := 8800
var _scratch: DirAccess
var _path: String
var _issues: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var directory := ""
	var verify := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--onboarding-dir="):
			directory = arg.trim_prefix("--onboarding-dir=")
		elif arg == "--verify-onboarding":
			verify = true
	if directory == "" and not verify:
		_scratch = DirAccess.create_temp("tempest-fresh-onboarding")
		if _scratch != null:
			directory = _scratch.get_current_dir()
	if not directory.is_absolute_path() or not DirAccess.dir_exists_absolute(directory):
		_check(false, "the test requires a separate absolute QA directory")
		_finish()
		return
	_path = directory.path_join(PROFILE_NAME)
	if verify:
		await _reopen(directory)
	elif not FileAccess.file_exists(_path) and not FileAccess.file_exists(_path + Profile.BACKUP_SUFFIX):
		await _play(directory)
	else:
		_check(false, "refusing to start over an existing onboarding fixture")
	_finish()


func _play(directory: String) -> void:
	var lobby := await _open_lobby()
	if lobby == null:
		return
	_check(lobby._wallet.text == "星辰粉尘 0" and lobby._mode.text.contains("标准"), "the first lobby opens in standard with zero dust")
	_check(lobby._character == &"maud" and lobby._profile.unlocked_characters == [&"maud"] and lobby._profile.unlocked_maps == [Biomes.WOODS], "a new player only starts with Maud and Woods")
	_check(root.gui_get_focus_owner() == lobby._buttons[0], "the first expedition card is focused")
	await _tap(KEY_2)
	_check(current_scene == lobby and lobby._hint.text.contains("粉尘不足") and not FileAccess.file_exists(_path), "a fresh player cannot enter a locked map or spend dust")
	for mode in ["深渊", "极速试炼", "标准"]:
		await _tap(KEY_M)
		_check(lobby._mode.text.contains(mode), "difficulty rotates to " + mode)
	await _tap(KEY_1)
	var standard := await _wait_for_arena()
	if standard == null:
		return
	_check(standard.biome == Biomes.WOODS and standard.character == &"maud" and not standard.abyss and not standard._rush and standard._daily_day == "", "keyboard opens the normal Woods expedition as Maud")
	var first := await _wait_for_defeat(standard, "标准")
	if first.is_empty():
		return
	lobby = await _back_to_lobby()
	if lobby == null:
		return
	_check(lobby._wallet.text == "星辰粉尘 %d" % int(first["dust"]), "standard dust reloads in the lobby")
	await _tap(KEY_D)
	_check(lobby._daily.visible and lobby._daily._body.text.contains("今日暂无纪录"), "the daily preview has no score after the standard run")
	var day: String = lobby._daily_day
	_check(lobby._daily._body.text.contains("种子 %d" % Daily.seed_for(day)), "the preview displays the UTC date's seed")
	await _tap(KEY_ENTER)
	var daily := await _wait_for_arena()
	if daily == null:
		return
	_check(daily._daily_day == day and daily.biome == Daily.map_for(day) and daily._rng.seed == Daily.seed_for(day) and daily.character == &"maud", "confirm opens the dated daily route with the announced map and seed")
	var second := await _wait_for_defeat(daily, "每日")
	if second.is_empty():
		return
	lobby = await _back_to_lobby()
	if lobby == null:
		return
	var expected := {"standard": first, "daily": second, "day": day}
	await _check_save(lobby, expected)
	if _issues.is_empty() and _scratch == null:
		var file := FileAccess.open(directory.path_join("settlements.json"), FileAccess.WRITE)
		_check(file != null and file.store_string(JSON.stringify(expected) + "\n"), "write replay expectations for an independent process")


func _wait_for_defeat(arena: Node, mode: String) -> Dictionary:
	# Remain at spawn and choose the first upgrade when offered; do not alter
	# the clock, player health, enemies, rewards, or save data from the test.
	for _frame in range(MAX_RUN_FRAMES):
		if arena._run_finished:
			break
		if not arena._build.choices.is_empty():
			await _tap(KEY_1)
		await physics_frame
	if not _check(arena._run_finished and arena._player.hp == 0 and not arena._settlement_won, mode + " reaches a regular defeat"):
		return {}
	var seconds: float = arena._time
	var kills: int = arena._kills
	var dust := floori(seconds / 60.0 * 5.0 + kills * 0.1)
	_check(arena._boss_kills == 0 and dust > 0 and arena._journal.committed, mode + " settles an early defeat with dust")
	_check(arena._settlement_reward.get(&"total", -1) == dust and arena._hud._result_title.text.begins_with(mode)
		and arena._hud._result_stats.text.contains("倒下原因") and arena._hud._result_award.text.contains("获得 %d" % dust), mode + " displays the cause and correctly calculated reward")
	var elapsed_cs := floori(seconds * 100.0 + 0.00001)
	var row := {"time": seconds, "seconds": int(seconds), "elapsed_cs": elapsed_cs, "kills": kills, "dust": dust}
	print("ONBOARDING_SETTLED ", mode, " ", JSON.stringify(row))
	return row


func _reopen(directory: String) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("settlements.json")))
	if not _check(data is Dictionary and data.has_all(["standard", "daily", "day"]), "load the completed playthrough's expectations"):
		return
	var lobby := await _open_lobby()
	if lobby != null:
		await _check_save(lobby, data)


func _check_save(lobby: Node, expected: Dictionary) -> void:
	var first: Dictionary = expected["standard"]
	var second: Dictionary = expected["daily"]
	var day: String = expected["day"]
	var dust := int(first["dust"]) + int(second["dust"])
	var profile: Profile = lobby._profile
	_check(lobby._wallet.text == "星辰粉尘 %d" % dust and profile.stardust == dust and profile.lifetime_stardust == dust, "both rewards are present once in the lobby and lifetime balance")
	_check(int(profile.career.get("total.kills", -1)) == int(first["kills"]) + int(second["kills"])
		and is_equal_approx(float(profile.career.get("total.combat_seconds", -1)), float(first["time"]) + float(second["time"])), "both rounds contribute their exact time and kills once")
	var stored := ConfigFile.new()
	_check(stored.load(_path) == OK and stored.get_value("progress", "best_standard_seconds", -1) == int(first["seconds"])
		and not stored.has_section_key("progress", "best_abyss_seconds") and not stored.has_section_key("progress", "best_rush_seconds"), "daily does not overwrite the standard result or create a record for other modes")
	var daily: Dictionary = profile.daily_results.get(day, {})
	var actual := {"won": false, "seconds": int(second["seconds"]), "kills": int(second["kills"]), "elapsed_cs": int(second["elapsed_cs"])}
	_check(profile.daily_results.size() == 1 and daily == actual, "the daily result persists to centiseconds separately")
	_check(not profile.recovered_from_backup and not profile.backup_needs_refresh
		and FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "the primary reloads healthy and matches its backup")
	if day == Daily.today():
		await _tap(KEY_D)
		_check(lobby._daily.visible and lobby._daily._body.text.contains("最佳：存活")
			and lobby._daily._body.text.contains(Daily.format_time(actual["seconds"], actual["elapsed_cs"])), "the daily preview displays the persisted precision")
		await _tap(KEY_ESCAPE)
	print("ONBOARDING_RELOADED dust=%d daily=%s kills=%d" % [dust, day, int(first["kills"]) + int(second["kills"])])


func _open_lobby() -> Node:
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	if not _check(scene != null, "load the configured main menu"):
		return null
	var lobby := scene.instantiate()
	lobby.profile_path = _path
	root.add_child(lobby)
	current_scene = lobby
	await process_frame
	return lobby


func _wait_for_arena() -> Node:
	for _frame in range(8):
		if current_scene != null and current_scene.scene_file_path == ARENA:
			return current_scene
		await process_frame
	_check(false, "the menu did not open the arena")
	return null


func _back_to_lobby() -> Node:
	await _tap(KEY_F10)
	for _frame in range(8):
		if current_scene != null and current_scene.scene_file_path == ProjectSettings.get_setting("application/run/main_scene"):
			return current_scene
		await process_frame
	_check(false, "F10 did not return to the lobby")
	return null


func _tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await physics_frame


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_issues.append(label)
	return condition


func _finish() -> void:
	for issue in _issues:
		printerr("FAIL: ", issue)
	if _issues.is_empty():
		print("PASS: new-profile menu, natural standard and daily defeats, durable and separate rewards.")
	root.get_node("DesktopShutdown").request_close(0 if _issues.is_empty() else 1)
