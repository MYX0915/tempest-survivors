extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const LOBBY := preload("res://game/expedition_menu.tscn")
const Characters = preload("res://game/characters.gd")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Profile = preload("res://game/profile.gd")
const Ruins = preload("res://game/ruins.gd")
const PixelUi = preload("res://game/pixel_ui.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")

var issues: Array[String] = []
var profile_path: String
var _capture_path := ""
var _shadow_capture_path := ""
var _frost_capture_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	profile_path = "user://character-smoke-%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(profile_path)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_capture_path = args[0]
		_shadow_capture_path = args[1] if args.size() > 1 else ""
		_frost_capture_path = args[4] if args.size() > 4 else ""
	await _test_unlocks()
	await _test_revivals()
	await _test_roster_routes()
	await _test_traits()
	await _test_nyssa_water_footing()
	await _test_kane_meteor_expiry_frame()
	await _test_full_equipment()
	var shadow := await _fixture(Characters.VEYL)
	await _test_shadow_step(shadow)
	await _cleanup(shadow)
	await _test_shadow_step_after_quake_revival()
	await _test_talent_effects_on_final_kill(Characters.VEYL, false)
	await _test_talent_effects_on_final_kill(Characters.VEYL, true)
	await _test_talent_effects_on_final_kill(Characters.GARETH, false)
	await _test_talent_effects_on_final_kill(Characters.GARETH, true)
	DirAccess.remove_absolute(profile_path)
	for issue in issues:
		printerr("FAIL: ", issue)
	if issues.is_empty():
		print("PASS: seven playable profiles and talents, collision-safe Shadow Step on keyboard and gamepad, persistent unlocks, drops, revivals, roster UI and scene routing.")
	root.get_node("DesktopShutdown").request_close(0 if issues.is_empty() else 1)


func _test_unlocks() -> void:
	var save := _profile()
	_check(save.unlocked_characters == [Characters.MAUD], "brand-new save starts with Maud only")
	var locked := await _fixture(Characters.KANE)
	_check(locked.character == Characters.MAUD, "arena rejects a locked character from a direct route")
	await _cleanup(locked)
	_check(save.credit_stardust(4999) == OK and Characters.NYSSA not in save.unlocked_characters, "4,999 Stardust is below Nyssa's threshold")
	_check(save.unlock_map(Biomes.WASTES) == OK and save.stardust == 3999 and save.lifetime_stardust == 4999, "spending does not erase lifetime Stardust")
	_check(save.credit_stardust(1) == OK and save.stardust == 4000 and Characters.NYSSA in save.unlocked_characters, "Nyssa unlocks at 5,000 lifetime Stardust")
	_check(save.record_wastes_kills(4999) == OK, "previous Wastes kills persist")
	var wastes := await _fixture(Characters.MAUD, Biomes.WASTES)
	var foe: Node = wastes._spawn(&"skeleton", Vector3.ZERO)
	wastes._damage_enemy(foe, foe.hp)
	wastes._finish_run()
	_check(Characters.KANE in _profile().unlocked_characters and _profile().wastes_kills == 5000, "real Wastes kill completes Kane unlock at settlement")
	wastes._flush_wastes_kills()
	_check(_profile().wastes_kills == 5000, "leaving a settled run does not record kills twice")
	await _cleanup(wastes)
	var frost := await _fixture(Characters.MAUD, Biomes.FROST)
	frost._time = 899.99
	frost._tick_boss(0.0)
	_check(Characters.AISHA not in _profile().unlocked_characters, "Aisha not before 15:00")
	frost._time = 900.0
	frost._tick_boss(0.0)
	_check(Characters.AISHA in _profile().unlocked_characters, "Frost survival unlocks Aisha")
	await _cleanup(frost)
	var harmed := await _fixture(Characters.MAUD)
	harmed._player.hp = 47
	harmed._loot_rng.seed = _seed_below(0.05)
	var mob: Node = harmed._spawn(&"skeleton", Vector3.ZERO)
	harmed._damage_enemy(mob, mob.hp)
	_check(harmed._field_items.size() == 1, "small enemy death can drop a real potion")
	harmed._tick_field_items()
	_check(harmed._player.hp == 97 and harmed._healing_item_used, "collecting a potion restores half maximum HP and marks the run")
	harmed._time = 1200.0
	harmed._final_cleared = true
	harmed._finish_run()
	_check(Characters.VEYL not in _profile().unlocked_characters, "potion use does not meet Veyl's alternate unlock")
	await _cleanup(harmed)
	await _test_shop_potion_prevents_clean_unlock()
	var clean := await _fixture(Characters.MAUD)
	clean._time = 1200.0
	clean._final_cleared = true
	clean._finish_run()
	_check(Characters.VEYL in _profile().unlocked_characters, "clean victory unlocks Veyl")
	await _cleanup(clean)
	save = _profile()
	_check(save.credit_stardust(100, Characters.ROLAND) == OK, "boss character reward is available to the roster")


func _test_shop_potion_prevents_clean_unlock() -> void:
	var arena := await _fixture(Characters.MAUD)
	arena._time = 300.0
	arena._economy.advance(arena)
	_check(is_instance_valid(arena._economy.merchant), "clean-unlock fixture has a merchant")
	if is_instance_valid(arena._economy.merchant):
		arena._player.position = arena._economy.merchant.position.slide(Vector3.UP)
		arena._coins = 100
		arena._player.hp = 50
		arena._economy.buy(arena, &"heal")
		_check(arena._player.hp == 100 and arena._coins == 0, "the merchant sells a real potion")
		arena._time = 1200.0
		arena._confirm_final_clear(false)
		var save := _profile()
		_check(arena._settlement_won and Characters.VEYL not in save.unlocked_characters
			and not save.achievement_states.has("no_potion"), "a purchased potion disqualifies both clean-win rewards")
	await _cleanup(arena)


func _test_revivals() -> void:
	for i in range(5):
		var arena := await _fixture(Characters.MAUD)
		arena._loot_rng.seed = _seed_below(0.05)
		arena._roll_chest_item(Vector3.ZERO)
		arena._tick_field_items()
		_check(arena._has_revival, "revival can be rolled by a chest and picked up")
		arena._player.hp = 0
		arena._physics_process(0.0)
		_check(arena._player.hp == 50 and not arena._has_revival and arena._revival_used, "a lethal event consumes the cross and restores 50% HP")
		var save := _profile()
		_check(save.revivals == i + 1 and (Characters.GARETH in save.unlocked_characters) == (i == 4), "Gareth only unlocks at the fifth consumed cross")
		arena._roll_chest_item(Vector3.ZERO)
		_check(not arena._field_items.any(func(item: Node3D) -> bool: return item.get_meta("field_item") == arena.REVIVAL_CROSS), "no second cross after revival")
		arena._player.hp = 0
		arena._physics_process(0.0)
		_check(arena._run_finished and _profile().revivals == i + 1, "a second death ends the run and does not add another revival")
		await _cleanup(arena)


func _test_roster_routes() -> void:
	var lobby := LOBBY.instantiate()
	lobby.profile_path = profile_path
	root.add_child(lobby)
	current_scene = lobby
	await process_frame
	for card: Button in lobby._buttons:
		var font := card.get_theme_font("font")
		var font_size := card.get_theme_font_size("font_size")
		var content := card.size - card.get_theme_stylebox("normal").get_minimum_size()
		var lines := font.get_multiline_string_size(card.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		_check(font == PixelUi.FONT and font_size == 12 and lines.x <= content.x and lines.y <= content.y
			and card.size == Vector2(208, 68), "larger native map text fits within the original card")
	lobby._open_character_select()
	var selector: Node = lobby._character_select
	_check(selector._buttons.size() == 7 and selector.visible, "lobby displays all seven selectable cards")
	_check(lobby._home.is_ancestor_of(lobby._audio_control) and lobby._home.get_index() < selector.get_index() and lobby._home.get_index() < lobby._meta_menu.get_index(), "lobby controls are behind modal text")
	selector.display(Profile.new(), Characters.MAUD, &"")
	_test_roster_details(selector)
	selector.display(lobby._profile, Characters.MAUD, &"")
	_test_roster_details(selector)
	selector.handle_key(KEY_7)
	_check(not selector._confirm.disabled and selector._details.text.contains("150"), "Gareth shows the real preview and is selectable after unlock")
	_check(selector._appearance.visible, "true ending enables the Holy Armor cosmetic picker")
	selector._appearance.pressed.emit()
	selector._confirm.pressed.emit()
	if not _capture_path.is_empty():
		await RenderingServer.frame_post_draw
		var preview := root.get_texture().get_image()
		preview.resize(1440, 810, Image.INTERPOLATE_NEAREST)
		_check(preview.save_png(_capture_path) == OK, "lobby preview exported")
	lobby._close_character_select()
	lobby._select(0)
	await scene_changed
	_check(current_scene.character == Characters.GARETH and current_scene._player.max_hp == 150 and current_scene._player.sprite.texture == Characters.HOLY_ARMOR, "selected character and cosmetic enter the arena without changing stats")
	Input.action_press(&"restart")
	await scene_changed
	Input.action_release(&"restart")
	_check(current_scene.character == Characters.GARETH and current_scene.holy_armor, "restart retains character and cosmetic")
	Input.action_press(&"map_menu")
	await scene_changed
	Input.action_release(&"map_menu")
	_check(current_scene._character == Characters.GARETH and current_scene.profile_path == profile_path, "returning to the lobby retains character and profile")
	current_scene.queue_free()
	await process_frame


func _test_roster_details(selector: Node) -> void:
	for id in Characters.ORDER:
		selector._inspect(id)
		var detail: Label = selector._details
		var extent := detail.get_combined_minimum_size()
		_check(detail.get_theme_font("font") == PixelUi.FONT and detail.get_theme_font_size("font_size") == 12,
			"character description uses larger non-pixel text")
		_check(detail.position.y + extent.y <= selector._confirm.position.y - 4.0, "character detail fits above the action row")
		_check(detail.position.x + extent.x <= 456.0, "character detail fits inside the 480-pixel canvas with a right margin")


func _test_traits() -> void:
	for id in Characters.ORDER:
		var arena := await _fixture(id)
		var record: Dictionary = Characters.DATA[id]
		_check(arena._player.hp == record["hp"] and arena._hud.health.max_value == record["hp"], "%s starts with matching HP" % id)
		_check(arena._build.weapons.size() == 1 and arena._build.weapons.has(record["weapon"]), "%s starts with the specified weapon only" % id)
		_check(arena._player.sprite.texture == record["art"] and is_equal_approx(arena._build.character_luck, record["luck"]), "%s applies its portrait and luck" % id)
		Input.action_press(&"build")
		arena._update_hud()
		_check(arena._hud.equipment.visible and arena._hud.equipment.text.begins_with(record["name"]) and arena._hud.equipment.text.contains(record["trait"]), "%s shows its real identity and talent on the first equipment frame" % id)
		Input.action_release(&"build")
		arena._update_hud()
		match id:
			Characters.MAUD:
				_check(arena._hero.disaster_duration() == 1.15 and arena._hero.disaster_damage() == 0.9, "Maud applies her own weather scales")
				_check(not arena._hero.shadow_step(arena, Vector3.LEFT) and not arena._hud._shadow_step.visible, "Shadow Step is exclusive to Veyl")
			Characters.NYSSA:
				_test_nyssa(arena)
			Characters.KANE:
				_test_kane(arena)
			Characters.ROLAND:
				_test_roland(arena)
			Characters.AISHA:
				await _test_aisha(arena)
			Characters.VEYL:
				_test_veyl(arena)
			Characters.GARETH:
				_test_gareth(arena)
		await _cleanup(arena)


func _test_full_equipment() -> void:
	var arena := await _fixture(Characters.VEYL)
	var build: Build = arena._build
	build.level = 26
	build.weapons.clear()
	for id: StringName in [Build.ARCANE, Build.FIRE, Build.ICE, Build.CHAIN, Build.HOLY, Build.CURSE]:
		build.weapons[id] = Build.WEAPON_CAP
		var passive: StringName = Build.WEAPONS[id][1]
		build.passives[passive] = Build.PASSIVES[passive][2]
	build.perks.assign(Build.PERKS.keys())
	arena._passive_cursor = 2
	Input.action_press(&"build")
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var spells := hud.get("_equipment_spells") as Label
	if spells == null:
		_check(false, "full equipment fits separate side panels instead of covering the player")
	else:
		_check(hud.equipment.text.contains("【3 ") and not hud.equipment.text.contains("元素融合"), "numbered slots use the real passive order, not combat perks")
		_check(hud.equipment.text.count("◆") == 7 and hud.equipment.text.contains("◆ 卸下会解除进化"), "six active evolution requirements have a marker and a discard explanation")
		for id: StringName in build.weapons:
			_check(spells.text.contains(Build.WEAPONS[id][2]), "the spell panel names the actual evolved form")
		for id: StringName in build.perks:
			_check(spells.text.contains(build.title(id).trim_prefix("元素融合：")), "the panel retains every acquired perk")
		await process_frame
		var left: Rect2 = hud.equipment.get_parent().get_global_rect()
		var right: Rect2 = spells.get_parent().get_global_rect()
		_check(left.end.x < 224.0 and right.position.x > 256.0 and not left.intersects(right), "panels reserve a clear area around the player")
		_check(hud.equipment.get_minimum_size().y <= left.size.y and spells.get_minimum_size().y <= right.size.y, "all six passives, six spells and twelve perks fit the panels")
		var args := OS.get_cmdline_user_args()
		if args.size() > 2 and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(args[2]) == OK, "full equipment layout captured")
		arena._spawn_boss(Vector3(-4, 0, -2))
		arena._boss_intro = 0.0
		var lord: Node = arena._boss
		lord.hp = 1000
		lord.tick(0.01, arena._player.position)
		lord._next_acid = INF
		lord._clock = lord._next_charge
		lord.tick(0.01, arena._player.position)
		arena._update_hud()
		_check(hud._boss_compact.visible and hud._boss_compact.text.contains("石像鬼领主") and hud._boss_compact.text.contains("横移或绕墙") and hud._boss_bar.visible and not hud._control_hint.visible, "while reviewing equipment the live boss health and warning replace the bottom keyboard legend")
		_check(hud._boss_backdrop.get_global_rect().position.y >= maxf(left.end.y, right.end.y), "the boss bar no longer covers the bottom equipment lines")
		if args.size() > 3 and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(args[3]) == OK, "equipment leaves the boss status visible")
	Input.action_release(&"build")
	arena._update_hud()
	_check(not hud.equipment.visible, "releasing the equipment key hides the panel")
	if spells != null:
		_check(not hud._boss_compact.visible and hud._boss_title.visible and hud._control_hint.visible, "the full boss panel and keyboard legend return on release")
	await _cleanup(arena)


func _test_nyssa(arena: Node) -> void:
	var target: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._deal_spell_damage(target, 100, Build.WATER)
	_check(target.hp == 210 and is_equal_approx(arena._build.cooldown(Build.WATER), float(Build.WEAPONS[Build.WATER][7]) * 0.95), "Nyssa's attack and cooldown are applied")
	arena._player.position = Ruins.PUDDLES[0]
	arena._player.hp = 70
	arena._hero.advance(arena, 1.0)
	_check(arena._player.hp == 72, "Nyssa stacks water healing with innate regeneration")
	var rain: Node = arena._add_acid(Vector3.ZERO, false)
	rain.advance(rain.started_at + rain._age + 2.0)
	arena._player.lift_time = 0.5
	arena._deal_spell_damage(target, 100, Build.WATER)
	_check(target.hp == 30, "Nyssa's actual attack doubles in active rain even while lifted")
	arena._player.lift_time = 0.0
	var spell_pool := Vector3(128, 0, 128)
	arena._player.position = spell_pool
	arena._elemental._add_field(arena, spell_pool, 1.2, 1.0, 0, 101)
	var deadline: float = arena._elemental._fields[0].until
	arena._time = deadline - 0.5
	arena._player.hp = 70
	arena._hero._regen = 0.97
	arena._hero.advance(arena, 1.0 / 60.0)
	_check(arena._player.hp == 71, "Nyssa heals from an active spell pool")
	arena._time = deadline
	arena._player.hp = 70
	arena._hero._regen = 0.97
	arena._hero.advance(arena, 1.0 / 60.0)
	_check(arena._player.hp == 70, "an expired spell pool cannot heal Nyssa before the field cleanup")


func _test_nyssa_water_footing() -> void:
	var arena := await _fixture(Characters.NYSSA)
	var pool := Vector3(128, 0, 128)
	arena._elemental._add_field(arena, pool, 1.2, 1.0, 0, 101)
	arena._volumes.start(arena, Storm.FLOOD, Vector3(-128, 0, -128), 1.0)
	var flood = arena._volumes._floods[0]
	_check_nyssa_water_bonus(arena, Ruins.PUDDLES[0], "map puddle")
	_check_nyssa_water_bonus(arena, pool, "spell pool")
	arena._time = flood.starts + 10.0
	arena._volumes.sync_flood_fronts(arena._time)
	var flooded_at: Vector3 = flood.origin + Vector3.RIGHT * 14.0
	_check(arena._volumes.flooded(flooded_at) and not arena._terrain.natural_water_at(flooded_at), "temporary flood provides the only water at the test point")
	_check_nyssa_water_bonus(arena, flooded_at, "temporary flood")
	await _cleanup(arena)


func _check_nyssa_water_bonus(arena: Node, at: Vector3, label: String) -> void:
	arena._player.position = at
	arena._player.hp = 70
	arena._player.lift_time = 0.5
	arena._hero._regen = 0.0
	_check(arena._is_water_at(at), "the water is active: " + label)
	arena._hero.advance(arena, 1.0)
	_check(arena._player.hp == 70 and is_equal_approx(arena._hero._regen, 0.9),
		"above water, Nyssa keeps only her innate regeneration: " + label)
	arena._player.advance(Vector3.ZERO, 0.0, 0.5)
	arena._player.hp = 70
	arena._hero._regen = 0.0
	arena._hero.advance(arena, 1.0)
	_check(arena._player.hp == 72 and is_equal_approx(arena._hero._regen, 0.7),
		"landing in water immediately restores the bonus: " + label)


func _test_kane(arena: Node) -> void:
	var target: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._deal_spell_damage(target, 100, Build.FIRE)
	_check(target.hp == 162, "Kane's initial fire damage includes the 25% talent and attack stat")
	arena._hit_player_with_disaster(40, true)
	_check(arena._player.hp == 130, "Kane ignores damaging ground fire")
	arena._hit_player_with_disaster(40)
	_check(arena._player.hp == 92, "Kane still takes other disaster damage, reduced by armor")
	_test_kane_meteor_fire(arena, target)


func _test_kane_meteor_expiry_frame() -> void:
	var arena := await _fixture(Characters.KANE)
	var origin := Vector3(128, 0, 128)
	var delta := 1.0 / 60.0
	arena._player.position = origin
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._fire_cooldown = INF
	var meteor: Node = arena._add_meteor(origin)
	arena._time = meteor.started_at + meteor.WARNING_SECONDS + meteor.BURN_SECONDS - delta * 0.5
	meteor.advance(arena._time)
	var last_tick: Node = arena._spawn(&"troll", origin)
	last_tick.stun_time = 5.0
	var target: Node = arena._spawn(&"troll", origin + Vector3.RIGHT * 3.0)
	target.stun_time = 5.0
	arena._build.weapons[Build.ARCANE] = 1
	arena._player.cooldown = INF
	arena._spawn_shot(Build.ARCANE, target, Vector3.RIGHT)
	arena._shots.back().view.position = target.position + Vector3(-0.1, 0.57, 0)
	_check(arena._in_meteor_fire(origin), "the fire boosts Kane immediately before its expiry frame")
	arena._physics_process(delta)
	_check(target.hp == target.max_hp - 17, "a real projectile hit on the expiry frame uses only Kane's base damage")
	_check(last_tick.hp == last_tick.max_hp - 8 and not arena._in_meteor_fire(origin), "expiry still resolves the last burn tick before removing the fire")
	await _cleanup(arena)


func _test_kane_meteor_fire(arena: Node, target: Node) -> void:
	var center := Vector3.RIGHT * 10.0
	var first: Node = arena._add_meteor(center)
	var second: Node = arena._add_meteor(center + Vector3.RIGHT)
	arena._player.position = center
	_check(_kane_spell_hit(arena, target, Build.FIRE) == 138, "meteor warning does not grant any bonus")
	arena._player.position = Vector3.ZERO
	first.advance(first.started_at + first._age + first.WARNING_SECONDS)
	second.advance(second.started_at + second._age + second.WARNING_SECONDS)
	_check(_kane_spell_hit(arena, target, Build.FIRE) == 138, "the bonus depends on Kane's position, not just the presence of fire")
	arena._player.position = center
	_check(_kane_spell_hit(arena, target, Build.FIRE) == 275, "two overlapping meteor fires double fire damage only once")
	_check(_kane_spell_hit(arena, target, Build.ARCANE) == 220, "non-fire spells also double in the active fire")
	arena._player.lift_time = 0.25
	_check(_kane_spell_hit(arena, target, Build.FIRE) == 138 and _kane_spell_hit(arena, target, Build.ARCANE) == 110, "Kane does not gain heat while lifted above the crater")
	arena._player.lift_time = 0.0
	_check(_kane_spell_hit(arena, target, Build.ARCANE) == 220, "landing in live afterfire restores the bonus")
	first.advance(first.started_at + first._age + first.BURN_SECONDS)
	arena._player.position = center - Vector3.RIGHT * 1.5
	_check(_kane_spell_hit(arena, target, Build.ARCANE) == 110, "expired fire no longer grants the bonus")
	arena._player.position = center
	var rain: Node = arena._add_acid(center, false)
	rain.advance(rain.started_at + rain._age + rain.WARNING)
	_check(not second.is_burning() and _kane_spell_hit(arena, target, Build.FIRE) == 138, "live acid rain extinguishes meteor fire and immediately removes the bonus")


func _kane_spell_hit(arena: Node, target: Node, weapon: StringName) -> int:
	target.hp = target.max_hp
	arena._deal_spell_damage(target, 100, weapon)
	return target.max_hp - target.hp


func _test_roland(arena: Node) -> void:
	arena._player.position = Vector3(0, 0, 4)
	var primary: Node = arena._spawn(&"troll", Vector3.ZERO)
	var secondary: Node = arena._spawn(&"troll", Vector3(2.1, 0, 0))
	arena._rng.seed = _seed_below(0.30)
	arena._on_lightning(Vector3.ZERO)
	_check(primary.hp == 275 and secondary.hp == 285, "Roland adds a second target to a thunder strike")
	_check(arena._hurt_player(40) == 38, "Roland's 5 armor is applied")


func _test_aisha(arena: Node) -> void:
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	snow.starts = arena._time
	_check(is_equal_approx(arena._move_speed(), arena.MAGE_SPEED), "Aisha is not slowed by active blizzard")
	var source: Node = arena._spawn(&"troll", arena._player.position + Vector3(3, 0, 1))
	arena._rng.seed = _seed_below(0.15)
	arena._hurt_player(20, source)
	_check(source.stun_time == 1.0 and source.frozen_until == 1.0, "reactive frost freezes the actual attacker for one second")
	var normal := Color("#aab879")
	source.sprite.modulate = normal
	arena._time = 0.99
	arena._sync_crowd_visuals()
	var frozen := source.sprite.material_override as ShaderMaterial
	_check(frozen != null and frozen.get_shader_parameter(&"single_frozen") == true, "reactive frost draws ice on a standalone enemy")
	if not _frost_capture_path.is_empty():
		await _capture_frost(arena, source)
	arena._damage_enemy(source, 1)
	arena._sync_crowd_visuals()
	var flash := source.sprite.material_override as ShaderMaterial
	_check(flash != null and flash.get_shader_parameter(&"single_flash") == true, "damage flash temporarily takes priority over ice")
	source.hit_flash_until = 0.0
	arena._sync_crowd_visuals()
	_check(source.sprite.material_override == frozen, "ice returns when the damage flash ends before thawing")
	arena._time = 1.0
	arena._sync_crowd_visuals()
	_check(source.stun_time > 0.0 and source.sprite.material_override == null and source.sprite.modulate == normal, "expired frost restores standalone tint even when a stun remains")


func _capture_frost(arena: Node, source: Node) -> void:
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	var native := root.get_texture().get_image()
	_check(native.save_png(_frost_capture_path) == OK, "reactive frost preview saves")
	var center := Vector2i(arena._camera.unproject_position(source.sprite.global_position))
	for dense in [false, true]:
		var frozen := await _capture_frost_state(arena, dense, 0.99)
		var normal := await _capture_frost_state(arena, dense, 1.0)
		var blue_shift := 0
		for y in range(center.y - 30, center.y + 30):
			for x in range(center.x - 30, center.x + 30):
				var before := normal.get_pixel(x, y)
				var after := frozen.get_pixel(x, y)
				if (after.b - after.r) - (before.b - before.r) > 0.08:
					blue_shift += 1
		_check(blue_shift >= 40, "frost changes enemy pixels toward blue (dense=%s, samples=%d)" % [dense, blue_shift])
	arena._time = 0.99
	paused = false


func _capture_frost_state(arena: Node, dense: bool, time: float) -> Image:
	arena._crowd_visuals.sync(arena._enemies, arena._camera.global_basis, dense, time)
	await process_frame
	await RenderingServer.frame_post_draw
	return arena._world_view.get_texture().get_image()


func _test_veyl(arena: Node) -> void:
	var target: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._player.advance(Vector3.RIGHT, arena._move_speed(), 0.016)
	arena._hero.advance(arena, 0.0)
	_check(arena._hero._echoes.size() == 1 and target.hp == 300, "moving Veyl leaves an echo without immediate damage")
	var echo: Sprite3D = arena._hero._echoes[0].view
	_check(not arena._player.sprite.visible and echo.is_visible_in_tree(), "echo is visible without drawing a duplicate player body")
	_check(echo.texture == arena._player.sprite.texture and echo.flip_h == arena._player.sprite.flip_h, "echo keeps the selected portrait and facing")
	var opacity := echo.modulate.a
	arena._time = 0.5
	arena._hero.advance(arena, 0.0)
	_check(echo.visible and echo.modulate.a < opacity and echo.modulate.a > 0.28 and target.hp == 300, "the echo fades as it arms without dealing early damage")
	arena._time = 1.0
	arena._player.advance(Vector3.ZERO, 0.0, 0.0)
	arena._hero.advance(arena, 0.0)
	_check(arena._hero._echoes.is_empty() and not echo.visible and echo.is_queued_for_deletion() and target.hp < 300, "echo is cleared when it detonates and damages enemies at one second")


func _test_shadow_step(arena: Node) -> void:
	var start := Vector3.ZERO
	arena._player.position = start
	arena._move_direction = Vector3.LEFT
	arena._update_hud()
	_check(arena._hud._shadow_step.visible and arena._hud._shadow_step.text.contains("就绪"), "the selected Veyl sees the dedicated input hint")
	var hud: CanvasLayer = arena._hud
	var shadow: Label = hud._shadow_step
	await process_frame
	var text_end := shadow.get_global_rect().position + shadow.get_combined_minimum_size()
	_check(hud._left_status_panel.get_global_rect().has_point(text_end) and hud._shelter_panel.position.y > text_end.y, "the skill line fits its backdrop without overlapping the shelter hint")
	var strike: Node = arena._add_lightning(start)
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	await _press_shadow_step(arena, shift)
	_check(arena._player.position.is_equal_approx(Vector3.LEFT * 3.0) and arena._hero._echoes.size() == 1 and arena._hero._echoes[0].center == start, "Shift displaces Veyl three meters and leaves one echo at the start")
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._hud._shadow_step.text.contains("6 秒"), "a successful step shows the cooldown")
	var echo: Sprite3D = arena._hero._echoes[0].view
	_check(echo.is_visible_in_tree() and echo.position.slide(Vector3.UP) == start, "Shadow Step leaves its visible afterimage at takeoff, not at landing")
	if not _shadow_capture_path.is_empty():
		await _capture_shadow_step(echo)
	strike.advance(strike.started_at + strike.LEAD)
	_check(arena._player.hp == 80, "a real lightning strike misses the vacated point")
	var landing_strike: Node = arena._add_lightning(arena._player.position)
	landing_strike.advance(landing_strike.started_at + landing_strike.LEAD)
	_check(arena._player.hp == 55, "Shadow Step does not grant immunity to lightning at its landing")
	var after: Vector3 = arena._player.position
	_check(not arena._hero.shadow_step(arena, Vector3.LEFT) and arena._player.position == after, "a second step cannot bypass cooldown")
	arena._time = 7.0
	_check(not arena._hero.shadow_step(arena, Vector3.LEFT), "paralysis still blocks Shadow Step after cooldown")
	arena._player.stun_time = 0.0
	arena._player.wind_throw_until = 7.5
	_check(not arena._hero.shadow_step(arena, Vector3.LEFT), "tornado knockback cannot be cancelled with Shadow Step")
	arena._player.wind_throw_until = 0.0
	arena._player.position = Vector3(3.8, 0, 1.3)
	arena._move_direction = Vector3.BACK
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_RIGHT_SHOULDER
	await physics_frame
	await _press_shadow_step(arena, button)
	_check(arena._player.position.z > 1.3 and arena._player.position.z < 2.275 and arena._hero.shadow_step_left(arena._time) > 5.9, "gamepad RB triggers a shortened step against a real wall")
	arena._time = 14.0
	var echo_count: int = arena._hero._echoes.size()
	_check(not arena._hero.shadow_step(arena, Vector3.BACK) and arena._hero.shadow_step_left(arena._time) == 0.0
		and arena._hero._echoes.size() == echo_count, "a fully blocked step does not spend cooldown or leave an echo")
	var short_start: Vector3 = arena._player.position - Vector3.BACK * 0.025
	arena._player.position = short_start
	var stepped: bool = arena._hero.shadow_step(arena, Vector3.BACK)
	var travel: float = arena._player.position.z - short_start.z
	_check(travel > 0.0 and travel < 0.05, "the near-wall fixture allows less than five centimeters of actual forward travel")
	_check(stepped and is_equal_approx(arena._hero.shadow_step_left(arena._time), 6.0)
		and arena._hero._echoes.size() == echo_count + 1 and arena._hero._echoes.back().center == short_start,
		"even a very short nonzero step spends cooldown and leaves an echo at takeoff")
	arena._time = 21.0
	arena._player.position = Vector3(15, 0, 0)
	arena._move_direction = Vector3.RIGHT
	await physics_frame
	await _press_shadow_step(arena, shift.duplicate() as InputEvent)
	_check(arena._player.position.is_equal_approx(Vector3(18, 0, 0)) and arena._world._focus == Vector2i(1, 0), "a step across a chunk boundary updates streamed map focus")


func _test_shadow_step_after_quake_revival() -> void:
	var arena := await _fixture(Characters.VEYL)
	var player: Node3D = arena._player
	var center := Vector3.ZERO
	player.position = center
	arena._move_direction = Vector3.LEFT
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	arena._time = quake.starts
	arena._regional_weather.advance(arena)
	_check(player.lift_time == 1.0 and player.stun_time == 1.0, "a real quake launches Veyl")
	player.hp = 20
	arena._has_revival = true
	arena._on_lightning(center)
	_check(player.hp == 0 and not arena._resolve_downed_player() and player.hp == 40 and player.stun_time == 0.0 and player.lift_time > 0.0, "revival clears stun but the quake lift has not ended")
	arena._update_hud()
	_check(arena._hud._shadow_step.text.contains("受控不可用"), "the HUD reports Shadow Step blocked while Veyl is still lifted")
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	await _press_shadow_step(arena, shift)
	_check(player.position == center and arena._hero.shadow_step_left(arena._time) == 0.0 and arena._hero._echoes.is_empty(), "an airborne attempt cannot move Veyl, start cooldown, or leave an echo")
	player.advance(Vector3.ZERO, 0.0, 1.0)
	arena._update_hud()
	_check(arena._hud._shadow_step.text.contains("就绪"), "the skill becomes ready when the lift finishes")
	await _press_shadow_step(arena, shift.duplicate() as InputEvent)
	_check(player.position.is_equal_approx(Vector3.LEFT * 3.0) and arena._hero._echoes.size() == 1, "the same keyboard input works after Veyl lands")
	await _cleanup(arena)


func _capture_shadow_step(echo: Sprite3D) -> void:
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	var visible_frame := root.get_texture().get_image()
	echo.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden_frame := root.get_texture().get_image()
	echo.show()
	paused = false
	_check(visible_frame.save_png(_shadow_capture_path) == OK, "Shadow Step preview saves")
	var changed := 0
	for y in range(0, visible_frame.get_height(), 4):
		for x in range(0, visible_frame.get_width(), 4):
			if not visible_frame.get_pixel(x, y).is_equal_approx(hidden_frame.get_pixel(x, y)):
				changed += 1
	_check(changed > 35 and changed < visible_frame.get_width() * visible_frame.get_height() / 200, "the afterimage changes a local region in the actual frame")


func _press_shadow_step(arena: Node, event: InputEvent) -> void:
	arena.set_physics_process(true)
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	var released := event.duplicate() as InputEvent
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()


func _test_gareth(arena: Node) -> void:
	var target: Node = arena._spawn(&"troll", Vector3.ZERO)
	arena._player.hp = 45
	arena._hero.advance(arena, 0.0)
	_check(target.hp == 300 and arena._hero._burst_at == 0.0, "exactly 30% health does not trigger Holy burst")
	arena._player.hp = 44
	arena._hero._regen = 0.995
	arena._hero.advance(arena, 1.0 / 60.0)
	_check(arena._player.hp == 45 and target.hp == 246 and arena._hero._burst_at == 30.0,
		"same-step regeneration does not erase Gareth's pending low-health burst")
	arena._player.hp = 44
	arena._time = 29.99
	arena._hero.advance(arena, 0.0)
	_check(target.hp == 246, "Holy burst cannot repeat before 30 seconds")
	arena._time = 30.0
	arena._hero.advance(arena, 0.0)
	_check(target.hp == 192, "Holy burst cooldown resets after 30 seconds")


func _test_talent_effects_on_final_kill(id: StringName, abyss: bool) -> void:
	var arena := await _fixture(id)
	arena.abyss = abyss
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Node = arena._final_boss
	boss.position = arena._player.position
	boss.phase = 3
	boss.hp = 8
	var hero: Variant = arena._hero
	var remaining_echo: Sprite3D
	if id == Characters.VEYL:
		hero._leave_echo(arena, arena._player, boss.position)
		arena._time += 0.25
		hero._leave_echo(arena, arena._player, boss.position)
		remaining_echo = hero._echoes[1].view
		arena._time += 0.75
	else:
		arena._player.hp = 44
	hero.advance(arena, 0.0)
	_check(arena._final_cleared and arena._run_finished != abyss, "the talent kills the final boss through normal damage")
	var tint := Color("#c98be4") if id == Characters.VEYL else Color("#ffe9ab")
	var rings: Array[Node] = arena.find_children("*", "MeshInstance3D", true, false).filter(
		func(node: Node) -> bool: return node is Ring and node.material_override.albedo_color == tint)
	_check(rings.size() == 1, "the killing talent created one flash ring")
	if rings.size() == 1:
		_check(rings[0].is_visible_in_tree() == abyss, "talent radius rings retire only when the run actually settles")
	if is_instance_valid(remaining_echo):
		_check(remaining_echo.is_visible_in_tree() == abyss and hero._echoes.size() == (1 if abyss else 0),
			"remaining echoes stay active in Abyss but disappear on standard settlement")
	else:
		_check(id == Characters.GARETH, "Veyl fixture has a second unspent echo at the time of settlement")
	if not abyss:
		_check(arena._settlement_won and arena._journal.committed, "the final talent kill is saved as a victory")
	await _cleanup(arena)


func _seed_below(bound: float) -> int:
	var rng := RandomNumberGenerator.new()
	for i in range(10000):
		rng.seed = i
		if rng.randf() < bound:
			return i
	return 0


func _fixture(id: StringName, map := Biomes.WOODS) -> Node:
	var arena := ARENA.instantiate()
	arena.character = id
	arena.biome = map
	arena.profile_path = profile_path
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	return arena


func _profile() -> Profile:
	var reopened := Profile.new()
	reopened.load_from(profile_path)
	return reopened


func _cleanup(arena: Node) -> void:
	paused = false
	arena.queue_free()
	await process_frame


func _check(value: bool, message: String) -> void:
	if not value:
		issues.append(message)
