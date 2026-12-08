extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Profile = preload("res://game/profile.gd")
const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const Characters = preload("res://game/characters.gd")
const Dragon = preload("res://game/bosses/storm_dragon.gd")

var _scratch: DirAccess
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_scratch = DirAccess.create_temp("tempest-save-navigation")
	await _test_navigation(&"map_menu", false)
	await _test_navigation(&"restart", true)
	await _test_navigation(&"map_menu", true)
	await _test_deferred_rewards(false)
	await _test_deferred_rewards(true)
	await _test_deferred_survival_unlock()
	for issue in _failures:
		printerr("FAIL: ", issue)
	if _failures.is_empty():
		print("PASS: failed navigation preserves the run; retry records pending dust, revivals and character unlocks exactly once.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_navigation(action: StringName, finished: bool) -> void:
	var path := _scratch.get_current_dir().path_join("%s-%s.cfg" % [action, finished])
	var profile := Profile.new()
	profile.load_from(path)
	_check(profile.credit_stardust(17) == OK, "seed a disposable confirmed profile")
	if finished:
		_check(profile.record_wastes_kills(0, {}, {"total.combat_seconds": 13.5}) == OK, "seed earlier recorded battle time")
	var arena := Arena.instantiate()
	arena.profile_path = path
	arena.biome = Biomes.WASTES
	root.add_child(arena)
	current_scene = arena
	arena.set_physics_process(false)
	var victim: Node3D = arena._spawn(&"skeleton", Vector3(80, 0, 80))
	var meteor: Node3D = arena._add_meteor(victim.position)
	meteor.advance(meteor.started_at + meteor._age + 3.0)
	_check(arena._kills == 1 and arena._pending_hazard_kills.get(Storm.METEOR) == 1, "fixture records a real kill and mastery progress")
	var snapshot := FileAccess.get_file_as_bytes(path)
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "only the temporary write destination is blocked")
	if finished:
		arena._time = 61.0
		arena._player.hp = 1
		arena._hit_player_with_disaster(25, false, Storm.THUNDER)
		_check(arena._player.hp == 0 and not arena._run_finished, "a real lethal hit is waiting for the next frame's settlement")
	else:
		arena._time = 37.25
		paused = true
	await _tap(arena, action)
	var kept := current_scene == arena
	_check(kept and paused, "the navigation action keeps the same paused arena when writing fails")
	_check(FileAccess.get_file_as_bytes(path) == snapshot, "the failed write preserves the last confirmed snapshot")
	DirAccess.remove_absolute(path + ".tmp")
	if not kept:
		await process_frame
		_dispose_scene()
		return
	_check(not arena._journal.committed and arena._pending_hazard_kills.get(Storm.METEOR) == 1, "unsaved progress remains available for retry")
	_check(arena._hud._result_award.text.contains("存档写入失败") if finished else arena._hud.evolution.text.contains("已保留对局"), "the UI explains that the save did not succeed")
	await _tap(arena, action)
	# The old scene is removed immediately, but the replacement is added later in the loop.
	for _frame in range(8):
		if current_scene != null and current_scene != arena:
			break
		await process_frame
	profile.load_from(path)
	_check(profile.wastes_kills == 1 and profile.hazard_kills.get(Storm.METEOR) == 1 and int(profile.career.get("total.kills", 0)) == 1, "retry saves each kind of progress exactly once")
	var data := ConfigFile.new()
	_check(data.load(path) == OK and data.has_section_key(Profile.SECTION, "best_standard_seconds") == finished, "only a finished run records a settlement")
	_check(profile.stardust == (22 if finished else 17), "settlement retry preserves dust; mid-run navigation creates no dust")
	_check(is_equal_approx(float(profile.career.get("total.combat_seconds", -1.0)), 74.5 if finished else 37.25), "retry adds the battle clock only once, including an unfinished run")
	_check(current_scene != null and current_scene != arena and not paused, "a successful retry now completes navigation")
	_dispose_scene()
	await process_frame


func _test_deferred_rewards(finished: bool) -> void:
	var path := _scratch.get_current_dir().path_join("deferred-%s.cfg" % finished)
	var profile := Profile.new()
	profile.load_from(path)
	_check(profile.credit_stardust(17) == OK, "seed the wallet independently of the fault")
	for _i in range(4):
		_check(profile.record_revival() == OK, "seed four genuine revival records")
	var arena := Arena.instantiate()
	arena.profile_path = path
	root.add_child(arena)
	arena.set_physics_process(false)
	if finished:
		arena._spawn_boss(Vector3(80, 0, 80))
		arena._damage_enemy(arena._boss, 10000)
	var confirmed: int = arena._profile.stardust
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "fail only the next writes")
	var dragon := Dragon.new()
	dragon.setup(arena)
	arena._register_boss(dragon, Vector3(85, 0, 80))
	arena._damage_enemy(dragon, 5000)
	arena._damage_enemy(dragon, 5000)
	arena._player.hp = 0
	arena._has_revival = true
	_check(arena._try_revive() and arena._player.hp == 50, "an obstructed save does not undo the cross's gameplay effect")
	profile.load_from(path)
	_check(profile.stardust == confirmed and profile.revivals == 4, "neither failed immediate transaction is credited early")
	arena._time = 61.0
	if finished:
		arena._finish_run()
		_check(not arena._journal.committed, "a blocked complete settlement keeps deferred rewards")
	DirAccess.remove_absolute(path + ".tmp")
	_check(arena._save_before_leaving(false) and arena._save_before_leaving(false), "retry succeeds and a second leave does not pay again")
	profile.load_from(path)
	_check(profile.stardust == (172 if finished else 117), "only earned unpaid boss dust plus any actual settlement is deposited")
	_check(profile.revivals == 5 and Characters.GARETH in profile.unlocked_characters and Characters.ROLAND in profile.unlocked_characters, "the recovered write preserves both earned character unlocks and exactly one revival")
	_check(int(profile.career.get("total.kills", 0)) == (2 if finished else 1), "recovered rewards and kills are committed as one transaction")
	_check(profile.career.get("total.combat_seconds", -1.0) == 61.0, "repeated leave does not accrue battle time twice")
	paused = false
	arena.free()
	await process_frame


func _test_deferred_survival_unlock() -> void:
	var path := _scratch.get_current_dir().path_join("frost.cfg")
	var arena := Arena.instantiate()
	arena.profile_path = path
	arena.biome = Biomes.FROST
	root.add_child(arena)
	arena.set_physics_process(false)
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "block the first survival unlock write")
	arena._time = arena.DRAGON_ARRIVAL
	arena._tick_boss(0.0)
	_check(arena._dragon_started and Characters.AISHA not in arena._profile.unlocked_characters, "the milestone happens even though it cannot immediately persist")
	DirAccess.remove_absolute(path + ".tmp")
	_check(arena._save_before_leaving(false), "a later successful progress write restores the survival unlock")
	var profile := Profile.new()
	profile.load_from(path)
	_check(Characters.AISHA in profile.unlocked_characters and profile.stardust == 0, "the retry grants Aisha without producing a settlement or any dust")
	arena.free()
	await process_frame


func _tap(arena: Node, action: StringName) -> void:
	arena.set_physics_process(true)
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	if is_instance_valid(arena) and current_scene == arena:
		arena.set_physics_process(false)


func _dispose_scene() -> void:
	if current_scene != null:
		current_scene.free()
		current_scene = null
	paused = false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
