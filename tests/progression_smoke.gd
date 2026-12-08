extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const RunBuild = preload("res://game/run_build.gd")
const EnemyCatalog = preload("res://game/enemy_catalog.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_rules()
	_test_opening_weapon_offers()
	_test_weapon_rank_floor()
	_test_new_weapon_guarantee()
	_test_focused_offers()
	_test_passive_free_offers()
	_test_upgrade_previews()
	await _test_spawn_step_when_upgrade_pauses()
	var arena := SCENE.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	current_scene = arena
	await _ticks(3)
	arena._spawn_wait = 999.0
	arena._goblin_at = 999.0
	_clear_fight(arena)
	await _test_pickup_and_choices(arena)
	await _test_live_weapons(arena)
	await _test_evolution_discard()
	await _test_evolution_feedback(arena)
	await _test_chest_evolutions(arena)
	_test_enemy_xp_scaling(arena)
	await _test_focused_card(arena)
	await _test_preview_card_layout(arena)
	await _test_long_upgrade_card_layout(arena)
	await _test_healing_offers(arena)
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: XP curve, spawn-tier XP rewards, opening weapon choices, evolution, real pickup, and spell damage.")
	var exit_code := 0 if _failures.is_empty() else 1
	root.get_node("DesktopShutdown").request_close(exit_code)


func _test_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var build := RunBuild.new()
	var thresholds: Array[int] = [5, 10, 20, 35, 55, 80, 110, 150, 200, 280]
	for i in range(thresholds.size()):
		_check(RunBuild.cost_for(i + 2) == thresholds[i], "expected XP for level %d" % (i + 2))
	_check(RunBuild.cost_for(15) == 600 and RunBuild.cost_for(20) == 1200 and RunBuild.cost_for(21) == 1400, "late XP thresholds")
	build.award(20, rng)
	_check(build.level == 2 and build.xp == 15 and build.choices.size() == 3, "large gem triggers one pending level")
	_check(build.choices[0] != build.choices[1] and build.choices[0] != build.choices[2] and build.choices[1] != build.choices[2], "three unique choices")
	_check(build.choose(-1, rng) == &"" and build.choices.size() == 3, "invalid selection leaves the offer intact")
	build.choose(1, rng)
	_check(build.level == 3 and build.xp == 5 and build.choices.size() == 3, "overflow opens the next offer")
	build.choose(2, rng)
	_check(build.choices.is_empty() and build.total_xp == 20, "two selections consume precisely two levels")
	build.weapons[RunBuild.ARCANE] = 8
	build.passives[RunBuild.TOME] = 5
	_check(not build.evolved(RunBuild.ARCANE) and RunBuild.ARCANE not in build.eligible(), "max weapon does not evolve early or offer rank nine")
	_check(build.shot_count(RunBuild.ARCANE) == 6 and build.weapon_damage(RunBuild.ARCANE) == 22, "Lv.8 arcane profile")
	build.passives[RunBuild.TOME] = 6
	_check(build.evolved(RunBuild.ARCANE) and is_equal_approx(build.cooldown(RunBuild.ARCANE), 1.05), "max tome evolves arcane and reduces cooldown")
	build.weapons[RunBuild.FIRE] = 8
	_check(build.shot_count(RunBuild.FIRE) == 3 and build.weapon_damage(RunBuild.FIRE) == 40, "Lv.8 fire profile")
	build.passives[RunBuild.CORE] = 6
	_check(build.evolved(RunBuild.FIRE) and build.fire_damage(15) == 29, "max fire core unlocks Supernova and amplifies lava damage")


func _test_weapon_rank_floor() -> void:
	var rng := RandomNumberGenerator.new()
	var build := RunBuild.new()
	build.level = 13
	build.weapons[RunBuild.ICE] = 3
	build.weapons[RunBuild.ARCANE] = 4
	build.passives[RunBuild.FROST] = 5
	build.choices.assign([RunBuild.ARCANE, RunBuild.FIRE, RunBuild.FROST])
	var rng_before := rng.state
	_check(build.choose(-1, rng) == &"" and build.weapons[RunBuild.ICE] == 3, "invalid card cannot advance weapons")
	_check(build.pending_weapon_floor() == 8 and build.choice_text(RunBuild.ARCANE).contains("升级至 Lv.8")
		and build.choice_text(RunBuild.FIRE).contains("获得 Lv.1"), "previews distinguish existing and new weapons")
	_check(build.choice_text(RunBuild.FROST).contains("立即进化：绝对零度"), "passive previews count the same-choice weapon floor")
	build.choose(1, rng)
	_check(build.weapons[RunBuild.FIRE] == 1 and build.weapons[RunBuild.ICE] == 8 and build.weapons[RunBuild.ARCANE] == 8,
		"choosing a new weapon catches up existing weapons only")
	_check(build.level == 13 and build.total_xp == 0 and rng.state == rng_before, "catch-up has no extra XP, levels or RNG draws")
	build.choices.assign([RunBuild.FROST])
	build.choose(0, rng)
	_check(build.weapons[RunBuild.FIRE] == 8 and build.evolved(RunBuild.ICE) and build.pending_weapon_floor() == 0,
		"the following choice catches up the acquired weapon without skipping the evolution conditions")
	build.level = 7
	build.weapons[RunBuild.ARCANE] = 4
	build.choices.assign([RunBuild.ARCANE])
	build.choose(0, rng)
	_check(build.weapons[RunBuild.ARCANE] == 5, "a deliberate weapon upgrade can outrun the floor")


func _test_new_weapon_guarantee() -> void:
	for level in range(5, 9):
		for seed_value in range(1, 65):
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var build := RunBuild.new()
			build.level = level - 1
			build.award(RunBuild.cost_for(level), rng, true)
			_check(build.choices[0] == RunBuild.ARCANE and build.focused_choice == RunBuild.ARCANE
				and build.choices.any(func(id: StringName) -> bool: return RunBuild.WEAPONS.has(id) and not build.weapons.has(id)),
				"Lv.%d seed %d retains its recommended card and a new weapon" % [level, seed_value])


func _test_upgrade_previews() -> void:
	var build := RunBuild.new()
	_check(build.choice_text(RunBuild.ARCANE).contains("伤害 15→16"), "arcane card displays the next rank's real damage change")
	_check(build.choice_text(RunBuild.WATER).contains("伤害 10 · 弹数 2"), "a new weapon previews its starting damage and payload count")
	build.weapons[RunBuild.ICE] = 2
	_check(build.choice_text(RunBuild.ICE).contains("Lv.5 弹数增至 4"), "a stat-neutral rank points to the next actual increase")
	build.weapons[RunBuild.ICE] = 7
	_check(build.choice_text(RunBuild.ICE).contains("命中减速") and not build.choice_text(RunBuild.ICE).contains("立即进化"), "base cap tells the player what unlocks without its passive")
	build.passives[RunBuild.FROST] = 6
	var ice_preview := build.choice_text(RunBuild.ICE)
	_check(ice_preview.contains("立即进化：绝对零度") and ice_preview.contains("全屏冻结"), "weapon rank triggers the evolution preview when the matching passive is ready")
	build.weapons[RunBuild.ICE] = 8
	build.passives[RunBuild.FROST] = 5
	var passive_preview := build.choice_text(RunBuild.FROST)
	_check(passive_preview.contains("立即进化：绝对零度"), "last passive rank previews evolution with a capped weapon")
	_check(build.weapons[RunBuild.ICE] == 8 and build.passives[RunBuild.FROST] == 5 and not build.evolved(RunBuild.ICE), "reading the preview never mutates the build")


func _test_opening_weapon_offers() -> void:
	var rng := RandomNumberGenerator.new()
	for starting: StringName in RunBuild.WEAPONS:
		for seed_value in range(1, 33):
			for target_level in range(2, RunBuild.FOCUSED_OFFER_LEVEL):
				rng.seed = seed_value
				var build := RunBuild.new()
				build.level = target_level - 1
				build.weapons.assign({starting: 1})
				build.character_luck = 0.15 if seed_value % 2 == 0 else 0.0
				build.award(RunBuild.cost_for(target_level), rng)
				var offered := build.choices.any(func(id: StringName) -> bool: return RunBuild.WEAPONS.has(id))
				_check(offered, "opening levels offer a weapon or upgrade while only one is equipped")
				_check(build.choices.size() == 3 and build.choices[0] != build.choices[1] and build.choices[0] != build.choices[2] and build.choices[1] != build.choices[2], "opening options remain distinct")
				_check(build.focused_choice == &"", "opening variety does not use the evolution recommendation")
	var capped := RunBuild.new()
	capped.weapons[RunBuild.ARCANE] = RunBuild.WEAPON_CAP
	capped.award(RunBuild.cost_for(2), rng)
	_check(RunBuild.ARCANE not in capped.choices and capped.choices.any(func(id: StringName) -> bool: return RunBuild.WEAPONS.has(id)), "an opening offer never exceeds the existing weapon's rank cap")


func _test_focused_offers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var build := RunBuild.new()
	build.level = RunBuild.FOCUSED_OFFER_LEVEL - 1
	build.weapons[RunBuild.FIRE] = 2
	build.passives[RunBuild.CORE] = 1
	for i in range(11):
		var expected := RunBuild.FIRE if i < 6 else RunBuild.CORE
		build.award(RunBuild.cost_for(build.level + 1), rng)
		_check(build.choices.size() == 3 and build.choices[0] == expected and build.choices.count(expected) == 1, "first offer follows the closest evolution without duplicating the random slots")
		build.choose(0, rng)
	_check(build.evolved(RunBuild.FIRE) and build.weapons[RunBuild.ARCANE] == 8, "following the offered path also catches up the starting weapon")
	build.passives.erase(RunBuild.CORE)
	build.weapons[RunBuild.ARCANE] = 7
	for id in [RunBuild.TOME, RunBuild.FANG, RunBuild.MAGNET, RunBuild.MASK, RunBuild.TIDE, RunBuild.FROST]:
		build.passives[id] = 1
	build.award(RunBuild.cost_for(build.level + 1), rng)
	_check(build.choices[0] == RunBuild.ARCANE and RunBuild.CORE not in build.choices, "a full passive inventory cannot be bypassed by the focused offer")
	build.choose(0, rng)
	build.weapons[RunBuild.ARCANE] = RunBuild.WEAPON_CAP
	build.weapons[RunBuild.ICE] = RunBuild.WEAPON_CAP
	build.passives[RunBuild.TOME] = 6
	build.passives[RunBuild.FROST] = 6
	build.award(RunBuild.cost_for(build.level + 1), rng)
	_check(build.choices.size() == 3 and build.focused_choice == &"" and RunBuild.TOME not in build.choices and RunBuild.FIRE not in build.choices, "all exhausted or blocked evolutions fall back to ordinary picks")


func _test_passive_free_offers() -> void:
	var checked_replacement := false
	var checked_normal_offer := false
	for can_heal in [false, true]:
		for seed_value in range(1, 65):
			var normal_rng := RandomNumberGenerator.new()
			normal_rng.seed = seed_value
			var naked_rng := RandomNumberGenerator.new()
			naked_rng.seed = seed_value
			var normal := RunBuild.new()
			var naked := RunBuild.new()
			for build: RunBuild in [normal, naked]:
				build.level = 17
				build.weapons[RunBuild.ARCANE] = RunBuild.WEAPON_CAP
			# This passive does not change the eligible IDs or the Arcane recommendation.
			normal.passives[RunBuild.TATTOO] = 1
			normal.award(RunBuild.cost_for(18), normal_rng, can_heal)
			naked.award(RunBuild.cost_for(18), naked_rng, can_heal)
			_check(normal_rng.state == naked_rng.state, "the passive-free offer does not advance the combat RNG")
			var normal_has_alternative := normal.choices.any(func(id: StringName) -> bool: return not RunBuild.PASSIVES.has(id))
			if normal_has_alternative:
				checked_normal_offer = true
				_check(naked.choices == normal.choices, "existing non-passive alternatives leave the entire offer intact")
				continue
			checked_replacement = true
			_check(naked.choices.size() == 3 and naked.choices.slice(0, 2) == normal.choices.slice(0, 2), "a forced passive offer preserves the first two cards")
			var option := naked.choices.back() as StringName
			_check(not RunBuild.PASSIVES.has(option) and (can_heal or option != RunBuild.HEAL), "a passive-free run has an actual non-passive choice")
			_check(naked.focused_choice == normal.focused_choice and naked.focused_choice == naked.choices[0], "the recommended passive is still offered")
			naked.choose(2, naked_rng, can_heal)
			_check(naked.passives.is_empty(), "taking the alternative does not award a passive")
	_check(checked_replacement and checked_normal_offer, "fixtures exercise both natural and corrected offers")


func _test_healing_offers(arena: Node) -> void:
	arena.set_physics_process(false)
	var rng := RandomNumberGenerator.new()
	var seed_value := 0
	for candidate in range(1, 300):
		rng.seed = candidate
		var build := RunBuild.new()
		build.award(5, rng)
		if RunBuild.HEAL in build.choices:
			seed_value = candidate
			break
	_check(seed_value != 0, "fixture finds a seed eligible for an opening heal")
	arena._build = RunBuild.new()
	arena._rng.seed = seed_value
	arena._player.hp = 100
	arena._award_xp(5)
	_check(RunBuild.HEAL not in arena._build.choices and arena._build.choices.size() == 3, "full health keeps three cards without a wasted healing option")
	var full_health: Array[StringName] = arena._build.choices.duplicate()
	var full_draw_state: int = arena._rng.state
	paused = false
	arena._upgrade_menu.hide()
	arena._build = RunBuild.new()
	arena._rng.seed = seed_value
	arena._player.hp = 80
	arena._time = 25.0
	arena._award_xp(5)
	arena._update_hud()
	var heal_index: int = arena._build.choices.find(RunBuild.HEAL)
	_check(heal_index >= 0 and arena._upgrade_menu._buttons[heal_index].text.contains("20 点生命"), "at 80 HP the same seed shows the actual capped healing of 20")
	for i in range(full_health.size()):
		if i != heal_index:
			_check(full_health[i] == arena._build.choices[i], "healthy replacement does not redraw the other valid cards")
	_check(arena._rng.state == full_draw_state, "replacement uses no additional randomness from combat")
	if heal_index >= 0:
		await _preview(4)
	paused = false
	arena._upgrade_menu.hide()

	var capped := RunBuild.new()
	for id: StringName in RunBuild.WEAPONS.keys().slice(0, RunBuild.MAX_SLOTS):
		capped.weapons[id] = RunBuild.WEAPON_CAP
	for id: StringName in RunBuild.PASSIVES.keys().slice(0, RunBuild.MAX_SLOTS):
		capped.passives[id] = RunBuild.PASSIVES[id][2]
	capped.perks.assign(RunBuild.PERKS.keys())
	arena._build = capped
	arena._player.hp = 80
	arena._award_xp(35)
	_check(paused and capped.choices.size() == 1 and capped.choices[0] == RunBuild.HEAL, "an injured maxed build can still heal")
	arena._choose_upgrade(0)
	_check(arena._player.hp == 100 and capped.level == 4 and capped.xp == 0 and capped.total_xp == 35, "overflow still levels a full-health maxed build without losing experience")
	_check(capped.choices.is_empty() and not paused and not arena._upgrade_menu.visible, "back-to-back levels do not queue another heal or get stuck on an empty modal")
	capped.level = 1
	capped.total_xp = 0
	arena._player.hp = 40
	arena._award_xp(35)
	arena._choose_upgrade(0)
	_check(arena._player.hp == 70 and paused and capped.choices == [&"heal"] and arena._upgrade_menu._buttons[0].text.contains("30 点生命"), "an overflow choice can still heal if the first card leaves the player injured")
	arena._choose_upgrade(0)
	_check(arena._player.hp == 100 and capped.choices.is_empty() and not paused, "the second heal consumes its level and does not add another empty choice")
	_test_same_frame_pickups(arena, seed_value, full_health, full_draw_state, capped)


func _test_same_frame_pickups(arena: Node, seed_value: int, full_health: Array[StringName], full_draw_state: int, capped: RunBuild) -> void:
	for pending: Node3D in arena._field_items:
		pending.queue_free()
	arena._field_items.clear()
	var at: Vector3 = arena._player.position
	for hp: int in [40, 80]:
		for potion_first: bool in [true, false]:
			arena._build = RunBuild.new()
			arena._rng.seed = seed_value
			arena._player.hp = hp
			arena._xp_cache.bank(at + Vector3.RIGHT * 15.0, 5)
			var kinds: Array[StringName] = [arena.HEAL_POTION, arena.MAGNET_FLOWER]
			if potion_first:
				kinds.reverse()
			for id in kinds:
				arena._drop_field_item(at, id)
			arena._tick_field_items()
			var expected := mini(hp + 50, 100)
			var label := "starting at %d HP, first pickup is %s" % [hp, kinds.back()]
			_check(arena._player.hp == expected and arena._build.total_xp == 5 and arena._field_items.is_empty() and arena._xp_cache.is_empty(), "both items settle once: " + label)
			var heal_index: int = arena._build.choices.find(RunBuild.HEAL)
			if expected == 100:
				_check(heal_index < 0 and arena._build.choices == full_health, "same-frame full health replaces only the heal card: " + label)
			else:
				_check(heal_index >= 0 and arena._upgrade_menu._buttons[heal_index].text.contains("10 点生命"), "same-frame partial healing shows only missing health: " + label)
			_check(paused and arena._upgrade_menu.visible and arena._rng.state == full_draw_state, "same-frame pickups keep the level and deterministic draw: " + label)
			paused = false
			arena._upgrade_menu.hide()
	capped.level = 1
	capped.total_xp = 0
	arena._build = capped
	arena._player.hp = 80
	arena._xp_cache.bank(at + Vector3.RIGHT * 15.0, 35)
	arena._drop_field_item(at, arena.HEAL_POTION)
	arena._drop_field_item(at, arena.MAGNET_FLOWER)
	arena._tick_field_items()
	_check(capped.total_xp == 35 and capped.level == 4 and capped.xp == 0, "a capped build receives all cached XP on the same frame as a healing pickup")
	_check(arena._player.hp == 100 and capped.choices.is_empty() and not paused and not arena._upgrade_menu.visible, "same-frame healing never pauses a capped build with no useful offers")
	paused = false
	arena._upgrade_menu.hide()


func _test_focused_card(arena: Node) -> void:
	arena.set_physics_process(false)
	var build := RunBuild.new()
	build.level = RunBuild.FOCUSED_OFFER_LEVEL - 1
	build.award(RunBuild.cost_for(build.level + 1), arena._rng)
	arena._upgrade_menu.display(build)
	var cards: Array[Button] = arena._upgrade_menu._buttons
	_check(cards[0].text.begins_with("1 · 推荐强化") and cards[1].text.begins_with("2\n") and cards[2].text.begins_with("3\n"), "only the guided card carries a visible label")
	await _preview(2)
	arena._upgrade_menu.hide()


func _test_preview_card_layout(arena: Node) -> void:
	var build := RunBuild.new()
	build.level = 13
	build.weapons[RunBuild.ARCANE] = 6
	build.weapons[RunBuild.ICE] = 7
	build.passives[RunBuild.FROST] = 5
	build.choices.assign([RunBuild.ARCANE, RunBuild.WATER, RunBuild.FROST])
	build.focused_choice = RunBuild.FROST
	arena._upgrade_menu.display(build)
	await process_frame
	var buttons: Array[Button] = arena._upgrade_menu._buttons
	_check(arena._upgrade_menu._heading.text.contains("已有武器至少 Lv.8")
		and root.get_visible_rect().encloses(arena._upgrade_menu._heading.get_global_rect()),
		"the floor is visible without widening the upgrade panel")
	for button in buttons:
		_check(button.size.x == 132.0 and button.size.y == 92.0, "weapon and evolution previews stay inside the regular card dimensions")
	_check(buttons[2].text.contains("推荐强化") and buttons[2].text.contains("绝对零度"), "the actual passive card displays the recommendation and immediate evolution")
	_check_weapon_card_bounds(buttons[0])
	await _preview(5)
	arena._upgrade_menu.hide()


func _test_long_upgrade_card_layout(arena: Node) -> void:
	var build := RunBuild.new()
	build.level = 12
	build.choices.assign([RunBuild.AFTERMATH, RunBuild.FORESIGHT, RunBuild.FANG])
	arena._upgrade_menu.display(build)
	await process_frame
	await process_frame
	var viewport := root.get_visible_rect()
	var buttons: Array[Button] = arena._upgrade_menu._buttons
	for index in range(buttons.size()):
		var button := buttons[index]
		var card := button.get_global_rect()
		_check(viewport.encloses(card) and card.size.x == 132.0,
			"long upgrade descriptions cannot widen or push card %d off the logical canvas" % (index + 1))
		_check(button.text.ends_with(build.choice_text(build.choices[index])) and not button.clip_text,
			"the complete upgrade description is retained for card %d" % (index + 1))
		_check(button.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and card.size.y >= button.get_minimum_size().y,
			"wrapped lines fit within the card's available height")
	_check(buttons[0].has_focus() and buttons[0].get_node(buttons[0].focus_neighbor_right) == buttons[1],
		"long descriptions keep all choices in the existing focus route")
	arena._upgrade_menu.hide()


func _check_weapon_card_bounds(card: Button) -> void:
	var font := card.get_theme_font("font")
	var font_size := card.get_theme_font_size("font_size")
	for weapon: StringName in RunBuild.WEAPONS:
		var probe := RunBuild.new()
		var passive: StringName = RunBuild.WEAPONS[weapon][1]
		var passive_cap: int = RunBuild.PASSIVES[passive][2]
		probe.passives[passive] = passive_cap - 1
		for rank in range(RunBuild.WEAPON_CAP):
			probe.weapons.erase(weapon)
			if rank > 0:
				probe.weapons[weapon] = rank
			var text := "1 · 推荐强化\n\n" + probe.choice_text(weapon)
			var size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
			_check(size.x <= card.size.x and size.y <= card.size.y, "rank %d for %s fits without wrapping" % [rank + 1, weapon])
		probe.weapons[weapon] = RunBuild.WEAPON_CAP
		var evolution := "1 · 推荐强化\n\n" + probe.choice_text(passive)
		var size := font.get_multiline_string_size(evolution, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		_check(size.x <= card.size.x and size.y <= card.size.y, "the evolution triggered by a final passive rank fits the card")


func _test_pickup_and_choices(arena: Node) -> void:
	arena._rng.seed = 68
	arena._drop_xp(Vector3.ZERO, 5)
	await _ticks(4)
	_check(paused and arena._upgrade_menu.visible and arena._build.level == 2, "picking up a medium XP gem opens the modal")
	var clock: float = arena._time
	var menu: Control = arena._upgrade_menu
	_check(menu._panel.position.y > menu.PANEL_AT.y and menu._buttons[0].has_focus() and not menu._buttons[0].disabled, "cards enter below their resting position with an immediately available selection")
	Input.action_press(&"pause")
	await _ticks(2)
	Input.action_release(&"pause")
	await _ticks(2)
	_check(paused and is_equal_approx(arena._time, clock), "Escape does not bypass the upgrade decision")
	await _ticks(12)
	_check(menu._panel.position == menu.PANEL_AT and arena._time == clock, "popup animates independently of the paused simulation")
	await _preview()
	var option: StringName = arena._build.choices[0]
	Input.action_press(&"upgrade_1")
	await _ticks(2)
	Input.action_release(&"upgrade_1")
	await _ticks(2)
	_check(not paused and not arena._upgrade_menu.visible and arena._build.choices.is_empty(), "keyboard selects and resumes simulation")
	if option == RunBuild.HEAL:
		_check(arena._player.hp == 100, "healing is capped at max HP")
	elif RunBuild.WEAPONS.has(option):
		_check(arena._build.weapons[option] > (1 if option == RunBuild.ARCANE else 0), "selection applies its weapon")
	elif RunBuild.PASSIVES.has(option):
		_check(arena._build.passives[option] == 1, "selection applies its passive")
	elif RunBuild.PERKS.has(option):
		_check(option in arena._build.perks, "selection applies its perk")
	_check(not arena._hud._evolution_burst.visible, "ordinary upgrade does not flash")


func _test_spawn_step_when_upgrade_pauses() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://progression-wave-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 68
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	_clear_fight(arena)
	const STEP := 1.0 / 60.0
	const WAVE_AT := 360.0
	arena._time = WAVE_AT - STEP
	arena._enemy_director._elite_wave = 1
	for kind in EnemyCatalog.WAVES:
		arena._enemy_director._next_wave[kind] = INF
	arena._goblin_at = INF
	arena._spawn_wait = STEP * 0.5
	arena._storm.next_impact = INF
	arena._drop_xp(arena._player.position, 5)
	arena._physics_process(STEP)
	_check(paused and arena._upgrade_menu.visible and arena._time == WAVE_AT, "a real pickup opens a card at the 6:00 wave boundary")
	var wave: Array = arena._enemies.filter(func(enemy: Node) -> bool: return enemy.wave_chest and enemy.kind == &"gargoyle")
	_check(wave.size() == 1 and arena._enemy_director._elite_wave == 2, "the fixed chest wave spawns on the step that opens the popup")
	_check(arena._enemies.any(func(enemy: Node) -> bool: return enemy.kind == &"skeleton") and arena._spawn_wait > STEP,
		"the same step accounts for already due ordinary spawns")
	var count: int = arena._enemies.size()
	arena._physics_process(STEP)
	_check(arena._time == WAVE_AT and arena._enemies.size() == count, "waiting for a card does not advance or duplicate the waves")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(not paused and arena._enemies.size() == count and arena._enemy_director._elite_wave == 2,
		"resuming the deferred weather step does not spawn the same wave again")
	arena.queue_free()
	await process_frame


func _test_evolution_feedback(arena: Node) -> void:
	arena.set_physics_process(false)
	_clear_fight(arena)
	arena._player.position = Vector3.ZERO
	arena._update_camera(1.0)
	arena._build = RunBuild.new()
	arena._build.weapons[RunBuild.ARCANE] = 8
	arena._build.passives[RunBuild.TOME] = 5
	arena._build.choices.append(RunBuild.TOME)
	arena._upgrade_menu.display(arena._build)
	arena._choose_upgrade(0)
	var hud: CanvasLayer = arena._hud
	var started: float = arena._time
	var glow: ColorRect = hud._evolution_burst
	_check(glow.visible and "奥术风暴" in hud.evolution.text and not arena._upgrade_menu.visible, "real rank change triggers one evolution glow and shows the evolved name")
	hud.flash_meteor(started)
	arena._update_hud()
	var shader := glow.material as ShaderMaterial
	_check(shader.get_shader_parameter(&"global_strength") == 0.0, "meteor flash suppresses the overlapping global part of the glow")
	arena._time = started + 0.16
	arena._update_hud()
	_check(glow.visible and shader.get_shader_parameter(&"progress") > 0.0, "evolution glow expands while playing")
	await _preview(1)
	arena._time = started + hud.EVOLUTION_SECONDS + 0.01
	arena._update_hud()
	_check(not glow.visible and hud.evolution.visible, "glow expires without removing the evolution message")
	arena.set_physics_process(true)


func _test_chest_evolutions(arena: Node) -> void:
	arena.set_physics_process(false)
	var hud: CanvasLayer = arena._hud
	arena._time += 4.0
	arena._build = RunBuild.new()
	arena._build.weapons.assign({RunBuild.ARCANE: 8, RunBuild.FIRE: 8})
	arena._build.passives.assign({RunBuild.TOME: 5, RunBuild.CORE: 5, RunBuild.TIDE: 6, RunBuild.FROST: 6, RunBuild.TATTOO: 6, RunBuild.STORM_EYE: 6})
	arena._journal.values.erase("seen.evolution.arcane")
	arena._journal.values.erase("seen.evolution.fire")
	var at: Vector3 = arena._player.position
	var elite: Node3D = arena._gem(at + Vector3.UP * 0.28, Color.WHITE, 0.44)
	elite.set_meta("elite", true)
	arena._boss_treasures.append(elite)
	var boss: Node3D = arena._gem(at + Vector3.UP * 0.28, Color.WHITE, 0.52)
	var boss_rewards: Array[StringName] = [RunBuild.TOME]
	boss.set_meta("items", boss_rewards)
	arena._boss_treasures.append(boss)
	arena._tick_treasures()
	arena._player.hp = 40
	arena._drop_field_item(at, arena.HEAL_POTION)
	arena._tick_field_items()
	arena._update_hud()
	_check(arena._boss_treasures.is_empty() and arena._build.evolved(RunBuild.ARCANE) and arena._build.evolved(RunBuild.FIRE), "boss and elite chest pickups evolve separate weapons in one tick")
	_check(arena._journal.values.has("seen.evolution.arcane") and arena._journal.values.has("seen.evolution.fire"), "chest evolutions are recorded just like upgrade choices")
	_check(hud._evolution_burst.visible and "奥术风暴" in hud.evolution.text and "超新星" in hud.evolution.text and arena._player.hp == 90, "a simultaneous potion does not replace either evolution name or lose its effect")
	await _preview(3)
	arena._time += 0.1
	hud.show_notice("下一帧提示", arena._time)
	_check(hud.evolution.text == "下一帧提示", "later notices still update normally")
	arena.set_physics_process(true)


func _test_evolution_discard() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://discard-evolution-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await process_frame
	var build: RunBuild = arena._build
	build.weapons[RunBuild.ARCANE] = 8
	build.passives[RunBuild.TOME] = 6
	build.passives[RunBuild.BOOTS] = 2
	arena._tick_weapons(0.0)
	var old_orbs: Array = arena._orbiters.duplicate()
	_check(old_orbs.size() == 8, "evolution starts eight live ring orbs")
	_check(arena._discard_passive(1) and build.evolved(RunBuild.ARCANE) and arena._orbiters.size() == 8, "discarding an unrelated passive leaves the evolution active")
	_check(arena._discard_passive(0) and not build.evolved(RunBuild.ARCANE) and arena._orbiters.is_empty(), "removing the matching passive immediately releases the ring")
	for orb: Sprite3D in old_orbs:
		_check(not orb.visible and orb.is_queued_for_deletion(), "expired evolution visuals stop drawing in the same frame")
	_check(arena._hud.evolution.text.contains("奥术风暴") and arena._hud.evolution.text.contains("奥术飞弹"), "discard notice identifies both spell forms")
	var target: Node = arena._spawn(&"troll", Vector3(3.0, 0, 0))
	arena._player.cooldown = 0.0
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 6 and arena._shots[0].target == target, "the next cast at the unchanged weapon rank fires six guided missiles")
	build.passives[RunBuild.TOME] = 6
	arena._tick_weapons(0.0)
	_check(arena._orbiters.size() == 8 and arena._shots.size() == 6, "evolution can return without cancelling already emitted projectiles")
	build.weapons[RunBuild.FIRE] = 8
	build.passives[RunBuild.CORE] = 6
	arena._spawn_shot(RunBuild.FIRE, null, Vector3.RIGHT)
	var launched: Variant = arena._shots.back()
	_check(arena._discard_passive(1) and launched.burn_seconds == 8.0, "an emitted fireball retains the form it had at launch")
	arena._explode(launched, Vector3(-5.0, 0, 3.0))
	arena._remove_shot(arena._shots.size() - 1)
	arena._spawn_shot(RunBuild.FIRE, null, Vector3.RIGHT)
	_check(arena._fire_zones.size() == 1 and arena._fire_zones[0].duration == 8.0 and arena._shots.back().burn_seconds == 2.0, "created fire keeps its lifetime while future projectiles use the base form")
	arena.queue_free()
	await process_frame


func _test_live_weapons(arena: Node) -> void:
	arena._build = RunBuild.new()
	arena._build.weapons[RunBuild.FIRE] = 1
	arena._player.cooldown = 999.0
	arena._spawn(&"skeleton", Vector3(2.4, 0, 0))
	arena._spawn(&"skeleton", Vector3(2.65, 0, 0.75))
	await _ticks(20)
	_check(arena._enemies.is_empty() and arena._kills == 2 and arena._fire_zones.is_empty(), "Lv.1 fireball deals AoE without spawning a burn zone")
	_clear_fight(arena)
	var count: int = arena._kills
	arena._build.weapons[RunBuild.ARCANE] = 8
	arena._build.passives[RunBuild.TOME] = 6
	arena._build.weapons.erase(RunBuild.FIRE)
	arena._spawn(&"skeleton", Vector3(1.75, 0, 0))
	await _ticks(24)
	_check(arena._orbiters.size() == 8 and arena._kills == count + 1, "Arcane Storm deploys eight orbs and deals live damage")

	_clear_fight(arena)
	arena._build.weapons[RunBuild.FIRE] = 8
	arena._build.passives[RunBuild.CORE] = 6
	var at := Vector3(-2.5, 0, 0)
	arena._spawn(&"skeleton", at)
	arena._fire_cooldown = 0.0
	await _ticks(16)
	_check(arena._fire_zones.size() == 1 and arena._fire_zones[0].duration == 8.0, "Supernova leaves an eight-second lava zone")
	var zone: Node3D = arena._fire_zones[0]
	arena._fire_burst.clear()
	arena._fire_cooldown = 999.0
	var center := Vector3(zone.position.x, 0, zone.position.z)
	arena._player.position = center + Vector3.BACK * 3.5
	arena._spawn(&"skeleton", center)
	# Drive the zone while leaving target positions fixed to isolate the lava tick.
	var hp: int = arena._player.hp
	arena._time = zone.started_at + 1.0
	arena._tick_fire_zones()
	_check(arena._enemies.is_empty() and arena._player.hp == hp, "weapon lava damages enemies, not the player")
	arena._time = zone.started_at + 8.0
	arena._tick_fire_zones()
	_check(arena._fire_zones.is_empty(), "lava expires")


func _test_enemy_xp_scaling(arena: Node) -> void:
	_clear_fight(arena)
	arena._time = 299.99
	var early: Node = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._time = 300.0
	arena._damage_enemy(early, early.hp)
	_check(_orb_values(arena) == [1], "an enemy keeps the reward from its spawn tier after the clock crosses a boundary")
	_clear_fight(arena)
	var troll: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._damage_enemy(troll, troll.hp)
	_check(_orb_values(arena) == [20, 5, 1, 1], "5-minute troll drops exactly 27 XP in supported denominations")
	_clear_fight(arena)
	arena._time = 1200.0
	var late: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._damage_enemy(late, late.hp)
	_check(_orb_values(arena) == [20, 20, 20, 20, 20, 20], "late enemy reward preserves the full eightfold XP with compact large gems")


func _orb_values(arena: Node) -> Array[int]:
	var result: Array[int] = []
	for orb: Node3D in arena._orbs:
		result.append(orb.get_meta("xp"))
	return result


func _clear_fight(arena: Node) -> void:
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	for shot: Variant in arena._shots:
		shot.view.queue_free()
	arena._shots.clear()
	for orb: Node in arena._orbs:
		orb.queue_free()
	arena._orbs.clear()


func _preview(slot := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(args[slot]) == OK, "upgrade preview renders")


func _ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
