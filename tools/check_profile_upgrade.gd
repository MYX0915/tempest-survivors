extends SceneTree

const Profile = preload("res://game/profile.gd")
const TEST_FILE := "qa-upgrade-probe.cfg"
const TEST_DAY := "2026-01-01"
const OLD_TOTAL := 73
const ADDED := 19


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	var phase := String(options.get("--phase", ""))
	var path := String(options.get("--qa-profile", ""))
	var version := String(ProjectSettings.get_setting("application/config/version"))
	var display := DisplayServer.get_name()
	print("UPGRADE phase=%s version=%s platform=%s display=%s" % [phase, version, OS.get_name(), display])
	if display != "headless":
		_fail("the save probe requires --headless")
		return
	if phase not in ["seed", "upgrade", "verify"] or version != options.get("--expected-version", ""):
		_fail("missing phase or incorrect pack version")
		return
	if not path.is_absolute_path() or path.begins_with("user://") or path.begins_with("res://") or path.get_file() != TEST_FILE:
		_fail("the probe requires a separate absolute test file")
		return
	if phase == "seed" and _already_exists(path):
		_fail("refusing to overwrite an existing test profile")
		return
	var profile := Profile.new()
	profile.load_from(path)
	if phase == "seed":
		if profile.credit_stardust(42, &"roland") != OK or profile.settle_run(31, 245, false, false, false, false, 0, {&"thunder": 17}, {"total.kills": 23}, TEST_DAY, 23) != OK:
			_fail("the older build could not create and settle the test save")
			return
	elif not _matches(profile, OLD_TOTAL if phase == "upgrade" else OLD_TOTAL + ADDED):
		_fail("the current build could not read the expected test progress")
		return
	if phase == "upgrade" and profile.credit_stardust(ADDED) != OK:
		_fail("the current build could not update the test save")
		return
	var expected := OLD_TOTAL if phase == "seed" else OLD_TOTAL + ADDED
	profile.load_from(path)
	var main := FileAccess.get_file_as_bytes(path)
	if not _matches(profile, expected) or main.is_empty() or main != FileAccess.get_file_as_bytes(path + ".bak"):
		_fail("the test profile or its backup did not preserve all expected fields")
		return
	print("UPGRADE_OK phase=%s stardust=%d" % [phase, profile.stardust])
	quit(0)


func _already_exists(path: String) -> bool:
	for suffix in ["", ".bak", ".tmp", ".bak.tmp", ".damaged"]:
		if FileAccess.file_exists(path + suffix) or DirAccess.dir_exists_absolute(path + suffix):
			return true
	return false


func _matches(profile: Profile, expected: int) -> bool:
	return profile.load_error == OK and not profile.recovered_from_backup and profile.stardust == expected \
		and &"roland" in profile.unlocked_characters and int(profile.hazard_kills.get(&"thunder", 0)) == 17 \
		and int(profile.career.get("total.kills", 0)) == 23 \
		and profile.daily_results.get(TEST_DAY) == {"won": false, "seconds": 245, "kills": 23}


func _fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
