extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Expedition = preload("res://game/expedition.gd")
const Meta = preload("res://game/meta_progression.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")

var _scratch: DirAccess
var _path := ""
var _settled := false
var _revived := false
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_scratch = DirAccess.create_temp("tempest-close-progress")
	_path = _scratch.get_current_dir().path_join("profile.cfg")
	var seed := _profile()
	_check(seed.credit_stardust(17) == OK, "write a confirmed wallet before the run")
	_check(seed.record_wastes_kills(4999, {Storm.METEOR: 99}, {"total.kills": 4999}) == OK, "start one kill short of both unlocks")
	var args := OS.get_cmdline_user_args()
	var arena: Node
	if "--daily-close" in args:
		var day := "2026-11-21"
		# Use an actual daily route whose fixed map is Wastes.
		for index in range(1, 29):
			day = "2026-11-%02d" % index
			if Daily.map_for(day) == Biomes.WASTES:
				break
		if Expedition.start(self, Biomes.WASTES, false, _path, Characters.MAUD, false, day) != OK:
			printerr("FAIL: could not open the daily fixture")
			quit(1)
			return
		await scene_changed
		arena = current_scene
		_check(arena.biome == Biomes.WASTES and arena._daily_day == day, "the daily close fixture uses the actual dated route")
	else:
		arena = ARENA.instantiate()
		arena.biome = Biomes.WASTES
		arena.profile_path = _path
		arena.run_seed_override = 90221
		root.add_child(arena)
		current_scene = arena
	arena.set_physics_process(false)
	var at := Vector3(12, 0, -9)
	arena._spawn(&"skeleton", at)
	var meteor: Node = arena._add_meteor(at)
	meteor.advance(meteor.started_at + meteor._age + 3.0)
	_check(arena._kills == 1 and arena._pending_hazard_kills.get(Storm.METEOR) == 1, "a real meteor gets the last kill")
	_check(_profile().wastes_kills == 4999, "ordinary kills are still pending before closure")
	var blocked := "--blocked-write" in args
	var before_close := FileAccess.get_file_as_bytes(_path)
	if blocked:
		_check(DirAccess.make_dir_absolute(_path + ".tmp") == OK, "only the staging path is obstructed")
	var downed := "--downed-close" in args or "--revive-close" in args
	_revived = "--revive-close" in args
	_settled = "--settled-close" in args or (downed and not _revived)
	if _settled or _revived:
		arena._time = 61.0
		arena._player.hp = 1
		if _revived:
			arena._apply_field_item(arena.REVIVAL_CROSS)
		arena._hit_player_with_disaster(25, false, Storm.THUNDER)
		if not downed:
			arena._finish_run()
		else:
			_check(arena._player.hp == 0 and not arena._run_finished, "close arrives after lethal damage but before normal resolution")
	paused = "--normal-close" not in args
	var shutdown := root.get_node("DesktopShutdown")
	if blocked:
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await process_frame
		await process_frame
		_check(is_instance_valid(arena) and current_scene == arena and not shutdown._closing, "a blocked close leaves this exact arena available for retry")
		_check(FileAccess.get_file_as_bytes(_path) == before_close, "the failed close leaves the confirmed primary unchanged")
		DirAccess.remove_absolute(_path + ".tmp")
	shutdown.ready_to_quit.connect(_verify_saved_progress, CONNECT_ONE_SHOT)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)


func _verify_saved_progress() -> void:
	var saved := _profile()
	_check(current_scene == null, "the active arena unloads before the final quit")
	_check(saved.wastes_kills == 5000 and Characters.KANE in saved.unlocked_characters, "the final kill is saved once and unlocks Kane")
	var skills := Meta.new()
	skills.configure(saved.upgrades, saved.hazard_kills)
	_check(saved.hazard_kills.get(Storm.METEOR) == 100 and skills.mastered(Storm.METEOR), "the meteor kill is saved once after the successful close")
	_check(int(saved.career.get("total.kills", 0)) == saved.wastes_kills and int(saved.career.get("total.wins", 0)) == 0, "career counts the same kills without granting a win")
	_check(saved.stardust == (22 if _settled else 17) and saved.daily_results.is_empty(), "early closure grants no settlement or daily record")
	_check(saved.revivals == int(_revived), "close resolves a pending revival once before saving")
	var snapshot := ConfigFile.new()
	_check(snapshot.load(_path) == OK and snapshot.has_section_key("progress", "best_standard_seconds") == _settled, "only a settled run is recorded on the standard timer")
	_check(FileAccess.get_file_as_bytes(_path) == FileAccess.get_file_as_bytes(_path + Profile.BACKUP_SUFFIX), "backup matches the confirmed shutdown snapshot")
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: desktop window close preserves pending progress once without manufacturing a settlement.")


func _profile() -> Profile:
	var profile := Profile.new()
	profile.load_from(_path)
	return profile


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
