extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")

var failures: Array[String] = []
var captures: Array[Image] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_scorch()
	await _test_lethal_ember_pickups(false)
	await _test_lethal_ember_pickups(true)
	await _test_last_ember_lethal()
	await _test_snow()
	await _test_snow_mirage_clearance()
	await _test_snow_first_split_during_freeze()
	await _test_fan_source_after_death()
	await _test_fan_cancels_on_settlement(false)
	await _test_fan_cancels_on_settlement(true)
	await _test_ice_wall_lifetime()
	await _test_spawn_around_live_ice_wall()
	await _test_colossus()
	await _test_colossus_summons_wait_for_thaw(false)
	await _test_colossus_summons_wait_for_thaw(true)
	await _test_colossus_summons_wait_for_thaw(false, false)
	await _test_colossus_interrupted_stomp(false)
	await _test_colossus_interrupted_stomp(true)
	await _test_colossus_launched_rock()
	await _test_colossus_rock_outlives_caster(false)
	await _test_colossus_rock_outlives_caster(true)
	await _test_frozen_regional_boss(Biomes.WASTES, &"scorch_demon", 485.0)
	await _test_frozen_regional_boss(Biomes.FROST, &"snow_maiden", 484.5)
	await _test_frozen_regional_boss(Biomes.KING, &"earth_colossus", 488.0)
	await _test_frozen_ember()
	await _test_paralyzed_ember()
	_write_montage()
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: regional bosses, frozen attack gates, fixed icicle lanes, ice wall expiry, mirages, quake, stomp, rocks, core and rewards.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_scorch() -> void:
	var arena := await _fixture(Biomes.WASTES, &"scorch_demon")
	var boss: Node = arena._boss
	var anchor := Vector3(-7.0, 0.0, -4.0)
	boss.position = anchor
	boss._track = anchor + Vector3.LEFT * 3.0
	arena._player.position = anchor + Vector3.BACK * 2.5
	arena._time = 483.0
	arena._tick_boss(0.0)
	_check(arena._meteors.size() == 5 and arena._boss_fires.size() == 1, "demon casts exactly five meteors and leaves a lava footprint")
	const SANDSTORM_START := 540.0
	arena._time = SANDSTORM_START
	boss._meteor_at = INF
	arena._terrain.step(arena)
	_check(arena._terrain.sandstorm(), "scorch warning is tested in an active wasteland sandstorm")
	arena._tick_boss(0.0)
	_check(is_instance_valid(boss._cone), "demon telegraphs a fixed fire cone")
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	_check(hud._boss_hint.visible and "横移" in hud._boss_hint.text, "boss panel explains how to dodge the windup")
	var original: PackedVector3Array = boss.flame_outline(arena._time)
	_check(hud._boss_sector.visible and hud._ground_warnings.get_index() > hud._field_mask.get_index() and hud._ground_warnings.get_index() < hud.player_silhouette.get_index(), "the cone outline stays above the weather and below the player")
	_check(boss.flame_exposure(arena._player.position, arena._time) > 0.0, "the replay can read the harmless windup's exposure")
	await _capture_scorch(arena)
	boss.position = anchor + Vector3.RIGHT * 3.0
	arena._time = SANDSTORM_START + 0.64
	arena._tick_boss(0.0)
	_check(arena._player.hp == 100 and boss.flame_outline(arena._time) == original, "a displaced caster cannot move the harmless locked cone")
	arena._time = SANDSTORM_START + 1.0
	arena._tick_boss(0.0)
	_check(arena._player.hp == 65 and arena._journal.last_hit == &"demon_breath", "the cone takes 35 HP and identifies the breath attack")
	arena._update_hud()
	_check("喷火中" in hud._boss_hint.text, "boss panel marks the active cone")
	arena._player.position = anchor + Vector3.LEFT * 2.5
	arena._player.hurt_time = 0.0
	arena._time = SANDSTORM_START + 2.0
	arena._tick_boss(0.0)
	_check(arena._player.hp == 65, "player can sidestep sustained cone damage")
	_check(boss.flame_exposure(arena._player.position, arena._time) == 0.0, "the sidestep also leaves the exposure geometry")
	arena._player.position = anchor + Vector3.BACK * 2.5
	arena._world.block(anchor + Vector3(0, 0.8, 1.3), Vector3(1.0, 1.6, 0.55), Color("#5f524d"), true)
	_check(arena._wall_between(anchor, arena._player.position), "test wall separates the cone origin from the player")
	_check(boss.flame_exposure(arena._player.position, arena._time) == 0.0, "the exposure helper recognizes actual cover")
	arena._time = SANDSTORM_START + 3.0
	arena._tick_boss(0.0)
	_check(arena._player.hp == 65, "solid cover still blocks the boss cone despite its visible sector")
	var split_center: Vector3 = boss.position
	arena._world.block(split_center + Vector3(1.6, 0.6, 0.0), Vector3(0.3, 1.2, 0.45), Color.WHITE, true)
	arena._damage_enemy(boss, 9999)
	_check(boss.phase == 2 and boss.hp == 1250 and boss._embers.size() == 3 and not boss.sprite.visible, "only three embers are present in phase two")
	_check(boss._embers[0].position.is_equal_approx(split_center + Vector3.RIGHT * 0.8), "a blocked ember contracts toward the boss instead of spawning in cover")
	var open_slot := split_center + Vector3(cos(TAU / 3.0), 0, sin(TAU / 3.0)) * 1.6
	_check(boss._embers[1].position.is_equal_approx(open_slot), "the unobstructed ember keeps its original slot")
	arena._update_hud()
	_check(not hud._boss_sector.visible and "小火魔" in hud._boss_hint.text, "phase transition clears the flame cues immediately")
	await _capture(arena)
	for ember in boss._embers.duplicate():
		_check(ember.hp == 300, "each ember has 300 HP")
		arena._damage_enemy(ember, 300)
	_check(arena._boss_fires.size() == 4, "each shattered ember leaves its own fire zone")
	arena._tick_boss(0.0)
	_check(arena._boss == null, "clearing the embers defeats the demon")
	_reward(arena, Build.CORE)
	await _cleanup(arena)


func _test_lethal_ember_pickups(revive: bool) -> void:
	var arena := await _fixture(Biomes.WASTES, &"scorch_demon")
	arena._boss_intro = 0.0
	arena._player.position = Vector3.ZERO
	arena._player.cooldown = 2.0
	arena._player.hp = 24
	arena._has_revival = revive
	var boss: Node = arena._boss
	boss.position = Vector3.RIGHT * 5.0
	arena._damage_enemy(boss, 9999)
	var ember: Node = boss._embers[0]
	ember.position = Vector3.RIGHT * 0.97
	ember.hp = 1
	arena._spawn_shot(Build.ARCANE, ember, Vector3.RIGHT)
	arena._shots.back().view.position = Vector3(0.76, 0.57, 0.0)
	arena._drop_coins(Vector3.ZERO, 10)
	arena._drop_xp(Vector3.ZERO, 5)
	var reward: Array[StringName] = [Build.CORE]
	arena._drop_chest(Vector3.ZERO, reward)
	arena._physics_process(1.0 / 60.0)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"demon_burst" and arena._kills == 1, "an in-flight spell shatters an ember and downs the player during the projectile step")
	_check(arena._coins == 0 and arena._coin_drops.size() == 1 and arena._boss_treasures.size() == 1 and arena._build.passive_rank(Build.CORE) == 0, "the fatal spell frame cannot collect coins or open a chest")
	_check(arena._orbs.size() == 1 and arena._build.total_xp == 0 and arena._build.choices.is_empty(), "the fatal spell frame does not collect XP or queue an unseen level")
	arena._physics_process(1.0 / 60.0)
	if revive:
		_check(arena._player.hp == 50 and arena._revival_used and not arena._run_finished, "the next step revives before collecting resumes")
		_check(arena._coins == 10 and arena._build.passive_rank(Build.CORE) == 1 and arena._build.total_xp == 5, "revival permits nearby rewards to be collected once")
		_check(arena._upgrade_menu.visible and paused and not arena._build.choices.is_empty(), "a level earned after revival both pauses and shows its choices")
		arena._upgrade_menu._buttons[0].pressed.emit()
		_check(not paused and not arena._upgrade_menu.visible and arena._build.choices.is_empty(), "selecting the visible upgrade resumes play")
	else:
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(arena._run_finished and arena._hud._result_stats.text.contains("小火魔爆炸") and saved.career.get("total.kills") == 1, "defeat retains the kill and actual damage source")
		_check(not saved.career.has("max.gold") and not saved.career.has("total.chests"), "uncollected rewards do not enter the career on defeat")
	paused = false
	await _cleanup(arena)


func _test_last_ember_lethal() -> void:
	var arena := await _fixture(Biomes.WASTES, &"scorch_demon", 125)
	var boss: Node = arena._boss
	boss.position = Vector3.RIGHT * 5.0
	arena._player.position = Vector3.LEFT * 8.0
	arena._damage_enemy(boss, 1250)
	for i in range(2):
		arena._damage_enemy(boss._embers.back(), 300)
	var last: Node = boss._embers[0]
	var survivor: Node = arena._spawn(&"skeleton", Vector3.FORWARD)
	last.position = Vector3.RIGHT
	last.hp = 1
	arena._player.position = Vector3.ZERO
	arena._player.hp = 24
	arena._player.hurt_time = 0.0
	arena._on_meteor_burn(Vector3.RIGHT * 2.9)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"demon_burst", "the last ember's explosion can still be lethal")
	_check(arena._boss_kills == 1 and arena._paid_boss_dust == 50 and arena._boss == null, "the last ember completes the regional boss before player settlement")
	_check(survivor.hp == survivor.max_hp and arena._boss_treasures.size() == 1 and arena._orbs.size() == 3, "nested defeat leaves exactly one reward batch and preserves other enemies")
	arena._resolve_downed_player()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._run_finished and not arena._settlement_won and saved.career.get("total.bosses", 0) == 1, "failure still saves the completed regional boss without counting a win")
	_check(saved.career.get("total.chests", 0) == 0 and arena._build.total_xp == 0 and saved.stardust == 90, "the 50 boss dust survives once without collecting the chest or gems")
	await process_frame
	_check(not is_instance_valid(boss) and arena._enemies.has(survivor), "deferred parent cleanup removes only the defeated boss")
	paused = false
	await _cleanup(arena)


func _test_snow() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden")
	var boss: Node = arena._boss
	var anchor := Vector3(-6.0, 0.0, 4.0)
	boss.position = anchor
	arena._player.position = anchor + Vector3.BACK * 4.0
	boss._wall_at = 485.0
	arena._time = 484.0
	arena._regional_weather.advance(arena)
	arena._tick_boss(0.0)
	var preview: Node3D = boss._fan_preview
	_check(arena._regional_weather.blizzard_live(arena._time, true) and is_instance_valid(preview) and preview.get_child_count() == 5 and arena._enemy_director._bolts.is_empty(), "the blizzard stays active while five harmless icicle lanes are marked")
	arena._update_hud()
	_check("横移" in arena._hud._boss_hint.text, "the dodge cue stays readable over dense snow")
	var hud: CanvasLayer = arena._hud
	_check(hud._ice_fan.visible and hud._ice_fan.get_child_count() == 5 and hud._ice_fan.get_index() > hud._field_mask.get_index() and hud._ice_fan.get_index() < hud.player_silhouette.get_index(), "the five projected lanes render above fog and below the player")
	await _capture_fan(arena)
	arena._player.position = anchor + Vector3.LEFT * 4.0
	arena._time = boss._fan_at - 0.01
	arena._tick_boss(0.2)
	_check(arena._enemy_director._bolts.is_empty() and boss.position == anchor and boss._fan_heading == Vector3.BACK, "moving during the tell does not move or retarget the origin")
	arena._time = boss._fan_at
	arena._tick_boss(0.0)
	_check(arena._enemy_director._bolts.size() == 5 and not preview.visible and not is_instance_valid(boss._fan_preview), "all five icicles launch once and clear the warning")
	arena._update_hud()
	_check(not hud._ice_fan.visible, "launch clears the projected lanes")
	for i in range(arena._enemy_director._bolts.size()):
		var bolt: Variant = arena._enemy_director._bolts[i]
		var expected := Vector3.BACK.rotated(Vector3.UP, boss.FAN_OFFSETS[i])
		_check(bolt.direction.is_equal_approx(expected) and bolt.view.position == anchor + Vector3.UP * 0.60, "each shot matches its locked preview lane")
	arena._enemy_director.advance_attacks(arena, 0.70)
	_check(arena._player.hp == 100, "sidestepping the telegraphed fan avoids actual damage")
	arena._player.position = anchor + Vector3.BACK * 4.0
	arena._time = 485.0
	arena._tick_boss(0.0)
	await physics_frame
	await physics_frame
	_check(is_instance_valid(boss._wall) and arena._wall_between(boss.position, arena._player.position), "ice wall registers an actual physics obstacle")
	arena._time = 490.0
	arena._tick_boss(0.0)
	await process_frame
	_check(not is_instance_valid(boss._wall), "wall despawns five seconds later")
	arena._time = 490.66
	arena._tick_boss(0.0)
	arena._time = 524.0
	arena._regional_weather.advance(arena)
	_check(arena._regional_weather.blizzard_live(arena._time, true), "blizzard does not expire with normal weather duration")
	arena._tick_boss(0.0)
	var interrupted: Node3D = boss._fan_preview
	arena._damage_enemy(boss, 9999)
	_check(boss.hp == 900 and boss.phase == 2 and boss._mirages.size() == 2 and not arena._regional_weather.blizzard_live(arena._time, true), "phase two ends boss snow and creates two one-hit decoys")
	_check(is_instance_valid(interrupted) and not interrupted.visible and not is_instance_valid(boss._fan_preview), "phase change discards the stale ice lanes")
	_check(boss.sprite.modulate == boss._mirages[0].sprite.modulate, "the phase transition does not visually reveal the true body")
	var last: Vector3 = boss.position
	arena._time += 0.05
	arena._tick_boss(0.0)
	arena._time = boss._fan_at
	arena._tick_boss(0.0)
	arena._time = boss._swap_at
	arena._tick_boss(0.0)
	_check(not boss.position.is_equal_approx(last), "true body changes to a different random slot")
	await _capture(arena)
	var fake: Node = boss._mirages[0]
	arena._damage_enemy(fake, 1)
	_check(fake.hp == 0 and boss._mirages.size() == 1 and boss.hp == 900, "the fake breaks without damaging the true body")
	var other: Node = boss._mirages[0]
	arena._damage_enemy(boss, 900)
	_check(other.hp == 0 and not arena._enemies.has(other), "true body death cleans up remaining mirages")
	_reward(arena, Build.FROST)
	await _cleanup(arena)


func _test_snow_mirage_clearance() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden", 71342)
	var boss: Node = arena._boss
	var target := Vector3(96, 0, 96)
	arena._player.position = target
	boss.position = target + Vector3.RIGHT * 6.0
	boss._fan_at = INF
	var standard: Array[Vector3] = []
	for i in range(3):
		var angle := TAU * i / 3.0 + 0.28
		standard.append(target + Vector3(cos(angle), 0, sin(angle)) * 4.0)
	arena._world.block(standard[0] + Vector3.UP * 0.6, Vector3(0.36, 1.2, 0.36), Color.WHITE, true)
	boss._build_wall(target)
	var wall: StaticBody3D = boss._wall
	wall.global_position = standard[1] + Vector3.UP * 0.65
	wall.rotation.y = 0.8
	await physics_frame
	arena._damage_enemy(boss, 900)
	var positions := _snow_positions(boss)
	_check(positions.size() == 3 and standard[2] in positions, "repositioning retains all images and preserves an unblocked slot")
	_check(standard[0] not in positions and standard[1] not in positions, "the split does not land in either static cover or its still-active ice wall")
	for i in range(positions.size()):
		_check(not arena._world.crowd_walls.contains(positions[i]), "relocated image is on open ground")
		for j in range(i):
			_check(positions[i].distance_to(positions[j]) >= 2.0, "relocated images remain visually separate")
	var previous: Vector3 = boss.position
	arena._time = boss._swap_at
	boss.tick(0.0, target)
	_check(boss.position != previous and _snow_positions(boss).all(func(at: Vector3) -> bool: return at in positions), "swapping exchanges distinct positions without re-entering either obstacle")

	arena._damage_enemy(boss._mirages[0], 1)
	arena._time = boss._swap_at
	boss.tick(0.0, target)
	_check(boss._mirages.size() == 1 and boss._wall == null, "ice-wall expiry allows the next swap without reviving a destroyed image")
	var blocked_target := Vector3(180, 0, 180)
	arena._world.block(blocked_target + Vector3.UP * 0.6, Vector3(16, 1.2, 16), Color.WHITE, true)
	var before := _snow_positions(boss)
	var random_state: int = arena._rng.state
	arena._time = boss._swap_at
	boss.tick(0.0, blocked_target)
	_check(_snow_positions(boss) == before and arena._rng.state == random_state and is_equal_approx(boss._swap_at, arena._time + 0.25), "no available formation defers the relocation without moving any image or drawing RNG")
	await _cleanup(arena)


func _snow_positions(boss: Node) -> Array[Vector3]:
	var result: Array[Vector3] = [boss.position]
	for mirage: Node3D in boss._mirages:
		result.append(mirage.position)
	return result


func _test_snow_first_split_during_freeze() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden", 14)
	var boss: Node = arena._boss
	var origin := Vector3(-3.0, 0.0, 1.0)
	boss.position = origin
	boss._fan_at = arena._time + 0.3
	_check(arena._elemental._freeze_screen(arena) and boss.frozen_until == arena._time + 2.0, "Absolute Zero freezes the visible Snow Maiden before her transition")
	var rng_state: int = arena._rng.state
	arena._damage_enemy(boss, 900)
	_check(boss.phase == 2 and boss.hp == 900 and boss._storm.cancelled, "the threshold ends the sustained storm immediately")
	_check(boss.position == origin and boss._mirages.is_empty() and arena._rng.state == rng_state, "a frozen transition does not relocate the boss, summon mirages, or roll a formation")
	_check(boss.objective_hint().contains("冻结中"), "the HUD does not tell the player to find a decoy before they appear")
	arena._time = boss.frozen_until - 0.001
	arena._tick_boss(1.0 / 60.0)
	_check(boss.position == origin and boss._mirages.is_empty() and boss._fan_preview == null, "crossing the old attack time does not initiate actions while frozen")
	arena._time = boss.frozen_until
	arena._tick_boss(1.0 / 60.0)
	_check(boss.position != origin and boss._mirages.size() == 2, "the first thawed step completes the initial three-slot formation")
	_check(is_instance_valid(boss._fan_preview) and is_equal_approx(boss._fan_at - arena._time, 0.65) and arena._enemy_director._bolts.is_empty(), "an overdue fan still gives the full warning after thaw")
	await _cleanup(arena)


func _test_fan_source_after_death() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden")
	var boss: Node = arena._boss
	boss.position = Vector3(96, 0, 96)
	arena._player.position = boss.position + Vector3.BACK * 2.4
	boss._fan_at = arena._time
	arena._tick_boss(0.0)
	arena._time = boss._fan_at
	arena._tick_boss(0.0)
	_check(arena._enemy_director._bolts.size() == 5, "all five real icicles are airborne before the boss dies")
	arena._damage_enemy(boss, 99999)
	arena._damage_enemy(boss, 99999)
	await process_frame
	_check(not is_instance_valid(boss), "the caster is freed before the ice projectile hits")
	arena._player.hp = 1
	arena._enemy_director.advance_attacks(arena, 0.6)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"snow_fan", "the fatal projectile retains the ability fired by the dead caster")
	arena._resolve_downed_player()
	_check(arena._hud._result_stats.text.contains("倒下原因 · 北境雪女的冰锥"), "settlement identifies the ice attack")
	paused = false
	await _cleanup(arena)


func _test_fan_cancels_on_settlement(abyss: bool) -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden")
	arena.abyss = abyss
	var boss: Node = arena._boss
	boss._build_wall(arena._player.position)
	var wall: StaticBody3D = boss._wall
	_check(wall.is_visible_in_tree() and wall.collision_layer == 1, "snow wall starts visible and solid")
	boss._fan_at = arena._time
	arena._tick_boss(0.0)
	var lanes: Node3D = boss._fan_preview
	_check(is_instance_valid(lanes) and arena._enemy_director._reserved_bolts == 5, "wind-up reserves the entire icicle fan")
	if not is_instance_valid(lanes):
		await _cleanup(arena)
		return
	arena._confirm_final_clear(false)
	if abyss:
		_check(lanes.is_visible_in_tree() and arena._enemy_director._reserved_bolts == 5,
			"confirming the final boss kill does not cancel the snow fan while Abyss continues")
		_check(wall.is_visible_in_tree() and wall.collision_layer == 1, "an unfinished Abyss keeps the live ice wall")
		arena._player.hp = 0
		arena._finish_run(false)
	_check(arena._run_finished and not lanes.is_visible_in_tree() and boss._fan_preview == null
		and arena._enemy_director._reserved_bolts == 0 and arena._enemy_director._bolts.is_empty(),
		"settlement cancels an unlaunched snow fan and returns all five reserved slots")
	_check(boss._wall == null and not wall.is_visible_in_tree() and wall.collision_layer == 0
		and wall.is_queued_for_deletion(), "settlement removes the snow wall and collider immediately")
	paused = false
	await _cleanup(arena)


func _test_ice_wall_lifetime() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden", 14)
	var boss: Node = arena._boss
	var origin := Vector3(96, 0, 100)
	var delta := 1.0 / 60.0
	arena._player.position = origin
	arena._world.follow(origin)
	arena._build.weapons.clear()
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._boss_intro = 0.0
	boss.position = origin + Vector3.RIGHT * 4.0
	boss._fan_at = INF
	boss._build_wall(origin)
	var wall: StaticBody3D = boss._wall
	var bank := wall.position.slide(Vector3.UP) + Vector3.LEFT * 0.47
	_check(arena._world.crowd_walls.clear_path(bank, bank + Vector3.RIGHT * 2.0), "no streamed terrain overlaps the ice-wall test corridor")
	arena._player.position = bank
	await physics_frame
	await physics_frame
	arena._time = boss._wall_end - delta * 2.0
	Input.action_press(&"move_east")
	arena._physics_process(delta)
	Input.action_release(&"move_east")
	_check(arena._player.position.x - bank.x < 0.035 and wall.visible, "the physical ice wall blocks real movement before the deadline")
	arena._player.position = bank
	arena._time = boss._wall_end - delta * 0.5
	Input.action_press(&"move_east")
	arena._physics_process(delta)
	Input.action_release(&"move_east")
	_check(arena._player.position.x - bank.x > 0.045, "movement already crosses the old wall edge on its expiration frame")
	_check(not wall.visible and not arena._wall_between(bank, bank + Vector3.RIGHT * 2.0), "both the visual and collider are removed before end-of-frame disposal")
	await process_frame
	boss._build_wall(origin)
	var remaining: StaticBody3D = boss._wall
	await physics_frame
	var side: Vector3 = remaining.global_basis.z
	var center: Vector3 = remaining.position.slide(Vector3.UP)
	_check(arena._wall_between(center - side, center + side), "the replacement wall is physically active")
	arena._damage_enemy(boss, 2000)
	_check(remaining.visible and arena._wall_between(center - side, center + side), "switching to mirages preserves the existing wall")
	arena._damage_enemy(boss, 2000)
	_check(not remaining.visible and not arena._wall_between(center - side, center + side), "snow maiden death retires the remaining wall immediately")
	await _cleanup(arena)


func _test_spawn_around_live_ice_wall() -> void:
	var arena := await _fixture(Biomes.FROST, &"snow_maiden", 14)
	var boss: Node = arena._boss
	var origin := Vector3(96, 0, 100)
	arena._world.follow(origin)
	arena._player.position = origin
	boss.position = origin + Vector3(4.0, 0.0, 2.0)
	boss._build_wall(origin)
	var wall: StaticBody3D = boss._wall
	var center := wall.global_position.slide(Vector3.UP)
	var normal := wall.global_basis.z
	var open := center + normal * 1.6
	_check(not arena._world.crowd_walls.contains(center) and not arena._world.crowd_walls.contains(open), "only the temporary ice wall obstructs the spawn fixture")
	var rng_state: int = arena._rng.state
	_check(not arena._spawn_ground_open(center), "the ice wall rejects a spawn immediately, before physics synchronization")
	_check(arena._reward_ground(center) == center, "a temporary ice wall does not alter the existing drop relocation rule")
	_check(arena._open_wave_position(open, -normal * 1.6).is_equal_approx(center + normal * 0.8), "a blocked slot falls back toward its clear formation center")
	_check(arena._open_wave_position(center, normal * 1.6).is_equal_approx(open), "an already clear slot stays at its authored position")
	arena._spawn_wave(&"goblin", center, 1, 0.0)
	var enemy: Node3D = arena._enemies.back()
	var local := wall.to_local(enemy.position)
	_check(absf(local.z) > 0.45 or absf(local.x) > 1.86, "spawn escapes the rotated ice wall when both the slot and its center are blocked")
	_check(arena._rng.state == rng_state, "ice wall fallback does not consume battle RNG")
	arena._time = boss._wall_end
	boss.expire_wall(arena._time)
	_check(arena._spawn_ground_open(center) and arena._open_wave_position(center, Vector3.ZERO) == center, "expired ice wall releases the original slot without waiting for node disposal")
	await _cleanup(arena)


func _test_colossus() -> void:
	var arena := await _fixture(Biomes.KING, &"earth_colossus")
	# Remove only the landmark reward from this reward fixture.
	for chest in arena._boss_treasures:
		chest.queue_free()
	arena._boss_treasures.clear()
	var boss: Node = arena._boss
	boss.position = Vector3(-5.0, 0.0, 1.0)
	arena._player.position = boss.position + Vector3.BACK * 2.6
	arena._time = 484.0
	arena._tick_boss(0.0)
	_check(arena._has_disaster(Storm.QUAKE), "colossus creates a real earthquake")
	arena._time = 488.0
	arena._tick_boss(0.0)
	_check(boss._strike_radius == 3.0 and is_instance_valid(boss._marker), "stomp warns a three-meter radius")
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._hud._boss_hint.visible and "圈外" in arena._hud._boss_hint.text and arena._player.hp == 100, "stomp warns how to dodge without dealing early damage")
	var args := OS.get_cmdline_user_args()
	if args.size() >= 5 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[4]) == OK, "saved stomp warning and escape hint")
	arena._time = 489.0
	arena._tick_boss(0.0)
	_check(arena._player.hp == 60 and arena._journal.last_hit == &"colossus_stomp", "stomp applies 40 damage under its own attack name")
	await _test_stomp_wave(arena, boss)
	arena._damage_enemy(boss, 9999)
	var trolls := 0
	for enemy in arena._enemies:
		if enemy.kind == &"troll":
			trolls += 1
	_check(boss.hp == 1500 and boss.phase == 2 and is_instance_valid(boss._shell) and trolls == 2, "phase two opens the core and summons two trolls")
	arena._damage_enemy(boss, 50)
	_check(boss.hp == 1400, "exposed core takes twice the usual damage")
	arena._time = 492.0
	var mark: Vector3 = arena._player.position
	arena._tick_boss(0.0)
	_check(is_instance_valid(boss._rock) and boss._rock.landing == mark and boss.impact_warning(arena._time) != null, "rock warning locks the original player position")
	arena._update_hud()
	_check(arena._hud._boss_hint.visible and "落点" in arena._hud._boss_hint.text, "rock warning tells the player to leave the locked landing spot")
	await _capture(arena)
	arena._player.position += Vector3.RIGHT * 2.5
	arena._player.hurt_time = 0.0
	arena._time = 493.5
	arena._tick_boss(0.0)
	_check(arena._player.hp == 60, "player can leave the rock impact zone")
	arena._update_hud()
	_check(arena._hud._boss_hint.visible and "核心外露" in arena._hud._boss_hint.text, "the phase objective returns after the strike")
	arena._damage_enemy(boss, 700)
	_reward(arena, Build.TATTOO)
	await _cleanup(arena)


func _test_colossus_summons_wait_for_thaw(kill_before_thaw: bool, freeze := true) -> void:
	var arena := await _fixture(Biomes.KING, &"earth_colossus", 14)
	var boss: Node = arena._boss
	boss.position = Vector3(-4.0, 0.0, 2.0)
	if freeze:
		_check(arena._elemental._freeze_screen(arena) and boss.frozen_until == arena._time + 2.0, "Absolute Zero freezes the visible colossus")
	else:
		var bolt: Node = arena._add_lightning(boss.position)
		bolt.advance(bolt.started_at + bolt.LEAD)
		_check(boss.stun_time == 1.0 and boss.frozen_until == 0.0, "a natural strike can control the colossus without freeze")
	var release_at: float = maxf(boss.frozen_until, arena._time + boss.stun_time)
	var initial_trolls := _count_trolls(arena)
	arena._damage_enemy(boss, 1500)
	_check(boss.phase == 2 and boss.hp == 1500 and is_instance_valid(boss._shell), "the core is exposed immediately even while frozen")
	_check(_count_trolls(arena) == initial_trolls, "the transition cannot summon trolls while frozen")
	if kill_before_thaw:
		arena._damage_enemy(boss, 750)
		arena._time = release_at
		arena._tick_boss(0.0)
		_check(not arena._active_bosses.has(boss) and _count_trolls(arena) == initial_trolls, "no pending summons survive the colossus's death")
	else:
		arena._time = release_at - 0.001
		boss.tick(boss.stun_time if freeze else 0.999, arena._player.position)
		_check(_count_trolls(arena) == initial_trolls, "a nearly expired freeze still blocks the summons")
		arena._time = release_at
		if not freeze:
			arena._tick_boss(0.001)
		arena._tick_boss(0.0)
		arena._tick_boss(0.0)
		_check(_count_trolls(arena) == initial_trolls + 2, "thaw releases one two-troll reinforcement wave")
	await _cleanup(arena)


func _count_trolls(arena: Node) -> int:
	var count := 0
	for enemy in arena._enemies:
		if enemy.kind == &"troll":
			count += 1
	return count


func _test_colossus_interrupted_stomp(freeze: bool) -> void:
	var arena := await _fixture(Biomes.KING, &"earth_colossus", 125)
	var boss: Node3D = arena._boss
	boss.position = Vector3.RIGHT * 2.8
	arena._time = 484.0
	boss.tick(0.0, arena._player.position)
	var quake: Variant = arena._regional_weather._events[0]
	arena._time = quake.starts
	arena._regional_weather.advance(arena)
	arena._time = 488.0
	boss.tick(0.0, arena._player.position)
	var marker: Node3D = boss._marker
	var deadline: float = boss._impact_at
	_check(quake.live and is_instance_valid(marker) and boss._stomp_wave == null, "the stomp is warned while the previous earthquake is live")
	arena._time += 0.10
	if freeze:
		_check(arena._elemental._freeze_screen(arena) and boss.frozen_until > deadline, "Absolute Zero overlaps the pending stomp")
	else:
		var strike: Node = arena._add_lightning(boss.position)
		strike.advance(strike.started_at + strike.LEAD)
		_check(boss.stun_time == 1.0 and boss.frozen_until == 0.0 and arena._player.hp == 100, "a real strike paralyzes only the colossus")
	boss.tick(0.0, arena._player.position)
	_check(boss._marker == null and not marker.visible and marker.is_queued_for_deletion(), "control removes the stomp warning before its deadline")
	arena._time = deadline
	boss.tick(0.0, arena._player.position)
	_check(arena._player.hp == 100 and boss._stomp_wave == null and quake.live and arena._regional_weather._events.has(quake), "the interrupted stomp cannot hit or draw a shockwave, but its existing earthquake stays live")
	arena._time = boss._stomp_at
	boss.advance(Vector3.ZERO, 0.0, 2.0)
	boss.position += Vector3.RIGHT
	boss.tick(0.0, arena._player.position)
	_check(is_instance_valid(boss._marker) and boss._strike_center == boss.position and is_equal_approx(boss._impact_at - arena._time, 0.85), "the next stomp starts a new full warning at the colossus's position")
	await _cleanup(arena)


func _test_colossus_launched_rock() -> void:
	var arena := await _fixture(Biomes.KING, &"earth_colossus", 125)
	var boss: Node3D = arena._boss
	boss.position = Vector3.RIGHT * 2.8
	arena._damage_enemy(boss, 1500)
	arena._time = boss._rock_at
	boss.tick(0.0, arena._player.position)
	arena._time += 0.3
	boss.tick(0.0, arena._player.position)
	var flight: Node3D = boss._rock
	_check(is_instance_valid(flight) and flight.view.global_position.distance_to(flight.origin) > 0.1, "the rock is already flying before Absolute Zero")
	_check(arena._elemental._freeze_screen(arena) and boss.frozen_until > flight.lands_at, "the colossus remains frozen at the rock's landing time")
	arena._time = flight.lands_at
	boss.tick(0.0, arena._player.position)
	_check(boss._marker == null and boss._rock == null and arena._player.hp == 60 and arena._journal.last_hit == &"colossus_rock", "the launched rock still lands on schedule and keeps its attribution")
	await _cleanup(arena)


func _test_colossus_rock_outlives_caster(dodge: bool) -> void:
	var arena := await _fixture(Biomes.KING, &"earth_colossus", 125)
	var boss: Node3D = arena._boss
	var center := Vector3(3.0, 0.0, 2.0)
	boss.position = Vector3.RIGHT * 2.8
	arena._player.position = center
	arena._player.hp = 40
	arena._regional_weather.start(arena, Storm.BLIZZARD, center, true)
	arena._damage_enemy(boss, 1500)
	arena._time = 484.0
	boss.tick(0.0, center)
	var deadline: float = arena._time + 1.1
	var marker: MeshInstance3D = boss.impact_warning(arena._time)
	_check(is_instance_valid(marker) and marker.position.slide(Vector3.UP) == center, "a real launched rock locks the original landing point")
	arena._time += 0.25
	arena._damage_enemy(boss, 2000)
	await process_frame
	_check(not is_instance_valid(boss) and arena._active_bosses.is_empty(), "the colossus is fully removed before the airborne rock lands")
	arena._update_hud()
	var projected: Node2D = arena._hud._ground_rings
	_check(arena._hud._field_mask.visible and projected.get_child_count() == 1 and projected.get_child(0).visible, "the orphaned rock still warns above dense snow")
	_check(is_instance_valid(marker) and marker.visible, "defeating the caster does not remove the rock's warning")
	arena._time = deadline - 0.01
	arena._tick_boss(0.0)
	_check(arena._player.hp == 40, "the airborne rock does not strike early")
	if dodge:
		arena._player.position = center + Vector3.RIGHT * 2.01
	arena._time = deadline
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(not is_instance_valid(marker) or not marker.visible, "the rock warning disappears at the locked impact time")
	if dodge:
		_check(arena._player.hp == 40, "moving beyond the locked landing radius dodges the orphaned rock")
	else:
		_check(arena._player.hp == 0 and arena._journal.last_hit == &"colossus_rock", "the orphaned rock lands once with the original damage source")
		var settled: bool = arena._resolve_downed_player()
		_check(settled and arena._hud._result_stats.text.contains("倒下原因 · 地震巨像抛岩"), "settlement attributes the rock to the defeated colossus")
		paused = false
	await _cleanup(arena)


func _test_stomp_wave(arena: Node, boss: Node) -> void:
	var wave := boss.get_node_or_null("StompWave") as MeshInstance3D
	_check(wave != null and wave.visible and boss.impact_warning(arena._time) == null, "the stomp replaces its warning with a visible shockwave")
	if wave == null:
		return
	var origin := wave.global_position
	var first_scale := wave.scale.x
	boss.position += Vector3.RIGHT
	arena._time += 0.12
	arena._player.hurt_time = 0.0
	arena._tick_boss(0.0)
	_check(wave.global_position == origin and wave.scale.x > first_scale, "the shockwave expands from the fixed impact point")
	await _capture_stomp(arena, wave)
	arena._time += 0.40
	arena._tick_boss(0.0)
	_check(not wave.visible and arena._player.hp == 60, "the fading wave despawns without a second hit")


func _capture_stomp(arena: Node, wave: MeshInstance3D) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4 or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await RenderingServer.frame_post_draw
	var visible_frame: Image = arena._world_view.get_texture().get_image()
	_check(root.get_texture().get_image().save_png(args[3]) == OK, "saved expanding stomp wave")
	wave.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden_frame: Image = arena._world_view.get_texture().get_image()
	wave.show()
	var changed := 0
	for y in range(60, 200):
		for x in range(100, 380):
			if not visible_frame.get_pixel(x, y).is_equal_approx(hidden_frame.get_pixel(x, y)):
				changed += 1
	_check(changed > 75 and changed < 2100, "the expanding ring visibly changes only a local area (%d pixels)" % changed)


func _test_frozen_regional_boss(biome: StringName, id: StringName, due: float) -> void:
	var arena := await _fixture(biome, id)
	var boss: Node = arena._boss
	boss.position = Vector3(2, 0, 0)
	arena._time = due
	_check(arena._elemental._freeze_screen(arena) and boss.frozen_until == due + 2.0, "%s is frozen by Absolute Zero" % id)
	for step in range(120):
		arena._time = due + step / 60.0
		arena._tick_boss(1.0 / 60.0)
	_check(_regional_attack_count(arena, boss, id) == 0, "%s cannot begin an overdue attack while frozen" % id)
	arena._time = due + 2.0
	arena._tick_boss(1.0 / 60.0)
	_check(_regional_attack_count(arena, boss, id) == 2, "%s resumes both overdue actions on thaw" % id)
	if id == &"snow_maiden":
		var fan: Node3D = boss._fan_preview
		_check(fan != null and arena._enemy_director._reserved_bolts == 5 and is_equal_approx(boss._fan_at - arena._time, boss.FAN_WINDUP), "the thawed ice fan gives a new full warning")
		if fan != null:
			arena._elemental._freeze_screen(arena)
			arena._time = boss._fan_at
			arena._tick_boss(1.0 / 60.0)
			_check(boss._fan_preview == null and arena._enemy_director._bolts.size() == 5 and arena._enemy_director._reserved_bolts == 0, "an already locked ice fan keeps its warning deadline and launches during freeze")
	await _cleanup(arena)


func _regional_attack_count(arena: Node, boss: Node, id: StringName) -> int:
	match id:
		&"scorch_demon": return int(not arena._meteors.is_empty()) + int(is_instance_valid(boss._cone))
		&"snow_maiden": return int(is_instance_valid(boss._wall)) + int(is_instance_valid(boss._fan_preview))
		&"earth_colossus": return int(not arena._regional_weather._events.is_empty()) + int(is_instance_valid(boss._marker))
	return 0


func _test_frozen_ember() -> void:
	var arena := await _fixture(Biomes.WASTES, &"scorch_demon")
	var boss: Node = arena._boss
	boss.position = Vector3(2, 0, 0)
	arena._damage_enemy(boss, 1250)
	var ember: Node3D = boss._embers[0]
	ember.position = arena._player.position
	arena._elemental._freeze_screen(arena)
	_check(ember.frozen_until == 482.0, "the close ember is frozen before contact")
	arena._tick_boss(1.0 / 60.0)
	_check(arena._player.hp == 100 and ember.cooldown == 0.0, "a frozen ember neither deals contact damage nor spends its attack cooldown")
	ember.advance(Vector3.ZERO, 0.0, 2.0)
	ember.position = arena._player.position + Vector3.RIGHT * 0.4
	var frozen_position := ember.position
	arena._time = ember.frozen_until - 0.01
	arena._tick_boss(1.0 / 60.0)
	_check(ember.position == frozen_position and arena._player.hp == 100 and ember.cooldown == 0.0, "ember waits for thaw before walking or attacking")
	ember.position = arena._player.position
	arena._time = ember.frozen_until
	arena._tick_boss(1.0 / 60.0)
	_check(arena._player.hp == 87, "the ember can deal contact damage again on thaw")
	await _cleanup(arena)


func _test_paralyzed_ember() -> void:
	var arena := await _fixture(Biomes.WASTES, &"scorch_demon", 125)
	var boss: Node = arena._boss
	boss.position = Vector3(8, 0, 0)
	arena._damage_enemy(boss, 1250)
	var ember: Node3D = boss._embers[0]
	ember.position = Vector3.ZERO
	arena._player.position = Vector3.LEFT * 5.0
	var strike: Node = arena._add_lightning(ember.position)
	strike.advance(strike.started_at + strike.LEAD)
	_check(ember.hp == 275 and ember.stun_time == 1.0 and ember.frozen_until == 0.0, "natural lightning paralyzes the ember without freeze")
	arena._player.position = ember.position
	arena._time += 0.5
	boss.tick(0.5, arena._player.position)
	_check(arena._player.hp == 100 and ember.cooldown == 0.0, "a paralyzed ember cannot attack in reach or spend its cooldown")
	arena._time += 0.5
	boss.tick(0.5, arena._player.position)
	_check(ember.stun_time == 0.0 and arena._player.hp == 100 and ember.cooldown == 0.0, "the last controlled step cannot attack")
	arena._time += 1.0 / 60.0
	boss.tick(1.0 / 60.0, arena._player.position)
	_check(arena._player.hp == 87 and ember.cooldown == 1.0, "after paralysis the ember resumes contact attacks")
	await _cleanup(arena)


func _fixture(biome: StringName, expected: StringName, seed_override := 0) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.run_seed_override = seed_override
	arena.profile_path = "user://regional-boss-%s-%d.cfg" % [biome, OS.get_process_id()]
	DirAccess.remove_absolute(arena.profile_path)
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._rng.seed = 125
	await physics_frame
	arena._time = 479.99
	arena._tick_boss(0.0)
	_check(arena._boss == null, "no early boss spawn")
	arena._time = 480.0
	arena._tick_boss(0.0)
	_check(arena._boss.encounter_id == expected and arena._boss_intro == 1.0, "08:00 starts the correct encounter")
	return arena


func _reward(arena: Node, expected: StringName) -> void:
	var profile := Profile.new()
	profile.load_from(arena.profile_path)
	_check(arena._boss == null and arena._boss_treasures.size() == 1 and arena._orbs.size() == 3 and profile.stardust == 50, "regional boss saves dust and drops a chest plus XP")
	if arena._boss_treasures.is_empty():
		return
	var chest: Node3D = arena._boss_treasures[0]
	arena._player.position = chest.position.slide(Vector3.UP)
	arena._tick_treasures()
	_check(arena._build.passive_rank(expected) == 1, "chest grants the boss-specific passive")


func _cleanup(arena: Node) -> void:
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + ".bak")
	arena.queue_free()
	await process_frame


func _capture(arena: Node) -> void:
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless":
		return
	arena._boss_intro = 0.0
	arena._update_hud()
	arena._update_camera(1.0)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(480, 270, Image.INTERPOLATE_NEAREST)
	captures.append(image)


func _capture_fan(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[1]) == OK, "saved snowy fan windup")


func _capture_scorch(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or DisplayServer.get_name() == "headless":
		return
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[2]) == OK, "saved demon cone windup and HUD hint")


func _write_montage() -> void:
	if captures.size() != 3:
		return
	var sheet := Image.create_empty(1440, 270, false, Image.FORMAT_RGBA8)
	for i in range(3):
		sheet.blit_rect(captures[i], Rect2i(0, 0, 480, 270), Vector2i(i * 480, 0))
	_check(sheet.save_png(OS.get_cmdline_user_args()[0]) == OK, "saved regional boss montage")


func _check(condition: bool, issue: String) -> void:
	if not condition:
		failures.append(issue)
