extends SceneTree

const ARENA = preload("res://game/arena.tscn")
const LOBBY = preload("res://game/expedition_menu.tscn")
const Profile = preload("res://game/profile.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Characters = preload("res://game/characters.gd")
const Expedition = preload("res://game/expedition.gd")
const Catalog = preload("res://game/achievements.gd")
const Build = preload("res://game/run_build.gd")
const Meta = preload("res://game/meta_progression.gd")
const Biomes = preload("res://game/biomes.gd")
const Economy = preload("res://game/run_economy.gd")
const Storm = preload("res://game/storm.gd")

var failures: Array[String] = []
var path: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	path = "user://career-smoke-%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(path)
	await _career()
	await _wealth_threshold()
	await _daily()
	await _daily_rollover()
	await _campfire_achievement()
	await _test_standing_streaks()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + Profile.BACKUP_SUFFIX)
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: 120 achievements, single-run wealth threshold, combat and campfire progress, durable one-time rewards, fixed daily RNG, restart, UTC rollover and precise daily records.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_standing_streaks() -> void:
	for probe in [["lava", 10.0, Biomes.WASTES], ["camp", 30.0, Biomes.WOODS], ["corner", 60.0, Biomes.WOODS]]:
		var arena := ARENA.instantiate()
		var id: String = probe[0]
		var goal: float = probe[1]
		var key := "max." + id
		arena.biome = probe[2]
		arena.profile_path = "user://qa-standing-%s-%d.cfg" % [id, OS.get_process_id()]
		arena.run_seed_override = 21304
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		var player: Node3D = arena._player
		match id:
			"lava": player.position = Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
			"camp": player.position = arena.CAMPFIRE_AT.slide(Vector3.UP)
			"corner": player.position = Vector3(-13.5, 0, 13.5)
		arena._journal.exposure(arena, goal - 0.5)
		_check(arena._journal.values.get(key, 0.0) == goal - 0.5, "%s starts an eligible ground streak" % id)
		var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, player.position)
		arena._time = quake.starts
		arena._regional_weather.advance(arena)
		_check(player.lift_time == 1.0, "%s fixture uses a real ground eruption to lift the player" % id)
		arena._journal.exposure(arena, 0.5)
		_check(arena._journal.values.get(key, 0.0) == goal - 0.5, "%s does not complete while airborne or erase the existing best" % id)
		player.advance(Vector3.ZERO, 0.0, 1.0)
		arena._journal.exposure(arena, 0.5)
		_check(arena._journal.values.get(key, 0.0) == goal - 0.5, "%s landing does not resume the interrupted streak" % id)
		arena._journal.exposure(arena, goal - 0.5)
		_check(arena._flush_wastes_kills(), "%s achievement progress saves normally" % id)
		var save := Profile.new()
		save.load_from(arena.profile_path)
		_check(save.achievement_progress(key) == goal and save.achievement_states.get(id, 0) == 1, "%s unlocks after a fresh full ground streak" % id)
		DirAccess.remove_absolute(arena.profile_path)
		DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
		arena.queue_free()
		await process_frame


func _campfire_achievement() -> void:
	const FIELD := Vector3(-160, 0, 128)
	var arena := ARENA.instantiate()
	arena.biome = Biomes.FROST
	arena.run_seed_override = 21304
	arena.profile_path = path
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._player.position = arena.CAMPFIRE_AT.slide(Vector3.UP)
	arena._journal.exposure(arena, 5.0)
	_check(arena._journal.values.get("max.camp") == 5.0, "the starting fire still counts")
	arena._player.position = Vector3(8, 0, 8)
	arena._journal.exposure(arena, 1.0)
	arena._time = 300.0
	arena._terrain.step(arena)
	var shelter: Node3D = arena._terrain._shelter
	if is_instance_valid(shelter):
		arena._player.position = shelter.position
		arena._terrain.resolve_recovery(arena, 0.0)
		arena._time = 304.0
		_check(not arena._terrain.sheltered(shelter.position, arena._time), "the shelter protection window has expired")
		arena._journal.exposure(arena, 10.0)
		_check(arena._journal.values.get("max.camp") == 10.0, "the expired shelter still has a campfire")
	else:
		_check(false, "the fixed seed spawns a shelter")
	arena._player.position = FIELD
	arena._world.follow(FIELD)
	arena._journal.exposure(arena, 1.0)
	var site = arena._world.frontier_site_at(FIELD)
	var hearth: Vector3 = site.hearth.position.slide(Vector3.UP)
	arena._player.position = hearth
	arena._journal.exposure(arena, 29.0)
	_check(arena._journal.values.get("max.camp") == 29.0, "the streamed hearth starts a separate streak")
	arena._player.position = hearth + Vector3.RIGHT * 1.6
	arena._journal.exposure(arena, 1.0)
	arena._player.position = hearth
	arena._journal.exposure(arena, 1.0)
	_check(arena._journal.values.get("max.camp") == 29.0, "stepping outside resets rather than finishing the streak")
	arena._journal.exposure(arena, 29.0)
	_check(arena._flush_wastes_kills(), "leaving the expedition saves the campfire record")
	var save := _profile()
	_check(save.career.get("max.camp", 0) == 30.0 and save.achievement_states.get("camp", 0) == 1,
		"30 consecutive seconds at a frontier hearth unlocks the achievement in the reloaded save")
	arena.queue_free()
	await process_frame


func _career() -> void:
	var ids := {}
	var counts := [30, 25, 15, 20, 15, 15]
	var pages := Catalog.pages()
	for index in range(pages.size()):
		var page: Array = pages[index]
		_check(page.size() == counts[index], "category has the exact design size")
		for row in page:
			_check(not ids.has(row[0]) and row[3] > 0 and row[5] > 0, "each real achievement has a unique ID, threshold and reward")
			ids[row[0]] = true
	_check(ids.size() == 120, "catalog reports exactly the implemented entries")
	var arena := ARENA.instantiate()
	arena.profile_path = path
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var foe: Node = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._deal_spell_damage(foe, 100, Build.ARCANE)
	arena._drop_coins(Vector3.ZERO, 5000)
	arena._tick_coins()
	var elite: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._enemy_director.make_elite(arena, elite, &"swift")
	elite.hp = 81
	arena._deal_spell_damage(elite, 27, Build.FIRE)
	arena._deal_spell_damage(elite, 27, Build.WATER)
	arena._deal_spell_damage(elite, 27, Build.ICE)
	var bat: Node = arena._spawn(&"bat", Vector3.ZERO)
	for i in range(10):
		arena._player.hurt_time = 0.0
		arena._hurt_player(1, bat)
	arena._flush_wastes_kills()
	arena._flush_wastes_kills()
	var reloaded := _profile()
	_check(reloaded.achievement_states.get("first_blood") == 1 and reloaded.career["total.kills"] == 2, "real combat unlocks first blood; leaving twice records once")
	_check(reloaded.achievement_states.get("rich") == 1, "coin pickup unlocks wealth achievement")
	_check(reloaded.achievement_states.get("elite_elements") == 1, "three different actual element hits unlock the elite achievement")
	_check(reloaded.achievement_states.get("feed_bat") == 1, "ten actual hits by a bat unlock the hidden achievement")
	_check(reloaded.stardust == 0, "unlock does not double-credit the wallet before claim")
	arena.queue_free()
	await process_frame

	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	menu._open_achievements()
	_check(menu._achievements.visible and not menu._achievements._claim.disabled, "achievement panel exposes the claim control")
	await _capture()
	menu._achievements._claim.pressed.emit()
	_check(_profile().stardust == 70 and _profile().achievement_states.get("first_blood") == 2, "four real rewards claim exactly 70 dust")
	_check(reloaded.claim_achievements() == 0 and _profile().stardust == 70, "stale profile cannot claim the same achievements again")
	menu._close_achievements()
	menu._process(300.0)
	_check(_profile().achievement_states.get("idle_title") == 1, "five real lobby minutes unlock the title secret")
	menu.queue_free()
	await process_frame


func _wealth_threshold() -> void:
	var scratch := DirAccess.create_temp("tempest-wealth-threshold")
	var profile_path := scratch.get_current_dir().path_join("profile.cfg")
	for income in [4999, 1, 5000]:
		var arena := ARENA.instantiate()
		arena.profile_path = profile_path
		arena.run_seed_override = 90221
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		arena._drop_coins(arena._player.position, income)
		arena._tick_coins()
		if income == 5000:
			arena._time = 300.0
			arena._economy.advance(arena)
			_check_price_does_not_reduce_income(arena)
		_check(arena._flush_wastes_kills(), "the expedition saves its single-run income")
		var saved := Profile.new()
		saved.load_from(profile_path)
		var expected := 5000 if income == 5000 else 4999
		_check(saved.load_error == OK and saved.achievement_progress("max.gold") == expected,
			"income is the maximum of single-run totals, not their sum or the remaining wallet")
		_check(saved.achievement_states.get("rich", 0) == int(income == 5000),
			"the wealth reward becomes claimable only at 5,000 in one expedition")
		arena.queue_free()
		await process_frame


func _check_price_does_not_reduce_income(arena: Node) -> void:
	var merchant: Node3D = arena._economy.merchant
	_check(is_instance_valid(merchant), "the wealth fixture has a real merchant")
	if not is_instance_valid(merchant):
		return
	arena._player.position = merchant.position
	arena._player.hp = 42
	_check(arena._economy.buy(arena, Economy.HEAL) == "已购买血瓶" and arena._coins == 4900,
		"a real 100-coin transaction lowers the wallet below the achievement threshold")


func _daily() -> void:
	var save := _profile()
	_check(save.buy_upgrade(Meta.HP) == OK, "test wallet buys a permanent rank")
	var lobby := LOBBY.instantiate()
	lobby.profile_path = path
	root.add_child(lobby)
	current_scene = lobby
	lobby._open_daily()
	var day := Daily.today()
	_check(lobby._daily._body.text.contains(day) and lobby._daily._body.text.contains(str(Daily.seed_for(day))), "daily screen shows UTC date and exact seed")
	lobby._daily._confirm.pressed.emit()
	await scene_changed
	var arena := current_scene
	_check(arena._daily_day == day and arena.biome == Daily.map_for(day) and arena._player.max_hp == 100 and not arena.abyss, "daily starts at fixed map/rules without owned upgrades")
	var first: Array = [arena._storm.next_kind, arena._rng.randi(), arena._loot_rng.randi()]
	Input.action_press(&"restart")
	await scene_changed
	Input.action_release(&"restart")
	arena = current_scene
	var second: Array = [arena._storm.next_kind, arena._rng.randi(), arena._loot_rng.randi()]
	_check(arena._daily_day == day and first == second, "restart reproduces forecast and both random streams")
	arena._time = 321.73
	arena._finish_run()
	save = _profile()
	_check(save.daily_results[day]["seconds"] == 321 and not save.daily_results[day]["won"], "daily settlement writes a local record")
	_check(save.daily_results[day].get("elapsed_cs", -1) == 32173 and arena._hud._result_stats.text.contains("05:21.73"), "daily combat settlement preserves and displays subsecond time")
	save.settle_run(0, 320, false, false, false, true, 0, {}, {}, day, 3)
	_check(save.daily_results[day]["seconds"] == 321, "shorter defeat cannot overwrite a better time")
	paused = false
	_check(Expedition.start(self, Daily.map_for(day), false, path, Characters.MAUD, false, day) == OK, "open the same daily again for a controlled victory")
	await scene_changed
	arena = current_scene
	arena.set_physics_process(false)
	_defeat_daily_boss(arena)
	save = _profile()
	_check(arena._run_finished and arena._settlement_won and save.achievement_states.get("daily_win", 0) == 1, "taking the real final boss through all phases unlocks the daily achievement")
	_check(save.daily_results[day].get("won", false) and save.daily_results[day].get("elapsed_cs", -1) == 123000, "the controlled victory replaces the earlier defeat in the actual daily record")
	save.settle_run(0, 1240, false, true, true, true, 0, {}, {}, day, 9)
	_check(save.daily_results[day]["won"] and save.daily_results[day]["seconds"] == 1230, "wins beat losses and faster wins beat slower wins")
	var raw := ConfigFile.new()
	raw.load(path)
	_check(not raw.has_section_key("progress", "best_standard_seconds"), "daily does not alter the standard timer record")
	paused = false
	arena.queue_free()
	await process_frame
	await _daily_precision(day)


func _defeat_daily_boss(arena: Node) -> void:
	arena._time = 1230.0
	arena._tick_boss(0.0)
	var wrath: Node = arena._final_boss
	arena._damage_enemy(wrath, 100000)
	for index in wrath._order:
		arena._damage_enemy(wrath._elements[index], 800)
	arena._damage_enemy(wrath, 100000)
	arena._damage_enemy(wrath, 100000)


func _daily_precision(day: String) -> void:
	_check(Daily.better({"won": false, "seconds": 321, "elapsed_cs": 32173, "kills": 1}, {"won": false, "seconds": 321, "elapsed_cs": 32110, "kills": 10}), "surviving longer wins within one second even with fewer kills")
	var legacy := {"won": true, "seconds": 1230, "kills": 2}
	_check(Daily.format_time(1230) == "20:30" and not Daily.better({"won": true, "seconds": 1230, "elapsed_cs": 123027, "kills": 1}, legacy), "comparisons with a legacy tie use kills rather than assuming an unknown fraction")
	var raw := ConfigFile.new()
	_check(raw.load(path) == OK, "load the actual legacy daily record")
	var stored: Dictionary = raw.get_value("daily", day)
	stored.merge({"elapsed_cs": 123080, "kills": 12, "future_notes": {"group": 4}}, true)
	raw.set_value("daily", day, stored)
	_check(raw.save(path) == OK, "stage the slower precise record and its extension")
	var save := _profile()
	_check(save.settle_run(0, 1230, false, true, true, true, 0, {}, {}, day, 1, false, 123027) == OK, "settle the faster precise win")
	_check(save.settle_run(0, 1230, false, true, true, true, 0, {}, {}, day, 99, false, 123035) == OK, "settle a slower win with more kills")
	var best: Dictionary = _profile().daily_results[day]
	_check(best["elapsed_cs"] == 123027 and best["kills"] == 1 and best["future_notes"] == {"group": 4}, "a faster same-second win is retained and preserves unknown fields")
	_check(save.settle_run(0, 1230, false, true, true, true, 0, {}, {}, day, 2, false, 123027) == OK and _profile().daily_results[day]["kills"] == 2, "kills break a truly equal duration")
	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	menu._open_daily()
	_check(menu._daily._body.text.contains("20:30.27") and menu._daily._body.text.contains("击败 2"), "the daily dialog shows the same precision and tie-break result as the save")
	menu.queue_free()
	await process_frame


func _daily_rollover() -> void:
	var old_day := "2001-01-01"
	var save := _profile()
	_check(save.settle_run(0, 42, false, false, false, false, 0, {}, {}, old_day, 7) == OK, "seed an old daily record for the rollover")
	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	current_scene = menu
	menu._open_daily()
	menu._daily_day = old_day
	menu._daily._body.text = "旧预览 " + old_day
	menu._daily._confirm.pressed.emit()
	var today := Daily.today()
	var refreshed: bool = not menu._changing_scene and menu._daily_day == today and menu._daily.visible
	_check(refreshed, "confirming a stale UTC preview refreshes instead of starting a run")
	if not refreshed:
		if menu._changing_scene:
			await scene_changed
			current_scene.queue_free()
			await process_frame
		else:
			menu.queue_free()
			await process_frame
		return
	_check(menu._daily._body.text.contains("日期已更新") and menu._daily._body.text.contains(str(Daily.seed_for(today))) and not menu._daily._body.text.contains(old_day), "the replacement dialog identifies the new day and exact seed")
	_check(menu._daily._body.text.contains("20:30.27") and root.gui_get_focus_owner() == menu._daily._confirm and menu._home.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED, "refresh displays the new day's own best and keeps focus out of the lobby")
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[1]) == OK, "saved the refreshed daily dialog")
	_confirm_with_keyboard()
	_check(menu._changing_scene, "Enter on the refreshed dialog requests a scene change")
	if not menu._changing_scene:
		menu.queue_free()
		await process_frame
		return
	await scene_changed
	var arena := current_scene
	_check(arena._daily_day == today and arena.biome == Daily.map_for(today), "confirming the refreshed preview starts the new daily only")
	_check(_profile().daily_results[old_day]["seconds"] == 42, "rollover does not rewrite the earlier result")
	arena.queue_free()
	await process_frame


func _confirm_with_keyboard() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = pressed
		root.push_input(event, true)


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var preview := root.get_texture().get_image()
	preview.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	_check(preview.save_png(args[0]) == OK, "achievement preview saved")


func _profile() -> Profile:
	var save := Profile.new()
	save.load_from(path)
	return save


func _check(condition: bool, title: String) -> void:
	if not condition:
		failures.append(title)
