extends SceneTree

const LOBBY = preload("res://game/expedition_menu.tscn")
const ARENA = preload("res://game/arena.tscn")
const Profile = preload("res://game/profile.gd")
const Catalog = preload("res://game/achievements.gd")
const Characters = preload("res://game/characters.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")

var failures: Array[String] = []
var path: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scratch := DirAccess.create_temp("tempest-achievement-completion")
	if scratch == null:
		printerr("FAIL: create an isolated achievement profile directory")
		quit(1)
		return
	path = scratch.get_current_dir().path_join("profile.cfg")
	await _rush_route()
	await _check_guide_taboo()
	await _check_clean_victory()
	for biome: StringName in [Biomes.WOODS, Biomes.KING]:
		await _check_flood_contact(biome, false)
		await _check_flood_contact(biome, true)
	await _check_tornado_control_contact()
	await _check_blizzard_control_contact(Characters.MAUD)
	await _check_blizzard_control_contact(Characters.AISHA)
	await _check_bat_streak()
	await _check_rich_hint()
	await _check_completion()
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: speed trial, applied guidance, independent clean-victory rules, 12 historical passives with six slots, uninterrupted bat hits, reward at 119/119 and real cosmetic routing.")
	quit(0 if failures.is_empty() else 1)


func _check_rich_hint() -> void:
	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	var panel: Control = menu._achievements
	panel.display(menu._profile)
	panel._show_page(Catalog.CATEGORIES.find("收集"))
	await process_frame
	var found := false
	for row: Label in panel._list.get_children():
		if not row.text.begins_with("富有的术士"):
			continue
		found = true
		_check(row.text.contains("单局累计获得 5,000 金币") and row.text.contains("活到 30:00") and row.text.contains("3,000 基础金币"),
			"the achievement explains its unchanged threshold and the Abyss settlement route")
		_check(row.get_minimum_size().x <= panel._scroll.size.x - panel._scroll.get_v_scroll_bar().size.x
			and row.size.y >= row.get_minimum_size().y, "the achievement hint fits the scroll pane without horizontal clipping")
	_check(found, "the Rich achievement is present on the collection page")
	menu.queue_free()
	await process_frame


func _rush_route() -> void:
	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	current_scene = menu
	var event := InputEventKey.new()
	event.physical_keycode = KEY_M
	event.pressed = true
	menu._unhandled_key_input(event)
	_check(menu._abyss and not menu._rush, "first mode toggle still enters abyss")
	menu._unhandled_key_input(event)
	_check(menu._rush and not menu._abyss, "second mode toggle allows speed trial")
	_check(menu._mode.text.contains("15:00 前通关"), "the lobby states the deadline before the player commits to the mode")
	menu._select(0)
	await scene_changed
	var arena := current_scene
	arena.set_physics_process(false)
	_check(arena._rush and not arena.abyss, "speed trial reaches actual arena")
	arena._time = 599.99
	arena._tick_boss(0.0)
	_check(arena._final_boss == null, "rush boss cannot spawn early")
	arena._time = 600.0
	arena._tick_boss(0.0)
	_check(is_instance_valid(arena._final_boss), "rush spawns the final boss at 10:00")
	_loadout(arena)
	_weather_contacts(arena)
	_defeat_rush_boss(arena)
	var profile := _profile()
	_check(arena._run_finished and arena._hud._result_title.text == "极速  ·  通关", "rush pays out on the real final boss death")
	_check(profile.achievement_states.get("rush_win", 0) == 1, "rush victory unlocks speed clear")
	_check(profile.achievement_states.get("no_guide", 0) == 1, "winning without charging unlocks the guidance taboo")
	_check(profile.achievement_states.get("passive_all", 0) == 1 and profile.achievement_states.get("no_passives", 0) == 0, "collecting then discarding is not a naked run")
	_check(profile.achievement_states.get("hazard_survivor", 0) == 1 and profile.achievement_states.get("no_damage_win", 0) == 0, "weather contacts and damage are independent tracked results")
	paused = false
	arena.queue_free()
	await process_frame


func _check_guide_taboo() -> void:
	var scratch := DirAccess.create_temp("tempest-guide-taboo")
	for apply_offset in [false, true]:
		var arena := ARENA.instantiate()
		arena.profile_path = scratch.get_current_dir().path_join("profile-%s.cfg" % str(apply_offset))
		arena.run_seed_override = 71342
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		arena._rush = true
		arena._time = 600.0
		arena._tick_boss(0.0)
		arena._time = 880.0
		Input.action_press(&"guide")
		arena._tick_player(Storm.GUIDE_SECONDS)
		Input.action_release(&"guide")
		_check(arena._journal.values.get("total.guide_charges", 0) == 1, "the player actually completed a charge")
		var pending: Vector3 = arena._storm.guide_offset
		arena._storm.next_impact = 882.0
		arena._storm.next_kind = Storm.ACID
		arena._start_scheduled_disaster()
		_check(not pending.is_zero_approx() and arena._storm.guide_offset == pending and arena._journal.values.get("total.guides", 0) == 0, "an ineligible warning leaves the guide pending")
		if apply_offset:
			arena._time = 883.0
			arena._storm.next_impact = 886.0
			arena._storm.next_kind = Storm.METEOR
			arena._start_scheduled_disaster()
			_check(arena._storm.guide_offset.is_zero_approx() and arena._journal.values.get("total.guides", 0) == 1, "a meteor consumes and applies the offset")
		_defeat_rush_boss(arena)
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(saved.achievement_states.get("rush_win", 0) == 1, "both guidance routes must reach a persisted victory")
		_check(saved.achievement_states.has("no_guide") == not apply_offset, "only actual offset disqualifies the guidance taboo")
		paused = false
		arena.queue_free()
		await process_frame


func _defeat_rush_boss(arena: Node) -> void:
	arena._time = 890.0
	var wrath: Node = arena._final_boss
	arena._damage_enemy(wrath, 100000)
	for index in wrath._order:
		arena._damage_enemy(wrath._elements[index], 800)
	arena._damage_enemy(wrath, 100000)
	arena._damage_enemy(wrath, 100000)


func _check_clean_victory() -> void:
	var scratch := DirAccess.create_temp("tempest-clean-victory")
	for cause in [&"retired", &"elite_death", &"player_damage", &"deadline"]:
		var arena := ARENA.instantiate()
		arena.profile_path = scratch.get_current_dir().path_join(String(cause) + ".cfg")
		arena.run_seed_override = 71342
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		arena._rush = true
		arena._time = 600.0
		arena._tick_boss(0.0)
		_clean_victory_event(arena, cause)
		if cause == &"deadline":
			arena._time = arena.RUSH_LIMIT
			arena._finish_run()
		else:
			_defeat_rush_boss(arena)
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		var won: bool = cause != &"deadline"
		_check(saved.load_error == OK and saved.achievement_states.has("rush_win") == won,
			"%s: persisted outcome matches whether the final boss died before the deadline" % cause)
		_check(saved.achievement_states.has("elite_free_win") == (won and cause != &"elite_death"),
			"%s: only a victory without elite deaths unlocks elite-free clear" % cause)
		_check(saved.achievement_states.has("no_damage_win") == (won and cause != &"player_damage"),
			"%s: only a victory without effective player damage unlocks no-damage clear" % cause)
		paused = false
		arena.queue_free()
		await process_frame


func _clean_victory_event(arena: Node, cause: StringName) -> void:
	match cause:
		&"retired":
			var wolf: Node = arena._spawn(&"werewolf", arena._player.position + Vector3.RIGHT * 120.0)
			arena._enemy_director.make_elite(arena, wolf, &"swift")
			arena._retire_distant_enemies()
			_check(not arena._enemies.has(wolf) and arena._journal.values.get("total.elites", 0) == 0,
				"a retired elite leaves no defeat event")
			var skeleton: Node = arena._spawn(&"skeleton", Vector3.RIGHT)
			arena._player.hurt_time = 0.17
			_check(arena._hurt_player(8, skeleton) == 0, "a blocked attack is not effective player damage")
		&"elite_death":
			var wolf: Node = arena._spawn(&"werewolf", Vector3.RIGHT)
			arena._enemy_director.make_elite(arena, wolf, &"swift")
			arena._damage_enemy(wolf, 1000, true, Storm.METEOR)
			_check(arena._journal.values.get("total.elites", 0) == 1, "natural disaster defeat counts as an elite death")
		&"player_damage":
			arena._apply_disaster_damage(2, Storm.THUNDER)
			_check(arena._apply_field_item(arena.HEAL_POTION) and arena._player.hp == arena._player.max_hp,
				"the health potion restored full health after an effective hit")


func _loadout(arena: Node) -> void:
	for item: StringName in Build.PASSIVES:
		if arena._build.passives.size() == Build.MAX_SLOTS:
			_check(arena._discard_passive(0), "player can free an occupied slot")
		_check(arena._build.grant_passive(item), "passives still respect the actual six-slot grant")
		_check(arena._build.passives.size() <= 6, "never more than six equipped")
	while not arena._build.passives.is_empty():
		arena._discard_passive(0)


func _weather_contacts(arena: Node) -> void:
	for kind: StringName in Storm.NAMES:
		if kind == Storm.FLOOD:
			continue
		arena._hit_player_with_disaster(2, false, kind)
	arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO)
	var flood: Variant = arena._volumes._floods.back()
	flood.width = 3.0
	arena._player.position = Vector3(15.0 * flood.side, 0.0, 0.0)
	arena._journal.exposure(arena, 0.01)
	_check(arena._journal.values.get("max.hazard_contacts", 0) == 8, "seven real damage pathways plus entering an inundated area")


func _check_flood_contact(biome: StringName, land: bool) -> void:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.profile_path = path.get_base_dir().path_join("flood-contact-%s-%s.cfg" % [biome, land])
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	for kind: StringName in Storm.NAMES:
		if kind != Storm.FLOOD:
			arena._hit_player_with_disaster(2, false, kind)
	var dry_speed: float = arena._move_speed()
	if biome == Biomes.KING:
		arena._time = 90.0
		arena._terrain.step(arena)
		arena._player.position = Vector3(10.65, 0.0, 0.0)
	else:
		arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
		arena._time = 9.0
		arena._volumes.sync_flood_fronts(arena._time)
		arena._player.position = Vector3(14.7, 0, -3.0)
	var player: Node3D = arena._player
	_check(arena._ground_speed(player.position) == 0.6, "test position is inside the active water's slowing region: %s" % biome)
	player.lift_time = 0.5
	_check(is_equal_approx(arena._move_speed(), dry_speed), "lifted player is not slowed by the water below: %s" % biome)
	arena._journal.exposure(arena, 1.0 / 60.0)
	_check(arena._journal.values.get("max.hazard_contacts") == 7, "passing above the water cannot become the eighth contact: %s" % biome)
	if land:
		player.advance(Vector3.ZERO, 0.0, 0.5)
		_check(is_equal_approx(arena._move_speed(), dry_speed * 0.6), "landing activates the wading slowdown: %s" % biome)
		arena._journal.exposure(arena, 1.0 / 60.0)
		_check(arena._journal.values.get("max.hazard_contacts") == 8, "real wading counts before the first drowning tick: %s" % biome)
	_check(arena._save_before_leaving(false), "the run saves the exact contacted set")
	var profile := Profile.new()
	profile.load_from(arena.profile_path)
	_check(profile.achievement_states.get("hazard_survivor", 0) == int(land),
		"reloading only unlocks the achievement after water contact: %s, landed=%s" % [biome, land])
	arena.queue_free()
	await process_frame


func _check_tornado_control_contact() -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = path.get_base_dir().path_join("tornado-control.cfg")
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	_add_other_contacts(arena, Storm.TORNADO)
	var player = arena._player
	var hp: int = player.hp
	arena._volumes.start(arena, Storm.TORNADO, player.position)
	var wind = arena._volumes._twisters.front()
	player.wind_immune_until = wind.starts + 0.25
	arena._time = wind.starts
	arena._volumes.advance(arena, 0.0)
	_check(not arena._volumes.holds(player) and arena._journal.values.get("max.hazard_contacts") == 7,
		"a vortex that could not capture the player cannot count as a contact")
	arena._time = wind.starts + 0.5
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes.holds(player) and not player.spell_push.is_zero_approx() and player.hp == hp,
		"the active vortex pulls the player before its first damage tick")
	_check(arena._journal.values.get("max.hazard_contacts") == 8,
		"real tornado pull counts even if it has not dealt damage")
	_check_control_contact_save(arena, true)
	arena.queue_free()
	await process_frame


func _check_blizzard_control_contact(hero: StringName) -> void:
	var arena := ARENA.instantiate()
	arena.profile_path = path.get_base_dir().path_join("blizzard-control-%s.cfg" % hero)
	if hero == Characters.AISHA:
		var roster := Profile.new()
		roster.load_from(arena.profile_path)
		_check(roster.unlock_character(hero) == OK, "ice witch is unlocked in the isolated profile")
	arena.character = hero
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	_check(arena.character == hero, "assigned hero is active in the battle")
	_add_other_contacts(arena, Storm.BLIZZARD)
	var hp: int = arena._player.hp
	var normal_speed: float = arena._move_speed()
	var snow = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time = snow.starts - 0.01
	arena._journal.exposure(arena, 1.0 / 60.0)
	_check(arena._journal.values.get("max.hazard_contacts") == 7, "a blizzard warning cannot become a contact")
	arena._time = snow.starts
	arena._regional_weather.advance(arena)
	var slowed := hero != Characters.AISHA
	_check(is_equal_approx(arena._move_speed(), normal_speed * (0.8 if slowed else 1.0)) and arena._player.hp == hp,
		"snow begins with movement effects before its cold damage")
	arena._journal.exposure(arena, 1.0 / 60.0)
	_check(arena._journal.values.get("max.hazard_contacts") == (8 if slowed else 7),
		"live snow contact comes from actual slowing, not from a movement-immune hero seeing the snow")
	_check_control_contact_save(arena, slowed)
	if not slowed:
		arena._time += arena._regional_weather.cold_damage_left(arena._time)
		arena._regional_weather.advance(arena)
		_check(arena._player.hp < hp and arena._journal.values.get("max.hazard_contacts") == 8,
			"movement immunity does not suppress a later real cold-damage contact")
	arena.queue_free()
	await process_frame


func _add_other_contacts(arena: Node, omitted: StringName) -> void:
	for kind: StringName in Storm.NAMES:
		if kind != omitted:
			arena._hit_player_with_disaster(2, false, kind)


func _check_control_contact_save(arena: Node, unlocked: bool) -> void:
	_check(arena._save_before_leaving(false), "run persists the contact set before returning to the lobby")
	var profile := Profile.new()
	profile.load_from(arena.profile_path)
	_check(profile.achievement_states.get("hazard_survivor", 0) == int(unlocked),
		"reloaded survivor achievement agrees with the actual control")


func _check_bat_streak() -> void:
	var scratch := DirAccess.create_temp("tempest-bat-streak")
	var arena := ARENA.instantiate()
	arena.profile_path = scratch.get_current_dir().path_join("profile.cfg")
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var bat: Node = arena._spawn(&"bat", Vector3.ZERO)
	var skeleton: Node = arena._spawn(&"skeleton", Vector3.RIGHT)
	_take_bat_hits(arena, bat, 8)
	_check(arena._hurt_player(1, skeleton) == 0, "invulnerability blocks an intervening hit")
	_take_bat_hits(arena, bat, 1)
	_check(arena._journal.values.get("max.feed_bat", 0) == 9, "a blocked hit did not break the bat streak")
	arena._player.hurt_time = 0.0
	_check(arena._hurt_player(1, skeleton) == 1, "skeleton landed an intervening hit")
	_take_bat_hits(arena, bat, 1)
	_check(arena._journal.values.get("max.feed_bat", 0) == 9, "other enemy damage breaks the bat streak")
	arena._apply_disaster_damage(1, Storm.THUNDER)
	_take_bat_hits(arena, bat, 9)
	_check(arena._journal.values.get("max.feed_bat", 0) == 9, "real hazard damage breaks the bat streak")
	arena._deal_spell_damage(bat, 1, Build.ARCANE)
	_take_bat_hits(arena, bat, 8)
	_check(arena._journal.values.get("max.feed_bat", 0) == 9, "counterattacking a bat breaks the streak")
	arena._player.hp = 1
	arena._apply_field_item(arena.REVIVAL_CROSS)
	_take_bat_hits(arena, bat, 1)
	_check(arena._player.hp == 0 and not arena._resolve_downed_player() and arena._player.hp == 50, "the ninth bat hit is lethal and the cross revives the player")
	_take_bat_hits(arena, bat, 1)
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(saved.achievement_progress("max.feed_bat") == 9 and not saved.achievement_states.has("feed_bat"), "revival starts a new streak without unlocking from separate streaks")
	paused = false
	arena.queue_free()
	await process_frame


func _take_bat_hits(arena: Node, bat: Node, count: int) -> void:
	for i in range(count):
		arena._player.hurt_time = 0.0
		_check(arena._hurt_player(1, bat) == 1, "bat landed hit %d" % (i + 1))


func _check_completion() -> void:
	var save := ConfigFile.new()
	for page in Catalog.pages():
		for entry in page:
			if entry[0] != Catalog.COMPLETION and entry[0] != &"feed_bat":
				save.set_value("achievements", String(entry[0]), 2)
	save.set_value("progress", "gareth_armor", true)
	save.save(path)
	var profile := _profile()
	_check(profile.achievement_states.size() == 118 and &"true_gold" not in profile.unlocked_skins, "118 unlocks do not expose the gold skin")
	var arena := ARENA.instantiate()
	arena.profile_path = path
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var bat: Node = arena._spawn(&"bat", Vector3.ZERO)
	_take_bat_hits(arena, bat, 10)
	arena._flush_wastes_kills()
	profile.load_from(path)
	_check(profile.achievement_states.size() == 120 and profile.achievement_states.get("true_tempest", 0) == 1, "last regular achievement automatically opens final achievement")
	_check(profile.unlocked_skins.size() == 6 and profile.valid_skin(Characters.MAUD, &"true_gold") and not profile.valid_skin(Characters.GARETH, &"true_gold"), "the reward is a real Maud-only skin")
	_check(profile.claim_achievements() == 110 and profile.claim_achievements() == 0, "final 100 powder can be claimed only once")
	arena.queue_free()
	await process_frame

	var menu := LOBBY.instantiate()
	menu.profile_path = path
	root.add_child(menu)
	current_scene = menu
	menu._open_character_select()
	var chooser: Node = menu._character_select
	chooser._appearance.pressed.emit()
	chooser._appearance.pressed.emit()
	var expected_tint: Color = preload("res://game/art_style_catalog.gd").SKIN_TINT[&"true_gold"]
	_check(menu._skin == &"true_gold" and chooser._portrait.modulate == expected_tint, "the actual selector cycles to the achievement skin and displays its tint")
	await _preview()
	menu._close_character_select()
	menu._select(0)
	await scene_changed
	arena = current_scene
	_check(arena._skin == &"true_gold" and arena._player.sprite.texture == Characters.SKINS[&"true_gold"][2] and arena._player.max_hp == 100, "gold skin changes sprite but not attributes")
	arena.queue_free()
	await process_frame


func _preview() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var preview := root.get_texture().get_image()
	preview.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	_check(preview.save_png(args[0]) == OK, "gold skin preview saved")


func _profile() -> Profile:
	var profile := Profile.new()
	profile.load_from(path)
	return profile


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
