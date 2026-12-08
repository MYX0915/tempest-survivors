extends SceneTree

const Arena = preload("res://game/arena.gd")
const Art = preload("res://game/art_preview.gd")
const Motion = preload("res://game/painted_motion.gd")
const Characters = preload("res://game/characters.gd")
const Biomes = preload("res://game/biomes.gd")
const Profile = preload("res://game/profile.gd")
const Lobby = preload("res://game/expedition_menu.gd")
const Dragon = preload("res://game/bosses/storm_dragon.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_frames()
	if Art.lab_requested():
		_check_lab()
	else:
		_check_battle_states()
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: painted locomotion, windup, recoil, real boss warning windows and isolated inspection mode.")
	quit(int(not failures.is_empty()))


func _check_frames() -> void:
	var ids: Array = Motion.HERO_IDS + Motion.ENEMY_IDS + Motion.Catalog.BOSSES + [&"maud", &"werewolf", &"wild_wrath"]
	for id: StringName in ids:
		var unique := {}
		for pose in [Motion.STEP_A, Motion.STEP_B, Motion.WINDUP, Motion.HURT, Motion.RELEASE]:
			if pose in [Motion.WINDUP, Motion.RELEASE] and id in [&"maud", &"werewolf"]:
				continue
			var frame := Motion.frame(id, pose)
			_check(frame != null and frame.get_width() >= 50 and frame.get_height() >= 50,
				"imported full frame exists: %s pose %d" % [id, pose])
			if frame != null:
				unique[hash(frame.get_image().get_data())] = true
		var expected := 3 if id in [&"maud", &"werewolf"] else 5
		_check(unique.size() == expected, "%s never substitutes a scaled standing frame" % id)


func _make_arena(hero: StringName = Characters.KANE) -> Arena:
	var arena := Arena.new()
	arena.run_seed_override = 73214
	arena.art_preview_requested = true
	arena.character = hero
	arena.profile_path = "user://art-motion-check.cfg"
	if not Art.lab_requested():
		var setup := Profile.new()
		setup.load_from(arena.profile_path)
		_check(setup.unlock_character(hero) == OK, "fixture gives access to the chosen hero")
	root.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _check_battle_states() -> void:
	var arena := _make_arena()
	var player := arena._player
	var art := arena._art_preview
	player.paint_moving = true
	player.paint_distance = 0.03
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.STEP_A), "movement picks the first drawn stride")
	player.paint_distance = 0.62
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.PASS_A), "the planted first foot has a distinct passing pose")
	player.paint_distance = 1.12
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.STEP_B), "travel swaps the leading leg")
	player.paint_distance = 1.74
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.PASS_B), "the mirrored support phase has its own crossing drawing")
	arena._fire_cooldown = 0.11
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.PASS_B), "auto-casting cannot snap the moving legs back to a stationary key")
	player.paint_moving = false
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.WINDUP), "a standing cast uses its anticipation drawing")
	player.take_hit(1)
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.HURT), "damage changes the pose, not just tint")
	player.hurt_time = 0.0
	arena._fire_cooldown = 0.0
	arena._tick_weapons(0.0)
	arena._sync_crowd_visuals()
	_check(art._other_hero.texture == Motion.frame(Characters.KANE, Motion.RELEASE), "actual projectile launch selects the painted release pose")
	var gargoyle := arena._spawn(&"gargoyle", Vector3(2.5, 0.0, 1.0))
	gargoyle.ai_mode = &"dive_windup"
	arena._sync_crowd_visuals()
	var warning_frame := Motion.frame(&"gargoyle", Motion.WINDUP)
	_check(arena._crowd_visuals._bands.has(warning_frame) and not gargoyle.sprite.visible, "gargoyle uses windup inside the crowd batch")
	_check_boss(arena)
	arena.free()


func _check_boss(arena: Arena) -> void:
	var dragon := Dragon.new()
	dragon.setup(arena)
	arena._register_boss(dragon, Vector3(5.0, 0.0, 2.0))
	dragon._begin_beam(Vector3.ZERO)
	arena._sync_crowd_visuals()
	var warning := arena._hud._painted_boss_cues
	_check(dragon.sprite.texture == Motion.frame(&"storm_dragon", Motion.WINDUP), "declared beam loads a drawn anticipation")
	_check(not dragon.sprite.flip_h, "left-facing beam is not reversed when the windup illustration changes")
	_check(warning.visible and "横向" in warning.text, "boss beam names the attack and the evasive move")
	_arena_clock(arena, dragon._beam_ignite)
	_check(not warning.visible, "windup warning ends when the beam becomes active")
	_check(dragon.sprite.texture == Motion.frame(&"storm_dragon", Motion.RELEASE), "beam activation selects a separately drawn release")
	dragon.hit_flash_until = arena._time + 0.10
	arena._sync_crowd_visuals()
	_check(dragon.sprite.texture == Motion.frame(&"storm_dragon", Motion.HURT), "boss recoil is distinguishable after windup")
	dragon._clear_beam()
	dragon._warn_dive(Vector3.ZERO)
	arena._sync_crowd_visuals()
	_check(warning.visible and "俯冲" in warning.text, "different big attacks get different captions")
	dragon.clear_ground_attacks()
	arena._sync_crowd_visuals()
	_check(not warning.visible, "an interrupted attack cannot leave a stale banner")


func _arena_clock(arena: Arena, now: float) -> void:
	arena._time = now
	arena._sync_crowd_visuals()


func _check_lab() -> void:
	var lobby := Lobby.new()
	root.add_child(lobby)
	_check(lobby.profile_path == Art.LAB_PROFILE_PATH and lobby._profile.unlocked_maps.size() == Biomes.ORDER.size(),
		"inspection unlocks all maps without reading the normal profile")
	lobby.free()
	var arena := _make_arena()
	_check(arena._motion_lab and arena.character == Characters.KANE and arena._enemies.is_empty()
		and not arena._enemy_director.spawning, "inspection starts with selected hero and controlled spawns")
	arena._lab_action(KEY_F5)
	arena._lab_action(KEY_F5, true)
	_check(arena._enemies.size() == 2 and arena._enemies[0].kind == arena._enemies[1].kind
		and arena._enemies[0].elite == &"" and arena._enemies[1].elite == &"split",
		"normal and split lab spawners can compare the same species")
	arena._lab_action(KEY_F6)
	arena._lab_action(KEY_F7)
	_check(arena._enemies.size() == 4 and arena._active_bosses.size() == 2, "hotkeys exercise the actual encounter factory")
	arena._lab_action(KEY_F9)
	_check(arena._boss.phase == 2 and arena._boss.hp > 0, "phase hotkey uses the existing boss phase transition")
	var hp := arena._player.hp
	arena._lab_action(KEY_F8)
	_check(arena._player.hp < hp and arena._player.hurt_time > 0.0, "hit hotkey calls the real damage feedback path")
	var chests := arena._boss_treasures.size()
	arena._lab_action(KEY_F11)
	_check(arena._boss_treasures.size() == chests + 1 and arena._field_items.size() >= 2
		and is_instance_valid(arena._economy.merchant), "supply inspection uses real pickups and landmark")
	var strikes := arena._extra_thunder.size()
	arena._lab_action(KEY_F12)
	_check(arena._extra_thunder.size() == strikes + 1 and arena._lab_weather == 1,
		"weather inspection schedules the normal lightning warning before a strike")
	arena.free()


func _check(condition: bool, text: String) -> void:
	if not condition:
		failures.append(text)
