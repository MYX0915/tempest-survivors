extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const Ruins = preload("res://game/ruins.gd")
const GargoyleLord = preload("res://game/gargoyle_lord.gd")
const EarthColossus = preload("res://game/bosses/earth_colossus.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const AcidRain = preload("res://game/hazards/acid_rain.gd")
const SpellFireZone = preload("res://game/spell_fire_zone.gd")
const RunBuild = preload("res://game/run_build.gd")
const Profile = preload("res://game/profile.gd")
const Soundscape = preload("res://game/soundscape.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	current_scene = arena
	await _ticks(4)
	arena.set_physics_process(false)
	arena._spawn_wait = 5000.0
	arena._goblin_at = 5000.0
	arena._enemy_director.spawning = false
	_clear_targets(arena)
	await _test_schedule(arena)
	_test_lightning(arena)
	_test_lightning_recovery(arena)
	await _test_revival_lightning_recovery()
	await _test_acid(arena)
	await _test_meteor_boss_cap()
	await _test_lord_interrupted_attack(false, false)
	await _test_lord_interrupted_attack(true, false)
	await _test_lord_interrupted_attack(false, true)
	await _test_lord_interrupted_attack(true, true)
	await _test_lord_dive_timeout()
	_test_lord_charge_launch()
	await _test_lord_dive_takeoff(0.0)
	await _test_lord_dive_takeoff(0.5 / 60.0)
	await _test_lord_dive_last_step(0.25, false)
	await _test_lord_dive_last_step(0.16, true)
	await _test_lord_dive_last_step(0.10, false, 0.0)
	await _test_boss(arena)
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: weather rotation, puddle chaining, player recovery, acid fractions, extinguishing, Boss introduction, armor, charge warning, wall stagger, loot and save.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_schedule(arena: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var weather := Storm.new()
	weather.guide_offset = Vector3.RIGHT * 5.0
	_check(weather.take_offset(180.0, 1.0, false) == Vector3.ZERO and weather.guide_offset.x == 5.0, "full acid rain does not spend a targeted guide")
	var previous := &""
	var streak := 0
	for index in range(160):
		streak = streak + 1 if weather.next_kind == previous else 1
		previous = weather.next_kind
		weather.roll_successor(rng)
		if streak > 2:
			_check(false, "no three natural hazards repeat consecutively")
			break
	arena._storm.next_kind = Storm.THUNDER
	arena._time = 178.01
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	arena._player.position = Vector3.ZERO
	arena._tick_storm(0.0)
	_check(arena._bolts_left == 10 and arena._strikes.is_empty(), "02:58 thunder heads-up precedes its first local marker")
	arena._update_hud()
	_check(arena._hud._thunder_outlook.visible and "首雷 2 秒" in arena._hud.warning.text, "first thunder forecast lights the horizon and shows the lead time")
	_check(Soundscape.CUES[&"thunder_warning"].get_length() > 1.50, "forecast has a dedicated distant thunder cue")
	await _preview_thunder()
	arena._time = 179.1
	arena._update_hud()
	_check(not arena._hud._thunder_outlook.visible and "首雷 1 秒" in arena._hud.warning.text, "cold flash expires before the countdown ends")
	for index in range(10):
		var scheduled: float = 179.24 + index * 1.5
		arena._time = scheduled
		arena._tick_storm(1.5)
		_check(arena._bolts_left == 9 - index, "thunder launches bolt %d at the expected cadence" % (index + 1))
		if index == 0:
			_check(arena._strikes[0].position.is_equal_approx(Vector3.RIGHT * 5.0), "guide shifts thunder point before the point locks")
		if index == 1:
			arena._update_hud()
			_check(not arena._hud._thunder_outlook.visible and not "首雷" in arena._hud.warning.text, "forecast ends and does not restart with subsequent bolts")
	arena._time = 198.0
	arena._tick_storm(5.26)
	_check(arena._bolts_left == 0 and arena._strikes.is_empty(), "thunder ends after exactly ten bolts")
	arena._player.hp = 100


func _preview_thunder() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(frame.save_png(args[2]) == OK, "thunder outlook preview saves")


func _test_lightning(arena: Node) -> void:
	var center := Vector3(3.8, 0, 2.6)
	arena._player.position = Vector3(3.8, 0, 3.46)
	arena._spawn(&"skeleton", Vector3(3.8, 0, 1.76))
	_check(arena._wall_between(arena._player.position, arena._enemies[0].position), "lightning fixture uses a real wall")
	var bolt: Lightning = arena._add_lightning(center)
	bolt.advance(bolt.started_at + 0.7)
	_check(arena._player.hp == 100 and arena._enemies.size() == 1, "warned lightning is not yet harmful")
	_check(bolt.get_child(0).no_depth_test, "the lightning flash itself ignores world depth")
	bolt.advance(bolt.started_at + bolt.LEAD)
	_check(arena._player.hp == 77 and arena._player.stun_time == 1.0 and arena._enemies.is_empty(), "lightning damages both sides and paralyzes the player")
	var wet: Vector3 = Ruins.PUDDLES[0]
	arena._player.position = wet + Vector3.RIGHT * 1.24
	arena._player.hp = 100
	arena._spawn(&"skeleton", wet - Vector3.RIGHT * 1.2)
	arena._spawn(&"skeleton", wet + Vector3.BACK * 2.4)
	arena._on_lightning(wet)
	_check(arena._player.hp == 86 and arena._enemies[0].hp == 5, "same puddle chains 15 damage beyond the direct bolt")
	_check(arena._enemies[1].hp == 20, "water chain does not affect dry ground")
	_clear_targets(arena)


func _test_lightning_recovery(arena: Node) -> void:
	var player: Node3D = arena._player
	var now: float = arena._time + 5.0
	var dry := Vector3(-20, 0, -20)
	player.position = dry
	player.hp = 100
	player.stun_time = 0.0
	arena._time = now
	var troll: Node = arena._spawn(&"troll", dry + Vector3.RIGHT * 0.6)
	arena._on_lightning(dry)
	_check(player.hp == 77 and player.stun_time == 1.0 and troll.hp == 275, "first lightning strike deals damage and paralyzes both targets")
	arena._time = now + 0.5
	player.advance(Vector3.ZERO, 0.0, 0.5)
	troll.advance(Vector3.ZERO, 0.0, 0.5)
	arena._on_lightning(dry)
	_check(player.hp == 54 and player.stun_time == 0.5, "immediate lightning still hurts but does not restart player paralysis")
	_check(troll.hp == 250 and troll.stun_time == 1.0, "enemies do not gain the player's recovery window")
	arena._time = now + 1.2
	player.advance(Vector3.ZERO, 0.0, 0.7)
	arena._on_lightning(dry)
	_check(player.hp == 31 and player.stun_time == 0.0, "a bolt during recovery cannot prevent movement but still deals full damage")
	player.advance(Vector3.RIGHT, arena.MAGE_SPEED, 1.0 / 60.0)
	_check(player.position.x > dry.x, "the player can move during the gap between stuns")
	arena._time = now + 1.46
	player.hp = 100
	var wet: Vector3 = Ruins.PUDDLES[0]
	player.position = wet
	arena._build.perks.append(RunBuild.WATER_NET)
	arena._on_lightning(wet)
	arena._build.perks.erase(RunBuild.WATER_NET)
	_check(player.hp == 77 and player.stun_time == 2.0, "after recovery a water-net strike still applies its full two-second stun")
	_check(is_equal_approx(arena._thunder_control_ready, arena._time + 2.45), "water-net stun receives its own full recovery window")
	player.stun_time = 0.0
	_clear_targets(arena)


func _test_revival_lightning_recovery() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://revive-thunder-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear_targets(arena)
	var player: Node3D = arena._player
	var dry := Vector3(-20, 0, -20)
	for offset in [0.25, 2.30, 2.70]:
		# Begin each case with a real two-second water-net stun.
		var started: float = arena._time + 5.0
		var wet: Vector3 = Ruins.PUDDLES[0]
		player.position = wet
		player.hp = 100
		arena._time = started
		arena._build.perks.append(RunBuild.WATER_NET)
		arena._on_lightning(wet)
		arena._build.perks.erase(RunBuild.WATER_NET)
		_check(player.stun_time == 2.0, "water-net paralysis starts each revival case")
		arena._time = started + offset
		player.advance(Vector3.ZERO, 0.0, offset)
		player.position = dry
		player.hp = 20
		arena._has_revival = true
		arena._revival_used = false
		arena._on_lightning(dry)
		_check(player.hp == 0 and not arena._resolve_downed_player() and player.hp == 50 and player.stun_time == 0.0, "a fatal bolt consumes the cross and clears paralysis")
		if offset < 2.0:
			arena._time = started + offset + 0.44
			arena._on_lightning(dry)
			_check(player.hp == 27 and player.stun_time == 0.0, "a hit just before the shortened recovery expires still deals damage without another stun")
		arena._time = started + (0.71 if offset < 2.0 else maxf(2.46, offset + 0.01))
		arena._on_lightning(dry)
		_check(player.stun_time == 1.0 and player.hp == (4 if offset < 2.0 else 27), "revival neither keeps cancelled paralysis nor extends an existing or expired recovery window (%s)" % offset)
	for suffix in ["", Profile.BACKUP_SUFFIX]:
		DirAccess.remove_absolute(arena.profile_path + suffix)
	arena.queue_free()
	await process_frame


func _test_acid(arena: Node) -> void:
	arena._time += 1.0 # Clear the prior lightning fixture's transient screen tint.
	arena._player.hp = 100
	arena._player.position = Vector3(-8, 0, 4)
	var local: AcidRain = arena._add_acid(Vector3.ZERO, true)
	arena._update_hud()
	_check(not arena._hud._acid_outlook.visible and local._ring.material_override.no_depth_test, "local acid warns with a visible ring but no purple tint outside")
	arena._player.position = Vector3.ZERO
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._hud._acid_outlook.visible and "2 秒" in arena._hud.warning.text and not arena._hud._rain.visible, "inside a local warning the purple tint appears without any rain")
	_check(Soundscape.CUES[&"acid_warning"].get_length() > 1.80, "acid has a dedicated warning rain sound")
	await _preview_acid()
	local.queue_free()
	arena._rains.erase(local)
	arena._player.position = Vector3(-4, 0, 4)
	var meteor: Node3D = arena._add_meteor(Vector3(1, 0, 0))
	meteor.advance(meteor.started_at + meteor._age + 3.01)
	var fire := SpellFireZone.new()
	fire.configure(8.0, 15, arena._time)
	arena.add_child(fire)
	arena._fire_zones.append(fire)
	arena._spawn(&"goblin", Vector3(-5, 0, 5))
	var rain: AcidRain = arena._add_acid(Vector3.ZERO, false)
	arena._time += 0.20
	arena._update_hud()
	_check(arena._hud._acid_outlook.visible and not arena._hud._rain.visible, "full acid warns even away from its origin")
	rain.advance(rain.started_at + rain._age + 1.99)
	_check(not rain.live and not arena._fire_zones.is_empty(), "acid warning does not extinguish ahead of time")
	rain.advance(rain.started_at + rain._age + 0.01)
	_check(rain.live and arena._fire_zones.is_empty() and meteor._extinguished, "acid onset extinguishes spell and meteor fire")
	rain.advance(rain.started_at + rain._age + 3.0)
	_check(arena._player.hp == 92 and arena._enemies[0].hp == 11, "three acid ticks carry fractional damage for both max-HP pools")
	arena._update_hud()
	_check(arena._hud._rain.visible and not arena._hud._acid_outlook.visible, "full acid rain replaces the forecast with active rain")
	var falling: Node3D = arena._add_meteor(Vector3(1, 0, 0))
	_check(not falling._extinguished, "rain cannot extinguish a fire zone that has not formed")
	rain.advance(rain.started_at + rain._age + 20.0)
	_check(rain.is_queued_for_deletion(), "acid rain ends after amplified duration")
	falling.advance(falling.started_at + falling._age + 3.01)
	_check(not falling._extinguished, "meteor that lands after rain can start its fire zone")
	_clear_targets(arena)


func _preview_acid() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4 or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(frame.save_png(args[3]) == OK, "acid forecast screenshot saves")


func _test_meteor_boss_cap() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://meteor-boss-cap-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await process_frame
	_clear_targets(arena)
	arena._spawn_boss(Vector3.ZERO)
	var lord: GargoyleLord = arena._boss
	var normal: Node = arena._spawn(&"skeleton", Vector3.RIGHT * 1.2)
	var elite: Node = arena._spawn(&"skeleton", Vector3.LEFT * 1.2)
	arena._enemy_director.make_elite(arena, elite, &"swift")
	var impact: Node = arena._add_meteor(Vector3.ZERO)
	impact.advance(impact.started_at + impact._age + 3.0)
	_check(lord.hp == 1800, "a real direct hit deals up to 200 to a vulnerable boss after resistance")
	_check(arena._player.hp == 73 and normal.hp == 0 and elite.hp == 14, "player, ordinary and elite damage are unchanged")
	arena._player.position = Vector3(6, 0, 0)
	var prior := lord.hp
	impact.advance(impact.started_at + impact._age + 1.0)
	_check(lord.hp == prior - 4, "lingering meteor fire still applies the usual boss resistance")
	lord.curse_time = 1.0
	prior = lord.hp
	var cursed_hit: Node = arena._add_meteor(Vector3.ZERO)
	cursed_hit.advance(cursed_hit.started_at + cursed_hit._age + 3.0)
	_check(lord.hp == prior - 200, "curse cannot exceed the direct-hit cap")
	lord.mode = GargoyleLord.STONE
	prior = lord.hp
	var blocked_hit: Node = arena._add_meteor(Vector3.ZERO)
	blocked_hit.advance(blocked_hit.started_at + blocked_hit._age + 3.0)
	_check(lord.hp == prior, "petrification still blocks the capped hit")
	_test_meteor_against_exposed_core(arena)
	arena.queue_free()
	await process_frame


func _test_meteor_against_exposed_core(arena: Node) -> void:
	var colossus := EarthColossus.new()
	var at := Vector3(12, 0, 0)
	colossus.setup(arena)
	arena._register_boss(colossus, at)
	arena._damage_enemy(colossus, 1400)
	var turn_hit: Node = arena._add_meteor(at)
	turn_hit.advance(turn_hit.started_at + turn_hit._age + 3.0)
	_check(colossus.phase == 2 and colossus.hp == 1500, "the impact cap still respects the Colossus phase gate")
	var before := colossus.hp
	var core_hit: Node = arena._add_meteor(at)
	core_hit.advance(core_hit.started_at + core_hit._age + 3.0)
	_check(colossus.hp == before - 200, "the exposed core cannot double a meteor impact above 200")
	colossus.curse_time = 1.0
	before = colossus.hp
	var cursed_hit: Node = arena._add_meteor(at)
	cursed_hit.advance(cursed_hit.started_at + cursed_hit._age + 3.0)
	_check(colossus.hp == before - 200, "curse and an exposed core together cannot exceed the impact cap")
	colossus.curse_time = 0.0
	before = colossus.hp
	cursed_hit.advance(cursed_hit.started_at + cursed_hit._age + 1.0)
	_check(colossus.hp == before - 8, "the exposed core still doubles ordinary meteor fire damage after boss resistance")
	before = colossus.hp
	arena._damage_enemy(colossus, 140, false, &"", RunBuild.ARCANE)
	_check(colossus.hp == before - 280, "the impact cap does not apply to ordinary spells hitting the core")


func _test_boss(arena: Node) -> void:
	var save_path := "user://boss-smoke-%d.cfg" % OS.get_process_id()
	arena._profile.load_from(save_path)
	arena._storm.next_impact = 9999.0
	arena._time = 479.9
	arena._tick_boss(0.0)
	_check(arena._boss == null, "Boss does not arrive early")
	arena._time = 480.0
	arena._tick_boss(0.0)
	var lord: GargoyleLord = arena._boss
	arena._update_hud()
	_check(lord.hp == 2000 and arena._boss_intro == 1.0 and arena._hud._boss_banner.visible, "08:00 Boss intro and HP bar")
	arena.set_physics_process(true)
	await _ticks(32)
	arena.set_physics_process(false)
	_check(arena._time > 480.13 and arena._time < 480.24, "intro slows the simulation for the first real second")
	_check_camera_intro(arena)
	await _preview_intro()
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._camera.size == 17.5 and not arena._hud._boss_intro_shade.visible, "base framing and clear screen return when the entrance ends")
	arena._player.hp = 100
	arena._player.acid_damage_remainder = 0
	arena._player.hurt_time = 0.0
	arena._player.position = Vector3.ZERO
	lord.position = Vector3(2.3, 0, 0)
	lord._clock = 3.99
	lord.tick(0.02, Vector3.ZERO)
	_check(lord.mode == GargoyleLord.DIVE_WARNING and is_instance_valid(lord._telegraph), "dive locks a visible point before dealing damage")
	lord.tick(1.16, Vector3.ZERO)
	for _i in range(12):
		lord.tick(1.0 / 60.0, Vector3.ZERO)
		if lord.mode == GargoyleLord.FLIGHT:
			break
	_check(lord.mode == GargoyleLord.FLIGHT and arena._player.hp == 70, "diving Gargoyle Lord deals 30 damage at the warned point")
	lord._clock = 6.99
	lord._next_dive = 999.0
	lord.tick(0.02, Vector3.ZERO)
	_check(arena._enemies.size() == 7, "Boss summons six gargoyles")
	for enemy: Node in arena._enemies.duplicate():
		if enemy != lord:
			arena._enemies.erase(enemy)
			enemy.queue_free()
	lord._clock = 9.99
	lord.tick(0.02, Vector3.ZERO)
	arena._damage_enemy(lord, 80)
	_check(lord.invulnerable() and lord.hp == 2000, "stone phase blocks damage")
	lord.tick(2.99, Vector3.ZERO)
	_check(lord.invulnerable(), "stone lasts three seconds")
	lord.tick(0.02, Vector3.ZERO)
	arena._damage_enemy(lord, 200, true)
	_check(not lord.invulnerable() and lord.hp == 1900, "Boss takes half hazard damage")
	arena._damage_enemy(lord, 900)
	arena._player.hp = 100
	arena._player.position = Vector3(3.8, 0, 4.2)
	lord.tick(0.01, arena._player.position)
	_check(lord.phase == 2 and lord.collision_mask == 1, "half HP transitions to ground phase")
	lord.tick(0.8, arena._player.position)
	var local_rain: AcidRain = arena._rains.back() if not arena._rains.is_empty() else null
	_check(local_rain != null and local_rain.radius == AcidRain.LOCAL_RADIUS, "Boss casts a localized acid rain independently of full-map rain")
	if local_rain != null:
		local_rain.advance(2.0)
	lord.position = Vector3(3.8, 0, 1.78)
	arena._boss_intro = 0.0
	arena._update_hud()
	await _preview(arena, lord)
	await _test_lord_charge(arena, lord)
	var death_site := lord.position
	arena._damage_enemy(lord, 2500)
	_check(arena._boss == null and arena._orbs.size() == 3 and arena._boss_treasures.size() == 1, "Boss defeat drops three large XP gems and one treasure")
	var reloaded := Profile.new()
	reloaded.load_from(save_path)
	_check(reloaded.stardust == 50 and &"roland" in reloaded.unlocked_characters, "50 Stardust and Roland are persisted")
	arena._player.position = death_site
	arena._tick_treasures()
	_check(arena._boss_treasures.is_empty() and (arena._build.passives.has(RunBuild.TOME) or arena._build.passives.has(RunBuild.HOLY_BADGE)), "treasure grants the Tome or Holy Badge")
	DirAccess.remove_absolute(save_path)


func _test_lord_charge(arena: Node, lord: GargoyleLord) -> void:
	var target: Vector3 = arena._player.position
	var origin := lord.position
	lord._next_charge = lord._clock
	lord.tick(0.01, target)
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var lane: Node2D = hud._lord_charge
	_check(lane.visible and lane.get_child_count() == 1 and lane.get_index() > hud._field_mask.get_index() and lane.get_index() < hud.player_silhouette.get_index(), "charge center line appears above fog and below the player")
	_check(hud._boss_hint.text.contains("绕墙"), "charge offer explains how to evade")
	var direction := lord._charge_direction
	lord.tick(0.40, target + Vector3.RIGHT * 4)
	_check(lord.mode == GargoyleLord.CHARGE_WARNING and lord.position == origin and lord._charge_direction == direction and arena._player.hp == 100, "player movement does not change the locked windup or cause early damage")
	var marker_origin := lord._charge_preview.global_position
	lord.position += Vector3.RIGHT
	_check(lord._charge_preview.global_position.is_equal_approx(marker_origin + Vector3.RIGHT), "the warning origin follows knockback while preserving aim")
	lord.position = origin
	var args := OS.get_cmdline_user_args()
	if args.size() > 4 and DisplayServer.get_name() != "headless":
		lord.sync_sprite_effects(false)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[4]) == OK, "gargoyle charge preview saves")
	lord.tick(0.51, target)
	arena._update_hud()
	_check(not lane.visible, "projection clears when the charge starts")
	for _i in range(10):
		lord.tick(1.0 / 60.0, target)
		if lord.mode == GargoyleLord.STAGGERED:
			break
	arena._update_hud()
	_check(lord.mode == GargoyleLord.STAGGERED and lord._until - lord._clock >= 2.98, "charge hits a real wall and staggers for three seconds")
	_check(hud._boss_hint.text.contains("眩晕"), "wall impact explains the opening to attack")
	var center := Vector3(96.0, 0, 96.0)
	var wall: MeshInstance3D = arena._world.block(center + Vector3.UP, Vector3(0.06, 2.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._player.position = center + Vector3.RIGHT * 0.30
	lord.position = center + Vector3.LEFT * 0.62
	lord.mode = GargoyleLord.CHARGING
	lord._charge_direction = Vector3.RIGHT
	lord._charge_hit = false
	lord._until = lord._clock + 1.0
	arena._player.hurt_time = 0.0
	var hp: int = arena._player.hp
	lord.tick(1.0 / 60.0, arena._player.position)
	_check(lord.mode == GargoyleLord.CHARGING and arena._player.hp == hp and not lord._charge_hit, "lord cannot land a proximity hit before the wall collision")
	for _i in range(5):
		lord.tick(1.0 / 60.0, arena._player.position)
	_check(lord.mode == GargoyleLord.STAGGERED and arena._player.hp == hp, "thin cover blocks the lord and prevents contact damage")
	arena._player.position = center + Vector3(-0.32, 0, 0.30)
	lord.position = center + Vector3.LEFT * 0.37
	lord.mode = GargoyleLord.CHARGING
	lord._charge_hit = false
	lord._until = lord._clock + 1.0
	lord.tick(1.0 / 60.0, arena._player.position)
	_check(lord.get_slide_collision_count() > 0 and lord.position.x < center.x, "the lord reaches the real wall in one step")
	_check(lord.mode == GargoyleLord.STAGGERED and lord._charge_hit and arena._player.hp == hp - 30, "the lord hits the exposed player before the wall and still staggers")
	arena._player.hp = hp
	arena._player.hurt_time = 0.0
	arena._player.position = center + Vector3(-0.31, 0, 1.19)
	lord.position = center + Vector3.LEFT * 0.34
	lord.mode = GargoyleLord.CHARGING
	lord._charge_hit = false
	lord._charge_direction = (Vector3.RIGHT + Vector3.BACK).normalized()
	lord._until = lord._clock + 1.0
	lord.tick(1.0 / 60.0, arena._player.position)
	_check(lord.mode == GargoyleLord.STAGGERED and lord.position.distance_to(arena._player.position) < lord.CHARGE_RADIUS,
		"the glancing charge ends close enough only after its lateral slide")
	_check(not lord._charge_hit and arena._player.hp == hp, "the path after striking the wall does not deal charge damage")
	arena._player.position = center + Vector3(0.30, 0, 3.0)
	lord.position = center + Vector3(-0.62, 0, 3.0)
	lord.mode = GargoyleLord.CHARGING
	lord._charge_hit = false
	lord._charge_direction = Vector3.RIGHT
	lord._until = lord._clock + 1.0
	lord.tick(1.0 / 60.0, arena._player.position)
	arena._player.hurt_time = 0.0
	lord.tick(1.0 / 60.0, arena._player.position)
	_check(lord._charge_hit and arena._player.hp == hp - 30 and arena._journal.last_hit == &"lord_charge", "an unobstructed lord charge hits once under its own name")
	lord.position = origin
	arena._player.position = target
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	await _test_lord_charge_deadline(arena, lord)


func _test_lord_charge_deadline(arena: Node, lord: GargoyleLord) -> void:
	var original := lord.position
	var target: Vector3 = arena._player.position
	var origin := Vector3(160, 0, 160)
	for i in range(3):
		var remaining := 0.0 if i == 0 else 0.004
		var hit := i == 2
		var hp: int = arena._player.hp
		arena._player.hurt_time = 0.0
		arena._player.position = origin + Vector3.RIGHT * (1.13 if hit else 1.18)
		lord.position = origin
		lord.mode = GargoyleLord.CHARGING
		lord._charge_hit = false
		lord._charge_direction = Vector3.RIGHT
		lord._until = lord._clock + remaining
		lord.tick(1.0 / 60.0, arena._player.position)
		_check(absf(lord.position.x - origin.x - remaining * lord.CHARGE_SPEED) < 0.001, "lord does not move beyond the charge window")
		_check(arena._player.hp == hp - (30 if hit else 0) and lord.mode == GargoyleLord.GROUND, "lord only hits inside the live charge window and exits the state")
	var wall: MeshInstance3D = arena._world.block(origin + Vector3(0.39, 1, 0), Vector3(0.06, 2.0, 2.0), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._player.position = origin + Vector3.RIGHT * 4.0
	for remaining in [0.004, 0.012]:
		lord.position = origin
		lord.mode = GargoyleLord.CHARGING
		lord._until = lord._clock + remaining
		lord.tick(1.0 / 60.0, arena._player.position)
		var expected := GargoyleLord.GROUND if remaining < 0.01 else GargoyleLord.STAGGERED
		_check(lord.mode == expected, "only an actual collision within the remaining charge time causes wall stagger")
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	lord.position = original
	arena._player.position = target


func _test_lord_interrupted_attack(grounded: bool, moving: bool) -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://lord-control-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	_clear_targets(arena)
	arena._spawn_boss(Vector3.RIGHT * 4.0)
	var lord: GargoyleLord = arena._boss
	lord._next_stone = INF
	if grounded:
		lord._enter_phase_two()
		lord._next_charge = lord._clock
		lord.tick(0.01, arena._player.position)
	else:
		lord.tick(4.01, arena._player.position)
	var warning: Node3D = lord._charge_preview if grounded else lord._telegraph
	_check(is_instance_valid(warning), "the lord has warned its attack before being paralyzed")
	if moving:
		lord.tick((lord.CHARGE_WINDUP if grounded else 1.15) + 0.01, arena._player.position)
		lord.tick(1.0 / 60.0, arena._player.position)
		_check(lord.mode == (GargoyleLord.CHARGING if grounded else GargoyleLord.DIVING), "the lord is already moving when the strike lands")
	var bolt: Lightning = arena._add_lightning(lord.position)
	bolt.advance(bolt.started_at + bolt.LEAD)
	_check(lord.stun_time == 1.0, "a real strike paralyzes the lord in either phase")
	lord.tick(0.01, arena._player.position)
	arena._update_hud()
	_check(lord.mode == (GargoyleLord.GROUND if grounded else GargoyleLord.FLIGHT) and warning.is_queued_for_deletion() and not warning.visible, "paralysis interrupts the attack and removes its warning")
	_check(not arena._hud._lord_charge.visible and lord.dive_warning() == null and arena._player.hp == 100, "an interrupted attack has no residual HUD warning or damage")
	lord.tick(1.0, arena._player.position)
	var new_target := Vector3.BACK * 2.0
	var retry_at := lord._next_charge if grounded else lord._next_dive
	lord.tick(maxf(0.0, retry_at - lord._clock) + 0.01, new_target)
	if grounded:
		_check(lord.mode == GargoyleLord.CHARGE_WARNING and lord._charge_direction.is_equal_approx(lord.position.direction_to(new_target)) and is_equal_approx(lord._until - lord._clock, lord.CHARGE_WINDUP), "a fresh charge locks the new heading and gives a full warning")
	else:
		_check(lord.mode == GargoyleLord.DIVE_WARNING and lord._aim == new_target and is_equal_approx(lord._until - lord._clock, 1.15), "a fresh dive locks the new position and gives a full warning")
	arena.queue_free()
	await process_frame


func _test_lord_dive_timeout() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://lord-timeout-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._spawn_boss(Vector3.RIGHT * 40.0)
	var lord: GargoyleLord = arena._boss
	lord.tick(4.01, arena._player.position)
	lord.tick(1.16, arena._player.position)
	for i in range(70):
		lord.tick(1.0 / 60.0, arena._player.position)
		if lord.mode == GargoyleLord.FLIGHT:
			break
	_check(lord.mode == GargoyleLord.FLIGHT and lord.dive_warning() == null and lord.position.distance_to(arena._player.position) > 10.0 and arena._player.hp == 100, "the lord deals no dive damage if it times out before reaching the warning")
	arena.queue_free()
	await process_frame


func _test_lord_charge_launch() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://lord-charge-launch-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	var target: Vector3 = arena._player.position
	var origin := target + Vector3.RIGHT * 4.0
	arena._spawn_boss(origin)
	var lord: GargoyleLord = arena._boss
	lord._enter_phase_two()
	const STEP := 1.0 / 60.0
	for after_warning in [0.0, STEP * 0.5]:
		lord.position = origin
		lord.mode = GargoyleLord.GROUND
		lord._next_charge = lord._clock
		lord._next_acid = INF
		lord.tick(STEP, target)
		var release := lord._until
		lord._clock = release - STEP + after_warning
		lord.tick(STEP, target)
		_check(lord.mode == GargoyleLord.CHARGING and lord._charge_preview == null, "the lord clears its lane at release")
		_check(lord.position.is_equal_approx(origin + Vector3.LEFT * lord.CHARGE_SPEED * after_warning),
			"the lord only moves during the released part of the first charge step")
		_check(is_equal_approx(lord._until, release + lord.CHARGE_SECONDS), "the lord anchors the charge deadline to its windup")
	arena.queue_free()


func _test_lord_dive_takeoff(after_warning: float) -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://lord-takeoff-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	var target: Vector3 = arena._player.position
	var origin := target + Vector3.RIGHT * 4.0
	arena._spawn_boss(origin)
	var lord: GargoyleLord = arena._boss
	const STEP := 1.0 / 60.0
	lord.tick(4.0, target)
	var takeoff := lord._until
	lord._clock = takeoff - STEP + after_warning
	lord.tick(STEP, target)
	_check(lord.mode == GargoyleLord.DIVING and lord.dive_warning() != null and arena._player.hp == 100,
		"the lord keeps its locked warning as the flight begins")
	_check(lord.position.is_equal_approx(origin + Vector3.LEFT * (16.0 * after_warning)),
		"the lord travels only the portion of the first step after warning")
	_check(is_equal_approx(lord._until, takeoff + 1.1), "the warning deadline anchors the full dive window")
	arena.queue_free()
	await process_frame


func _test_lord_dive_last_step(distance: float, lands: bool, remaining := 0.004) -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://lord-last-step-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._spawn_boss(Vector3.RIGHT * 40.0)
	var lord: GargoyleLord = arena._boss
	var target: Vector3 = arena._player.position
	lord.tick(4.01, target)
	lord.tick(1.16, target)
	_check(lord.mode == GargoyleLord.DIVING, "a real wind-up reaches the diving state")
	await physics_frame
	lord._clock = lord._until - remaining
	lord.position = target + Vector3.RIGHT * distance
	var before := lord.position
	lord.tick(1.0 / 60.0, target)
	_check(lord.position.distance_to(before) <= remaining * 16.0 + 0.001, "the lord travels only the remaining dive time")
	_check(lord.mode == GargoyleLord.FLIGHT and lord.dive_warning() == null and arena._player.hp == (70 if lands else 100),
		"the final step hits only if the lord reaches the warning within the remaining time")
	arena.queue_free()
	await process_frame


func _check_camera_intro(arena: Node) -> void:
	var camera: Camera3D = arena._camera
	var feather := camera.global_position - camera.global_basis.z * 15.0 + camera.global_basis.x * 16.5
	_check(is_equal_approx(camera.size, 21.0) and camera.is_position_in_frustum(feather), "boss entrance widens the rendered frustum")
	_check(not arena._camera.is_in_combat_view(feather), "boss entrance does not widen skills that target the combat screen")
	var view: Vector3 = camera.global_basis.transposed() * camera.global_position / arena._camera.world_units_per_pixel()
	_check(is_equal_approx(view.x, roundf(view.x)) and is_equal_approx(view.y, roundf(view.y)), "cinematic camera continues to snap to its pixel grid")
	var shade: ColorRect = arena._hud._boss_intro_shade
	var material := shade.material as ShaderMaterial
	_check(shade.visible and material.get_shader_parameter(&"strength") == 1.0 and shade.get_index() < arena._hud._ice_warning.get_index(), "letterbox runs behind danger overlays")


func _preview_intro() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(frame.save_png(args[1]) == OK, "boss entrance preview saves")


func _clear_targets(arena: Node) -> void:
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	for orb: Node in arena._orbs:
		orb.queue_free()
	arena._orbs.clear()
	for event: Node in arena._meteors + arena._strikes + arena._rains:
		event.queue_free()
	arena._meteors.clear()
	arena._strikes.clear()
	arena._rains.clear()
	arena._bolts_left = 0


func _preview(arena: Node, lord: GargoyleLord) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	var previous := lord.position
	lord.position = Vector3(6.3, 0, 3.4)
	arena._update_camera(1.0)
	await create_timer(0.24).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "boss screenshot saves")
	lord.position = previous
	await physics_frame


func _ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
