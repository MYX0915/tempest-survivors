extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const Catalog = preload("res://game/enemy_catalog.gd")
const Director = preload("res://game/enemy_director.gd")
const Actor = preload("res://game/actor.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Meteor = preload("res://game/meteor.gd")
const RegionalWeather = preload("res://game/hazards/regional_weather.gd")
const FxPool = preload("res://game/fx_pool.gd")
const Biomes = preload("res://game/biomes.gd")
const Profile = preload("res://game/profile.gd")
const Journal = preload("res://game/run_journal.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 117
	root.add_child(arena)
	current_scene = arena
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	arena._rng.seed = 117
	_test_spawn_times(arena)
	_test_midgame_basic_waves(arena)
	_test_opening_skeleton_tempo(arena)
	_test_terminal_basic_waves(arena)
	_test_shared_enemy_budget()
	_test_bat_and_wolf(arena)
	await _test_charge_cover(arena)
	_test_charge_deadlines(arena)
	_test_charge_launch(arena)
	_test_charge_sweep(arena)
	_test_freeze_deadline_blocks_enemy_actions(arena)
	_test_cultist_and_stone(arena)
	_test_cultist_waits_for_projectile_slot(arena)
	await _test_bolt_cover(arena)
	await _test_delayed_bolt_source(arena)
	_test_leech_ranged_attacks(arena)
	_test_gargoyle_dodge(arena)
	_test_gargoyle_contact(arena)
	await _test_gargoyle_dive_cover()
	await _test_gargoyle_dive_battle_clock()
	_test_troll(arena)
	_test_troll_magma(arena)
	_test_troll_meteor(arena)
	_test_troll_regen_during_actions(arena)
	_test_troll_regen_burn_deadline(arena)
	await _test_troll_friend_continuity(arena)
	_test_elites(arena)
	_test_meteor_evade(arena)
	_test_meteor_evasion_clock(arena)
	_test_fissure_evade(arena)
	_test_frame_weather(arena)
	_test_acid_pursuit(arena)
	var args := OS.get_cmdline_user_args()
	await _test_summon_smoke(arena, args[5] if args.size() > 5 else "")
	await _test_split_silhouette(arena, args[4] if args.size() > 4 else "")
	await _test_charge_cues(arena, args[1] if args.size() > 1 else "")
	if not args.is_empty() and not args[0].is_empty() and DisplayServer.get_name() != "headless":
		await _capture(arena, args[0])
	arena.queue_free()
	await process_frame
	await _test_bolt_lifetime_edge()
	await _test_delayed_ground_sources()
	await _test_blocked_spawn_edge()
	await _test_scorched_bones(args[6] if args.size() > 6 else "")
	await _test_elite_fire(args[7] if args.size() > 7 else "")
	var resistance_arena := SCENE.instantiate()
	resistance_arena.profile_path = "user://resistance-test-%d.cfg" % OS.get_process_id()
	resistance_arena.run_seed_override = 71342
	root.add_child(resistance_arena)
	current_scene = resistance_arena
	resistance_arena.set_physics_process(false)
	await physics_frame
	await _test_resistance_birth_location(resistance_arena, args[3] if args.size() > 3 else "")
	await _test_resistance_badge(resistance_arena, args[2] if args.size() > 2 else "")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: enemy waves, attacks, troll healing cadence, elite fire lifetime and visibility, elite silhouettes and summon smoke, readable immunity and charge cues, local disaster evasion, and rain pursuit.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_opening_skeleton_tempo(arena: Node) -> void:
	var saved_rng: int = arena._rng.state
	arena._enemy_director.spawning = false
	for row in [[4.0, 1.0], [9.0, 1.675], [14.0, 2.35], [33.0, 2.35], [43.5, 1.675], [54.0, 1.0]]:
		arena._time = row[0]
		_check(is_equal_approx(arena._opening_skeleton_rate(), row[1]), "the opening wave accelerates and returns smoothly")
	arena._time = 18.0
	arena._spawn_wait = 1.0
	arena._goblin_at = 30.0
	arena._tick_spawn(0.25)
	_check(arena._spawn_wait == 0.75 and arena._enemies.is_empty(), "an already scheduled skeleton keeps its remaining wait")
	arena._tick_spawn(0.75)
	var newborn: Actor = arena._enemies.back()
	_check(is_equal_approx(arena._spawn_wait, 2.45/2.35) and arena._goblin_at == 30.0,
		"the next skeleton is scheduled faster without moving the goblin wave")
	_check(newborn.kind == &"skeleton" and newborn.hp == 20 and newborn.xp_reward == 1
		and newborn.attack_scale == 1.0, "opening changes timing, not the skeleton reward or stats")
	arena.abyss = true
	_check(arena._opening_skeleton_rate() == 1.0, "Abyss keeps the base opening")
	arena.abyss = false
	arena._rush = true
	_check(arena._opening_skeleton_rate() == 1.0, "Rush keeps the base opening")
	arena._rush = false
	arena._daily_day = "2026-11-24"
	_check(arena._opening_skeleton_rate() == 1.0, "the daily challenge keeps the base opening")
	arena._daily_day = ""
	arena._enemy_director.spawning = true
	arena._spawn_wait = 3.0
	arena._rng.state = saved_rng
	_clear(arena)


func _test_terminal_basic_waves(arena: Node) -> void:
	var build: Build = arena._build
	var saved_rng: int = arena._rng.state
	arena._enemy_director.spawning = false
	arena._time = 1140.0
	build.weapons = {Build.ARCANE: 8, Build.FIRE: 8, Build.HOLY: 8}
	_check(arena._terminal_wave_strength() == 0.0, "unformed loadouts retain the ordinary terminal cadence")
	build.weapons[Build.BONE] = 6
	_check(is_equal_approx(arena._terminal_wave_strength(), 0.5), "a partial loadout gets a partial ramp")
	build.weapons[Build.CHAIN] = 6
	_check(is_equal_approx(arena._terminal_wave_strength(), 1.0), "the mature loadout can use the full ramp")
	for row in [[1065.0, 0.0], [1102.5, 0.5], [1175.0, 1.0], [1187.5, 0.5], [1200.0, 0.0]]:
		arena._time = row[0]
		_check(is_equal_approx(arena._terminal_wave_strength(), row[1]), "terminal ramp reaches zero before the boss fight")
	arena._time = 1175.0
	arena.abyss = true
	_check(arena._terminal_wave_strength() == 0.0, "Abyss keeps the base late waves")
	arena.abyss = false
	arena._rush = true
	_check(arena._terminal_wave_strength() == 0.0, "Rush keeps the base late waves")
	arena._rush = false
	arena._daily_day = "2026-11-24"
	_check(arena._terminal_wave_strength() == 0.0, "daily challenges keep the base late waves")
	arena._daily_day = ""
	arena._spawn_wait = 0.0
	arena._goblin_at = 1176.0
	arena._tick_spawn(1.0 / 60.0)
	var veteran: Actor = arena._enemies.back()
	var wait_before: float = arena._spawn_wait
	_check(veteran.hp == 135 and veteran.xp_reward == 5 and is_equal_approx(veteran.attack_scale, 2.0)
		and is_equal_approx(wait_before, 2.45 / 2.5 / 2.3), "a boosted skeleton preserves damage and XP")
	arena._time = 1200.0
	arena._goblin_at = 1200.0
	arena._tick_spawn(1.0 / 60.0)
	_check(is_equal_approx(arena._spawn_wait, wait_before - 1.0 / 60.0) and veteran.hp == 135,
		"boss arrival does not cancel pending waves or alter living enemies")
	_check(is_equal_approx(arena._goblin_at, 1204.0), "the next goblin wave at boss arrival returns to baseline")
	for index in range(1, arena._enemies.size()):
		var goblin: Actor = arena._enemies[index]
		_check(goblin.kind == &"goblin" and goblin.hp == 96 and goblin.xp_reward == 8, "a post-ramp goblin keeps its normal tier")
	build.weapons = {Build.ARCANE: 1}
	arena._enemy_director.spawning = true
	arena._spawn_wait = 3.0
	arena._goblin_at = 30.0
	arena._rng.state = saved_rng
	_clear(arena)


func _test_midgame_basic_waves(arena: Node) -> void:
	_clear(arena)
	var build: Build = arena._build
	var saved_rng: int = arena._rng.state
	arena._enemy_director.spawning = false
	arena._time = 540.0
	build.weapons = {Build.ARCANE: 8, Build.FIRE: 8, Build.HOLY: 8}
	_check(arena._midgame_wave_strength() == 0.0, "24 ranks retain the standard waves")
	arena._build.weapons[Build.BONE] = 6
	_check(is_equal_approx(arena._midgame_wave_strength(), 0.5), "30 ranks enable half of the added pressure")
	arena._build.weapons[Build.CHAIN] = 6
	_check(is_equal_approx(arena._midgame_wave_strength(), 1.0), "36 ranks enable the full time ramp")
	for clock: float in [465.0, 690.0]:
		arena._time = clock
		_check(arena._midgame_wave_strength() == 0.0, "only the intended chapter can increase new waves")
	arena._time = 540.0
	arena.abyss = true
	_check(arena._midgame_wave_strength() == 0.0, "Abyss keeps its existing schedule")
	arena.abyss = false
	arena._rush = true
	_check(arena._midgame_wave_strength() == 0.0, "Rush keeps its existing schedule")
	arena._rush = false
	arena._daily_day = "2026-11-24"
	_check(arena._midgame_wave_strength() == 0.0, "daily challenges keep their schedule")
	arena._daily_day = ""
	var veteran: Actor = arena._spawn(&"skeleton", Vector3(96, 0, 96))
	arena._spawn_wait = 1.0
	arena._goblin_at = 541.0
	arena._tick_spawn(0.25)
	_check(arena._spawn_wait == 0.75 and arena._goblin_at == 541.0 and arena._enemies.size() == 1,
		"the ramp does not shorten a pending timer or alter a live enemy")
	arena._spawn_wait = 0.0
	arena._goblin_at = 540.0
	arena._tick_spawn(1.0/60.0)
	_check(is_equal_approx(arena._spawn_wait, 2.45 / 1.5 / 2.7) and is_equal_approx(arena._goblin_at, 540.0 + 12.0 / 1.5 / 2.7),
		"only a new scheduled wave gets the shorter interval")
	var newborn: Actor = arena._enemies.back()
	_check(veteran.hp == 36 and newborn.hp == 52 and newborn.xp_reward == 2
		and is_equal_approx(newborn.attack_scale, 1.2), "only new ordinary skeleton life changes")
	for i in range(1, arena._enemies.size() - 1):
		var goblin: Actor = arena._enemies[i]
		_check(goblin.kind == &"goblin" and goblin.hp == 32 and goblin.xp_reward == 2, "goblins keep their ordinary reward")
	arena._enemy_director.spawning = true
	build.weapons = {Build.ARCANE: 1}
	arena._rng.state = saved_rng
	arena._spawn_wait = 3.0
	arena._goblin_at = 30.0
	_clear(arena)


func _test_spawn_times(arena: Node) -> void:
	_clear(arena)
	_check(Catalog.PROFILES.size() == 7, "seven baseline enemies")
	arena._time = 59.9
	arena._enemy_director.spawn_waves(arena, 32)
	_check(arena._enemies.is_empty(), "bats do not appear before 01:00")
	arena._time = 60.0
	arena._enemy_director.spawn_waves(arena, 32)
	_check(arena._enemies.size() >= 3 and arena._enemies.size() <= 5, "01:00 bat flock size")
	_check(_has(arena, &"bat") and not _has(arena, &"werewolf"), "only bats unlock at 01:00")
	for row in [[180.0, &"werewolf"], [240.0, &"cultist"], [360.0, &"gargoyle"], [420.0, &"troll"]]:
		_clear(arena)
		arena._time = row[0]
		arena._enemy_director.spawn_waves(arena, 32)
		_check(_has(arena, row[1]), "arrival time for %s" % row[1])
		if row[0] == 240.0:
			_check(arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.elite != &"").size() == 1, "04:00 standard elite")
		if row[0] == 360.0:
			var chests: Array = arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.wave_chest)
			_check(chests.size() == 1 and chests[0].kind == &"gargoyle", "06:00 chest wave starts with one gargoyle")
			arena._time = 365.99
			arena._enemy_director.spawn_waves(arena, 0)
			_check(arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.wave_chest).size() == 1, "reinforcements do not arrive early")
			arena._time = 366.0
			arena._enemy_director.spawn_waves(arena, 0)
			arena._enemy_director.spawn_waves(arena, 0)
			arena._time = 372.0
			arena._enemy_director.spawn_waves(arena, 0)
			var kinds: Array = arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.wave_chest).map(func(enemy: Actor) -> StringName: return enemy.kind)
			_check(kinds == [&"gargoyle", &"cultist", &"gargoyle"], "all three chest elites arrive once, in order, despite saturation")
	_clear(arena)
	arena._time = 720.0
	arena._enemy_director.spawn_waves(arena, 0)
	_check(arena._enemies.size() == 4 and arena._enemies[0].wave_chest, "12:00 elites reserve slots despite saturation")
	arena._time = 300.0
	var scaled: Actor = arena._spawn(&"troll", Vector3.ZERO)
	_check(scaled.hp == 540 and is_equal_approx(scaled.attack_scale, 1.2), "05:00 HP and damage thresholds apply")
	_check(Catalog.band(900.0) == Vector3(5.0, 2.0, 2.5) and Catalog.band(1200.0) == Vector3(8.0, 3.0, 3.0), "15:00 and 20:00 chapter 17 bands")


func _test_shared_enemy_budget() -> void:
	var arena := SCENE.instantiate()
	arena.biome = Biomes.WASTES
	arena.run_seed_override = 71342
	arena.profile_path = "user://enemy-budget-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear(arena)
	for index in range(477):
		arena._spawn(&"goblin", Vector3(80, 0, float(index) * 0.1))
	# Deliberately overlap the ritual allowance with the largest regional split.
	arena._ritual_rain = arena._add_acid(Vector3.ZERO, true, arena.RITUAL_RADIUS)
	arena._ritual_rain.advance(arena._ritual_rain.started_at + arena._ritual_rain._age + 2.0)
	arena._ritual_wave_at = 1200.0
	arena._time = 1200.0
	arena._tick_spawn(0.0)
	var elites: Array = arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.elite != &"")
	var cultists: Array = arena._enemies.filter(func(enemy: Actor) -> bool: return enemy.kind == &"cultist" and enemy.elite == &"")
	_check(arena._enemies.size() == 489 and cultists.size() == 4 and elites.size() == 8, "four ritual slots and all milestone elites remain available at ordinary saturation")
	arena._wet_cultist_kills = arena.RAIN_HUNT_GOAL
	arena._tick_boss(0.0)
	_check(arena._active_bosses.size() == 4 and arena._enemies.size() == 493, "all four coexisting bosses enter despite saturation")
	var demon: Actor = arena._active_bosses[0]
	arena._damage_enemy(demon, demon.max_hp)
	arena._damage_enemy(arena._final_boss, 5000)
	_check(arena._enemies.size() == 500 and arena._final_boss._elements.size() == 4, "regional and final-boss phase parts fill the remaining slots without exceeding 500")
	arena._summon_gargoyles(Vector3.ZERO)
	arena._active_bosses[1]._summon_bats()
	arena._witch._summon_rats()
	_check(arena._enemies.size() == 500, "optional boss reinforcements cannot consume reserved capacity")
	var split: Actor = arena._enemies[0]
	arena._enemy_director.make_elite(arena, split, &"split")
	arena._damage_enemy(split, 10000)
	_check(arena._enemies.size() == 499, "splitting cannot use encounter slots even after its parent is removed")
	arena.queue_free()


func _test_bat_and_wolf(arena: Node) -> void:
	_clear(arena)
	var bat: Actor = arena._spawn(&"bat", Vector3(0.53, 0, 0))
	arena._enemy_director.step(arena, bat, 1.0 / 60.0)
	_check(arena._player.hp == 95 and bat.ai_mode == &"retreat" and bat.collision_mask == 0, "bat pecks and then retreats in flight")
	_clear(arena)
	arena._player.position = Vector3(3.8, 0, 4.3)
	var wolf: Actor = arena._spawn(&"werewolf", Vector3(3.8, 0, 1.8))
	arena._enemy_director.step(arena, wolf, 1.0 / 60.0)
	_check(wolf.ai_mode == &"windup" and wolf.ai_until == 1.0, "wolf locks a one-second charge warning")
	wolf.stun_time = 1.0
	arena._enemy_director.step(arena, wolf, 1.0 / 60.0)
	_check(wolf.ai_mode == &"pursuit", "hard control cancels the charge")
	wolf.stun_time = 0
	wolf.ai_ready = 0
	_step(arena, wolf, 90)
	_check(wolf.ai_mode == &"stagger" and wolf.ai_until > arena._time + 1.3, "wolf strikes actual wall and staggers")
	_check(arena._player.hp == 100, "wall prevents the wolf charging into player")


func _test_charge_cover(arena: Node) -> void:
	var center := Vector3(96.0, 0, 96.0)
	var wall: MeshInstance3D = arena._world.block(center + Vector3.UP, Vector3(0.06, 2.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	_clear(arena)
	arena._player.position = center + Vector3.RIGHT * 0.30
	var wolf: Actor = arena._spawn(&"werewolf", center + Vector3.LEFT * 0.42)
	wolf.ai_mode = &"charge"
	wolf.ai_until = 1.0
	wolf.aim_direction = Vector3.RIGHT
	_check(arena._wall_between(wolf.position, arena._player.position), "thin-wall fixture blocks the contact line")
	_step(arena, wolf, 1)
	_check(arena._player.hp == 100, "wolf cannot deal proximity damage before hitting the wall")
	_step(arena, wolf, 4)
	_check(wolf.ai_mode == &"stagger" and arena._player.hp == 100, "wolf charge ends at the wall and opens a stagger window")

	for kind: StringName in [&"skeleton", &"bat", &"gargoyle"]:
		_clear(arena)
		arena._player.position = center + Vector3.RIGHT * 0.30
		var elite: Actor = arena._spawn(kind, center + Vector3.LEFT * 0.46)
		arena._enemy_director.make_elite(arena, elite, &"charge")
		var flight_mask := elite.collision_mask
		elite.elite_stage = 2
		elite.elite_ready = 1.0
		elite.elite_aim = Vector3.RIGHT
		_step(arena, elite, 1)
		_check(elite.elite_stage == 2 and arena._player.hp == 100, "elite %s cannot land a proximity hit through cover" % kind)
		_step(arena, elite, 4)
		_check(elite.elite_stage == 0 and elite.position.x < center.x and arena._player.hp == 100, "elite %s stops at the wall before damaging the player" % kind)
		_check(elite.collision_mask == flight_mask, "elite %s keeps its ordinary movement collision settings" % kind)

	_clear(arena)
	arena._player.position = center + Vector3(0.30, 0, 3.0)
	var attacker: Actor = arena._spawn(&"bat", center + Vector3(-0.46, 0, 3.0))
	arena._enemy_director.make_elite(arena, attacker, &"charge")
	attacker.elite_stage = 2
	attacker.elite_ready = 1.0
	attacker.elite_aim = Vector3.RIGHT
	_step(arena, attacker, 2)
	_check(arena._player.hp == 95 and attacker.elite_stage == 0, "an unobstructed flying elite still deals damage and ends its charge")
	for kind: StringName in [&"werewolf", &"bat"]:
		_clear(arena)
		var exposed: Actor = arena._spawn(kind, center + Vector3.LEFT * 0.37)
		arena._player.position = center + Vector3(-0.32, 0, 0.30)
		if kind == &"werewolf":
			exposed.ai_mode = &"charge"
			exposed.ai_until = 1.0
			exposed.aim_direction = Vector3.RIGHT
		else:
			arena._enemy_director.make_elite(arena, exposed, &"charge")
			exposed.elite_stage = 2
			exposed.elite_ready = 1.0
			exposed.elite_aim = Vector3.RIGHT
		_step(arena, exposed, 1)
		_check(exposed.get_slide_collision_count() > 0 and exposed.position.x < center.x, "%s reaches the real wall on the hit step" % kind)
		_check(arena._player.hp == (85 if kind == &"werewolf" else 95), "%s hits the exposed player before the wall on the same step" % kind)
		_check(exposed.ai_mode == &"stagger" if kind == &"werewolf" else exposed.elite_stage == 0, "%s still stops its charge at the wall" % kind)
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	await physics_frame


func _test_charge_deadlines(arena: Node) -> void:
	for elite in [false, true]:
		for i in range(3):
			_clear(arena)
			var origin := Vector3(160, 0, 160)
			var remaining := 0.0 if i == 0 else 0.004
			var hit := i == 2
			arena._player.position = origin + Vector3.RIGHT * (0.67 if hit else 0.71)
			var enemy: Actor = arena._spawn(&"bat" if elite else &"werewolf", origin)
			var speed: float
			if elite:
				arena._enemy_director.make_elite(arena, enemy, &"charge")
				enemy.elite_stage = 2
				enemy.elite_aim = Vector3.RIGHT
				enemy.elite_ready = 1.0 + remaining
				speed = Director.ELITE_CHARGE_SPEED
			else:
				enemy.ai_mode = &"charge"
				enemy.aim_direction = Vector3.RIGHT
				enemy.ai_until = 1.0 + remaining
				speed = arena.MAGE_SPEED * Director.WOLF_CHARGE_SPEED_FACTOR
			var step := 1.0 / 60.0
			arena._time = 1.0 + step
			arena._enemy_director.step(arena, enemy, step)
			_check(absf(enemy.position.x - origin.x - remaining * speed) < 0.001, "%s does not move beyond the charge window" % enemy.kind)
			var damage := (5 if elite else 15) if hit else 0
			_check(arena._player.hp == 100 - damage, "%s only hits inside the live charge window" % enemy.kind)
			_check(enemy.elite_stage == 0 if elite else enemy.ai_mode == &"pursuit", "%s ends the charge when the window closes" % enemy.kind)


func _test_charge_launch(arena: Node) -> void:
	const STEP := 1.0 / 60.0
	for elite in [false, true]:
		for after_warning in [0.0, STEP * 0.5]:
			_clear(arena)
			var origin := Vector3(160, 0, 160)
			arena._player.position = origin + Vector3.RIGHT * 4.0
			var enemy: Actor = arena._spawn(&"bat" if elite else &"werewolf", origin)
			if elite:
				arena._enemy_director.make_elite(arena, enemy, &"charge")
				enemy.elite_ready = arena._time
			arena._enemy_director.step(arena, enemy, STEP)
			var release := enemy.elite_ready if elite else enemy.ai_until
			var duration := Director.ELITE_CHARGE_SECONDS if elite else Director.WOLF_CHARGE_SECONDS
			var speed: float = Director.ELITE_CHARGE_SPEED if elite else arena.MAGE_SPEED * Director.WOLF_CHARGE_SPEED_FACTOR
			arena._time = release + after_warning
			arena._enemy_director.step(arena, enemy, STEP)
			_check(enemy.position.is_equal_approx(origin + Vector3.RIGHT * speed * after_warning),
				"%s only moves during the released part of the first charge step" % enemy.kind)
			_check(is_equal_approx(enemy.elite_ready if elite else enemy.ai_until, release + duration),
				"%s anchors the charge deadline to the locked windup" % enemy.kind)


func _test_charge_sweep(arena: Node) -> void:
	for elite in [false, true]:
		for behind in [true, false]:
			_clear(arena)
			var origin := Vector3(160, 0, 160)
			arena._player.position = origin + (Vector3.LEFT * 0.25 if behind else Vector3(0.055, 0, 0.6495))
			var enemy: Actor = arena._spawn(&"bat" if elite else &"werewolf", origin)
			if elite:
				arena._enemy_director.make_elite(arena, enemy, &"charge")
				enemy.elite_stage = 2
				enemy.elite_aim = Vector3.RIGHT
				enemy.elite_ready = 1.0
			else:
				enemy.ai_mode = &"charge"
				enemy.aim_direction = Vector3.RIGHT
				enemy.ai_until = 1.0
			var step := 1.0 / 60.0
			arena._time = step
			arena._enemy_director.step(arena, enemy, step)
			var damage := 0 if behind else (5 if elite else 15)
			_check(arena._player.hp == 100 - damage, "%s charge %s" % [
				enemy.kind, "cannot hit behind its sweep" if behind else "can hit between step endpoints"])
			_check((enemy.elite_stage == 2 if elite else enemy.ai_mode == &"charge") == behind,
				"%s only ends its charge on actual contact" % enemy.kind)


func _test_freeze_deadline_blocks_enemy_actions(arena: Node) -> void:
	_clear(arena)
	var director: Director = arena._enemy_director
	director.charge_warnings.clear()
	var wolf: Actor = arena._spawn(&"werewolf", Vector3.RIGHT * 2.0)
	var mage: Actor = arena._spawn(&"cultist", Vector3.RIGHT * 6.1)
	var dt := 1.0 / 60.0
	director.step(arena, wolf, dt)
	_check(wolf.ai_mode == &"windup", "wolf begins a visible charge warning")
	arena._update_camera(1.0)
	_check(arena._elemental._freeze_screen(arena) and wolf.frozen_until > arena._time
		and mage.frozen_until > arena._time, "Absolute Zero freezes the charging wolf and cultist")
	for enemy: Actor in [wolf, mage]:
		enemy.advance(Vector3.ZERO, 0.0, 2.0)
	arena._time = wolf.frozen_until - 0.01
	arena._update_hud()
	_check(not arena._hud._enemy_charge_warnings.visible, "a cancelled charge arrow hides before the next enemy step")
	var old_positions := [wolf.position, mage.position]
	director.step(arena, wolf, dt)
	director.step(arena, mage, dt)
	_check(wolf.ai_mode == &"pursuit" and wolf.position == old_positions[0], "the unexpired freeze cancels the wolf charge")
	_check(director._bolts.is_empty() and mage.position == old_positions[1] and mage.ai_ready == 0.0,
		"the frozen cultist neither moves nor spends its shot")
	arena._time = mage.frozen_until
	director.step(arena, mage, dt)
	_check(director._bolts.size() == 1, "the cultist shoots once after thaw")
	director.charge_warnings.append(wolf)
	arena._enemies.erase(wolf)
	wolf.free()
	arena._update_hud()
	_check(not arena._hud._enemy_charge_warnings.visible, "the warning layer skips a freed actor from a prior step")


func _test_cultist_and_stone(arena: Node) -> void:
	_clear(arena)
	var mage: Actor = arena._spawn(&"cultist", Vector3(6.8, 0, 0))
	arena._enemy_director.step(arena, mage, 1.0 / 60.0)
	_check(arena._enemy_director._bolts.size() == 1 and mage.ai_ready == 2.5, "cultist uses a timed ranged attack")
	_step(arena, mage, 68)
	_check(arena._player.hp == 88 and arena._enemy_director._bolts.is_empty(), "dark projectile deals 12 damage on contact")
	_clear(arena)
	var gargoyle: Actor = arena._spawn(&"gargoyle", Vector3(0.61, 0, 0))
	arena._enemy_director.step(arena, gargoyle, 1.0 / 60.0)
	_check(gargoyle.ai_mode == &"dive_windup" and gargoyle.sprite.modulate != Color.WHITE and arena._player.hp == 100, "gargoyle telegraphs before dealing dive damage")
	arena._time = 0.49
	arena._enemy_director.step(arena, gargoyle, 1.0 / 60.0)
	_check(gargoyle.position.is_equal_approx(Vector3(0.61, 0, 0)) and arena._player.hp == 100, "gargoyle stays in place for the reaction window")
	arena._time = 0.50
	arena._enemy_director.step(arena, gargoyle, 1.0 / 60.0)
	_check(gargoyle.ai_mode == &"dive" and gargoyle.position.is_equal_approx(Vector3(0.61, 0, 0)) and arena._player.hp == 100,
		"the warning boundary arms the dive without treating earlier warning time as flight")
	_step(arena, gargoyle, 1)
	_check(gargoyle.ai_mode == &"stone" and is_equal_approx(gargoyle.ai_until, arena._time + 3.0) and arena._player.hp == 82,
		"gargoyle dives then petrifies for 3 seconds")
	arena._deal_spell_damage(gargoyle, 30, Build.WATER)
	_check(gargoyle.hp == 120 and is_equal_approx(gargoyle.ai_until, arena._time + 5.0), "water lengthens petrification while stone is invulnerable")
	arena._time = gargoyle.ai_until + 0.01
	arena._enemy_director.step(arena, gargoyle, 1.0 / 60.0)
	arena._deal_spell_damage(gargoyle, 18, Build.CHAIN)
	_check(gargoyle.hp == 111 and gargoyle.collision_mask == 0, "airborne gargoyle resumes flying and halves electric damage")


func _test_cultist_waits_for_projectile_slot(arena: Node) -> void:
	_clear(arena)
	var director: Director = arena._enemy_director
	var mage: Actor = arena._spawn(&"cultist", Vector3(6.8, 0, 0))
	_check(director.reserve_bolts(arena, arena.MAX_PROJECTILES), "fixture fills the shared projectile budget")
	director.step(arena, mage, 1.0 / 60.0)
	_check(mage.ai_ready == 0.0 and director._bolts.is_empty(), "a blocked cultist cast does not consume cooldown")
	director.release_bolts(1)
	arena._time = 0.1
	director.step(arena, mage, 1.0 / 60.0)
	_check(director._bolts.size() == 1 and is_equal_approx(mage.ai_ready, 2.6), "the cultist fires as soon as one slot is free and starts cooldown then")
	_check(director.available_projectile_slots(arena) == 0, "the cultist leaves the remaining reservations intact")
	director.release_bolts(arena.MAX_PROJECTILES - 1)
	_clear(arena)


func _test_bolt_cover(arena: Node) -> void:
	var center := Vector3(96.0, 0.0, 96.0)
	var wall: MeshInstance3D = arena._world.block(center + Vector3.UP, Vector3(0.06, 2.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	var director: Director = arena._enemy_director
	var start := center + Vector3.LEFT * 0.6
	var previous_indexed: bool = arena._crowd_static_rays
	for indexed: bool in [false, true]:
		arena._crowd_static_rays = indexed
		_clear(arena)
		arena._player.position = center + Vector3.LEFT * 0.28
		director.launch_bolt(arena, start, Vector3.RIGHT, 12, Color.WHITE, 6.5)
		director.advance_attacks(arena, 0.20)
		_check(arena._player.hp == 88 and director._bolts.is_empty(), "bolt hits exposed player before the wall (indexed=%s)" % indexed)

		_clear(arena)
		arena._player.position = center + Vector3.RIGHT * 0.28
		director.launch_bolt(arena, start, Vector3.RIGHT, 12, Color.WHITE, 6.5)
		director.advance_attacks(arena, 0.087)
		_check(arena._player.hp == 100 and director._bolts.size() == 1, "bolt hit radius does not leak across thin cover (indexed=%s)" % indexed)
		director.advance_attacks(arena, 0.02)
		_check(arena._player.hp == 100 and director._bolts.is_empty(), "bolt is stopped by the wall in front of the player (indexed=%s)" % indexed)

	arena._crowd_static_rays = previous_indexed
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	await physics_frame


func _test_bolt_lifetime_edge() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://bolt-range-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	var director: Director = arena._enemy_director
	var at := Vector3(96, 0, 96)
	var delta := 1.0 / 60.0
	var lifetime := 0.02
	for offset: float in [0.51, 0.455]:
		_clear(arena)
		arena._player.position = at + Vector3.RIGHT * offset
		director.launch_bolt(arena, at, Vector3.RIGHT, 12, Color.WHITE, 6.5, lifetime, true, null, &"snow_fan")
		director.advance_attacks(arena, delta)
		_check(arena._player.hp == 100 and director._bolts.size() == 1, "the first bolt step does not reach either target")
		arena._time += delta
		director.advance_attacks(arena, delta)
		if offset > 0.5:
			_check(arena._player.hp == 100, "hostile bolt cannot hit beyond the configured flight range")
		else:
			_check(arena._player.hp == 88 and arena._journal.last_hit == &"snow_fan", "the final partial bolt step can hit and retains its source")
		_check(director._bolts.is_empty(), "the shared projectile slot is returned on the expiry step")
	arena._world.block(at + Vector3(0.12, 0.5, 0), Vector3(0.008, 1.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	for indexed: bool in [false, true]:
		_clear(arena)
		arena._crowd_static_rays = indexed
		arena._player.position = at + Vector3.RIGHT * 0.455
		director.launch_bolt(arena, at, Vector3.RIGHT, 12, Color.WHITE, 6.5, lifetime)
		director.advance_attacks(arena, delta)
		arena._time += delta
		director.advance_attacks(arena, delta)
		_check(arena._player.hp == 100 and director._bolts.is_empty(), "the wall blocks the bolt on its final partial step (indexed=%s)" % indexed)
	arena.queue_free()
	await process_frame


func _test_gargoyle_dive_cover() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://gargoyle-cover-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear(arena)
	var origin := Vector3(160.0, 0.0, 160.0)
	arena._world.block(origin + Vector3(0.38, 0.5, 0.0), Vector3(0.08, 1.0, 1.8), Color.WHITE, true)
	await physics_frame
	await physics_frame
	for indexed in [false, true]:
		arena._crowd_static_rays = indexed
		arena._player.position = origin + Vector3.RIGHT * 0.75
		arena._player.hp = 100
		arena._player.hurt_time = 0.0
		var enemy: Actor = arena._spawn(&"gargoyle", origin)
		enemy.ai_mode = &"dive"
		enemy.ai_until = arena._time + 1.0
		enemy.aim_direction = Vector3.RIGHT
		_check(arena._wall_between(origin, arena._player.position), "thin divider is present in this ray path")
		arena._enemy_director.step(arena, enemy, 1.0 / 60.0)
		_check(arena._player.hp == 100 and enemy.ai_mode == &"dive", "wall shields a player inside the dive radius without ending flight (indexed=%s)" % indexed)
		enemy.position = origin + Vector3.RIGHT * 0.35
		arena._enemy_director.step(arena, enemy, 0.005)
		_check(arena._player.hp == 100 and enemy.ai_mode == &"dive", "a contact point inside the wall cannot hit through it (indexed=%s)" % indexed)
		enemy.position = origin + Vector3.RIGHT * 0.60
		arena._enemy_director.step(arena, enemy, 1.0 / 60.0)
		_check(arena._player.hp == 82 and enemy.ai_mode == &"stone", "an exposed player on the same side takes the normal dive hit (indexed=%s)" % indexed)
		_clear(arena)
	arena.queue_free()
	await process_frame


func _test_gargoyle_dive_battle_clock() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://gargoyle-clock-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear(arena)
	const STEP := 1.0 / 60.0
	const HALF := STEP * 0.5
	const ORIGIN := Vector3(160, 0, 160)
	var director = arena._enemy_director
	await physics_frame
	for offset: float in [-HALF, 0.0, HALF, STEP]:
		_clear(arena)
		var diver: Actor = arena._spawn(&"gargoyle", ORIGIN)
		diver.ai_mode = &"dive"
		diver.ai_until = 1.0
		diver.aim_direction = Vector3.RIGHT
		arena._player.position = ORIGIN + Vector3.RIGHT * 0.73
		arena._time = diver.ai_until + offset
		director.step(arena, diver, STEP)
		var travel: float = maxf(0.0, STEP - maxf(offset, 0.0)) * director.GARGOYLE_DIVE_SPEED
		_check(absf(diver.position.x - ORIGIN.x - travel) < 0.0001, "ordinary dive sweeps precisely the legal part of its final step (%s)" % offset)
		var expected_hp := 82 if offset < STEP else 100
		_check(arena._player.hp == expected_hp and diver.ai_mode == &"stone", "ordinary dive lands exactly once if the last legal sweep reaches the player (%s)" % offset)
	_clear(arena)
	var diver: Actor = arena._spawn(&"gargoyle", ORIGIN)
	diver.ai_mode = &"dive"
	diver.ai_until = 1.0
	diver.aim_direction = Vector3.RIGHT
	arena._player.position = ORIGIN + Vector3.RIGHT * 0.77
	arena._time = 1.0 + HALF
	director.step(arena, diver, STEP)
	_check(arena._player.hp == 100 and diver.ai_mode == &"stone", "ordinary dive cannot hit from the discarded portion of the last step")
	_clear(arena)
	diver = arena._spawn(&"gargoyle", ORIGIN)
	diver.ai_mode = &"dive_windup"
	diver.ai_until = 1.0
	diver.aim_direction = Vector3.RIGHT
	arena._player.position = ORIGIN + Vector3.RIGHT * 5.0
	arena._time = 1.0 + HALF
	director.step(arena, diver, STEP)
	_check(diver.ai_mode == &"dive" and absf(diver.position.x - ORIGIN.x - HALF * director.GARGOYLE_DIVE_SPEED) < 0.0001,
		"the release step cannot move during the portion that was still a warning")
	arena.queue_free()
	await process_frame


func _test_blocked_spawn_edge() -> void:
	var arena := SCENE.instantiate()
	arena.biome = Biomes.WASTES
	arena.profile_path = "user://spawn-edge-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear(arena)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	_test_unloaded_edge(arena, origin)
	arena._world.follow(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71342
	var seed_state := rng.state
	var angle := rng.randf_range(0.0, TAU)
	var expected := Vector3.INF
	var expected_state := 0
	var points: Array[Vector3] = []
	for i in range(12):
		var heading := angle + i * TAU / 12.0
		var point := origin + Vector3(cos(heading), 0, sin(heading)) * rng.randf_range(12.0, 15.0)
		points.append(point)
		if not expected.is_finite() and not arena._world.crowd_walls.contains(point):
			expected = point
			expected_state = rng.state
	arena._rng.state = seed_state
	_check(expected.is_finite() and arena._spawn_edge() == expected and arena._rng.state == expected_state, "an unobstructed edge uses the original random candidate and draw count")
	for point in points:
		arena._world.block(point + Vector3.UP, Vector3(1.3, 2.0, 1.3), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._rng.state = seed_state
	arena._spawn_wait = 0.0
	arena._tick_spawn(0.0)
	var basic: Actor = arena._enemies.back()
	_check(basic.kind == &"skeleton" and not arena._world.crowd_walls.contains(basic.position)
		and basic.position.distance_to(origin) >= 12.0, "ordinary spawns find an open edge when all random candidates are blocked")
	_check(arena._rng.state == rng.state, "blocked-edge recovery consumes no additional random draws")
	arena._rng.state = seed_state
	arena._time = arena.BOSS_ARRIVAL
	arena._tick_boss(0.0)
	_check(is_instance_valid(arena._boss) and not arena._world.crowd_walls.contains(arena._boss.position)
		and arena._boss.position.distance_to(origin) >= 12.0, "the regional boss arrives on time in open space, not in a blocked edge")
	arena.queue_free()
	await process_frame


func _test_unloaded_edge(arena: Node, origin: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 512):
		rng.seed = seed_value
		var state := rng.state
		var angle := rng.randf_range(0.0, TAU)
		var at := origin + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(12.0, 15.0)
		var footprints: Array[Rect2] = arena._world.unloaded_frontier_footprints(at, 0.0, 0.25)
		if not arena._in_unloaded_obstacle(at, footprints):
			continue
		var loaded: Array = arena._world._chunks.keys()
		arena._rng.state = state
		var safe: Vector3 = arena._spawn_edge()
		var safe_footprints: Array[Rect2] = arena._world.unloaded_frontier_footprints(safe, 0.0, 0.25)
		_check(safe != at and not arena._in_unloaded_obstacle(safe, safe_footprints)
			and loaded == arena._world._chunks.keys(), "edge spawn avoids a future obstacle without loading its chunk")
		return
	_check(false, "fixture found an obstructed future edge candidate")


func _test_delayed_bolt_source(arena: Node) -> void:
	_clear(arena)
	var cultist: Actor = arena._spawn(&"cultist", Vector3(2.0, 0, 0))
	var director: Director = arena._enemy_director
	director.launch_bolt(arena, cultist.position, Vector3.LEFT, 12, Color.WHITE, 6.5, 2.0, false, cultist)
	var bolt: Director.Bolt = director._bolts[0]
	arena._damage_enemy(cultist, 1000)
	_check(bolt.source.get_ref() == null, "the projectile no longer has a live attacker")
	await process_frame
	var reused: Actor = arena._spawn(&"cultist", Vector3(4, 0, 0))
	director.make_elite(arena, reused, &"leech")
	reused.hp = 10
	arena._player.hp = 5
	var previous: int = arena._journal.damage_taken.get(&"cultist", 0)
	director.advance_attacks(arena, 0.30)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"cultist", "a fatal projectile retains its caster after the caster is removed")
	_check(arena._journal.damage_taken[&"cultist"] == previous + 5, "damage totals count actual life lost, not raw overkill")
	_check(reused == cultist and reused.hp == 10, "the old bolt cannot heal the leech in the recycled body")
	arena._hit_player_with_disaster(40, false, Storm.THUNDER)
	_check(arena._journal.last_hit == &"cultist", "a second hazard cannot overwrite the hit after the player is down")
	_clear(arena)


func _test_delayed_ground_sources() -> void:
	for flame in [false, true]:
		var arena := SCENE.instantiate()
		arena.profile_path = "user://enemy-ground-cause-%s-%d.cfg" % [flame, OS.get_process_id()]
		arena.run_seed_override = 71342
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		_clear(arena)
		var kind := &"skeleton" if flame else &"troll"
		var attacker: Actor = arena._spawn(kind, Vector3.RIGHT * 3.0)
		var director: Director = arena._enemy_director
		if flame:
			director.make_elite(arena, attacker, &"flame")
			attacker.elite_ready = arena._time
		director.step(arena, attacker, 1.0 / 60.0)
		if director._attacks.size() == 1:
			var attack := director._attacks[0]
			arena._damage_enemy(attacker, attacker.hp)
			_check(attack.source.get_ref() == null, "the delayed ground attack outlives its source")
			arena._player.position = attack.center
			arena._player.hp = 1
			arena._time = attack.due
			director.advance_attacks(arena, 0.0)
			arena._resolve_downed_player(false)
			var id := &"elite_fire" if flame else &"troll_rock"
			var caption := "精英火焰护甲" if flame else "巨魔落石"
			_check(arena._journal.last_hit == id and arena._journal.damage_taken.get(id, 0) == 1,
				"fatal ground attack records its own source and effective damage: " + caption)
			_check(arena._run_finished and arena._hud._result_stats.text.contains("倒下原因 · " + caption),
				"settlement names the ground attack even after the attacker has died: " + caption)
		else:
			_check(false, "the ground attack fixture spawns exactly one attack")
		DirAccess.remove_absolute(arena.profile_path)
		DirAccess.remove_absolute(arena.profile_path + ".bak")
		paused = false
		arena.free()
		await process_frame


func _test_leech_ranged_attacks(arena: Node) -> void:
	_clear(arena)
	var director: Director = arena._enemy_director
	var cultist: Actor = arena._spawn(&"cultist", Vector3(6.8, 0, 0))
	director.make_elite(arena, cultist, &"leech")
	cultist.hp = 20
	director.step(arena, cultist, 1.0 / 60.0)
	_step(arena, cultist, 68)
	_check(arena._player.hp == 88 and cultist.hp == 32, "a cultist recovers the actual damage dealt by its dark bolt")
	var healing_baseline := cultist.hp
	director.launch_bolt(arena, Vector3.RIGHT, Vector3.LEFT, 12, Color.WHITE, 6.5, 2.0, false, cultist)
	arena._player.hurt_time = 0.17
	director.advance_attacks(arena, 0.20)
	_check(arena._player.hp == 88 and cultist.hp == healing_baseline and director._bolts.is_empty(), "a bolt rejected by hit immunity grants no healing")
	cultist.hp = cultist.max_hp - 1
	arena._player.hurt_time = 0.0
	director.launch_bolt(arena, Vector3.RIGHT, Vector3.LEFT, 12, Color.WHITE, 6.5, 2.0, false, cultist)
	director.advance_attacks(arena, 0.20)
	_check(arena._player.hp == 76 and cultist.hp == cultist.max_hp, "leech remains capped at maximum life")

	_clear(arena)
	var troll: Actor = arena._spawn(&"troll", Vector3(4, 0, 0))
	director.make_elite(arena, troll, &"leech")
	troll.hp = 200
	troll.ai_secondary = INF
	arena._player.hp = 7
	director.step(arena, troll, 1.0 / 60.0)
	_check(director._attacks.size() == 1 and troll.hp == 200, "the rock warning grants no healing")
	arena._time = 2.0
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 0 and troll.hp == 207, "a fatal rock heals only the actual life lost, not its full base damage")
	_clear(arena)


func _test_charge_cues(arena: Node, path: String) -> void:
	_clear(arena)
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	var wolf: Actor = arena._spawn(&"werewolf", Vector3(-4, 0, -1))
	var elite: Actor = arena._spawn(&"skeleton", Vector3(4, 0, -2))
	arena._enemy_director.make_elite(arena, elite, &"charge")
	elite.elite_ready = arena._time
	arena._tick_enemies(1.0 / 60.0)
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer: Node2D = hud._enemy_charge_warnings
	_check(wolf.ai_until == 4.0 and is_equal_approx(elite.elite_ready, 3.65) and arena._player.hp == 100, "both existing charge delays stay harmless until release")
	_check(layer.visible and layer.get_child_count() == 2 and hud._field_mask.get_index() < layer.get_index() and layer.get_index() < hud.player_silhouette.get_index(), "both directional cues draw above snow and below the player")
	if layer.get_child_count() == 2:
		var wolf_line := layer.get_child(0) as Line2D
		var elite_line := layer.get_child(1) as Line2D
		var camera: Camera3D = arena._camera
		var wolf_end: Vector3 = wolf.position + wolf.aim_direction * (arena.MAGE_SPEED * Director.WOLF_CHARGE_SPEED_FACTOR * Director.WOLF_CHARGE_SECONDS)
		var elite_end := elite.position + elite.elite_aim * Director.ELITE_CHARGE_SPEED * Director.ELITE_CHARGE_SECONDS
		_check(wolf_line.points[1] == camera.unproject_position(wolf_end).round() and elite_line.points[1] == camera.unproject_position(elite_end).round() and wolf_line.default_color != elite_line.default_color, "each cue points along the actual charge axis")
		arena._player.position = Vector3(0, 0, 2)
		arena._time = 3.25
		arena._tick_enemies(1.0 / 60.0)
		arena._update_hud()
		_check(wolf_line.points[1] == camera.unproject_position(wolf_end).round() and elite_line.points[1] == camera.unproject_position(elite_end).round(), "changing sides cannot turn a locked charge cue")
	if path != "" and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(path) == OK, "saved simultaneous charge cues")
	arena._damage_enemy(elite, 200)
	arena._update_hud()
	_check(layer.visible and not layer.get_child(1).visible, "same-frame defeat immediately clears its cue")
	wolf.stun_time = 0.4
	arena._update_hud()
	_check(not layer.visible, "hit-induced hard control hides the cue even before the next move")
	arena._tick_enemies(1.0 / 60.0)
	_check(wolf.ai_mode == &"pursuit", "hard control still cancels the actual charge")
	wolf.stun_time = 0.0
	wolf.ai_ready = arena._time
	arena._tick_enemies(1.0 / 60.0)
	arena._update_hud()
	_check(layer.visible and layer.get_child_count() == 2, "a later windup reuses a marker")
	arena._time = wolf.ai_until
	arena._tick_enemies(1.0 / 60.0)
	arena._update_hud()
	_check(wolf.ai_mode == &"charge" and not layer.visible, "normal release clears the cue without changing the attack")
	snow.cancelled = true
	arena._regional_weather.advance(arena)


func _test_gargoyle_dodge(arena: Node) -> void:
	_clear(arena)
	var gargoyle: Actor = arena._spawn(&"gargoyle", Vector3(2.0, 0, 0))
	var dt := 1.0 / 60.0
	arena._enemy_director.step(arena, gargoyle, dt)
	arena._player.position = Vector3(0, 0, 1.5)
	arena._time = 0.50
	_step(arena, gargoyle, 36)
	_check(gargoyle.ai_mode == &"stone" and arena._player.hp == 100, "sidestepping the locked direction avoids the dive")


func _test_gargoyle_contact(arena: Node) -> void:
	const DT := 1.0 / 60.0
	_clear(arena)
	var origin := Vector3.RIGHT * 2.0
	var diver: Actor = arena._spawn(&"gargoyle", origin)
	arena._enemy_director.step(arena, diver, DT)
	arena._player.position = origin + Vector3(0.55, 0.0, 0.25)
	arena._time = diver.ai_until
	arena._enemy_director.step(arena, diver, DT)
	_step(arena, diver, 1)
	_check(arena._player.hp == 100 and diver.ai_mode == &"dive" and diver.position.x < origin.x, "close behind the gargoyle is outside its committed dive")

	_clear(arena)
	diver = arena._spawn(&"gargoyle", origin)
	arena._enemy_director.step(arena, diver, DT)
	arena._player.position = origin + Vector3.LEFT * 0.75
	arena._player.hp = 18
	arena._time = diver.ai_until
	arena._enemy_director.step(arena, diver, DT)
	_step(arena, diver, 1)
	_check(arena._player.hp == 0 and diver.ai_mode == &"stone", "the swept dive hits on the frame it first reaches a player in front")
	_check(arena._journal.last_hit == &"gargoyle_dive" and Journal.damage_name(arena._journal.last_hit) == "石像鬼俯冲", "a fatal dive is credited to its actual attack in settlement")

	_clear(arena)
	diver = arena._spawn(&"gargoyle", origin)
	diver.ai_mode = &"dive"
	diver.aim_direction = Vector3.LEFT
	diver.ai_until = 1.0
	arena._player.position = origin + Vector3.LEFT * 0.60
	arena._time = diver.ai_until + DT
	arena._enemy_director.step(arena, diver, DT)
	_check(arena._player.hp == 100 and diver.position == origin and diver.ai_mode == &"stone", "a step entirely after expiry cannot hit past the locked window")


func _test_troll(arena: Node) -> void:
	_clear(arena)
	var troll: Actor = arena._spawn(&"troll", Vector3(4.0, 0, 0))
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(arena._enemy_director._attacks.size() == 1 and arena._enemy_director._attacks[0].due == 2.0, "rock telegraphs an impact 2 seconds ahead")
	arena._time = 1.99
	arena._enemy_director.advance_attacks(arena, 0)
	_check(arena._player.hp == 100, "rock warning causes no damage")
	arena._time = 2.0
	arena._enemy_director.advance_attacks(arena, 0)
	_check(arena._player.hp == 70, "rock impact deals 30 damage at the locked point")
	troll.hp = 125
	arena._time = 5.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 135, "troll regenerates ten HP")
	arena._time = 9.0
	arena._deal_spell_damage(troll, 25, Build.FIRE)
	arena._time = 10.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 110, "fire blocks regeneration")
	troll.hp = 85
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.velocity.length() > 2.05, "troll below 30 percent gains speed")


func _test_troll_magma(arena: Node) -> void:
	_clear(arena)
	var at := Vector3(7, 0, -4)
	var troll: Actor = arena._spawn(&"troll", at)
	var immune: Actor = arena._spawn(&"troll", at)
	immune.immunity = Storm.MAGMA
	immune.hp = 250
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, at)
	arena._time = fissure.starts
	arena._regional_weather.advance(arena)
	_check(troll.hp == 300 and troll.burning_until == 0.0, "magma warns and activates without an early burn tick")
	arena._time = fissure.tick_at
	arena._regional_weather.advance(arena)
	_check(troll.hp == 275 and troll.burning_until == 8.0, "actual magma damage ignites troll without changing damage")
	_check(immune.hp == 250 and immune.burning_until == 0.0, "magma immunity blocks both damage and ignition")
	fissure.cancelled = true
	arena._regional_weather.advance(arena)
	arena._time = 5.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	arena._enemy_director.step(arena, immune, 1.0 / 60.0)
	_check(troll.hp == 275 and immune.hp == 260, "only the burned troll misses the first healing tick")
	arena._time = 10.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 285, "healing resumes on its normal cadence once burned status expires")


func _test_troll_meteor(arena: Node) -> void:
	_clear(arena)
	var at := Vector3(7, 0, -4)
	var troll: Actor = arena._spawn(&"troll", at)
	arena._enemy_director.make_elite(arena, troll, &"swift")
	var meteor: Node3D = arena._add_meteor(at)
	arena._time = 3.0
	meteor.advance(meteor.started_at + meteor._age + 3.0)
	_check(troll.hp == 210 and troll.burning_until == 0.0, "surviving the impact does not ignite the troll")
	arena._time = 4.0
	meteor.advance(meteor.started_at + meteor._age + 1.0)
	_check(troll.hp == 202 and troll.burning_until == 9.0, "actual meteor fire suppresses healing")
	meteor.extinguish()
	meteor.queue_free()
	arena._meteors.erase(meteor)


func _test_troll_regen_during_actions(arena: Node) -> void:
	for action: StringName in [&"stun", &"evade", &"blind", &"charge"]:
		_clear(arena)
		var troll: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
		troll.hp = 200
		troll.ai_ready = INF
		var flags := 0
		match action:
			&"stun": troll.stun_time = 2.0
			&"evade":
				troll.ai_mode = &"evade"
				troll.ai_until = 7.0
				troll.aim_direction = Vector3.RIGHT
			&"blind": flags = Director.BLIND
			&"charge":
				troll.elite = &"charge"
				troll.elite_stage = 1
				troll.elite_ready = INF
		arena._time = 4.99
		arena._enemy_director.step(arena, troll, 1.0 / 60.0, flags)
		_check(troll.hp == 200, "%s does not move recovery ahead of the scheduled tick" % action)
		arena._time = 5.0
		arena._enemy_director.step(arena, troll, 1.0 / 60.0, flags)
		_check(troll.hp == 210 and troll.ai_secondary == 10.0, "%s does not postpone passive recovery" % action)
	_clear(arena)
	var troll: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
	troll.ai_ready = INF
	arena._time = 4.0
	arena._deal_spell_damage(troll, 25, Build.FIRE)
	troll.stun_time = 2.0
	arena._time = 5.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 275 and troll.ai_secondary == 10.0, "a burning stunned troll skips the scheduled recovery")
	troll.stun_time = 0.0
	arena._time = 9.01
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 275, "the skipped recovery does not get paid after burning ends")
	arena._time = 10.0
	arena._enemy_director.step(arena, troll, 1.0 / 60.0)
	_check(troll.hp == 285, "the next scheduled recovery occurs once")


func _test_troll_regen_burn_deadline(arena: Node) -> void:
	const DEADLINE := 10.0
	const STEP := 1.0 / 60.0
	for burn_end_offset: float in [-0.004, 0.0, 0.004]:
		_clear(arena)
		var troll: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
		troll.ai_ready = INF
		# The first healing deadline is at 5 s; the actual fire hit is around it.
		var impact := DEADLINE - 5.0 + burn_end_offset
		if impact >= 5.0:
			arena._time = 5.0
			arena._enemy_director.step(arena, troll, STEP)
		arena._time = impact
		arena._deal_spell_damage(troll, 25, Build.FIRE)
		if impact < 5.0:
			arena._time = 5.0
			arena._enemy_director.step(arena, troll, STEP)
		_check(troll.hp == 275 and troll.ai_secondary == DEADLINE
			and is_equal_approx(troll.burning_until, DEADLINE + burn_end_offset), "a real fireball sets the burn end around the second healing deadline")
		var expected := 275 if burn_end_offset > 0.0 else 285
		arena._time = DEADLINE + 0.008
		arena._enemy_director.step(arena, troll, STEP)
		_check(troll.hp == expected and troll.ai_secondary == 15.0,
			"troll heals only if the fire had ended when the tick was due (offset %.3f)" % burn_end_offset)
		arena._time += STEP
		arena._enemy_director.step(arena, troll, STEP)
		_check(troll.hp == expected, "the blocked or completed tick is never replayed")
		arena._time = 15.0
		arena._enemy_director.step(arena, troll, STEP)
		_check(troll.hp == expected + 10, "the following healing deadline stays on its original cadence")


func _test_troll_friend_continuity(arena: Node) -> void:
	for interruption in [&"evade", &"blind", &"charge", &"stun", &"push"]:
		_clear(arena)
		arena._journal.values.erase("max.troll_friend")
		var troll: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
		troll.ai_ready = INF
		_follow_troll(arena, troll, 120)
		_check(is_equal_approx(float(arena._journal.values.get("max.troll_friend", 0.0)), 2.0), "a moving troll starts a pursuit streak")
		var flags := 0
		match interruption:
			&"evade":
				troll.ai_mode = &"evade"
				troll.ai_until = arena._time + 1.0
				troll.aim_direction = Vector3.RIGHT
			&"blind": flags = Director.BLIND
			&"charge":
				troll.elite = &"charge"
				troll.elite_stage = 1
				troll.elite_ready = INF
			&"stun": troll.stun_time = 1.0
			&"push": troll.spell_push = Vector3.RIGHT * 6.2
		arena._enemy_director.step(arena, troll, 1.0 / 60.0, flags)
		troll.ai_mode = &"pursuit"
		troll.elite = &""
		troll.elite_stage = 0
		troll.stun_time = 0.0
		troll.spell_push = Vector3.ZERO
		_follow_troll(arena, troll, 60)
		_check(is_equal_approx(float(arena._journal.values.get("max.troll_friend", 0.0)), 2.0), "%s interrupts continuous pursuit instead of joining both intervals" % interruption)

	_clear(arena)
	arena._journal.values.erase("max.troll_friend")
	var friend: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
	friend.ai_ready = INF
	_follow_troll(arena, friend, 1799)
	var profile := Profile.new()
	var path := "user://troll-friend-%d.cfg" % OS.get_process_id()
	profile.load_from(path)
	_check(profile.settle_run(0, 29, false, false, false, false, 0, {}, arena._journal.report(arena, false)) == OK and not profile.achievement_states.has("troll_friend"), "one tick short of thirty seconds does not unlock the achievement")
	_follow_troll(arena, friend, 1)
	_check(profile.settle_run(0, 30, false, false, false, false, 0, {}, arena._journal.report(arena, false)) == OK, "the continuous result saves")
	var reopened := Profile.new()
	reopened.load_from(path)
	_check(reopened.achievement_states.get("troll_friend", 0) == 1, "thirty uninterrupted seconds unlock the claimable achievement after reloading")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")

	var old_id := friend.combat_id()
	arena._enemies.erase(friend)
	arena._actor_pool.recycle(friend)
	await process_frame
	var replacement: Actor = arena._spawn(&"troll", Vector3.RIGHT * 4.0)
	_check(replacement == friend and replacement.combat_id() != old_id and replacement.get("troll_follow_seconds") == 0.0, "reusing a troll's body does not reuse its pursuit time or identity")


func _follow_troll(arena: Node, troll: Actor, frames: int) -> void:
	for _i in range(frames):
		arena._time += 1.0 / 60.0
		troll.position = Vector3.RIGHT * 4.0
		arena._enemy_director.step(arena, troll, 1.0 / 60.0, 0)


func _test_elites(arena: Node) -> void:
	_clear(arena)
	var elite: Actor = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._enemy_director.make_elite(arena, elite, &"steel")
	arena._damage_enemy(elite, 12)
	_check(elite.hp == 34, "steel halves damage")
	arena._storm.next_kind = Storm.METEOR
	arena._enemy_director.make_elite(arena, elite, &"resistant")
	arena._damage_enemy(elite, 90, true, Storm.METEOR)
	_check(elite.hp == elite.max_hp, "hazard resistance blocks its chosen disaster")
	arena._damage_enemy(elite, 6, true, Storm.THUNDER)
	_check(elite.hp == elite.max_hp - 6, "other disasters still damage the elite")
	arena._enemy_director.make_elite(arena, elite, &"split")
	elite.wave_chest = true
	arena._damage_enemy(elite, 9999)
	_check(arena._enemies.size() == 3 and arena._enemies[0].hp == 10, "split creates three small targets")
	_check(arena._coin_drops.size() == 1 and arena._boss_treasures.size() == 1, "elite wave victim drops gold and a chest")
	arena._tick_treasures()
	arena._tick_coins()
	_check(arena._coins >= 10 and arena._coins <= 20 and arena._build.passives.size() == 1, "opening a chest grants a passive and gold is collectable")
	_clear(arena)
	var swift: Actor = arena._spawn(&"skeleton", Vector3(4, 0, 0))
	arena._enemy_director.make_elite(arena, swift, &"swift")
	arena._enemy_director.step(arena, swift, 1.0 / 60.0)
	_check(swift.velocity.length() > 3.1, "swift modifier raises movement speed")
	var leech: Actor = arena._spawn(&"skeleton", Vector3(0.58, 0, 0))
	arena._enemy_director.make_elite(arena, leech, &"leech")
	leech.hp = 20
	arena._enemy_director.step(arena, leech, 1.0 / 60.0)
	_check(leech.hp == 28 and arena._player.hp == 92, "leech heals actual attack damage")
	var flame: Actor = arena._spawn(&"skeleton", Vector3(4.3, 0, 0))
	arena._enemy_director.make_elite(arena, flame, &"flame")
	arena._time = 1.1
	arena._enemy_director.step(arena, flame, 1.0 / 60.0)
	_check(arena._enemy_director._attacks.size() == 1 and arena._enemy_director._attacks[0].flame, "flame elite leaves fire")
	var summon: Actor = arena._spawn(&"skeleton", Vector3(5.3, 0, 0))
	arena._enemy_director.make_elite(arena, summon, &"summon")
	var before: int = arena._enemies.size()
	arena._time += 10.01
	arena._enemy_director.step(arena, summon, 1.0 / 60.0)
	_check(arena._enemies.size() == before + 2, "summoner creates two monsters")
	var charge: Actor = arena._spawn(&"skeleton", Vector3(2.3, 0, 0))
	arena._enemy_director.make_elite(arena, charge, &"charge")
	arena._time += 1.01
	arena._enemy_director.step(arena, charge, 1.0 / 60.0)
	_check(charge.elite_stage == 1, "charge elite begins a separate windup")


func _test_elite_fire(capture: String) -> void:
	var arena := SCENE.instantiate()
	arena.biome = Biomes.FROST
	arena.profile_path = "user://elite-fire-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	_clear(arena)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	var origin := Vector3(2.2, 0, -0.7)
	var elite: Actor = arena._spawn(&"skeleton", origin)
	var director: Director = arena._enemy_director
	director.make_elite(arena, elite, &"flame")
	elite.elite_ready = arena._time
	director.step(arena, elite, 1.0 / 60.0)
	if director._attacks.size() != 1:
		_check(false, "the flame elite creates a trail")
		arena.free()
		return
	var attack := director._attacks[0]
	arena._player.position = origin + Vector3.LEFT * 0.55
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 100, "the newly visible trail does not deal damage at placement")
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer: Node2D = hud._ground_active_rings
	var marker := layer.get_child(0) as Sprite2D if layer.get_child_count() > 0 else null
	if marker != null:
		var expected: Vector2 = arena._camera.unproject_position(attack.view.global_position).round()
		_check(marker.visible and marker.position == expected and is_equal_approx(attack.view.mesh.size.x, attack.radius * 2.0), "the fire marker matches damage geometry")
		_check(hud._field_mask.get_index() < hud._ground_warnings.get_index() and hud._ground_warnings.get_index() < hud.player_silhouette.get_index(), "the fire remains visible above snow and below the player")
		_check(layer.get_index() < hud._ground_rings.get_index(), "the active fire outline does not cover new warnings")
	else:
		_check(false, "active elite fire has an outline under dense snow")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		arena._player.position = origin + Vector3.LEFT * 1.8
		var elite_position := elite.position
		elite.position = origin + Vector3.RIGHT * 1.2
		arena._update_camera(1.0)
		arena._update_hud()
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "saved elite fire under snow")
		elite.position = elite_position
	arena._time = 4.0
	arena._player.position = origin + Vector3.LEFT * 0.65
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 100 and director._attacks.size() == 1, "first tick misses outside the ring and the trail remains in its second second")
	arena._time = 4.5
	arena._player.position = origin + Vector3.LEFT * 0.55
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 100 and not director._attacks.is_empty(), "walking back into the trail waits for its second tick")
	arena._time = 5.0
	director.advance_attacks(arena, 0.0)
	arena._update_hud()
	_check(arena._player.hp == 100 - attack.damage and director._attacks.is_empty() and not attack.view.visible, "the second tick deals damage before expiring the fire and clearing the world view")
	_check(marker != null and not marker.visible, "expiration clears the snow overlay marker")
	_test_elite_fire_in_rain(arena, elite, origin)
	arena.queue_free()
	await process_frame


func _test_elite_fire_in_rain(arena: Node, elite: Actor, origin: Vector3) -> void:
	var director: Director = arena._enemy_director
	arena._build.perks.append(Build.TOXIC_FUME)
	var rain: Node = arena._add_acid(origin, true, 0.4)
	elite.position = origin
	elite.elite_ready = arena._time
	arena._player.position = origin + Vector3.LEFT * 0.55
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	director.step(arena, elite, 1.0 / 60.0)
	if director._attacks.size() != 1:
		_check(false, "a second flame patch was created")
		return
	var patch := director._attacks[0]
	arena._time += 1.0
	rain.advance(rain.started_at + rain._age + 1.0)
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 100 - patch.damage, "standing in the dry trail takes its first tick")
	arena._time += 1.0
	arena._player.hurt_time = 0.0
	rain.advance(rain.started_at + rain._age + 1.0)
	director.advance_attacks(arena, 0.0)
	_check(arena._player.hp == 100 - patch.damage and director._attacks.is_empty() and not patch.view.visible, "acid activation at the final tick clears the patch before further damage")
	_check(arena._combos._clouds.size() == 1 and arena._combos._clouds[0].center == origin, "extinguishing the elite trail creates one correctly centered toxic cloud")


func _test_split_silhouette(arena: Node, capture: String) -> void:
	_clear(arena)
	var kinds: Array = Catalog.PROFILES.keys()
	for i in range(kinds.size()):
		var kind: StringName = kinds[i]
		var base: Texture2D = Catalog.PROFILES[kind][5]
		var at := Vector3(-4.5 + float(i % 4) * 3.0, 0, -1.2 if i < 4 else 2.2)
		var elite: Actor = arena._spawn(kind, at)
		var center := elite.sprite.global_position
		arena._enemy_director.make_elite(arena, elite, &"split")
		var art := elite.sprite.texture
		_check(art != base and art.get_width() > base.get_width() and art.get_height() == base.get_height(), "%s gets a wider three-head sprite at the original height" % kind)
		_check(elite.sprite.global_position == center, "%s keeps its original sprite anchor" % kind)
		if art == base:
			continue
		var pixels := art.get_image()
		var margin := (art.get_width() - base.get_width()) / 2
		var left := pixels.get_region(Rect2i(0, 0, margin, art.get_height())).get_used_rect()
		var right := pixels.get_region(Rect2i(art.get_width() - margin, 0, margin, art.get_height())).get_used_rect()
		_check(left.has_area() and right.has_area(), "%s draws a new head on each side of the base artwork" % kind)
	var original: Actor = arena._spawn(&"skeleton", Vector3(5, 0, 2.2))
	arena._update_camera(1.0)
	arena._crowd_visuals.sync(arena._enemies, arena._camera.global_basis, true, arena._time)
	_check(arena._enemies.all(func(enemy: Actor) -> bool: return not enemy.sprite.visible), "ordinary and three-head sprites both use dense batches")
	var bands: Dictionary = arena._crowd_visuals._bands
	for enemy: Actor in arena._enemies:
		var band: Variant = bands.get(enemy.sprite.texture)
		_check(band != null and band.view.multimesh.visible_instance_count == 1, "split and ordinary art use different visible batches")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "three-head crowd preview saves")
	var recycled: Actor = arena._enemies[0]
	var variant := recycled.sprite.texture
	arena._damage_enemy(recycled, 1)
	arena._crowd_visuals.sync(arena._enemies, arena._camera.global_basis, false, arena._time)
	var flash := recycled.sprite.material_override as ShaderMaterial
	_check(flash != null and flash.get_shader_parameter(&"art") == variant, "hit flash uses the whole multi-head silhouette")
	arena._damage_enemy(recycled, 9999)
	await process_frame
	await process_frame
	var fresh: Actor = arena._spawn(&"skeleton", Vector3(5, 0, 4))
	_check(fresh == recycled and fresh.sprite.texture == original.sprite.texture and fresh.elite == &"", "a reused split enemy returns to its ordinary single head")


func _test_scorched_bones(capture: String) -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://bones-smoke-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._loot_rng.seed = 125
	_clear(arena)
	var burn_at := Vector3(2.2, 0, -1)
	var skeleton: Actor = arena._spawn(&"skeleton", burn_at)
	var before: int = arena._kills
	arena._deal_spell_damage(skeleton, 4, Build.FIRE)
	_check(skeleton.hp == 16 and _bone_views(arena).is_empty(), "nonlethal fire does not leave a pile")
	var normal: Actor = arena._spawn(&"skeleton", Vector3(-2, 0, -1))
	arena._deal_spell_damage(normal, 10, Build.HOLY)
	_check(normal.hp == 0 and _bone_views(arena).is_empty(), "holy damage still doubles, but does not leave charred bones")
	arena._deal_spell_damage(skeleton, 16, Build.FIRE)
	var views := _bone_views(arena)
	_check(skeleton.hp == 0 and arena._kills == before + 2 and views.size() == 1, "lethal fire creates one bone pile and normal kill credit")
	if not views.is_empty():
		var pile: Sprite3D = views[0]
		_check(pile.global_position.slide(Vector3.UP) == burn_at and absf(pile.basis.z.dot(Vector3.UP)) > 0.99, "the pose is a flat, anchored ground effect")
		if capture != "" and DisplayServer.get_name() != "headless":
			await _capture_bones(arena, pile, capture)
		pile.seek(2.51)
		_check(not pile.visible, "the bone pile expires into the shared visual pool")
	var crushed: Actor = arena._spawn(&"skeleton", Vector3(-3, 0, -2))
	arena._damage_enemy(crushed, 40, true, Storm.METEOR)
	_check(_bone_views(arena).is_empty(), "direct meteor impact is not a fire finishing blow")
	for hazard: StringName in [Storm.METEOR, Storm.MAGMA, Storm.TORNADO]:
		var victim: Actor = arena._spawn(&"skeleton", Vector3(4, 0, 2))
		arena._damage_enemy(victim, 40, true, hazard, &"", 0, true)
	_check(_bone_views(arena).size() == 3, "meteor embers, magma and fire tornado create scorched bones")
	var kills: int = arena._kills
	for i in range(FxPool.BACKGROUND_CAP + 5):
		var victim: Actor = arena._spawn(&"skeleton", Vector3(6, 0, 2))
		arena._deal_spell_damage(victim, 25, Build.FIRE)
	_check(_bone_views(arena).size() == FxPool.BACKGROUND_CAP and arena._kills == kills + FxPool.BACKGROUND_CAP + 5, "decoration saturation does not suppress kills")
	var active: int = arena._fx_pool._active_visuals
	arena._show_spell_impact(Vector3.ZERO, Vector3.RIGHT)
	_check(arena._fx_pool._active_visuals == active + 1, "there is still room for combat VFX after the background limit")
	arena.queue_free()
	await process_frame


func _bone_views(arena: Node) -> Array[Node]:
	return arena._fx_pool.get_children().filter(func(effect: Sprite3D) -> bool:
		var atlas := effect.texture as AtlasTexture
		return effect.visible and atlas != null and atlas.atlas.resource_path.ends_with("/scorched-bones.svg")
	)


func _capture_bones(arena: Node, pile: Sprite3D, capture: String) -> void:
	arena._update_camera(1.0)
	arena._update_hud()
	paused = true
	await RenderingServer.frame_post_draw
	var shown: Image = arena._world_view.get_texture().get_image()
	_check(root.get_texture().get_image().save_png(capture) == OK, "saved scorched bones preview")
	pile.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden: Image = arena._world_view.get_texture().get_image()
	pile.show()
	paused = false
	var center := Vector2i(arena._camera.unproject_position(pile.global_position))
	var changed := 0
	for y in range(center.y - 22, center.y + 22):
		for x in range(center.x - 30, center.x + 30):
			if not shown.get_pixel(x, y).is_equal_approx(hidden.get_pixel(x, y)):
				changed += 1
	_check(changed > 70 and changed < 800, "bone pile draws a small local patch (%d pixels)" % changed)


func _test_summon_smoke(arena: Node, capture: String) -> void:
	_clear(arena)
	var enemy: Actor = arena._spawn(&"skeleton", Vector3(2.7, 0, -1.2))
	arena._enemy_director.make_elite(arena, enemy, &"summon")
	arena._update_camera(1.0)
	var smoke := enemy.get_node_or_null("SummonSmoke") as AnimatedSprite3D
	_check(smoke != null and smoke.is_visible_in_tree() and smoke.is_playing(), "summoner has an active looping smoke marker at birth")
	if smoke != null:
		await create_timer(0.16).timeout
		_check(smoke.frame > 0 and smoke.sprite_frames.get_animation_loop(smoke.animation), "summon smoke animates and loops")
		enemy.set_sprite_height(1.9)
		arena._crowd_visuals.sync(arena._enemies, arena._camera.global_basis, true, arena._time)
		_check(smoke.is_visible_in_tree() and not enemy.sprite.visible and smoke.position.y > enemy.sprite.position.y, "smoke follows height and remains visible in dense rendering")
		enemy.set_sprite_height(0.62)
		arena._crowd_visuals.sync(arena._enemies, arena._camera.global_basis, true, arena._time)
		if capture != "" and DisplayServer.get_name() != "headless":
			await _capture_summon_smoke(arena, smoke, capture)
	var ordinary_cap: int = arena._enemies.size() + arena._ordinary_enemy_slots()
	var near_cap := ordinary_cap - 1
	for i in range(1, near_cap):
		arena._spawn(&"goblin", Vector3(60 + i % 12, 0, 60))
	arena._time = 10.0
	arena._enemy_director.step(arena, enemy, 0.0)
	_check(arena._enemies.size() == near_cap, "a summoner cannot exceed the budget when only one slot remains")
	var filler: Actor = arena._enemies.pop_back()
	filler.queue_free()
	var center := Vector3(-224, 0, 192)
	enemy.position = center
	arena._world.block(center + Vector3(0.8, 0.5, 0), Vector3(0.3, 1, 0.5), Color.WHITE, true)
	var walls: Variant = arena._world.crowd_walls
	_check(walls.contains(center + Vector3.RIGHT * 0.8) and not walls.contains(center), "summoning fixture blocks one outer slot only")
	arena._time = 20.0
	arena._enemy_director.step(arena, enemy, 0.0)
	_check(arena._enemies.size() == ordinary_cap, "the next summon creates both skeletons when two ordinary slots are available")
	var summoned: Array = arena._enemies.slice(-2)
	_check(summoned.all(func(child: Actor) -> bool: return child.kind == &"skeleton" and not walls.contains(child.position)), "both summoned skeletons avoid wall interiors")
	_check(summoned[1].position == center + Vector3.LEFT * 0.8 and summoned[1].turn_side == 1.0, "the unobstructed summon keeps its exact formation position and movement behavior")
	arena._damage_enemy(enemy, 9999)
	if smoke != null:
		_check(not smoke.is_visible_in_tree() and not smoke.is_playing(), "death immediately hides and stops smoke")
	await process_frame
	await process_frame
	var regular: Actor = arena._spawn(&"skeleton", Vector3(3, 0, 3))
	_check(regular == enemy and (smoke == null or not smoke.is_visible_in_tree()), "a recycled ordinary skeleton never inherits the smoke")


func _capture_summon_smoke(arena: Node, smoke: AnimatedSprite3D, capture: String) -> void:
	paused = true
	smoke.frame = 10
	await process_frame
	await RenderingServer.frame_post_draw
	var visible_frame: Image = arena._world_view.get_texture().get_image()
	_check(root.get_texture().get_image().save_png(capture) == OK, "summoner preview saves")
	smoke.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden_frame: Image = arena._world_view.get_texture().get_image()
	smoke.show()
	paused = false
	var affected := 0
	for y in range(55, 180):
		for x in range(140, 340):
			if not visible_frame.get_pixel(x, y).is_equal_approx(hidden_frame.get_pixel(x, y)):
				affected += 1
	_check(affected >= 60 and affected < 1200, "summon smoke alters only a small local area in the rendered world (%d pixels)" % affected)


func _test_resistance_birth_location(arena: Node, path: String) -> void:
	_clear(arena)
	var director: Director = arena._enemy_director
	var outside := Vector3.ZERO
	var center := Vector3(2.0, 0, 0)
	arena._storm.next_kind = Storm.THUNDER
	arena._player.position = outside
	var rain: Node = arena._add_acid(center, true, 1.0)
	var inside: Actor = arena._spawn(&"skeleton", center)
	director.make_elite(arena, inside, &"resistant")
	_check(inside.immunity == Storm.ACID, "elite born in a locked local acid warning chooses acid even while player is outside")
	arena._update_camera(1.0)
	arena._update_storm_light()
	arena._update_hud()
	_check(not arena._hud.warning.visible and arena._hud._elite_resistance.visible and arena._hud._elite_resistance_text.text == "免疫 · 酸雨", "acid immunity is shown without making the player's weather acidic")
	if path != "" and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(path) == OK, "saved local acid immunity preview")
	arena._player.position = center
	var dry: Actor = arena._spawn(&"skeleton", outside)
	director.make_elite(arena, dry, &"resistant")
	_check(dry.immunity == Storm.THUNDER, "dry spawn uses next natural disaster even with player inside local acid")
	arena._player.position = outside
	dry.position = center
	var dry_hp := dry.hp
	rain.advance(rain.started_at + rain._age + rain.WARNING + 2.0)
	_check(inside.hp == inside.max_hp and dry.hp < dry_hp, "same acid ticks spare the matching elite and damage the other one")
	inside.position = outside
	arena._storm.next_kind = Storm.METEOR
	arena._damage_enemy(inside, 8, true, Storm.THUNDER)
	_check(inside.immunity == Storm.ACID and inside.hp == inside.max_hp - 8, "leaving the rain and changing forecast do not retune the elite")
	var full: Node = arena._add_acid(center, false)
	var global_target: Actor = arena._spawn(&"skeleton", outside)
	director.make_elite(arena, global_target, &"resistant")
	_check(global_target.immunity == Storm.ACID, "full-arena acid still applies to every birth location")
	for zone in [rain, full]:
		arena._rains.erase(zone)
		zone.queue_free()
	_clear(arena)


func _test_resistance_badge(arena: Node, path: String) -> void:
	_clear(arena)
	var hud: CanvasLayer = arena._hud
	var director: Director = arena._enemy_director
	var colors: Array[Color] = []
	var valid := Director.RESISTANCE_TINTS.size() == Storm.NAMES.size()
	for kind: StringName in Storm.NAMES:
		arena._storm.next_kind = kind
		var enemy: Actor = arena._spawn(&"skeleton", Vector3(2.0, 0, 0))
		director.make_elite(arena, enemy, &"resistant")
		arena._update_camera(1.0)
		arena._update_hud()
		arena._damage_enemy(enemy, 8, true, kind)
		valid = valid and enemy.immunity == kind and enemy.base_tint == enemy.sprite.modulate and not colors.has(enemy.base_tint)
		valid = valid and enemy.hp == enemy.max_hp and hud._elite_resistance.visible and hud._elite_resistance_text.text == "免疫 · " + Storm.NAMES[kind]
		colors.append(enemy.base_tint)
		enemy.queue_free()
		arena._enemies.erase(enemy)
	_check(valid, "each of the eight actual immunities gets a unique tint and an exact readable label")
	var near: Actor = arena._spawn(&"skeleton", Vector3(2.0, 0, 0))
	var far: Actor = arena._spawn(&"goblin", Vector3(-3.4, 0, 0))
	arena._storm.next_kind = Storm.THUNDER
	director.make_elite(arena, near, &"resistant")
	arena._storm.next_kind = Storm.ACID
	director.make_elite(arena, far, &"resistant")
	arena._damage_enemy(near, 8, true, Storm.THUNDER)
	_check(near.hp == near.max_hp, "labeled thunder immunity reflects the real damage rule after forecast changes")
	arena._damage_enemy(near, 8, true, Storm.ACID)
	_check(near.hp == near.max_hp - 8, "other hazards still damage the resistant elite")
	arena._crowd_static_rays = true
	var wall: MeshInstance3D = arena._world.block(Vector3(1.0, 0.5, 0), Vector3(0.16, 1.0, 0.55), Color.WHITE, true)
	arena._update_hud()
	_check(hud._elite_resistance_text.text == "免疫 · 酸雨", "a closer elite behind a wall does not hide a visible one")
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	near.position = Vector3(5.25, 0, 0)
	far.position = Vector3(-5.25, 0, 0)
	arena._update_hud()
	_check(not hud._elite_resistance.visible, "icons stay hidden outside the five-metre range")
	near.position = Vector3(2.0, 0, 0)
	far.position = Vector3(-3.4, 0, 0)
	arena._update_hud()
	_check(hud._elite_resistance_text.text == "免疫 · 雷暴", "closest visible elite is selected when its line clears")
	var badge: Control = hud._elite_resistance
	var nameplate: Label = hud._elite_resistance_text
	_check(badge.get_global_rect().encloses(nameplate.get_global_rect()) and nameplate.get_theme_font("font").has_char("免".unicode_at(0)), "the Chinese badge is contained and uses the gameplay font")
	if path != "" and DisplayServer.get_name() != "headless":
		arena._time = 372.0
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(path) == OK, "saved elite resistance preview")
		arena._time = 0.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time = 3.0
	arena._regional_weather.advance(arena)
	arena._update_hud()
	_check(hud._elite_resistance.visible and hud._elite_resistance_text.text == "免疫 · 雷暴", "clear center of the blizzard still allows reading a nearby elite")
	arena._damage_enemy(near, 1000)
	arena._update_hud()
	_check(not hud._elite_resistance.visible, "the marker disappears after death instead of locating a monster concealed by snow")
	await process_frame
	var recycled: Actor = arena._spawn(&"skeleton", Vector3(1.5, 0, 0))
	arena._update_hud()
	_check(recycled == near and recycled.immunity == &"" and recycled.base_tint == Color.WHITE and not hud._elite_resistance.visible, "recycled ordinary monsters do not inherit the elite cue")


func _capture(arena: Node, path: String) -> void:
	_clear(arena)
	for drop: Node in arena._coin_drops + arena._orbs:
		drop.queue_free()
	arena._coin_drops.clear()
	arena._orbs.clear()
	for row in [[&"bat", -2.6, 0.2], [&"werewolf", 2.8, -1.2], [&"cultist", 4.8, -1.5], [&"gargoyle", -2.2, -3.6], [&"troll", 2.2, 1.3], [&"goblin", -2.7, 2.1], [&"skeleton", 2.0, 3.9]]:
		arena._spawn(row[0], Vector3(row[1], 0, row[2]))
	arena._enemy_director.step(arena, arena._enemies[4], 1.0 / 60.0)
	arena._update_camera(1.0)
	arena._time = 420.0
	arena._update_hud()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	_check(frame.save_png(path) == OK, "enemy preview saved")


func _test_meteor_evade(arena: Node) -> void:
	_clear(arena)
	var center := Vector3(1.0, 0, 0)
	var meteor: Node3D = arena._add_meteor(center)
	var foe: Actor = arena._spawn(&"skeleton", center + Vector3.RIGHT * 1.8)
	var dt := 1.0 / 60.0
	arena._enemy_director.step(arena, foe, dt)
	_check(foe.ai_mode == &"pursuit" and foe.velocity.x < 0.0, "ordinary enemies chase before the last moment of a meteor warning")
	meteor.advance(meteor.started_at + meteor._age + 2.3)
	arena._time = 2.3
	var start := foe.position.x
	arena._enemy_director.step(arena, foe, dt)
	_check(foe.ai_mode == &"evade" and foe.position.x > start, "enemy near the warning edge turns away instead of attacking")
	var resistant: Actor = arena._spawn(&"skeleton", center + Vector3.RIGHT)
	resistant.immunity = Storm.METEOR
	arena._enemy_director.step(arena, resistant, dt)
	_check(resistant.ai_mode == &"pursuit" and resistant.velocity.x < 0.0, "meteor immunity prevents unnecessary evasion")
	var stunned: Actor = arena._spawn(&"skeleton", center)
	stunned.stun_time = 2.0
	arena._enemy_director.step(arena, stunned, dt)
	_check(stunned.position.is_equal_approx(center), "stunned enemies cannot evade")
	foe.position = center + Vector3.RIGHT * 2.1
	arena._enemy_director.step(arena, foe, dt)
	_check(foe.ai_mode == &"evade", "an enemy keeps escaping briefly after crossing the edge")
	meteor.advance(meteor.started_at + meteor._age + 0.71)
	arena._time = 3.01
	arena._enemy_director.step(arena, foe, dt)
	_check(foe.hp == 20 and foe.ai_mode == &"pursuit", "an enemy outside the blast survives and resumes pursuit after the cooldown")
	_check(stunned.hp == 0 and resistant.hp == 20, "normal meteor damage and matching immunity are unchanged")
	arena._meteors.erase(meteor)
	meteor.free()


func _test_meteor_evasion_clock(arena: Node) -> void:
	_clear(arena)
	arena._time = 20.0
	var center := Vector3(160.0, 0.0, 160.0)
	var meteor: Meteor = arena._add_meteor(center)
	var probe: Actor = arena._spawn(&"skeleton", center + Vector3.RIGHT * 0.5)
	var lead_starts := meteor.started_at + Meteor.WARNING_SECONDS - RegionalWeather.EVADE_LEAD
	var fire_ends := meteor.started_at + meteor._burn_ends
	var dt := 1.0 / 60.0
	# Enemy movement queries the current battle step before weather damage advances.
	for sample in [
		[lead_starts - dt, lead_starts - dt, false, "before the final warning"],
		[lead_starts - dt, lead_starts, true, "on the first step of the final warning"],
		[fire_ends - dt, fire_ends - dt, true, "while the fire is active"],
		[fire_ends - dt, fire_ends, false, "on the expiry step before the last burn tick"],
	]:
		probe.position = center + Vector3.RIGHT * 4.0
		arena._time = sample[0]
		meteor.advance(arena._time)
		probe.position = center + Vector3.RIGHT * 0.5
		arena._time = sample[1]
		_check_meteor_evasion_paths(arena, probe, sample[2], sample[3])
	meteor.extinguish()
	arena._time = fire_ends - dt
	_check_meteor_evasion_paths(arena, probe, false, "after extinguishing an otherwise active fire")
	arena._meteors.erase(meteor)
	meteor.free()


func _check_meteor_evasion_paths(arena: Node, probe: Actor, expected: bool, phase: String) -> void:
	for use_cells in [false, true]:
		arena._use_meteor_evasion_cells = use_cells
		if use_cells:
			arena._index_meteor_evasion()
		var direction: Vector3 = arena._disaster_escape(probe)
		_check(direction.is_equal_approx(Vector3.RIGHT if expected else Vector3.ZERO),
			"meteor evasion %s (spatial index: %s)" % [phase, use_cells])
	arena._use_meteor_evasion_cells = false
	arena._meteor_evasion_cells.clear()


func _test_fissure_evade(arena: Node) -> void:
	_clear(arena)
	var event: Variant = arena._regional_weather.start(arena, Storm.MAGMA, Vector3(3.0, 0, 0))
	var line: Node3D = event.lines[0]
	var flank := line.to_global(Vector3(0.28, 0, 0)).slide(Vector3.UP)
	var foe: Actor = arena._spawn(&"skeleton", flank)
	var bat: Actor = arena._spawn(&"bat", flank)
	var wolf: Actor = arena._spawn(&"werewolf", flank)
	wolf.ai_mode = &"windup"
	wolf.ai_until = 3.0
	arena._time = 1.30
	arena._enemy_director.step(arena, foe, 1.0 / 60.0)
	arena._enemy_director.step(arena, bat, 1.0 / 60.0)
	arena._enemy_director.step(arena, wolf, 1.0 / 60.0)
	_check(foe.ai_mode == &"evade" and foe.velocity.dot(line.global_basis.x) > 0.0, "ground enemies leave a rotated fissure through its near edge")
	_check(bat.ai_mode != &"evade" and wolf.ai_mode == &"windup", "flying immunity and committed attacks take precedence")
	event.cancelled = true
	arena._regional_weather.advance(arena)


func _test_frame_weather(arena: Node) -> void:
	_clear(arena)
	arena._player.position = Vector3(-50, 0, -50)
	var wet: Actor = arena._spawn(&"goblin", Vector3(-56, 0, -50))
	var dry: Actor = arena._spawn(&"goblin", Vector3(-44, 0, -50))
	var wolf: Actor = arena._spawn(&"werewolf", Vector3(-50, 0, -57))
	var rain: Node = arena._add_acid(wet.position, true)
	var base: float = arena.MAGE_SPEED * 0.8
	arena._tick_enemies(1.0 / 60.0)
	_check(is_equal_approx(wet.velocity.length(), base), "an acid warning does not change movement")
	rain.advance(rain.started_at + rain._age + rain.WARNING)
	arena._start_disaster(Storm.THUNDER)
	arena._tick_enemies(1.0 / 60.0)
	_check(is_equal_approx(wet.velocity.length(), base * 1.20) and is_equal_approx(dry.velocity.length(), base), "acid raises normal goblin speed by 20 percent only inside the active rain")
	_check(is_equal_approx(wolf.velocity.length(), arena.MAGE_SPEED * 0.60 * 1.20), "thunder speed bonus applies to werewolves")
	var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time = snow.starts
	arena._regional_weather.advance(arena)
	arena._tick_enemies(1.0 / 60.0)
	_check(is_equal_approx(wet.velocity.length(), base * 0.50) and is_equal_approx(dry.velocity.length(), base * 0.50), "snow takes precedence over acid during overlap")
	snow.cancelled = true
	arena._regional_weather.advance(arena)
	arena._tick_enemies(1.0 / 60.0)
	_check(is_equal_approx(wet.velocity.length(), base * 1.20), "the next movement phase sees the new weather state")


func _test_acid_pursuit(arena: Node) -> void:
	_clear(arena)
	var origin := Vector3(-85, 0, -85)
	arena._player.position = origin
	var goblin: Actor = arena._spawn(&"goblin", origin + Vector3.LEFT * 1.2)
	var rain: Node = arena._add_acid(origin, false)
	rain.advance(rain.started_at + rain._age + rain.WARNING)
	var speed: float = arena._move_speed()
	var dt := 1.0 / 60.0
	for _i in range(60):
		arena._player.advance(Vector3.RIGHT, speed, dt)
		arena._enemy_director.step(arena, goblin, dt)
	_check(arena._player.position.distance_to(goblin.position) > 1.3 and arena._player.hp == 100, "a regular rain goblin cannot close the gap on Maud running over dry ground")
	goblin.elite = &"swift"
	arena._enemy_director.step(arena, goblin, dt)
	_check(goblin.velocity.length() > speed, "swift elite goblins can still outrun base Maud in rain")


func _step(arena: Node, enemy: Actor, frames: int) -> void:
	for _i in range(frames):
		arena._time += 1.0 / 60.0
		arena._player.hurt_time = maxf(0.0, arena._player.hurt_time - 1.0 / 60.0)
		arena._enemy_director.step(arena, enemy, 1.0 / 60.0)
		arena._enemy_director.advance_attacks(arena, 1.0 / 60.0)


func _has(arena: Node, kind: StringName) -> bool:
	return arena._enemies.any(func(enemy: Actor) -> bool: return enemy.kind == kind)


func _clear(arena: Node) -> void:
	for enemy: Actor in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	for event: Variant in arena._enemy_director._attacks + arena._enemy_director._bolts:
		event.view.queue_free()
	arena._enemy_director._attacks.clear()
	arena._enemy_director._bolts.clear()
	arena._time = 0.0
	arena._player.position = Vector3.ZERO
	arena._player.hurt_time = 0
	arena._player.hp = 100


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
