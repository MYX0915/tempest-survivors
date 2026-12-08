extends SceneTree

const ARENA = preload("res://game/arena.tscn")
const LOBBY = preload("res://game/expedition_menu.tscn")
const Profile = preload("res://game/profile.gd")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Meta = preload("res://game/meta_progression.gd")
const MetaMenu = preload("res://game/meta_menu.gd")
const Achievements = preload("res://game/achievements.gd")
const Storm = preload("res://game/storm.gd")
const Build = preload("res://game/run_build.gd")

var failures: Array[String] = []
var _path: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_path = "user://meta-smoke-%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(_path)
	await _check_attribution()
	await _check_boss_attribution()
	await _check_menu()
	_check_prices()
	_check_full_purchase_budget()
	await _check_effects()
	DirAccess.remove_absolute(_path)
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: permanent track prices and caps, 11,200 dust budget, legacy save and wallet consistency, all 11 effects, 8 mastery effects, real hazard and boss attribution and both codices.")
	quit(0 if failures.is_empty() else 1)


func _check_attribution() -> void:
	# Simulate a legacy save and one kill short of two thresholds.
	var data := ConfigFile.new()
	data.set_value("progress", "stardust", 4700)
	data.set_value("hazard_kills", String(Storm.ACID), 99)
	data.set_value("hazard_kills", String(Storm.THUNDER), 99)
	data.save(_path)
	var arena := await _fixture()
	_check(not arena._hero.meta.mastered(Storm.ACID), "99 is below mastery")
	var weapon_target: Node = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._deal_spell_damage(weapon_target, 100, Build.FIRE)
	var acid_target: Node = arena._spawn(&"troll", Vector3.ZERO)
	acid_target.hp = 7
	var rain: Node = arena._add_acid(Vector3.ZERO, false)
	rain.advance(rain.started_at + rain._age + 3.0)
	_check(acid_target.hp == 0 and arena._pending_hazard_kills.get(Storm.ACID, 0) == 1, "actual acid tick counts as a hazard kill")
	var strike_target: Node = arena._spawn(&"skeleton", Vector3(6, 0, -7.0))
	arena._on_lightning(strike_target.position)
	_check(arena._pending_hazard_kills.size() == 2 and arena._pending_hazard_kills.get(Storm.THUNDER, 0) == 1, "actual lightning counts; fire weapon kill does not")
	arena._time = 0.0
	arena._finish_run()
	arena._flush_wastes_kills()
	var save := _profile()
	_check(save.hazard_kills[Storm.ACID] == 100 and save.hazard_kills[Storm.THUNDER] == 100 and save.hazard_kills[Storm.MAGMA] == 0, "settlement credits once and keeps separate counts")
	_check(not arena._hero.meta.mastered(Storm.ACID), "mastery snapshot does not change during a run")
	await _cleanup(arena)


func _check_boss_attribution() -> void:
	var arena := await _fixture()
	arena._time = 480.0
	arena._spawn_boss(Vector3(-3, 0, 0))
	_check(_profile().achievement_progress("collection.bosses") == 0, "boss appearance alone does not create an entry")
	arena._damage_enemy(arena._boss, 2000)
	arena._spawn_boss(Vector3(3, 0, 0))
	arena._damage_enemy(arena._boss, 2000)
	arena._flush_wastes_kills()
	var saved := _profile()
	_check(saved.achievement_progress("seen.boss.gargoyle_lord") == 1 and saved.achievement_progress("collection.bosses") == 1, "two real kills register one unique boss after reloading")
	_check(saved.achievement_progress("total.bosses") == 2 and saved.achievement_states.get("boss_gargoyle_lord", 0) == 1, "codex and achievement share the persisted kill event")
	await _cleanup(arena)


func _check_menu() -> void:
	var menu := LOBBY.instantiate()
	menu.profile_path = _path
	root.add_child(menu)
	menu._open_meta()
	var pane: Node = menu._meta_menu
	pane._rows[0].pressed.emit()
	_check(menu._profile.upgrades[Meta.HP] == 1 and menu._wallet.text.contains("4760"), "purchase button updates both panels")
	_check(menu._profile.lifetime_stardust == 4800, "spending preserves the legacy lifetime balance plus boss rewards")
	pane._switch(3)
	_check(pane._rows.size() == 8 and pane._rows[2].text.contains("已精通") and pane._rows[0].text.contains("0/100"), "codex distinguishes unlocked and locked weather")
	await _capture(0)
	pane.handle_key(KEY_E)
	_check(root.gui_get_focus_owner() == pane._tabs[4] and pane._status.text.contains("1/7"), "E opens the boss codex and focuses its tab")
	_check(MetaMenu.BOSS_ENTRIES.size() == Achievements.BOSS_NAMES.size(), "every achievement boss has an entry")
	for i in range(Achievements.BOSS_NAMES.size()):
		var row: Button = pane._rows[i]
		_check(row.visible and row.disabled and row.size.x <= 432.0, "boss rows are read-only and fit the panel")
	_check(not pane._rows[7].visible and pane._rows[0].text.contains("引它撞墙"), "only seven rows show; defeated boss reveals its tactic")
	_check(pane._rows[1].text.contains("未记录") and not pane._rows[1].text.contains("小火魔"), "undefeated boss does not reveal its tactic")
	_check(pane._rows[5].text.contains("未知首领") and not pane._rows[5].text.contains("邪教徒"), "secret boss does not reveal its trigger")
	pane.handle_key(KEY_1)
	_check(menu._profile.stardust == 4760, "codex cannot spend stardust")
	await _capture(1)
	pane.handle_key(KEY_Q)
	_check(pane._rows[7].visible and pane._rows[2].text.contains("已精通"), "returning to the weather tab restores all eight rows")
	_check_all_boss_notes_fit(pane)
	pane.handle_key(KEY_P)
	_check(not pane.visible, "P closes the permanent progression panel")
	await _cleanup(menu)


func _check_all_boss_notes_fit(pane: MetaMenu) -> void:
	var completed := Profile.new()
	for id: StringName in Achievements.BOSS_NAMES:
		completed.career["seen.boss." + String(id)] = 1
	pane.display(completed)
	pane.handle_key(KEY_E)
	_check(pane._status.text.contains("7/7") and pane._rows[5].text.contains("瘟疫女巫") and pane._rows[5].text.contains("邪教徒"), "all saved entries reveal names and tactics including the hidden encounter")
	for i in range(Achievements.BOSS_NAMES.size()):
		var row := pane._rows[i]
		var font := row.get_theme_font("font")
		var width := font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x
		_check(width + row.get_theme_stylebox("disabled").get_minimum_size().x <= row.custom_minimum_size.x, "full note fits the fixed row")


func _check_prices() -> void:
	var save := _profile()
	var stale := _profile()
	var expected := [2000, 1500, 1200]
	var ranks := 0
	for i in range(Meta.GROUPS.size()):
		var sum := 0
		for id: StringName in Meta.GROUPS[i]:
			for from in range(Meta.max_rank(id)):
				sum += Meta.cost(id, from)
				ranks += 1
				if id != Meta.HP or from != 0:
					_check(save.buy_upgrade(id) == OK, "buy every specified rank")
			_check(save.buy_upgrade(id) == ERR_UNAVAILABLE, "reject max rank")
		_check(sum == expected[i], "branch follows total designed cost")
	_check(ranks == 43 and save.stardust == 100 and save.lifetime_stardust == 4800, "all 43 explicit ranks cost 4,700")
	_check(stale.buy_upgrade(Meta.SPEED) == ERR_UNAVAILABLE and stale.stardust == 100, "late call on outdated wallet cannot overspend")
	_check(stale.buy_upgrade(&"invalid") == ERR_INVALID_PARAMETER, "unknown upgrades are not accepted")
	var remaining := {}
	for kind: StringName in Meta.CODEX:
		if save.hazard_kills[kind] < Meta.KILL_GOAL:
			remaining[kind] = Meta.KILL_GOAL - save.hazard_kills[kind]
	_check(save.record_wastes_kills(0, remaining) == OK, "additional hazard progress persists")


func _check_full_purchase_budget() -> void:
	var path := "user://meta-budget-%d.cfg" % OS.get_process_id()
	for suffix in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX]:
		DirAccess.remove_absolute(path + suffix)
	var save := Profile.new()
	save.load_from(path)
	_check(save.unlocked_maps == [Biomes.WOODS], "only woods is available without purchases")
	_check(save.credit_stardust(11199) == OK, "credit one dust short of the full purchase budget")
	for id in Biomes.ORDER:
		_check(save.unlock_map(id) == OK, "buy map %s" % id)
	_check(save.unlock_map(Biomes.KING) == OK and save.stardust == 4699, "all map purchases cost 6,500 with no duplicate charge")
	for id: StringName in Meta.TRACKS:
		var count := Meta.max_rank(id) - (1 if id == Meta.LUCK else 0)
		for rank in range(count):
			_check(save.buy_upgrade(id) == OK, "buy %s rank %d within the budget" % [id, rank + 1])
	var digest := FileAccess.get_sha256(path)
	var last_rank := Meta.max_rank(Meta.LUCK) - 1
	_check(save.stardust == Meta.cost(Meta.LUCK, last_rank) - 1, "wallet is exactly one dust short of the last rank")
	_check(save.buy_upgrade(Meta.LUCK) == ERR_UNAVAILABLE, "cannot buy the last rank while one dust short")
	_check(not digest.is_empty() and FileAccess.get_sha256(path) == digest and FileAccess.get_sha256(path + Profile.BACKUP_SUFFIX) == digest, "rejected purchase does not write either snapshot")
	_check(save.credit_stardust(1) == OK and save.buy_upgrade(Meta.LUCK) == OK, "exact final payment buys the last rank")
	save.load_from(path)
	_check(save.load_error == OK and not save.recovered_from_backup and not save.backup_needs_refresh, "full purchases reload from matching snapshots")
	_check(save.stardust == 0 and save.lifetime_stardust == 11200, "full payment leaves zero dust and preserves lifetime earnings")
	_check(save.unlocked_maps == Biomes.ORDER and Characters.NYSSA in save.unlocked_characters, "all maps and the lifetime earnings unlock survive spending")
	for id: StringName in Meta.TRACKS:
		_check(save.upgrades.get(id, 0) == Meta.max_rank(id), "%s remains maxed after reload" % id)
	for suffix in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX]:
		DirAccess.remove_absolute(path + suffix)


func _check_effects() -> void:
	var arena := await _fixture()
	_check(arena._player.max_hp == 150 and arena._player.hp == 150, "permanent health applies in the next arena")
	_check(is_equal_approx(arena._move_speed(), arena.MAGE_SPEED * 1.15), "speed ranks apply to movement")
	_check(is_equal_approx(arena._build.character_luck, 0.15), "luck ranks apply to loot selection")
	_check(arena._hero.mitigate(100) == 95, "armor ranks mitigate damage")
	_check(is_equal_approx(arena._hero.disaster_duration(), 1.15 * 1.30), "duration composes with Maud's talent")
	_check(is_equal_approx(arena._hero.disaster_damage(), 0.90 * 0.85), "disaster resistance composes with Maud's talent")
	arena._player.hp = 100
	arena._hero.advance(arena, 2.0)
	_check(arena._player.hp == 105, "regen adds 2.5 HP per second at rank five")
	arena._drop_coins(Vector3.ZERO, 5)
	arena._drop_coins(Vector3.ZERO, 5)
	arena._tick_coins()
	_check(arena._coins == 13, "small coin bonuses preserve fractions")
	arena._drop_xp(Vector3(2.65, 0, 0), 1)
	arena._tick_orbs(0.5)
	var orb: Node3D = arena._orbs.back()
	_check(orb.position.x < 0.1, "pickup ranks expand the actual attraction radius")
	arena._time = 178.0
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.next_impact = 180.0
	arena._start_scheduled_disaster()
	_check(is_equal_approx(arena._storm.next_impact, 180.0 + 90.0 / 1.3) and arena._bolts_left == 13, "frequency and duration alter the actual storm schedule")
	_test_damage_masteries(arena)
	_test_meteor_mastery_ignores_blocked_ticks(arena)
	_test_control_masteries(arena)
	await _cleanup(arena)


func _test_damage_masteries(arena: Node) -> void:
	var tank: Node = arena._spawn(&"troll", Vector3(3.1, 0, 3.0))
	tank.hp = 5000
	var expected := {Storm.QUAKE: 110, Storm.THUNDER: 105, Storm.MAGMA: 105, Storm.ACID: 105, Storm.FLOOD: 105, Storm.METEOR: 100}
	for kind: StringName in expected:
		var before: int = tank.hp
		arena._damage_enemy(tank, 100, true, kind)
		_check(tank.hp == before - expected[kind], "%s damage applies only its intended mastery" % kind)
	var before: int = tank.hp
	for i in range(3):
		arena._on_meteor_burn(tank.position)
	_check(tank.hp == before - 25, "meteor burn accrues +5% across low integer damage ticks")
	before = tank.hp
	arena._deal_spell_damage(tank, 100, Build.ARCANE)
	arena._deal_spell_damage(tank, 100, Build.FIRE)
	arena._deal_spell_damage(tank, 100, Build.WATER)
	_check(tank.hp == before - (125 + 131 + 131), "attack ranks and magma / flood weapon masteries apply")
	tank.max_hp = 1000
	var acid: Node = arena._add_acid(tank.position, false)
	before = tank.hp
	acid.advance(acid.started_at + acid._age + 4.0)
	_check(tank.hp == before - 63, "acid mastery increases actual acid ticks, without discarding the fraction")


func _test_meteor_mastery_ignores_blocked_ticks(arena: Node) -> void:
	var at := Vector3(96, 0, 96)
	var gargoyle: Node = arena._spawn(&"gargoyle", at)
	var immune: Node = arena._spawn(&"troll", at + Vector3.RIGHT * 0.8)
	gargoyle.ai_mode = &"stone"
	immune.immunity = Storm.METEOR
	for i in range(2):
		arena._on_meteor_burn(at)
	_check(gargoyle.hp == gargoyle.max_hp and immune.hp == immune.max_hp,
		"petrification and meteor immunity block the burn")
	_check(gargoyle.mastery_damage_remainders.is_empty() and immune.mastery_damage_remainders.is_empty(),
		"blocked meteor burns bank no mastery damage")
	gargoyle.ai_mode = &"pursuit"
	arena._on_meteor_burn(at)
	_check(gargoyle.hp == gargoyle.max_hp - 8, "thaw does not carry bonus damage from blocked burns")
	gargoyle.ai_mode = &"stone"
	arena._on_meteor_burn(at)
	gargoyle.ai_mode = &"pursuit"
	for i in range(2):
		arena._on_meteor_burn(at)
	_check(gargoyle.hp == gargoyle.max_hp - 25 and immune.burning_until == 0.0,
		"only three accepted burn ticks contribute to +5%, while the immune troll never burns")


func _test_control_masteries(arena: Node) -> void:
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	snow.starts = arena._time
	var minion: Node = arena._spawn(&"skeleton", Vector3(-2.0, 0, 0))
	arena._enemy_director.step(arena, minion, 1.0 / 60.0)
	_check(is_equal_approx(minion.velocity.length(), arena.MAGE_SPEED * 0.45 * 0.90), "blizzard mastery slows enemies, not the player's permanent stats")
	arena._volumes.start(arena, Storm.TORNADO, Vector3.ZERO)
	var event: Variant = arena._volumes._twisters.back()
	var a: Node = arena._spawn(&"troll", Vector3(3.25, 0, 0))
	var b: Node = arena._spawn(&"troll", Vector3(-3.25, 0, 0))
	arena._volumes._apply_twister(arena, event, a, false)
	arena._volumes._apply_twister(arena, event, b, false)
	_check(event.links.has(a.get_instance_id()) and not event.links.has(b.get_instance_id()), "mastered tornado has exactly one extra edge capture")


func _capture(index: int) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= index or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var preview := root.get_texture().get_image()
	_check(preview.save_png(args[index]) == OK, "codex preview saved")


func _fixture() -> Node:
	var arena := ARENA.instantiate()
	arena.profile_path = _path
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	return arena


func _cleanup(node: Node) -> void:
	node.queue_free()
	paused = false
	await process_frame


func _profile() -> Profile:
	var save := Profile.new()
	save.load_from(_path)
	return save


func _check(condition: bool, title: String) -> void:
	if not condition:
		failures.append(title)
