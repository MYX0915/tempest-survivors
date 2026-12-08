extends SceneTree

const ArenaScene := preload("res://game/arena.tscn")
const Build := preload("res://game/run_build.gd")
const Actor := preload("res://game/actor.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	await _test_arcane_orb_contact(false)
	await _test_arcane_orb_contact(true)
	await _test_fire_trail()
	await _test_player_bolt_cover()
	await _test_terminal_glancing_hit(false)
	await _test_terminal_glancing_hit(true)
	await _test_projectile_lifetime_edge()
	await _test_fireball_wall_impact()
	await _test_saturated_player_casts()
	await _test_partial_volley_aim()
	await _test_ice()
	await _test_shatter_after_displacement()
	await _test_chain()
	await _test_chain_protection()
	await _test_chain_thin_cover(false)
	await _test_chain_thin_cover(true)
	await _test_chain_tied_targets()
	await _test_screen_spell_protection()
	await _test_screen_spells_during_meteor_shake(Build.BONE, 1.0)
	await _test_screen_spells_during_meteor_shake(Build.ICE, -1.0)
	await _test_chain_steam()
	await _test_chain_steam_rim(false)
	await _test_chain_steam_rim(true)
	await _test_water()
	await _test_wave_visual_lifecycle()
	await _test_wave_wall_contact(false)
	await _test_wave_wall_contact(true)
	await _test_bone()
	await _test_bone_bleed_refresh()
	await _test_bone_bleed_battle_clock()
	await _test_holy()
	await _test_curse()
	await _test_curse_contact(false)
	await _test_curse_contact(true)
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: weapon profiles, arcane and curse contact, fireball and tsunami wall impacts, ice shatter, chain cover and tie order, judgment, bone/rend, holy/pillar and void.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_catalog() -> void:
	var build := Build.new()
	_check(Build.WEAPONS.size() == 8 and Build.PASSIVES.size() == 12, "complete weapon and passive catalog")
	var ids: Array[StringName] = [Build.ICE, Build.CHAIN, Build.WATER, Build.BONE, Build.HOLY, Build.CURSE]
	var counts := [3, 2, 2, 1, 1, 1]
	var max_counts := [5, 5, 5, 4, 3, 4]
	var cooldowns := [1.8, 2.5, 1.2, 3.0, 2.0, 4.0]
	for i in range(ids.size()):
		build.weapons[ids[i]] = 1
		_check(build.shot_count(ids[i]) == counts[i] and is_equal_approx(build.cooldown(ids[i]), cooldowns[i]), "base profile for %s" % ids[i])
		build.weapons[ids[i]] = 8
		_check(build.shot_count(ids[i]) == max_counts[i] and not build.evolved(ids[i]), "max rank profile before matching passive")
		var passive: StringName = Build.WEAPONS[ids[i]][1]
		build.passives[passive] = 6
		_check(build.evolved(ids[i]), "matching max passive evolves %s" % ids[i])
	build.weapons.erase(Build.CURSE)
	build.passives[Build.FROST] = 5
	_check(Build.CURSE not in build.eligible() and Build.FIRE not in build.eligible(), "six weapon slots prevent further acquisitions")
	_check(Build.BOOTS not in build.eligible() and Build.FROST in build.eligible(), "full passive slots still permit ranks on equipped items")


func _test_player_bolt_cover() -> void:
	var arena := await _fixture(Build.ARCANE)
	var origin := Vector3(160, 0, 160)
	arena._player.position = origin
	var wall: MeshInstance3D = arena._world.block(origin + Vector3(0.16, 0.5, 0), Vector3(0.03, 1, 2), Color.WHITE, true)
	await physics_frame
	await physics_frame
	for indexed: bool in [false, true]:
		arena._crowd_static_rays = indexed
		var exposed: Actor = arena._spawn(&"troll", origin + Vector3.RIGHT * 0.10)
		var covered: Actor = arena._spawn(&"troll", origin + Vector3.RIGHT * 0.1875)
		arena._spawn_shot(Build.ARCANE, exposed, Vector3.RIGHT)
		arena._enemy_grid_pending = indexed
		var shot: Variant = arena._shots.back()
		_check(arena._wall_ray(shot.view.position, shot.view.position + Vector3.RIGHT * 11.5 / 60.0), "fixture crosses a wall in the same simulation step")
		arena._tick_shots(1.0 / 60.0)
		_check(exposed.hp == exposed.max_hp - 15 and covered.hp == covered.max_hp and arena._shots.is_empty(), "the bolt hits the exposed target before a wall behind it (indexed=%s)" % indexed)
		arena._damage_enemy(exposed, 1000)
		arena._spawn_shot(Build.ARCANE, covered, Vector3.RIGHT)
		arena._enemy_grid_pending = indexed
		arena._tick_shots(1.0 / 60.0)
		_check(covered.hp == covered.max_hp and arena._shots.is_empty(), "the wall still shields an enemy just behind it (indexed=%s)" % indexed)
		arena._damage_enemy(covered, 1000)
	arena.queue_free()
	await process_frame


func _test_terminal_glancing_hit(indexed: bool) -> void:
	var arena := await _fixture(Build.ICE, 71342)
	var origin := Vector3(160, 0, 160)
	var wall_at := origin + Vector3(0.185, 0.5, 0)
	arena._world.block(wall_at, Vector3(0.03, 1.0, 2.0), Color.WHITE, true)
	var covered_at := origin + Vector3.BACK * 8.0
	arena._world.block(covered_at + Vector3(0.10, 0.5, 0.22), Vector3(0.8, 1.0, 0.03), Color.WHITE, true)
	if indexed:
		for i in range(40):
			arena._spawn(&"skeleton", origin + Vector3(8 + i % 8, 0, 10 + i / 8.0))
	await physics_frame
	await physics_frame
	arena._crowd_static_rays = indexed
	for case: String in ["wall", "expiry", "covered"]:
		var start := origin if case == "wall" else (covered_at if case == "covered" else origin + Vector3.BACK * 4.0)
		var target := _spawn(arena, &"troll", start + Vector3(0.085, 0.0, 0.437))
		arena._player.position = start
		arena._spawn_shot(Build.ICE, null, Vector3.RIGHT)
		if case != "wall":
			arena._shots.back().remaining = 0.0147
		arena._enemy_grid_pending = indexed
		arena._tick_shots(1.0 / 60.0)
		var expected := target.max_hp if case == "covered" else target.max_hp - 12
		_check(target.hp == expected and arena._shots.is_empty(),
			"terminal glancing bolt respects its traversed hit range (%s, indexed=%s)" % [case, indexed])
		_check(arena._enemy_grid.ready == indexed, "glancing fixture uses the intended enemy lookup")
		arena._damage_enemy(target, 1000)
	arena.queue_free()
	await process_frame


func _test_projectile_lifetime_edge() -> void:
	var arena := await _fixture(Build.ICE, 71342)
	var origin := Vector3(160, 0, 160)
	arena._player.position = origin
	var exposed := _spawn(arena, &"troll", origin + Vector3.RIGHT * 0.51)
	arena._spawn_shot(Build.ICE, exposed, Vector3.RIGHT)
	arena._shots.back().remaining = 0.01
	arena._tick_shots(1.0 / 60.0)
	_check(exposed.hp == 288 and arena._shots.is_empty(), "an ice bolt can hit during its final partial step")
	arena._damage_enemy(exposed, 1000)
	var beyond := _spawn(arena, &"troll", origin + Vector3.RIGHT * 0.90)
	arena._spawn_shot(Build.ICE, beyond, Vector3.RIGHT)
	arena._shots.back().remaining = 0.01
	arena._tick_shots(0.10)
	_check(beyond.hp == 300 and arena._shots.is_empty(), "the final step does not travel beyond the bolt's remaining lifetime")
	arena._damage_enemy(beyond, 1000)
	var wall_at := origin + Vector3.BACK * 4.0
	arena._world.block(wall_at + Vector3(0.08, 0.5, 0), Vector3(0.02, 1.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	var covered := _spawn(arena, &"troll", wall_at + Vector3.RIGHT * 0.24)
	arena._build.weapons[Build.FIRE] = 8
	for indexed: bool in [false, true]:
		arena._crowd_static_rays = indexed
		arena._player.position = wall_at
		arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
		arena._shots.back().remaining = 0.01
		arena._tick_shots(1.0 / 60.0)
		_check(arena._fire_zones.size() == 1 and arena._shots.is_empty(), "a fireball detonates on a wall reached in its final partial step (indexed=%s)" % indexed)
		if not arena._fire_zones.is_empty():
			var zone: Node3D = arena._fire_zones.pop_back()
			_check(zone.position.x > wall_at.x + 0.04 and zone.position.x < wall_at.x + 0.071, "the fire is placed just before the reached wall")
			zone.queue_free()
		_check(covered.hp == 300, "the final-step fireball does not damage the target behind the wall")
	arena._build.passives[Build.CORE] = 6
	arena._player.position = origin
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	arena._shots.back().remaining = 0.01
	arena._tick_shots(1.0 / 60.0)
	_check(arena._fire_zones.size() == 1 and arena._shots.is_empty(), "supernova still detonates at range")
	if not arena._fire_zones.is_empty():
		var zone: Node3D = arena._fire_zones[0]
		_check(absf(zone.position.x - (origin.x + 0.115)) < 0.001, "supernova expires at the last valid travel point")
	arena.queue_free()
	await process_frame


func _test_arcane_orb_contact(dense: bool) -> void:
	var arena := await _fixture(Build.ARCANE)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._time = 0.0
	arena._build.weapons[Build.ARCANE] = 8
	arena._build.passives[Build.TOME] = 6
	var orb_center := origin + Vector3.RIGHT * 1.8
	var stone := _spawn(arena, &"gargoyle", orb_center + Vector3.RIGHT * 0.03)
	stone.ai_mode = &"stone"
	var recent := _spawn(arena, &"troll", orb_center + Vector3.RIGHT * 0.08)
	recent.orbit_ready_at = 0.25
	var covered := _spawn(arena, &"troll", orb_center + Vector3.RIGHT * 0.24)
	arena._world.block(orb_center + Vector3(0.17, 0.5, 0), Vector3(0.08, 1, 0.13), Color.WHITE, true)
	var first := _spawn(arena, &"troll", orb_center + Vector3.BACK * 0.36)
	var second := _spawn(arena, &"troll", orb_center + Vector3.FORWARD * 0.36)
	if dense:
		for i in range(40):
			_spawn(arena, &"skeleton", origin + Vector3(12, 0, i))
	arena._crowd_static_rays = dense
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._enemy_grid.ready == dense, "arcane contact fixture selects the intended index")
	var damage: int = arena._build.weapon_damage(Build.ARCANE)
	arena._tick_weapons(0.0)
	_check(first.hp == first.max_hp - damage and second.hp == second.max_hp, "arcane contact ignores nearer ineligible enemies and breaks ties by spawn order (dense=%s)" % dense)
	arena._tick_weapons(0.0)
	_check(first.hp == first.max_hp - damage and second.hp == second.max_hp - damage, "arcane contact can hit a second target without double-hitting the first (dense=%s)" % dense)
	arena._tick_weapons(0.0)
	_check(stone.hp == stone.max_hp and stone.orbit_ready_at == 0.0 and recent.hp == recent.max_hp and covered.hp == covered.max_hp, "arcane contact preserves stone protection, cooldown and walls (dense=%s)" % dense)
	arena.queue_free()
	await process_frame


func _test_fire_trail() -> void:
	var arena := await _fixture(Build.FIRE)
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	var shot: Variant = arena._shots[0]
	var origin: Vector3 = shot.view.position
	_step_shots(arena, 1)
	_check(arena._particles.active == 2 and arena._particles._positions[0] == origin and shot.view.position.x > origin.x, "firebolt leaves two embers behind its moving head")
	_step_shots(arena, 1)
	_check(arena._particles.active == 2, "trail emissions are limited to their own cadence")
	_step_shots(arena, 10)
	await _preview(1)
	arena._remove_shot(0)
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	_check(arena._shots[0] == shot and shot.trail_wait == 0.0, "reused shot clears the prior ember timer")
	arena._particles.advance(0.20)
	_check(arena._particles.active == 0, "fire embers expire")
	arena.queue_free()
	await process_frame


func _test_fireball_wall_impact() -> void:
	var arena := await _fixture(Build.FIRE)
	var origin := Vector3(160, 0, 160)
	var contact := origin + Vector3.RIGHT * 0.151
	arena._player.position = origin
	arena._build.weapons[Build.FIRE] = Build.WEAPON_CAP
	arena._build.perks.append(Build.STEAM_BURST)
	arena._elemental._add_field(arena, contact, 0.06, 3.0, 0, 100)
	_check(not arena._is_water_at(origin) and arena._is_water_at(contact), "the fireball starts dry and only touches water near the wall")
	arena._world.block(origin + Vector3(0.16, 0.5, 0), Vector3(0.014, 1, 4), Color.WHITE, true)
	await physics_frame
	await physics_frame
	for indexed: bool in [false, true]:
		arena._crowd_static_rays = indexed
		var exposed: Actor = _spawn(arena, &"troll", origin + Vector3(0.14, 0, 1.245))
		var covered: Actor = _spawn(arena, &"troll", origin + Vector3.RIGHT * 0.176)
		arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
		arena._enemy_grid_pending = indexed
		arena._tick_shots(1.0 / 60.0)
		_check(arena._shots.is_empty() and arena._fire_zones.size() == 1, "wall impact consumes the fireball and leaves one fire zone (indexed=%s)" % indexed)
		if not arena._fire_zones.is_empty():
			var zone: Node3D = arena._fire_zones[0]
			_check(zone.position.slide(Vector3.UP).distance_to(contact) < 0.001, "fire zone starts just before the wall contact (indexed=%s)" % indexed)
		_check(exposed.hp == exposed.max_hp - 40 and covered.hp == covered.max_hp, "wall impact splash reaches the exposed edge but not through thin cover (indexed=%s)" % indexed)
		arena._time += 1.0
		arena._tick_fire_zones()
		_check(exposed.hp == exposed.max_hp - 48 and covered.hp == covered.max_hp, "the resulting fire zone also respects thin cover (indexed=%s)" % indexed)
		arena._time += 1.0
		arena._tick_fire_zones()
		arena._damage_enemy(exposed, 1000)
		arena._damage_enemy(covered, 1000)
	var clouds: Array = arena._combos._clouds
	_check(clouds.size() == 1 and clouds[0].steam and clouds[0].center.distance_to(contact) < 0.001, "water at the contact starts one steam cloud centered on the impact")
	arena.queue_free()
	await process_frame


func _test_saturated_player_casts() -> void:
	var arena := await _fixture(Build.ARCANE)
	var target := _spawn(arena, &"troll", Vector3(2.5, 0, 0))
	arena._build.weapons.assign({Build.ARCANE: 1, Build.FIRE: 8, Build.ICE: 1, Build.WATER: 1, Build.HOLY: 1})
	_check(arena._enemy_director.reserve_bolts(arena, 3), "reserve three slots for a boss warning")
	arena._enemy_director.launch_bolt(arena, target.position, Vector3.BACK, 1, Color.WHITE)
	for _i in range(arena.MAX_PROJECTILES - 4):
		arena._spawn_shot(Build.ARCANE, target, Vector3.RIGHT)
	_check(arena._enemy_director.available_projectile_slots(arena) == 0, "friendly shots, a hostile shot and reservations consume the full budget")
	var last_cast: float = arena._journal._cast_at
	arena._time = 1.0
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == arena.MAX_PROJECTILES - 4 and arena._journal._cast_at == last_cast, "a saturated frame cannot emit extra shots or record a cast")
	_check(arena._player.cooldown == 0.0 and arena._fire_cooldown == 0.0 and arena._fire_burst.is_empty() and arena._elemental._ready_at.is_empty(), "no projectile cooldown starts without a single launch")
	var launch_order: Array[StringName] = [Build.ICE, Build.WATER, Build.HOLY, Build.ARCANE, Build.FIRE]
	for id in launch_order:
		arena._remove_shot(0)
		arena._tick_weapons(0.0)
		_check(arena._shots.back().type == id and arena._enemy_director.available_projectile_slots(arena) == 0, "a freed slot launches the waiting %s without exceeding the budget" % id)
	_check(arena._enemy_director._reserved_bolts == 3 and arena._fire_burst.size() == 2 and arena._fire_cooldown > 0.0, "the first fireball starts its queued burst without touching the boss reservation")
	arena._time += 0.25
	arena._tick_weapons(0.0)
	_check(arena._fire_burst.is_empty() and arena._enemy_director._reserved_bolts == 3, "later shots in the started burst never spend reserved slots")
	arena._build.weapons[Build.CHAIN] = 1
	arena._tick_weapons(0.0)
	_check(arena._elemental._ready_at.has(Build.CHAIN) and target.hp < target.max_hp, "direct chain damage does not share the projectile budget")
	arena.queue_free()
	await process_frame


func _test_partial_volley_aim() -> void:
	var arena := await _fixture(Build.ICE, 71342)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	var target := _spawn(arena, &"troll", origin + Vector3.RIGHT * 5.0)
	arena._build.weapons[Build.ICE] = Build.WEAPON_CAP
	var reservation: int = arena.MAX_PROJECTILES - 1
	_check(arena._enemy_director.reserve_bolts(arena, reservation), "fill the projectile budget except one slot")
	arena._tick_weapons(0.0)
	if arena._shots.size() == 1:
		_check(arena._shots[0].direction.is_equal_approx(Vector3.RIGHT), "a one-slot ice volley is centered on its target")
		_step_shots(arena, 35)
		_check(target.hp == 288 and target.slow_time > 0.0, "the centered ice projectile hits and slows the locked enemy")
	else:
		_check(false, "partial ice volley uses exactly one slot")
	_flush_shots(arena)
	arena._enemy_director.release_bolts(1)
	arena._build.weapons.assign({Build.ARCANE: Build.WEAPON_CAP})
	arena._tick_weapons(0.0)
	if arena._shots.size() == 2:
		var left: Vector3 = arena._shots[0].direction
		var right: Vector3 = arena._shots[1].direction
		_check(left.is_equal_approx(Vector3.RIGHT.rotated(Vector3.UP, -0.12))
			and right.is_equal_approx(Vector3.RIGHT.rotated(Vector3.UP, 0.12)), "a two-slot arcane volley is symmetric around the locked target")
	else:
		_check(false, "partial arcane volley uses exactly two slots")
	_check(arena._enemy_director._reserved_bolts == reservation - 1, "partial volleys never consume hostile reservations")
	arena.queue_free()
	await process_frame


func _test_ice() -> void:
	var arena := await _fixture(Build.ICE)
	var target := _spawn(arena, &"gargoyle", Vector3(2.5, 0, 0))
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 3, "ice casts a three-projectile fan")
	_step_shots(arena, 20)
	_check(target.hp < 120, "ice projectile hits a live actor")
	var shatter: Array[Node] = arena._fx_pool.get_children().filter(func(node: Node) -> bool: return node.visible and node.texture.atlas == arena.ICE_IMPACT_SHEET)
	_check(shatter.size() == 1 and shatter[0]._frame_index == 12 and shatter[0]._frame_end == 22, "ice immediately plays only the shattering segment")
	arena._build.weapons[Build.ICE] = 8
	arena._elemental._ready_at.clear()
	_flush_shots(arena)
	arena._tick_weapons(0.0)
	_step_shots(arena, 20)
	_check(target.slow_time > 0 and is_equal_approx(target.slow_ratio, 0.30), "max-rank ice applies 30 percent slow")
	target.hp = 120
	arena._build.passives[Build.FROST] = 6
	arena._elemental._ready_at.clear()
	_flush_shots(arena)
	arena._tick_weapons(0.0)
	_check(target.stun_time == 2.0 and target.hp == 120, "absolute zero freezes without immediate shatter damage")
	_advance(arena, 119)
	_check(target.hp == 120, "shatter is deferred for the two-second freeze")
	_advance(arena, 2)
	_check(target.hp == 63, "shatter applies 30 base AoE scaled by frost passive")
	arena.queue_free()
	await process_frame


func _test_shatter_after_displacement() -> void:
	var arena := await _fixture(Build.ICE)
	arena._build.weapons[Build.ICE] = Build.WEAPON_CAP
	arena._build.passives[Build.FROST] = 6
	var previous := Vector3(2.5, 0, 0)
	var target := _spawn(arena, &"troll", previous)
	arena._tick_weapons(0.0)
	_check(arena._elemental._frozen.size() == 1, "only the original target receives the Absolute Zero payload")
	if arena._elemental._frozen.size() == 1:
		var before := _spawn(arena, &"troll", previous - Vector3.RIGHT * 1.15)
		var after := _spawn(arena, &"troll", previous + Vector3.RIGHT * 1.27)
		_advance(arena, 119)
		var payload: Variant = arena._elemental._frozen[0]
		arena._time = payload.until
		target.spell_push = Vector3.RIGHT * 8.0
		target.advance(Vector3.ZERO, 0.0, 1.0 / 60.0)
		_check(target.position.x > previous.x + 0.12, "a frozen actor can still be displaced by a spell push on the shatter frame")
		arena._elemental.advance(arena, 1.0 / 60.0)
		_check(target.hp == target.max_hp - 57 and after.hp == after.max_hp - 57 and before.hp == before.max_hp, "the shatter hit area follows the displaced target, not the previous position")
		var sheet := preload("res://assets/fx/ice-shatter.png")
		var effects := arena.get_children().filter(func(node: Node) -> bool:
			return node is Sprite3D and node.texture is AtlasTexture and node.texture.atlas == sheet)
		_check(effects.size() == 1 and effects[0].position == target.position, "the shatter sprite and damage share the displaced center")
		_check(arena._elemental._frozen.is_empty(), "the displaced target shatters once")
	arena.queue_free()
	await process_frame


func _test_chain() -> void:
	var arena := await _fixture(Build.CHAIN)
	var targets: Array[Actor] = []
	for i in range(5):
		targets.append(_spawn(arena, &"skeleton", Vector3(1.3 + i * 1.22, 0, 0)))
	arena._tick_weapons(0.0)
	_check(targets[0].hp == 2 and targets[1].hp == 2 and targets[2].hp == 20, "base lightning jumps to exactly two distinct targets")
	for target in targets:
		target.hp = 20
	arena._build.weapons[Build.CHAIN] = 8
	arena._elemental._ready_at.clear()
	arena._tick_weapons(0.0)
	_check(targets.all(func(enemy: Actor) -> bool: return enemy.hp == 2 and enemy.stun_time == 0.5), "max chain jumps to five and paralyzes")
	arena._build.passives[Build.STORM_EYE] = 6
	arena._elemental._ready_at.clear()
	arena._player.position = targets[0].position
	arena._tick_weapons(0.0)
	_check(arena._elemental._bolts.size() == 1 and arena._build.cooldown(Build.CHAIN) == 5.0, "evolution schedules a targeted five-second bolt")
	_advance(arena, 46)
	_check(arena._enemies.size() == 4 and arena._player.hp == 100, "spell lightning damages enemies, never the player")
	arena.queue_free()
	await process_frame


func _test_chain_protection() -> void:
	var arena := await _fixture(Build.CHAIN)
	var stone := _spawn(arena, &"gargoyle", Vector3(1.1, 0, 0))
	stone.ai_mode = &"stone"
	arena._tick_weapons(0.0)
	_check(not arena._elemental._ready_at.has(Build.CHAIN), "no valid opening target leaves the cast ready")
	var first := _spawn(arena, &"skeleton", Vector3(1.7, 0, 0))
	var second := _spawn(arena, &"skeleton", Vector3(2.9, 0, 0))
	arena._tick_weapons(0.0)
	_check(stone.hp == stone.max_hp and first.hp == 2 and second.hp == 2, "stone immunity consumes neither the first lock nor a later jump")
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Actor = arena._final_boss
	boss.position = Vector3(0, 0, 8)
	arena._damage_enemy(boss, 3000)
	var exposed: Actor = boss.exposed_element()
	exposed.position = Vector3(0, 0, 1.6)
	for part: Actor in boss._elements:
		if part != exposed:
			part.position = exposed.position + Vector3.BACK * 0.25
	var ordinary := _spawn(arena, &"troll", Vector3(0, 0, 2.8))
	_add_distant_enemies(arena)
	_check(arena._enemy_grid.ready, "protected-element fixture also exercises dense indexed jumps")
	arena._elemental._ready_at.clear()
	arena._tick_weapons(0.0)
	_check(exposed.hp < exposed.max_hp and ordinary.hp < ordinary.max_hp, "priority still hits the exposed element and skips the protected ones on the next jump")
	for part: Actor in boss._elements:
		if part != exposed:
			_check(part.hp == part.max_hp and part.stun_time == 0.0, "protected elements receive neither damage nor paralysis")
	arena.queue_free()
	await process_frame


func _test_chain_thin_cover(indexed: bool) -> void:
	var arena := await _fixture(Build.CHAIN)
	var center := Vector3(160, 0, 160)
	arena._player.position = center + Vector3.LEFT * 1.3
	arena._world.block(center + Vector3(0.013, 0.5, 0), Vector3(0.010, 1, 2), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._crowd_static_rays = indexed
	var first := _spawn(arena, &"troll", center)
	var covered := _spawn(arena, &"troll", center + Vector3.RIGHT * 0.023)
	var open := _spawn(arena, &"troll", center + Vector3.BACK * 1.5)
	if indexed:
		_add_distant_enemies(arena)
	_check(arena._wall_between(first.position, covered.position), "the two close targets are separated by real cover (indexed=%s)" % indexed)
	arena._tick_weapons(0.0)
	_check(first.hp == first.max_hp - 18 and covered.hp == covered.max_hp and open.hp == open.max_hp - 18, "chain skips the thin wall and uses its jump on an exposed target (indexed=%s)" % indexed)
	var prior := covered.hp
	arena._on_lightning(center)
	_check(covered.hp == prior - 25, "natural lightning still ignores the same cover (indexed=%s)" % indexed)
	arena.queue_free()
	await process_frame


func _test_chain_tied_targets() -> void:
	var arena := await _fixture(Build.CHAIN)
	var center := Vector3(160, 0, 160)
	arena._player.position = center + Vector3.FORWARD * 1.4
	var first := _spawn(arena, &"troll", center)
	var older := _spawn(arena, &"troll", center + Vector3.RIGHT * 1.5)
	var newer := _spawn(arena, &"troll", center + Vector3.LEFT * 1.5)
	for indexed: bool in [false, true]:
		if indexed:
			_add_distant_enemies(arena)
		arena._elemental._ready_at.clear()
		arena._tick_weapons(0.0)
		_check(first.hp == first.max_hp - 18 and older.hp == older.max_hp - 18 and newer.hp == newer.max_hp, "equal-distance targets use spawn order (indexed=%s)" % indexed)
		for target in [first, older, newer]:
			target.hp = target.max_hp
	arena.queue_free()
	await process_frame


func _add_distant_enemies(arena: Node) -> void:
	for i in range(40):
		arena._spawn(&"skeleton", Vector3(50 + i, 0, 60))
	arena._enemy_grid.rebuild(arena._enemies)


func _test_screen_spell_protection() -> void:
	var arena := await _fixture(Build.ICE)
	arena._build.weapons.assign({Build.ICE: 8, Build.CHAIN: 8, Build.BONE: 8})
	arena._build.passives.assign({Build.FROST: 6, Build.STORM_EYE: 6})
	var stone := _spawn(arena, &"gargoyle", Vector3(1.5, 0, 0))
	stone.ai_mode = &"stone"
	arena._time = 1200.0
	arena._boss_started = true
	arena._dragon_started = true
	arena._tick_boss(0.0)
	var boss: Actor = arena._final_boss
	boss.position = Vector3(3.0, 0, 0)
	arena._damage_enemy(boss, 3000)
	var exposed: Actor = boss.exposed_element()
	for part: Actor in boss._elements:
		part.position = Vector3(120, 0, 0) if part == exposed else Vector3(3.5, 0, 0)
	var old_rng: int = arena._rng.state
	arena._tick_weapons(0.0)
	_check(arena._elemental._ready_at.is_empty(), "bone, absolute zero and judgment stay ready when all visible enemies are protected")
	_check(arena._rng.state == old_rng and arena._elemental._bolts.is_empty(), "protected targets spend neither the cast nor the random roll")
	arena._build.passives[Build.TATTOO] = 6
	arena._tick_weapons(0.0)
	_check(arena._elemental._ready_at.is_empty(), "evolved bone also waits for a relevant target")
	exposed.position = Vector3(0, 0, 2.0)
	arena._tick_weapons(0.0)
	_check(arena._elemental._ready_at.size() == 3 and arena._elemental._frozen.size() == 1, "all three spells cast as soon as the vulnerable echo enters the screen")
	_check(exposed.stun_time == 2.0 and exposed.hp == exposed.max_hp - 38, "the exposed echo receives freeze and evolved bone damage")
	_check(stone.stun_time == 0.0 and stone.hp == stone.max_hp and boss.hp == 7000, "protected enemies remain untouched")
	_check(arena._elemental._bolts.size() == 1 and arena._elemental._bolts[0].position == exposed.position, "judgment picks the only eligible enemy")
	if arena._elemental._bolts.size() == 1:
		var mark: MeshInstance3D = arena._elemental._bolts[0]._ring
		_check(is_instance_valid(mark) and mark.visible and mark.material_override.albedo_color == Color("#9effdf"), "friendly judgment retains its distinct mint world marker")
	arena.queue_free()
	await process_frame


func _test_screen_spells_during_meteor_shake(spell: StringName, side: float) -> void:
	var arena := await _fixture(spell, 71342)
	if spell == Build.ICE:
		arena._build.weapons[Build.ICE] = Build.WEAPON_CAP
		arena._build.passives[Build.FROST] = 6
	var camera: Camera3D = arena._camera
	arena._update_camera(1.0)
	var depth := (camera.global_position.y - 0.5) / camera.global_basis.z.y
	var ground := camera.global_position - camera.global_basis.z * depth - Vector3.UP * 0.5
	var half_width := camera.size * 0.5 * 480.0 / 270.0
	var pixel: float = arena._camera.world_units_per_pixel()
	var along := camera.global_basis.x * side
	var outside := _spawn(arena, &"troll", ground + along * (half_width + pixel))
	_check(not camera.is_position_in_frustum(outside.position + Vector3.UP * 0.5), "target starts just outside the combat screen")
	arena._time = (PI if side > 0.0 else 3.0 * PI) / (2.0 * 68.0)
	arena._shake_until = arena._time + 0.30
	arena._update_camera(1.0)
	_check(camera.is_position_in_frustum(outside.position + Vector3.UP * 0.5), "two-pixel meteor shake brings the outside target into the rendered view")
	var rng_before: int = arena._rng.state
	arena._tick_weapons(0.0)
	_check(arena._elemental._ready_at.is_empty() and arena._rng.state == rng_before and outside.hp == outside.max_hp and outside.frozen_until <= arena._time,
		"render shake alone must not turn an outside target into a real cast: " + spell)
	var inside := _spawn(arena, &"troll", ground - along * (half_width - pixel))
	_check(not camera.is_position_in_frustum(inside.position + Vector3.UP * 0.5), "shake pushes the opposite combat-edge target outside the rendered view")
	arena._tick_weapons(0.0)
	var reached_inside: bool = inside.frozen_until > arena._time if spell == Build.ICE else inside.hp < inside.max_hp
	_check(arena._elemental._ready_at.has(spell) and reached_inside and outside.hp == outside.max_hp and outside.frozen_until <= arena._time,
		"the spell still affects the target inside the unshaken combat screen and does not hit the outside target: " + spell)
	arena.queue_free()
	await process_frame


func _test_chain_steam() -> void:
	var arena := await _fixture(Build.CHAIN)
	arena._build.perks.append(Build.STEAM_BURST)
	var lead := _spawn(arena, &"skeleton", Vector3(1.1, 0, 0))
	var screened := _spawn(arena, &"skeleton", Vector3(3.0, 0, 0))
	var clear := _spawn(arena, &"skeleton", Vector3(1.1, 0, 2.8))
	_check(arena._combos._try_cloud(arena, Vector3(3.3, 0, 0), true), "steam lies across the second lightning route")
	arena._tick_weapons(0.0)
	_check(lead.hp == 2 and screened.hp == screened.max_hp and clear.hp == 2, "the next jump avoids steam and selects a visible alternative")
	var args := OS.get_cmdline_user_args()
	if args.size() > 2 and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[2]) == OK, "lightning jump preview saved")
	arena._time = arena._combos._clouds[0].ends
	arena._elemental._ready_at.clear()
	lead.hp = lead.max_hp
	clear.hp = clear.max_hp
	arena._tick_weapons(0.0)
	_check(lead.hp == 2 and screened.hp == 2 and clear.hp == clear.max_hp, "a later lightning jump uses the nearest route immediately at steam expiry")
	arena.queue_free()
	await process_frame


func _test_chain_steam_rim(jump: bool) -> void:
	var arena := await _fixture(Build.CHAIN)
	arena._build.perks.append(Build.STEAM_BURST)
	var cloud := Vector3(160.0, 0.0, 160.0)
	var start := cloud + Vector3(-0.5, 0.0, 1.96)
	var end := start + Vector3.RIGHT
	arena._player.position = start + Vector3.BACK * 1.3 if jump else start
	_check(arena._combos.steam_at_contact(arena, cloud), "create an actual steam occluder")
	var lead: Actor = _spawn(arena, &"troll", start) if jump else null
	var screened := _spawn(arena, &"troll", end)
	var alternative: Actor
	if jump:
		alternative = _spawn(arena, &"troll", start + Vector3.LEFT * 1.55)
		_add_distant_enemies(arena)
		_check(arena._enemy_grid.ready, "the jump probes the dense target index")
	_check(not arena._combos.steam_at(start, arena._time) and not arena._combos.steam_at(end, arena._time)
		and arena._combos.steam_at(start.lerp(end, 0.5), arena._time), "the one-metre arc cuts the steam rim with both ends outside")
	_check(not arena._wall_between(start, end), "only steam, not a physical wall, covers the short route")
	arena._tick_weapons(0.0)
	_check(screened.hp == screened.max_hp, "steam protects the short opening or jump (jump=%s)" % jump)
	if jump:
		_check(lead.hp == lead.max_hp - 18 and alternative.hp == alternative.max_hp - 18,
			"the obstructed short jump does not consume a hit or prevent a clear alternative")
	else:
		_check(not arena._elemental._ready_at.has(Build.CHAIN), "when the only opening line crosses steam, the cast stays ready")
		alternative = _spawn(arena, &"troll", start + Vector3.LEFT * 1.55)
		arena._elemental._ready_at.clear()
		arena._tick_weapons(0.0)
		_check(alternative.hp == alternative.max_hp - 18 and screened.hp == screened.max_hp,
			"the obstructed nearest opening target is replaced by a clear target")
	var before_lightning := screened.hp
	arena._on_lightning(start)
	_check(screened.hp == before_lightning - 25, "natural lightning still strikes through the same steam rim")
	var ends: float = arena._combos._clouds[0].ends
	arena._time = ends
	arena._elemental._ready_at.clear()
	screened.hp = screened.max_hp
	arena._tick_weapons(0.0)
	_check(screened.hp == screened.max_hp - 18, "the short opening or jump works again at exact steam expiry (jump=%s)" % jump)
	arena.queue_free()
	await process_frame


func _test_water() -> void:
	var arena := await _fixture(Build.WATER)
	var primary := _spawn(arena, &"gargoyle", Vector3(2.6, 0, 0))
	var nearby := _spawn(arena, &"gargoyle", Vector3(2.6, 0, 0.55))
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 2, "water casts two missiles by default")
	arena._build.weapons[Build.WATER] = 8
	arena._elemental._ready_at.clear()
	_flush_shots(arena)
	arena._tick_weapons(0.0)
	_step_shots(arena, 16)
	_check(primary.hp < 120 and nearby.hp < 120, "max water missile creates a splash")
	_flush_shots(arena)
	primary.hp = 120
	nearby.hp = 120
	primary.elite = &"swift"
	nearby.ai_mode = &"stone"
	nearby.ai_until = arena._time + 3.0
	var stone_until := nearby.ai_until
	arena._hero.meta.configure({}, {&"flood": 100})
	arena._build.passives[Build.TIDE] = 6
	var mastered_damage := roundi(float(arena._build.weapon_damage(Build.WATER)) * 1.05)
	arena._elemental._ready_at.clear()
	arena._tick_weapons(0.0)
	_advance(arena, 9)
	_check(primary.hp == 120 - mastered_damage and primary.spell_push.x > 0, "tsunami advances, pushes and benefits from flood mastery")
	_check(primary.elemental_hits.has(&"water"), "evolved water damage counts as the water element against elites")
	_check(nearby.hp == 120 and nearby.ai_until == stone_until + 2.0, "tsunami extends petrification without dealing damage to a stone gargoyle")
	_check(arena._elemental.water_at(Vector3(1.4, 0, 0), arena._time) >= 100, "tsunami leaves an actual wet area")
	_check(arena._conductive_water_at(Vector3(0.2, 0, 0)).contains(Vector3(1.7, 0, 0)), "water field participates in lightning connectivity")
	await _preview()
	arena._elemental._add_field(arena, Vector3(0, 0, -2), 2.2, 4.0, 0, 701)
	arena._elemental._add_field(arena, Vector3(-3, 0, -2), 1.55, 4.0, 0, 702)
	_check(arena._conductive_water_at(Vector3(0.2, 0, 0)).contains(Vector3(-5.7, 0, -2)), "touching water from separate casts connects to natural puddles")
	_advance(arena, 300)
	_check(arena._elemental.water_at(Vector3(1.4, 0, 0), arena._time) == -1, "surge water expires")
	arena.queue_free()
	await process_frame


func _test_wave_visual_lifecycle() -> void:
	var arena := await _fixture(Build.WATER, 14)
	var origin := Vector3(96, 0, 100)
	arena._player.position = origin
	arena._world.follow(origin)
	await physics_frame
	await physics_frame
	_check(not arena._wall_between(origin, origin + Vector3.RIGHT * 7.0), "the seeded frontier corridor is clear before adding the test wall")
	var target := _spawn(arena, &"troll", origin + Vector3.RIGHT * 5.0)
	arena._build.weapons[Build.WATER] = 8
	arena._build.passives[Build.TIDE] = 6
	arena._elemental._cast_wave(arena, target)
	var wave: Variant = arena._elemental._waves.back()
	var view := wave.get("view") as Sprite3D
	if not is_instance_valid(view):
		_check(false, "a tsunami owns a visual bound to the advancing wave")
		arena.queue_free()
		await process_frame
		return
	_advance(arena, 9)
	_check(view.visible and view.position.slide(Vector3.UP).is_equal_approx(origin + Vector3.RIGHT * wave.travel), "PixelFX advances with the actual hit center")
	var wall: MeshInstance3D = arena._world.block(origin + Vector3(3.0, 0.5, 0.0), Vector3(0.2, 1, 2), Color.WHITE, true)
	await physics_frame
	await physics_frame
	_advance(arena, 10)
	_check(arena._elemental._waves.is_empty() and not view.visible and target.hp == target.max_hp, "a wall terminates the wave and its visual together")
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	await physics_frame
	await physics_frame
	arena._elemental._cast_wave(arena, target)
	_check(arena._elemental._waves.back().view == view, "the next wave can reuse the recycled effect")
	_advance(arena, 35)
	_check(arena._elemental._waves.is_empty() and not view.visible and arena._elemental.is_spell_water(origin + Vector3.RIGHT * 6.0, arena._time), "full travel retires the crest and preserves the water it left behind")
	arena._elemental._cast_wave(arena, target)
	arena._finish_run()
	_check(arena._elemental._waves.is_empty() and not view.visible, "settlement removes in-flight tsunami visuals")
	paused = false
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + ".bak")
	arena.queue_free()
	await process_frame


func _test_wave_wall_contact(indexed: bool) -> void:
	var arena := await _fixture(Build.WATER)
	var origin := Vector3(160, 0, 160)
	arena._player.position = origin
	arena._build.weapons[Build.WATER] = Build.WEAPON_CAP
	arena._build.passives[Build.TIDE] = 6
	arena._world.block(origin + Vector3(2.08, 0.5, 0), Vector3(0.014, 1, 7), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._crowd_static_rays = indexed
	var exposed := _spawn(arena, &"troll", origin + Vector3(2.05, 0, 2.638))
	var covered := _spawn(arena, &"troll", origin + Vector3.RIGHT * 2.095)
	arena._elemental._cast_wave(arena, covered)
	var crest: Sprite3D = arena._elemental._waves.back().view
	_advance(arena, 9)
	_check(exposed.hp == exposed.max_hp and covered.hp == covered.max_hp, "both targets are untouched before the wall-crossing step (indexed=%s)" % indexed)
	var damage: int = arena._build.weapon_damage(Build.WATER)
	_advance(arena, 1)
	_check(exposed.hp == exposed.max_hp - damage and exposed.spell_push.x > 0, "the wave hits at its final open edge (indexed=%s)" % indexed)
	_check(covered.hp == covered.max_hp and covered.spell_push.is_zero_approx(), "nearby thin cover blocks both the hit and push (indexed=%s)" % indexed)
	_check(arena._elemental._waves.is_empty() and not crest.visible, "the wave and crest stop at the wall (indexed=%s)" % indexed)
	var fields: Array = arena._elemental._fields
	_check(fields.size() == 2 and fields[1].center.is_equal_approx(origin + Vector3.RIGHT * 2.0), "the last water segment forms before the wall (indexed=%s)" % indexed)
	_check(arena._is_water_at(exposed.position), "the wall-side field still wets the exposed target after the crest is gone (indexed=%s)" % indexed)
	var hp_after_impact := exposed.hp
	_advance(arena, 1)
	_check(exposed.hp == hp_after_impact, "recycling the wave cannot trigger a second hit (indexed=%s)" % indexed)
	arena.queue_free()
	await process_frame


func _test_bone() -> void:
	var arena := await _fixture(Build.BONE)
	var targets: Array[Actor] = []
	for i in range(5):
		var target := _spawn(arena, &"gargoyle", Vector3(1.8 + 1.2 * i, 0, 0))
		target.elite = &"swift"
		targets.append(target)
	arena._tick_weapons(0.0)
	_check(targets.filter(func(enemy: Actor) -> bool: return enemy.hp == 100).size() == 1, "bone chooses one target at base rank")
	_check(targets.filter(func(enemy: Actor) -> bool: return enemy.elemental_hits.has(&"earth")).size() == 1, "basic bone strike registers an earth hit")
	for target in targets:
		target.hp = 120
		target.elemental_hits.clear()
	arena._build.weapons[Build.BONE] = 8
	arena._elemental._ready_at.clear()
	arena._tick_weapons(0.0)
	_check(targets.filter(func(enemy: Actor) -> bool: return enemy.bleed_until == arena._time + 3.0).size() == 4, "four distinct max-rank bone spikes bleed")
	for target in targets:
		target.elemental_hits.clear()
	_advance(arena, 60)
	_check(targets.filter(func(enemy: Actor) -> bool: return enemy.hp == 95).size() == 4, "bleed applies real periodic damage")
	_check(targets.filter(func(enemy: Actor) -> bool: return enemy.elemental_hits.has(&"earth")).size() == 4, "a delayed bleed tick retains its bone spell attribution")
	for target in targets:
		target.elemental_hits.clear()
	arena._build.passives[Build.TATTOO] = 6
	arena._elemental._ready_at.clear()
	arena._tick_weapons(0.0)
	_check(targets.all(func(enemy: Actor) -> bool: return enemy.lift_time == 1.0 and enemy.stun_time == 1.0), "earth rend lifts and disables all visible foes")
	_check(targets.all(func(enemy: Actor) -> bool: return enemy.elemental_hits.has(&"earth")), "earth rend counts toward the elite elemental achievement")
	arena.queue_free()
	await process_frame


func _test_bone_bleed_refresh() -> void:
	var arena := await _fixture(Build.BONE, 71342)
	arena._build.weapons[Build.BONE] = Build.WEAPON_CAP
	arena._build.passives[Build.TOME] = 6
	var target := _spawn(arena, &"troll", Vector3(2.5, 0, 0))
	arena._tick_weapons(0.0)
	_advance(arena, 135)
	_check(target.hp == 270, "bone spike deals 20 direct damage and two bleed ticks by 2.25 s")
	# A cooldown-reduced cast can refresh bleed between consecutive ticks.
	arena._build.passives[Build.TATTOO] = 2
	arena._tick_weapons(0.0)
	_check(target.hp == 244 and is_equal_approx(target.bleed_until - arena._time, 3.0), "recast updates the damage and refreshes the three-second duration")
	_advance(arena, 45)
	_check(target.hp == 237, "refresh retains the scheduled 3.00 s tick and uses the new bleed damage")
	_advance(arena, 136)
	_check(target.hp == 223 and arena._time > target.bleed_until, "refreshed bleed ticks through expiration without stacking")
	arena._tick_weapons(0.0)
	var health := target.hp
	_advance(arena, 59)
	_check(target.hp == health, "a fresh bleed waits a full second before damage")
	_advance(arena, 1)
	_check(target.hp == health - 7, "the first tick of a new bleed is not inherited from the expired one")
	arena.queue_free()
	await process_frame


func _test_bone_bleed_battle_clock() -> void:
	var arena := await _fixture(Build.BONE, 71342)
	const STEP := 1.0 / 60.0
	const CAST_AT := 40.0
	arena._build.weapons[Build.BONE] = Build.WEAPON_CAP
	var target := _spawn(arena, &"troll", Vector3(2.5, 0, 0))
	arena._time = CAST_AT
	arena._tick_weapons(STEP)
	arena._elemental.advance(arena, STEP)
	_advance(arena, 59)
	_check(target.hp == 280, "the casting step is not part of the first second of bleed")
	_advance(arena, 1)
	_check(target.hp == 275, "the first bleed hit happens exactly one battle second after the cast")
	_advance(arena, 119)
	_check(target.hp == 270, "the third bleed tick does not fire before its deadline")
	arena._time = CAST_AT + 3.0
	arena._tick_weapons(STEP)
	arena._elemental.advance(arena, STEP)
	_check(target.hp == 245, "recasting at the expiry still applies the already scheduled final tick")
	_advance(arena, 59)
	_check(target.hp == 245, "refreshing on a deadline does not advance the next tick")
	_advance(arena, 1)
	_check(target.hp == 240, "the refreshed effect ticks once at its next deadline")
	arena.queue_free()
	await process_frame


func _test_holy() -> void:
	var arena := await _fixture(Build.HOLY)
	var skeleton := _spawn(arena, &"skeleton", Vector3(1.8, 0, 0))
	skeleton.hp = 100
	arena._tick_weapons(0.0)
	_step_shots(arena, 16)
	_check(skeleton.hp == 64, "holy projectiles deal double damage to undead")
	arena._build.weapons[Build.HOLY] = 8
	arena._build.passives[Build.FANG] = 5
	arena._elemental._ready_at.clear()
	skeleton.hp = 20
	arena._player.hp = 80
	arena._tick_weapons(0.0)
	_step_shots(arena, 20)
	_check(arena._enemies.is_empty() and arena._player.hp == 83, "holy kill heals one, and lifesteal uses actual HP removed")
	var target := _spawn(arena, &"gargoyle", Vector3(2.5, 0, 0))
	arena._build.passives[Build.HOLY_BADGE] = 6
	arena._elemental._ready_at.clear()
	_flush_shots(arena)
	arena._tick_weapons(0.0)
	_check(arena._elemental._fields.size() == 1 and target.hp == 120, "holy evolution places a sustained zone")
	_advance(arena, 61)
	_check(target.hp == 78, "holy zone deals periodic damage")
	arena.queue_free()
	await process_frame


func _test_curse() -> void:
	var arena := await _fixture(Build.CURSE)
	arena._time = 0.0
	var target := _spawn(arena, &"gargoyle", Vector3(1.31, 0, 0))
	arena._tick_weapons(0)
	arena._elemental.advance(arena, 0.0)
	_check(arena._elemental._curses.size() == 1 and target.hp == 105, "curse summons a contact orb")
	arena._build.weapons[Build.CURSE] = 8
	for seconds in [4.1, 8.2, 12.3]:
		arena._time = seconds
		arena._tick_weapons(0)
	_check(arena._elemental._curses.size() == 4, "max curse accumulates four orbiters")
	arena._time = 0.0
	target.shadow_ready_at = 0.0
	arena._elemental.advance(arena, 0.0)
	_check(target.curse_time > 0.0, "max rank curses a contacted enemy")
	var before := target.hp
	arena._damage_enemy(target, 20)
	_check(target.hp == before - 22, "curse increases incoming damage by ten percent")
	arena._build.passives[Build.MASK] = 6
	target.position = Vector3(2.7, 0, 0)
	arena._elemental.advance(arena, 0.0)
	_check(target.spell_push.x < 0 and arena._elemental._curses[0].pixel_size > 0.013, "void evolution enlarges and attracts")
	arena.queue_free()
	await process_frame


func _test_curse_contact(dense: bool) -> void:
	var arena := await _fixture(Build.CURSE)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	arena._time = 0.0
	var contact := origin + Vector3.RIGHT * 1.3
	var stone := _spawn(arena, &"gargoyle", contact + Vector3.RIGHT * 0.03)
	stone.ai_mode = &"stone"
	var cooling := _spawn(arena, &"troll", contact + Vector3.RIGHT * 0.08)
	cooling.shadow_ready_at = 2.0
	var blocked := _spawn(arena, &"troll", contact + Vector3.RIGHT * 0.25)
	arena._world.block(contact + Vector3(0.17, 0.5, 0), Vector3(0.10, 1, 0.13), Color.WHITE, true)
	var first := _spawn(arena, &"troll", contact + Vector3.BACK * 0.36)
	var second := _spawn(arena, &"troll", contact + Vector3.FORWARD * 0.36)
	if dense:
		for i in range(40):
			_spawn(arena, &"skeleton", origin + Vector3(12, 0, i))
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._enemy_grid.ready == dense, "curse contact covers both linear and indexed battle snapshots")
	arena._tick_weapons(0.0)
	arena._elemental.advance(arena, 0.0)
	_check(first.hp == 285 and second.hp == 300, "orb reaches the first equally near eligible enemy past protection and cooldown")
	arena._elemental.advance(arena, 0.0)
	_check(first.hp == 285 and second.hp == 285, "recently hit enemy does not block the next eligible contact")
	arena._elemental.advance(arena, 0.0)
	_check(first.hp == 285 and second.hp == 285 and stone.hp == 120 and cooling.hp == 300 and blocked.hp == 300, "the orb never hits through a wall or ignores protection and shared hit cooldown")
	arena.queue_free()
	await process_frame


func _fixture(id: StringName, seed_override := 0) -> Node:
	var arena := ArenaScene.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = seed_override
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	arena._build.weapons.clear()
	arena._build.weapons[id] = 1
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._rng.seed = 14
	return arena


func _spawn(arena: Node, kind: StringName, at: Vector3) -> Actor:
	arena._spawn(kind, at)
	return arena._enemies.back()


func _step_shots(arena: Node, frames: int) -> void:
	for _i in range(frames):
		arena._tick_shots(1.0 / 60.0)


func _flush_shots(arena: Node) -> void:
	for shot: Variant in arena._shots:
		shot.view.queue_free()
	arena._shots.clear()


func _advance(arena: Node, frames: int) -> void:
	for _i in range(frames):
		arena._time += 1.0 / 60.0
		arena._elemental.advance(arena, 1.0 / 60.0)


func _preview(slot := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[slot]) == OK, "elemental preview renders")
	await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
