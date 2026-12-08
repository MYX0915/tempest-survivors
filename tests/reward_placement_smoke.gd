extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Dragon = preload("res://game/bosses/storm_dragon.gd")
const Build = preload("res://game/run_build.gd")
const Ruins = preload("res://game/ruins.gd")
const Meteor = preload("res://game/meteor.gd")
const Echo = preload("res://game/wrath_element.gd")
const AT := Vector3(-12.0, 0, 0.0)

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate()
	arena.run_seed_override = 71342
	arena.profile_path = "user://reward-placement-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.block(AT + Vector3.UP * 0.65, Vector3(2.4, 1.3, 2.4), Color("#706553"), true)
	await physics_frame
	await physics_frame
	_check(arena._world.crowd_walls.contains(AT), "fixture has a real solid ruin")
	_test_airborne_rewards(arena)
	await _test_boss(arena)
	_test_elite(arena)
	await _test_full_pack(arena)
	await _test_compound_wall(arena)
	await _test_reward_requires_player_clearance(arena)
	await _test_reward_requires_standing_space(arena)
	await _test_reward_after_chunk_unload(arena)
	DirAccess.remove_absolute(arena.profile_path)
	arena.queue_free()
	await process_frame
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: airborne, boss and elite rewards stay collectable around solid and streamed obstacles; blocked chests wait for usable slots.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_airborne_rewards(arena: Node) -> void:
	var start := AT + Vector3.LEFT * 4.0
	var player: CharacterBody3D = arena._player
	player.position = start
	var gargoyle: Node = arena._spawn(&"gargoyle", AT)
	var expected: int = gargoyle.xp_reward
	arena._damage_enemy(gargoyle, 10000, true, &"meteor")
	var echo := Echo.new()
	echo.setup(0)
	echo.position = AT
	echo.presentation(true)
	arena.add_child(echo)
	arena._enemies.append(echo)
	arena._damage_enemy(echo, 10000, true, &"meteor")
	var drops: Array = arena._orbs.duplicate()
	_check(drops.size() >= 3, "ordinary and echo defeats both produce real XP")
	var total := 0
	for orb: Node3D in drops:
		var ground := orb.position.slide(Vector3.UP)
		var open: bool = not arena._world.crowd_walls.contains(ground) and not player.test_move(player.global_transform, ground - player.position)
		_check(open, "airborne XP lands on the reachable side of the ruin")
		total += int(orb.get_meta("xp"))
	_check(total == expected + 10, "relocation preserves all ordinary and echo XP")
	for orb: Node3D in drops:
		if orb not in arena._orbs:
			continue
		player.position = start
		player.move_and_collide(orb.position.slide(Vector3.UP) - start)
		arena._tick_orbs(0.1)
	_check(arena._orbs.is_empty() and arena._build.total_xp == total, "the player collects relocated XP without a magnet")
	for orb in arena._orbs.duplicate():
		orb.queue_free()
	arena._orbs.clear()
	# The next fixtures verify independently obtained build rewards.
	arena._build = Build.new()
	arena._upgrade_menu.hide()
	paused = false


func _test_boss(arena: Node) -> void:
	arena._time = 901.0
	arena._player.position = AT + Vector3.LEFT * 4.0
	var contact: KinematicCollision3D = arena._player.move_and_collide(Vector3.RIGHT * 6.0)
	_check(contact != null and arena._player.position.distance_to(AT) > 0.65, "the real wall prevents approaching the original chest within pickup range")
	arena._player.position = AT + Vector3.LEFT * 4.0
	var rng_state: int = arena._rng.state
	var loot_state: int = arena._loot_rng.state
	var safe: Vector3 = arena._reward_ground(AT)
	_check(safe.x < AT.x and safe.distance_to(AT) <= 2.0 and not arena._world.crowd_walls.contains(safe), "unblocked ground on the player's side is preferred")
	_check(arena._world.crowd_walls.clear_path(arena._player.position, safe), "the relocated chest is reachable from that side of the wall")
	_check(arena._reward_ground(safe) == safe and arena._rng.state == rng_state and arena._loot_rng.state == loot_state, "clear drops and gameplay random streams are unchanged")
	var dragon := Dragon.new()
	dragon.setup(arena)
	arena._register_boss(dragon, AT)
	arena._damage_enemy(dragon, 10000, true, &"meteor")
	arena._damage_enemy(dragon, 10000, true, &"meteor")
	_check(arena._boss_kills == 1 and arena._boss_treasures.size() == 1, "actual boss defeat generates a single chest")
	if arena._boss_treasures.is_empty() or arena._coin_drops.is_empty():
		return
	var chest: Node3D = arena._boss_treasures[0]
	var coin: Node3D = arena._coin_drops[0]
	_check(chest is Sprite3D and chest.texture.get_size() == Vector2(16, 16) and chest.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "boss chest is distinguishable from gold as a nearest-filtered pixel sprite")
	_check(chest.position.slide(Vector3.UP) == safe and coin.position.slide(Vector3.UP) == safe and int(coin.get_meta("coins")) == 100, "boss chest and gold share the relocated anchor")
	_check(arena._orbs.size() == 3 and arena._orbs.all(func(orb: Node3D) -> bool: return orb.get_meta("xp") == 20 and not arena._world.crowd_walls.contains(orb.position)), "all sixty experience remain outside the solid")
	await _capture(arena, safe)
	arena._player.position = safe
	arena._tick_treasures()
	arena._tick_coins()
	for i in range(3):
		arena._tick_orbs(0.1)
	_check(arena._boss_treasures.is_empty() and arena._build.passive_rank(Build.STORM_EYE) == 1 and arena._coins == 100, "the player can open the boss chest and collect the actual 100 coins")
	_check(arena._build.total_xp == 60, "the player can absorb all relocation results without a magnet")


func _test_elite(arena: Node) -> void:
	var elite: Node = arena._spawn(&"gargoyle", AT)
	elite.elite = &"swift"
	elite.wave_chest = true
	var nearby: Vector3 = arena._player.position
	var coins: int = arena._coins
	arena._damage_enemy(elite, 10000)
	_check(arena._boss_treasures.size() == 1 and arena._boss_treasures[0].position.slide(Vector3.UP) == nearby, "the guaranteed milestone chest also lands outside the wall")
	arena._tick_treasures()
	arena._tick_coins()
	_check(arena._boss_treasures.is_empty() and arena._coins >= coins + 10 and arena._coins <= coins + 20, "elite contents and gold remain usable")


func _test_full_pack(arena: Node) -> void:
	while not arena._build.choices.is_empty():
		arena._choose_upgrade(0)
	arena._build.passives.clear()
	for id: StringName in [Build.TOME, Build.FROST, Build.TIDE, Build.FANG, Build.BOOTS, Build.MAGNET]:
		arena._build.grant_passive(id)
	var point := Vector3(0.5, 0, 1.45)
	arena._player.position = point + Vector3.LEFT * 0.62
	arena._time += 4.0
	_check(not arena._world.crowd_walls.contains(point), "waiting chest fixture uses open ground")
	var fixed: Array[StringName] = [Build.STORM_EYE]
	arena._drop_chest(point, fixed)
	var before: float = float(arena._journal.values.get("total.chests", 0))
	var rng: int = arena._rng.state
	var loot: int = arena._loot_rng.state
	arena._tick_treasures()
	arena._tick_treasures()
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._boss_treasures.size() == 1 and not arena._build.passives.has(Build.STORM_EYE), "full inventory does not consume the guaranteed chest")
	_check(arena._rng.state == rng and arena._loot_rng.state == loot and arena._journal.values.get("total.chests", 0) == before, "waiting cannot roll loot, alter RNG or count an opening")
	_check(arena._hud._waiting_chest_panel.visible and arena._hud._waiting_chest_text.text.contains("风暴之眼"), "HUD identifies the waiting reward and access to equipment")
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[1]) == OK, "waiting reward preview saves")
	arena._player.position = point + Vector3.RIGHT
	arena._tick_treasures()
	arena._update_hud()
	_check(not arena._hud._waiting_chest_panel.visible and arena._boss_treasures.size() == 1, "walking away hides the hint but keeps the chest")
	arena._discard_passive(5)
	arena._player.position = point
	arena._tick_treasures()
	_check(arena._boss_treasures.is_empty() and arena._build.passive_rank(Build.STORM_EYE) == 1 and arena._journal.values.get("total.chests", 0) == before + 1, "return with a free slot to grant the original reward exactly once")
	arena._build.passives[Build.STORM_EYE] = Build.PASSIVES[Build.STORM_EYE][2]
	var choices: Array[StringName] = [Build.CORE, Build.FROST]
	arena._drop_chest(point, choices)
	arena._drop_chest(point, fixed)
	arena._tick_treasures()
	_check(arena._boss_treasures.is_empty() and arena._build.passive_rank(Build.FROST) == 2, "a usable owned passive or fully maxed set still opens normally")


func _test_compound_wall(arena: Node) -> void:
	var at := Vector3(96, 0, 96)
	var player_start := at + Vector3.LEFT * 6.0
	arena._world.block(at + Vector3(-1.25, 0.65, 0.0), Vector3(3.5, 1.3, 2.2), Color("#706553"), true)
	await physics_frame
	await physics_frame
	arena._player.position = at + Vector3.LEFT * 40.0
	var remote: Vector3 = arena._reward_ground(at)
	_check(remote.distance_to(at) <= 1.3 and not arena._world.crowd_walls.contains(remote), "a distant defeat still keeps its reward near the defeat point")
	arena._player.position = player_start
	var blocked_side := at + Vector3.RIGHT
	_check(not arena._world.crowd_walls.contains(blocked_side) and arena._wall_between(player_start, blocked_side), "the closest open side is separated by a real solid wall")
	_check(arena._reward_ground(blocked_side) == blocked_side, "a reward that starts on clear ground is not relocated")
	var safe: Vector3 = arena._reward_ground(at)
	_check(safe.x < at.x and safe.distance_to(at) > 1.0 and not arena._world.crowd_walls.contains(safe), "a reward generated inside a thick ruin uses a farther point on the accessible side")
	var blocked: bool = arena._player.test_move(arena._player.global_transform, arena.to_global(safe) - arena._player.global_position)
	_check(not blocked, "the actual player capsule can reach the relocated reward")

	var resources: Array[StringName] = [Build.STORM_EYE]
	var boss := Dragon.new()
	boss.setup(arena)
	boss.chest_items = resources
	arena._register_boss(boss, at)
	arena._damage_enemy(boss, 10000)
	arena._damage_enemy(boss, 10000)
	_check(arena._boss_treasures.size() == 1 and arena._boss_treasures[0].position.slide(Vector3.UP) == safe, "a real boss defeat places the guaranteed chest on the reachable side")
	arena._player.position = safe
	arena._tick_treasures()
	arena._tick_coins()
	_check(arena._boss_treasures.is_empty() and arena._coin_drops.is_empty(), "real chest and gold are collectable from the landing point")


func _test_reward_requires_player_clearance(arena: Node) -> void:
	var at := Vector3(128, 0, 96)
	var player: CharacterBody3D = arena._player
	var start := at + Vector3.LEFT * 4.0
	arena._world.block(at + Vector3(0.32, 0.65, 0), Vector3(1.2, 1.3, 1.6), Color.WHITE, true)
	for side in [-1.0, 1.0]:
		arena._world.block(at + Vector3(-2.0, 0.65, side * 0.758), Vector3(0.45, 1.3, 1.0), Color.WHITE, true)
	player.position = start
	await physics_frame
	await physics_frame
	var narrow := at + Vector3.LEFT * 0.75
	_check(arena._world.crowd_walls.contains(at) and arena._world.crowd_walls.clear_path(start, narrow), "thin clearance fixture passes the crowd's steering probe")
	_check(player.test_move(player.global_transform, narrow - start), "actual player body cannot pass the gap to the closest candidate")
	var safe: Vector3 = arena._reward_ground(at)
	_check(not player.test_move(player.global_transform, safe - start) and safe.distance_to(at) <= 3.0 and safe != start, "reward prefers a nearby candidate reachable with the real player body")
	_check(player.position == start, "checking loot accessibility never displaces the player")
	var elite: Node = arena._spawn(&"gargoyle", at)
	elite.elite = &"swift"
	elite.wave_chest = true
	arena._damage_enemy(elite, 10000)
	_check(arena._boss_treasures.size() == 1 and arena._boss_treasures[0].position.slide(Vector3.UP) == safe, "the fixed elite chest uses the reachable candidate")
	player.move_and_collide(safe - start)
	arena._tick_treasures()
	_check(arena._boss_treasures.is_empty(), "walking to the chosen point permits real collection")


func _test_reward_requires_standing_space(arena: Node) -> void:
	var at := Vector3(160, 0, 96)
	var player: CharacterBody3D = arena._player
	arena._world.block(at + Vector3(0.32, 0.65, 0), Vector3(1.2, 1.3, 1.6), Color.WHITE, true)
	for side in [-1.0, 1.0]:
		arena._world.block(at + Vector3(-0.75, 0.65, side * 0.758), Vector3(0.32, 1.3, 1.0), Color.WHITE, true)
	player.position = at + Vector3.LEFT * 40.0
	await physics_frame
	await physics_frame
	var narrow := at + Vector3.LEFT * 0.75
	var pose := player.global_transform
	pose.origin = narrow
	_check(not arena._world.crowd_walls.contains(narrow) and player.test_move(pose, Vector3.ZERO, null, player.safe_margin, true), "the nearest point appears clear without allowing the player to stand there")
	var safe: Vector3 = arena._reward_ground(at)
	pose.origin = safe
	_check(safe != narrow and safe.distance_to(at) <= 2.0 and not player.test_move(pose, Vector3.ZERO, null, player.safe_margin, true), "an offscreen reward stays near the kill but outside a slit that cannot hold the player")


func _test_reward_after_chunk_unload(arena: Node) -> void:
	var world := arena._world as Ruins
	var site := Vector3(352, 0, -320)
	world.follow(site)
	var key := Ruins.chunk_at(site)
	var at := Vector3.INF
	for view: Node3D in world._chunks[key].get_children():
		if view.has_meta("solid_size"):
			at = view.position.slide(Vector3.UP)
			break
	if not at.is_finite():
		_check(false, "procedural reward fixture has a solid obstacle")
		return
	var elite: Node = arena._spawn(&"gargoyle", at)
	arena._enemy_director.make_elite(arena, elite, &"swift")
	elite.wave_chest = true
	elite.hp = 1
	var meteor: Node = arena._add_meteor(at)
	arena._player.position = site + Vector3.RIGHT * 128.0
	world.follow(arena._player.position)
	arena._retire_distant_enemies()
	await physics_frame
	_check(not world._chunks.has(key) and not world.crowd_walls.contains(at) and elite in arena._enemies, "the real obstacle unloads while a fixed-wave elite and its locked meteor remain")
	var old_coins: int = arena._coin_drops.size()
	var old_xp: int = arena._orbs.size()
	meteor.advance(meteor.started_at + meteor._age + Meteor.WARNING_SECONDS)
	_check(arena._boss_treasures.size() == 1 and arena._coin_drops.size() == old_coins + 1 and arena._orbs.size() > old_xp, "the remote meteor defeats the elite and drops its fixed chest, coins and XP")
	_check(not world._chunks.has(key) and world._chunks.size() <= 9, "placing drops must not reload the remote chunk")
	if arena._boss_treasures.is_empty():
		return
	var chest: Node3D = arena._boss_treasures[0]
	var coin: Node3D = arena._coin_drops.back()
	var safe := chest.position.slide(Vector3.UP)
	world.follow(site)
	await physics_frame
	await physics_frame
	_check(world.crowd_walls.contains(at) and safe.distance_to(at) <= 4.5 and not world.crowd_walls.contains(safe), "the chest remains outside the regenerated obstacle and near the kill")
	_check(coin.position.slide(Vector3.UP) == safe and arena._orbs.slice(old_xp).all(func(orb: Node3D) -> bool: return not world.crowd_walls.contains(orb.position)), "the regenerated obstacle does not bury any of the new coins or XP")
	var player: CharacterBody3D = arena._player
	player.position = safe + at.direction_to(safe) * 2.0
	var contact := player.move_and_collide(safe - player.position)
	_check(contact == null and player.position.is_equal_approx(safe), "the player can walk to the relocated chest after loading the chunk")
	arena._tick_treasures()
	arena._tick_coins()
	_check(arena._boss_treasures.is_empty() and not arena._coin_drops.has(coin), "returning to the streamed area allows actual collection")


func _capture(arena: Node, point: Vector3) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	arena._player.position = point + Vector3.LEFT * 1.2
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "relocated rewards preview saves")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
