extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")
const Build = preload("res://game/run_build.gd")
const Wrath = preload("res://game/wild_wrath.gd")
const Forecast = preload("res://game/storm_foresight.gd")
const Ruins = preload("res://game/ruins.gd")
const SpellFireZone = preload("res://game/spell_fire_zone.gd")
const BossFire = preload("res://game/bosses/fire_patch.gd")
const PoisonBottle = preload("res://game/bosses/poison_bottle.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _standard()
	await _freeze_deadline_blocks_wrath()
	await _freeze_deadline_blocks_echo()
	await _rage_strike_cover(false)
	await _rage_strike_cover(true)
	await _split_avoids_obstacles()
	await _final_hit_bounty(false)
	await _final_hit_bounty(true)
	await _final_gold_without_victory()
	await _abyss_final_gold_drop()
	await _abyss_victory_bounty("threshold", 5000, 0, 3000)
	await _abyss_victory_bounty("retry", 5000, 3, 3900)
	await _abyss_victory_bounty("below-threshold", 4999, 3, 0)
	await _abyss_victory_bounty("early-death", 5000, 3, 0)
	await _abyss_victory_bounty("no-final-kill", 5000, 3, 0)
	await _abyss_victory_bounty("wealth-below", 5000, 0, 3000, 1399, 4999)
	await _abyss_victory_bounty("wealth-exact", 5000, 0, 3000, 1400, 5000)
	for abyss in [false, true]:
		await _timed_finish_survival(abyss, false)
		await _timed_finish_survival(abyss, true)
	for finisher in ["fire", "lightning"]:
		await _boss_finish_survival(finisher, false)
		await _boss_finish_survival(finisher, true)
	await _rage_thunder_overlap()
	await _meteor_phase_limit()
	await _barrage_dodge()
	await _warning_visibility()
	await _reflection_feedback()
	await _reflection_settlement_stops_weather(false)
	await _reflection_settlement_stops_weather(true)
	await _reflection_settlement_stops_weather(false, true)
	for finisher in ["impact_reflect", "impact_direct", "burn_reflect"]:
		await _meteor_stops_after_settlement(false, finisher)
		await _meteor_stops_after_settlement(true, finisher)
	await _tornado_settlement_stops_captures(false)
	await _tornado_settlement_stops_captures(true)
	await _last_pull_reflection_settlement(true)
	await _last_pull_reflection_settlement(false)
	for abyss in [false, true]:
		await _fire_trail_settlement(abyss, false)
		await _fire_trail_settlement(abyss, true)
	await _tornado_escape_reflection_settlement()
	await _settlement_clears_boss_ground_effects(false)
	await _settlement_clears_boss_ground_effects(true)
	await _settlement_clears_live_boss_warnings(false)
	await _settlement_clears_live_boss_warnings(true)
	await _lightning_reflection_settlement(false)
	await _lightning_reflection_settlement(true)
	await _lightning_direct_settlement()
	await _judgment_clears_lightning(false)
	await _judgment_clears_lightning(true)
	await _acid_settlement(false, false)
	await _acid_settlement(false, true)
	await _acid_settlement(true, false)
	await _acid_settlement(true, true)
	await _combo_cloud_settlement(false)
	await _combo_cloud_settlement(true)
	await _resonance_settlement_stops_second_jump(false)
	await _resonance_settlement_stops_second_jump(true)
	await _lava_reflection_stops_casting(false)
	await _lava_reflection_stops_casting(true)
	await _spell_settlement_stops_pending_work(false)
	await _spell_settlement_stops_pending_work(true)
	await _holy_field_settlement(false)
	await _holy_field_settlement(true)
	await _shatter_settlement()
	await _fireball_indirect_impact_settles(false)
	await _fireball_indirect_impact_settles(true)
	await _last_fire_tick_settles()
	await _chain_settlement_stops_jumps()
	await _timed_meshes_settlement(false)
	await _timed_meshes_settlement(true)
	await _projectile_reservations()
	await _echo_waits_for_projectile_slots()
	await _auto_aim()
	await _in_flight_objective_lock()
	await _homing_ignores_petrified_gargoyles(false)
	await _homing_ignores_petrified_gargoyles(true)
	await _abyss()
	await _abyss(false)
	await _abyss_without_final_kill()
	await _final_trade(false)
	await _final_trade(true)
	await _final_trade(true, "close")
	await _final_trade(true, "menu")
	await _rush_result(false)
	await _rush_result(true)
	await _rush_frost_unlock(Biomes.FROST, true, false)
	await _rush_frost_unlock(Biomes.FROST, true, true)
	await _rush_frost_unlock(Biomes.FROST, false, false)
	await _rush_frost_unlock(Biomes.WOODS, true, false)
	await _simultaneous()
	await _shared_arrival()
	await _last_newcomer_defeated()
	for message in _failures:
		printerr("FAIL: ", message)
	if _failures.is_empty():
		print("PASS: final boss stages and warnings, volley reservations, aiming, reflection, same-frame player death, cross revival, and durable settlement rewards.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _freeze_deadline_blocks_wrath() -> void:
	var arena := _fixture("wrath-freeze-deadline", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.position = arena._player.position + Vector3.RIGHT * 3.0
	arena._update_camera(1.0)
	_check(arena._elemental._freeze_screen(arena) and boss.frozen_until > arena._time, "Absolute Zero freezes Wrath")
	# The cast step consumes control time; a later entrance mixes slow and normal steps.
	const STEP := 1.0 / 60.0
	boss.advance(Vector3.ZERO, 0.0, STEP)
	for i in range(152):
		var step := STEP * 0.34 if i < 50 else STEP
		arena._time += step
		boss.advance(Vector3.ZERO, 0.0, step)
	arena._time += STEP
	_check(boss.stun_time == 0.0 and arena._time < boss.frozen_until, "mixed fixed steps can exhaust stun before absolute freeze")
	boss._cast_at = arena._time
	boss._storm_at = arena._time
	var origin := boss.position
	boss.tick(1.0 / 60.0, arena._player.position)
	_check(boss.position == origin and boss._barrage == null and boss._storm_at == arena._time,
		"Wrath cannot begin a new attack or move early when the freeze deadline is still in the future")
	arena._time = boss.frozen_until
	boss.tick(0.0, arena._player.position)
	_check(is_instance_valid(boss._barrage) and boss._storm_at > arena._time, "Wrath starts due attacks after thaw")
	await _cleanup(arena)


func _freeze_deadline_blocks_echo() -> void:
	var arena := _fixture("echo-freeze-deadline", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.position = arena._player.position + Vector3.RIGHT * 3.0
	arena._damage_enemy(boss, 3000)
	var echo := boss.exposed_element()
	echo.position = arena._player.position + Vector3.RIGHT * 3.0
	for element in boss._elements:
		element.next_shot = INF
	arena._update_camera(1.0)
	_check(arena._elemental._freeze_screen(arena) and echo.frozen_until > arena._time, "Absolute Zero freezes the exposed echo")
	echo.advance(Vector3.ZERO, 0.0, 2.0)
	arena._time = echo.frozen_until - 0.01
	echo.next_shot = arena._time
	var origin := echo.position
	boss._update_elements(1.0 / 60.0, arena._player.position)
	_check(arena._enemy_director._bolts.is_empty() and echo.position == origin and echo.next_shot == arena._time,
		"the exposed echo cannot advance or fire before the freeze deadline")
	arena._time = echo.frozen_until
	boss._update_elements(0.0, arena._player.position)
	_check(arena._enemy_director._bolts.size() == 1, "the exposed echo fires the due projectile after thaw")
	await _cleanup(arena)


func _standard() -> void:
	var arena := _fixture("standard", false, Biomes.WASTES)
	arena._time = 1199.99
	arena._tick_boss(0.0)
	_check(arena._final_boss == null, "not before twenty minutes")
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	if not _check(is_instance_valid(boss), "final boss spawns on Wastes at 20:00"):
		await _cleanup(arena)
		return
	_check(boss.hp == 10000 and arena._boss_intro == 1.0, "final entrance and health")
	arena._time = 1202.0
	arena._tick_boss(0.0)
	_check(arena._has_disaster(boss._pair[0]) and arena._has_disaster(boss._pair[1]), "stage one activates its two disasters")
	await _test_barrage(arena, boss)
	arena._damage_enemy(boss, 100, true, Storm.THUNDER)
	_check(boss.hp == 9950, "boss takes half damage from weather")
	arena._damage_enemy(boss, 100000)
	_check(boss.phase == 2 and boss.hp == 7000, "damage cannot skip the second stage")
	_check(boss._elements.size() == 4 and boss.invulnerable(), "four elements shield the body")
	_check(boss._barrage == null, "entering the shielded phase cancels an unfinished volley")
	if boss._elements.size() != 4:
		await _cleanup(arena)
		return
	for echo in boss._elements:
		_check(echo.hp == 800, "every element has 800 HP")
	var wrong: Node = boss._elements[boss._order[1]]
	arena._damage_enemy(wrong, 800)
	arena._damage_enemy(boss, 1000)
	_check(wrong.hp == 800 and boss.hp == 7000, "out-of-order element and shielded body take no damage")
	await _preview(arena, boss)
	_defeat_elements(arena, boss)
	_check(not boss.invulnerable(), "ordered defeat drops the shield")
	arena._damage_enemy(boss, 100000)
	_check(boss.phase == 3 and boss.hp == 4000, "damage cannot skip the third stage")
	arena._tick_boss(0.0)
	for kind in [Storm.METEOR, Storm.THUNDER, Storm.TORNADO, Storm.QUAKE]:
		_check(arena._has_disaster(kind), "rage activates %s" % kind)
	_check(arena._wrath_density() == 3, "rage density triples")
	_test_rage_strike(arena, boss)
	boss.curse_time = 1.0
	arena._hit_player_with_disaster(20)
	_check(arena._player.hp == 82 and boss.hp == 3500, "actual player disaster damage reflects exactly 5% of the boss's maximum HP")
	arena._damage_enemy(boss, 100000)
	var reloaded := Profile.new()
	reloaded.load_from(arena.profile_path)
	_check(arena._run_finished and arena._hud._result_title.text.contains("通关"), "standard ends as soon as the final boss falls")
	_check(reloaded.stardust == 550 and reloaded.true_ending and reloaded.gareth_armor, "standard writes 550 dust and both unlock flags")
	arena._finish_run()
	reloaded.load_from(arena.profile_path)
	_check(reloaded.stardust == 550, "settlement cannot credit a second time")
	await _cleanup(arena)


func _rage_thunder_overlap() -> void:
	var arena := _fixture("rage-thunder", false, Biomes.KING)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._companion_started = true
	arena._rage_opened = true
	arena._time = 1204.0
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.next_impact = 1206.0
	arena._storm.guide_offset = Vector3.RIGHT * 5
	var plan := Forecast.new()
	plan.kind = Storm.THUNDER
	plan.impact_at = 1206.0
	plan.anchor = Vector3(-60, 0, -60)
	arena.add_child(plan)
	arena._foresight = plan
	arena._start_scheduled_disaster()
	var next_time: float = arena._storm.next_impact
	arena._time = 1204.25
	arena._start_altar_disaster(Storm.THUNDER)
	arena._time = 1204.5
	arena._damage_enemy(boss, 100000)
	boss.tick(0.0, arena._player.position)
	_check(boss.phase == 3 and arena._storm.next_impact == next_time, "triggering rage does not alter the next natural weather event")
	_check(arena._bolts_left == 10 and is_equal_approx(arena._pending_thunder_outlook().x, 1.5), "the natural thunder still owns the earliest countdown and original bolt count")
	arena._player.position = Vector3(96, 0, 96)
	arena._time = 1205.25
	arena._tick_storm(0.0)
	_check(arena._strikes.size() == 1 and arena._strikes[0].position == Vector3(-55, 0, -60), "the guided first bolt appears on its original frame and coordinate")
	_check(is_equal_approx(arena._next_bolt_at, 1206.74), "an existing normal volley keeps its 1.5-second spacing after rage begins")
	var launched := 1
	for step in range(1, 73):
		arena._time = 1205.25 + step * 0.25
		arena._player.position = Vector3(96.0 + 20.0 * (step % 5), 0, 96)
		arena._tick_storm(0.0)
		launched += arena._strikes.filter(func(bolt: Node) -> bool: return bolt.started_at == arena._time).size()
		match step:
			1: _check(arena._strikes.size() == 2, "the altar's first warning still lands between the natural and rage warnings")
			4: _check(arena._strikes.size() == 4, "only the rage volley starts its second warning after half a second")
			7: _check(arena._strikes.size() == 7, "the natural and altar volleys both keep one and a half seconds between warnings")
	_check(launched == 50 and arena._bolts_left == 0, "natural and altar each emit ten markers and rage emits thirty")
	await _cleanup(arena)


func _test_barrage(arena: Node, boss: Wrath) -> void:
	_check(is_instance_valid(boss._barrage) and boss._barrage.get_child_count() == 3, "stage one warns along three lanes")
	_check(arena._enemy_director._bolts.is_empty() and arena._player.hp == 100, "the tell itself does no damage")
	if boss._barrage == null:
		return
	var lane: MeshInstance3D = boss._barrage.get_child(0)
	_check(lane.material_override.no_depth_test, "lane indicator stays readable above terrain")
	var aim := boss._barrage_heading
	var origin := boss._barrage_origin
	var target: Vector3 = arena._player.position + Vector3.RIGHT * 3.0
	arena._time = boss._cast_at - 0.01
	boss.tick(0.0, target)
	_check(arena._enemy_director._bolts.is_empty() and boss._barrage_heading == aim, "the full reaction window stays locked even if the player moves")
	arena._time = boss._cast_at
	boss.tick(0.0, target)
	var bolts: Array = arena._enemy_director._bolts
	_check(boss._barrage == null and bolts.size() == 3, "expiry removes the warning and fires three shots")
	if bolts.size() == 3:
		_check(bolts[1].damage == 50 and bolts[1].direction.is_equal_approx(aim) and bolts[1].view.position.is_equal_approx(origin + Vector3.UP * 0.60), "the center shot matches the warned direction, origin and damage")
	arena._time = boss._cast_at
	boss.position = Vector3(4.0, 0, -1.2)
	boss.tick(0.0, arena._player.position)
	await _preview_barrage(arena)
	_check(boss._barrage != null, "the next volley starts with its own warning")


func _barrage_dodge() -> void:
	var arena := _fixture("barrage", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.position = Vector3(100, 0, 100)
	var bait := boss.position + Vector3.LEFT * 3.0
	for dodge in [true, false]:
		arena._player.position = bait
		boss._begin_barrage(bait)
		if dodge:
			arena._player.position += Vector3.BACK * 2.0
		arena._time += Wrath.BARRAGE_WINDUP
		boss._tick_barrage(arena._player.position)
		arena._enemy_director.advance_attacks(arena, 1.0)
		_check(arena._player.hp == (100 if dodge else 50), "crossing out of the marked fan avoids live projectiles; staying in the lane takes damage")
		if not dodge:
			_check(arena._journal.last_hit == &"wrath_barrage", "the element volley retains its named attack")
	await _cleanup(arena)


func _test_rage_strike(arena: Node, boss: Wrath) -> void:
	var now: float = arena._time
	var origin := boss.position
	arena._player.position = origin + Vector3.RIGHT * 0.8
	boss.cooldown = 0.0
	boss.tick(0.0, arena._player.position)
	_check(is_instance_valid(boss._rage_strike) and arena._player.hp == 100, "rage melee telegraphs instead of dealing instant touch damage")
	arena._time = now + 0.64
	boss.tick(0.0, arena._player.position)
	_check(arena._player.hp == 100, "melee does not damage before the advertised window")
	arena._time = now + 0.65
	arena._player.position = origin + Vector3.RIGHT * 2.0
	boss.tick(0.0, arena._player.position)
	_check(arena._player.hp == 100 and boss._rage_strike == null, "leaving the fixed ring avoids damage")
	boss.cooldown = 0.0
	arena._player.position = origin + Vector3.RIGHT * 0.8
	boss.tick(0.0, arena._player.position)
	arena._time += 0.65
	boss.tick(0.0, arena._player.position)
	_check(arena._player.hp == 50 and arena._journal.last_hit == &"wrath_strike", "the marked hit area takes the original melee damage under its own name")
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	arena._time = now


func _rage_strike_cover(indexed: bool) -> void:
	var arena := _fixture("strike-cover-%s" % indexed, false, Biomes.WOODS)
	var origin := Vector3(160.0, 0.0, 160.0)
	var boss := _rage_boss(arena)
	boss.position = origin
	boss._storm_at = INF
	boss._cast_at = INF
	arena._player.position = origin + Vector3.RIGHT * 0.75
	arena._world.block(origin + Vector3(0.38, 0.5, 0.0), Vector3(0.08, 1.0, 1.8), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._crowd_static_rays = indexed
	_check(arena._wall_between(origin, arena._player.position), "the fixture sees the thin wall")
	boss.tick(0.0, arena._player.position)
	_check(is_instance_valid(boss._rage_strike) and boss._rage_strike_center == origin, "the strike telegraphs its original center")
	boss.position = origin + Vector3.RIGHT
	arena._time = boss._rage_strike_at
	boss.tick(0.0, arena._player.position)
	_check(arena._player.hp == 100 and boss._rage_strike == null, "the wall blocks the strike from its locked origin (indexed=%s)" % indexed)
	arena._on_lightning(origin)
	_check(arena._player.hp < 100 and arena._journal.last_hit == Storm.THUNDER, "wall cover does not block natural lightning (indexed=%s)" % indexed)
	await _cleanup(arena)


func _warning_visibility() -> void:
	var arena := _fixture("warnings", false, Biomes.FROST)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	var hud: CanvasLayer = arena._hud
	arena._player.position = Vector3(-2, 0, 2)
	boss.position = Vector3(4, 0, -1.2)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time += 3.1
	arena._regional_weather.advance(arena)
	boss._begin_barrage(arena._player.position)
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	_check(hud._field_mask.visible and hud._wrath_lanes.visible and hud._wrath_lanes.get_child_count() == 3, "three lines remain visible in live blizzard")
	_check(hud._wrath_lanes.get_index() > hud._field_mask.get_index() and hud._wrath_ring.get_index() > hud._field_mask.get_index(), "final boss cues draw over dense fog")
	_check(hud.player_silhouette.get_index() > hud._wrath_ring.get_index() and hud.player_silhouette.get_index() > hud._wrath_lanes.get_index(), "the player remains in front of final boss cues")
	var stripe := boss._barrage.get_child(1) as Node3D
	var end: Vector3 = boss._barrage.global_position + 2.0 * (stripe.global_position - boss._barrage.global_position)
	var center_line := hud._wrath_lanes.get_child(1) as Line2D
	_check(center_line.points[1] == arena._camera.unproject_position(end).round() and hud._boss_hint.text.contains("横移"), "projected centerline follows the real attack and explains how to dodge")
	await _preview_barrage(arena)
	var snow: Node3D = arena._active_bosses[0]
	snow.position = Vector3(-6, 0, -3)
	snow._tick_fan(arena._player.position)
	arena._update_hud()
	_check(hud._ice_fan.visible and hud._ice_fan.get_child_count() == 5 and hud._wrath_lanes.visible, "the two simultaneous bosses keep separate projectile warning groups")
	await _save_warning(5)
	snow._clear_fan()
	arena._damage_enemy(boss, 3000)
	arena._update_hud()
	var active := boss.exposed_element()
	_check(not hud._wrath_lanes.visible and hud._wrath_ring.visible and active.vulnerable, "phase change swaps barrage for the current elemental target")
	_check(hud._wrath_ring.position == arena._camera.unproject_position(boss._focus.global_position).round(), "focus marker follows the vulnerable element ring")
	await _save_warning(2)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 3000)
	arena._player.position = boss.position + Vector3.LEFT * 0.6
	boss._tick_rage_strike(arena._player.position)
	arena._update_camera(1.0)
	arena._update_hud()
	_check(hud._wrath_ring.visible and hud._boss_hint.text.contains("离开警示圈"), "rage strike replaces the focus with a dodge cue")
	await _save_warning(3)
	arena._time += Wrath.RAGE_STRIKE_WINDUP
	boss._tick_rage_strike(arena._player.position)
	arena._update_hud()
	_check(not hud._wrath_ring.visible and hud._boss_hint.text.contains("反击"), "strike resolution clears the ring and restores the disaster counter hint")
	await _test_lightning_warnings(arena)
	arena._finish_run()
	_check(not hud._wrath_lanes.visible and not hud._wrath_ring.visible and not hud._boss_title.visible, "result hides all final boss cues")
	await _cleanup(arena)


func _reflection_feedback() -> void:
	var arena := _fixture("reflection", false, Biomes.FROST)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._player.position = Vector3(-2, 0, 2)
	boss.position = Vector3(3, 0, 0)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time += 3.1
	arena._regional_weather.advance(arena)
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._apply_disaster_damage(1, Storm.THUNDER)
	_check(boss.hp == 10000, "the first phase does not reflect storm damage")
	arena._damage_enemy(boss, 3000)
	arena._apply_disaster_damage(1, Storm.THUNDER)
	_check(boss.phase == 2 and boss.hp == 7000, "the shielded phase does not reflect storm damage")
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 3000)
	var hud: CanvasLayer = arena._hud
	var counter := hud.get_node_or_null("FinalReflection") as Node2D
	_check(counter != null, "final boss has a dedicated reflection layer")
	if counter == null:
		await _cleanup(arena)
		return
	_check(counter.get_child_count() == 0, "prior storm damage did not create a false reflection")
	arena._player.hurt_time = 0.0
	arena._hurt_player(5, boss)
	_check(boss.hp == 4000 and counter.get_child_count() == 0, "ordinary boss damage does not reflect")
	arena._on_lightning(arena._player.position)
	arena._update_hud()
	_check(boss.hp == 3500 and hud._boss_hint.text.contains("500"), "real thunder damage shows the actual reflected HP loss")
	_check(hud._field_mask.visible and counter.visible and counter.get_index() > hud._field_mask.get_index() and counter.get_index() < hud._wrath_lanes.get_index(), "gold reflection is visible above the storm, beneath attack tells")
	if _check(counter.get_child_count() == 1, "a single hazard hit emits exactly one reflection"):
		var line: Line2D = counter.get_child(0)
		_check(line.points.size() == 5 and line.default_color.r > line.default_color.b, "reflection draws a distinct gold connection")
		await _capture_reflection(counter)
	boss._begin_barrage(arena._player.position)
	arena._update_hud()
	_check(counter.visible and hud._boss_hint.text.contains("横移"), "incoming volley advice overrides the numeric reflection hint")
	boss._clear_barrage()
	arena._time += 0.4
	arena._update_hud()
	_check(not counter.visible and hud._boss_hint.text.contains("500"), "the arc fades before the numeric hint so the number stays readable")
	arena._time += 0.6
	arena._player.hp = 1
	arena._apply_disaster_damage(20, Storm.THUNDER)
	arena._update_hud()
	_check(arena._player.hp == 0 and boss.hp == 3500 and not counter.visible and not hud._boss_hint.text.contains("500"), "expired feedback clears; lethal player damage creates no new reflection")
	await _cleanup(arena)


func _capture_reflection(counter: Node2D) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= 6 or DisplayServer.get_name() == "headless":
		return
	await _save_warning(6)
	var visible_frame := root.get_texture().get_image()
	counter.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var hidden_frame := root.get_texture().get_image()
	counter.show()
	var changed := 0
	for y in range(visible_frame.get_height() / 4, visible_frame.get_height() * 3 / 4, 4):
		for x in range(visible_frame.get_width() / 4, visible_frame.get_width() * 3 / 4, 4):
			if not visible_frame.get_pixel(x, y).is_equal_approx(hidden_frame.get_pixel(x, y)):
				changed += 1
	_check(changed >= 40 and changed < 1000, "reflection visibly changes a narrow area in the actual frame (%d pixels)" % changed)


func _test_lightning_warnings(arena: Node) -> void:
	var hud: CanvasLayer = arena._hud
	var one: Node3D = arena._add_lightning(arena._player.position + Vector3.LEFT * 2.2)
	var two: Node3D = arena._add_lightning(arena._player.position + Vector3.BACK * 2.6)
	arena._update_hud()
	var layer: Node2D = hud._lightning_warnings
	_check(layer.visible and layer.get_index() > hud._field_mask.get_index() and layer.get_index() < hud.player_silhouette.get_index(), "lightning previews stay in front of the storm and behind the player")
	if not _check(layer.get_child_count() == 2, "two pending strikes show distinct previews"):
		return
	_check(layer.get_child(0).position == arena._camera.unproject_position(one.position + Vector3.UP * 0.034).round(), "preview uses the actual lightning center")
	await _save_warning(4)
	one.advance(one.started_at + one.LEAD)
	two.queue_free()
	arena._update_hud()
	_check(not layer.get_child(0).visible and not layer.get_child(1).visible, "impact or cancellation hides the projected circles immediately")


func _projectile_reservations() -> void:
	var arena := _fixture("reserved", false, Biomes.FROST)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	var snow: Node = arena._active_bosses[0]
	var shots: Variant = arena._enemy_director
	var target: Vector3 = arena._player.position
	for i in range(arena.MAX_PROJECTILES - 4):
		arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	snow._fan_at = arena._time
	_check(not snow._tick_fan(target) and not is_instance_valid(snow._fan_preview) and shots._reserved_bolts == 0, "ice fan waits rather than promising a partial volley")
	for i in range(4):
		arena._remove_shot(0)
	_check(snow._tick_fan(target) and boss._begin_barrage(target) and shots._reserved_bolts == 8, "both bosses reserve all eight slots before warning")
	arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	shots.launch_bolt(arena, target, Vector3.BACK, 1, Color.WHITE)
	_check(arena._shots.size() == arena.MAX_PROJECTILES - 8 and shots._bolts.is_empty(), "ordinary projectiles cannot spend a reserved slot")
	arena._time = boss._cast_at
	boss._tick_barrage(target)
	_check(shots._bolts.size() == 3 and shots._reserved_bolts == 5, "the first volley fires all three without using the five reserved for ice")
	arena._time = snow._fan_at
	snow._tick_fan(target)
	_check(shots._bolts.size() == 8 and shots._reserved_bolts == 0 and shots.available_projectile_slots(arena) == 0, "the second volley fires all five without exceeding the global cap")
	for i in range(8):
		arena._remove_shot(0)
	boss._begin_barrage(target)
	snow._fan_at = arena._time
	snow._tick_fan(target)
	arena._damage_enemy(boss, 3000)
	_check(shots._reserved_bolts == 5 and boss._barrage == null, "a shield transition returns only its own reservation")
	arena._damage_enemy(snow, 900)
	_check(shots._reserved_bolts == 0 and snow._fan_preview == null, "a second phase change also returns pending slots")
	snow._fan_at = arena._time
	snow._tick_fan(target)
	_check(shots._reserved_bolts == 5, "a later volley can reserve reclaimed slots")
	arena._damage_enemy(snow, 900)
	_check(shots._reserved_bolts == 0 and shots.available_projectile_slots(arena) == 8, "defeat returns the reservation without firing")
	await _cleanup(arena)


func _echo_waits_for_projectile_slots() -> void:
	var arena := _fixture("echo-bolt-cap", false, Biomes.FROST)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	var snow: Node = arena._active_bosses[0]
	var director: Variant = arena._enemy_director
	var target: Vector3 = arena._player.position
	arena._damage_enemy(boss, 3000)
	for element in boss._elements:
		element.next_shot = INF
	var first := boss._elements[0]
	var second := boss._elements[1]
	var due: float = arena._time
	first.next_shot = due
	second.next_shot = due
	snow._fan_at = due
	_check(snow._tick_fan(target) and director._reserved_bolts == 5, "Snow Maiden reserves five slots before echoes try to fire")
	for i in range(arena.MAX_PROJECTILES - 5):
		arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	boss._update_elements(0.0, target)
	_check(director._bolts.is_empty() and first.next_shot == due and second.next_shot == due,
		"echoes keep their due shot while the shared budget is full")
	arena._remove_shot(0)
	arena._time += 1.0 / 60.0
	boss._update_elements(0.0, target)
	_check(director._bolts.size() == 1 and is_equal_approx(first.next_shot, arena._time + 5.0)
		and second.next_shot == due and director._reserved_bolts == 5,
		"one spare slot fires exactly one echo and leaves the other due")
	arena._remove_shot(0)
	arena._time += 1.0 / 60.0
	boss._update_elements(0.0, target)
	_check(director._bolts.size() == 2 and is_equal_approx(second.next_shot, arena._time + 5.0)
		and director.available_projectile_slots(arena) == 0 and director._reserved_bolts == 5,
		"the waiting echo fires on the next free slot without spending the reserved fan")
	await _cleanup(arena)


func _auto_aim() -> void:
	var arena := _fixture("aim", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	var near: Node = arena._spawn(&"skeleton", Vector3(0, 0, 1.05))
	boss.position = Vector3(4, 0, 0)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == boss, "new casts prioritize the exposed body over regular enemies")
	_check(arena._spell_target(Vector3.ZERO, 3.0) == near, "body priority cannot extend a spell's reach")
	var blocker: Node = arena._spawn(&"skeleton", Vector3(1.3, 0, 0))
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 1 and arena._shots[0].target == boss, "an actual cast uses the body target")
	for i in range(12):
		arena._tick_shots(1.0 / 60.0)
	_check(blocker.hp == blocker.max_hp - 15 and boss.hp == 10000, "regular enemies can still intercept the actual projectile")
	arena._player.cooldown = 0.0
	arena._damage_enemy(boss, 3000)
	var first := boss.exposed_element()
	var second := boss._elements[boss._order[1]]
	first.position = Vector3(4, 0, 0)
	second.position = Vector3(0.3, 0, 0)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == first, "new cast favors the exposed element over closer enemies")
	_check(arena._spell_target(Vector3.ZERO, 3.0) == near, "objective lock does not extend the spell range")
	_check(arena._nearest_enemy(near.position, 0.44) == near, "projectile collision still resolves a local enemy")
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 1 and arena._shots[0].target == first, "an actual arcane volley receives the exposed element")
	for i in range(40):
		arena._spawn(&"skeleton", Vector3(50 + i, 0, 60))
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._homing_target(Vector3.ZERO) == first, "dense homing also locks on the objective")
	arena._damage_enemy(first, 800)
	_check(arena._homing_target(Vector3.ZERO) == second, "same-frame homing switches to the next exposed element")
	second.position = Vector3(4, 0, 0)
	arena._enemy_grid.rebuild(arena._enemies)
	arena._build.perks.append(Build.STEAM_BURST)
	arena._combos._try_cloud(arena, Vector3(2, 0, 0), true)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == near, "steam forces the objective lock to fall back")
	arena._combos._clouds.clear()
	arena._world.block(Vector3(2, 0.5, 0), Vector3(0.2, 1, 0.5), Color.WHITE, true)
	arena._crowd_static_rays = true
	_check(arena._spell_target(Vector3.ZERO, 8.2) == near, "solid cover forces the objective lock to fall back")
	arena._damage_enemy(second, 120)
	_check(boss.objective_hint().contains("680/800"), "HUD shows current element health during the ordered sequence")
	_defeat_elements(arena, boss)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == near, "the exposed body still cannot be locked through a wall")
	boss.position = Vector3(0, 0, 4)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == boss, "ordered defeat switches target priority back to the body")
	arena._damage_enemy(boss, 3000)
	_check(boss.phase == 3 and arena._spell_target(Vector3.ZERO, 8.2) == boss, "the vulnerable body remains a priority during the final stage")
	await _cleanup(arena)


func _in_flight_objective_lock() -> void:
	var arena := _fixture("in-flight-lock", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.position = Vector3(4, 0, 0)
	for i in range(40):
		arena._spawn(&"skeleton", Vector3(50 + i, 0, 60))
	arena._enemy_grid.rebuild(arena._enemies)
	var old_direction := Vector3.RIGHT
	arena._spawn_shot(Build.ARCANE, boss, old_direction)
	arena._spawn_shot(Build.HOLY, boss, old_direction)
	var origin := Vector3.ZERO
	_check(arena._homing_target(origin) == boss, "fixture caches the formerly exposed body")
	arena._damage_enemy(boss, 3000)
	var first := boss.exposed_element()
	first.position = Vector3(0, 0, 4)
	var second := boss._elements[boss._order[1]]
	second.position = Vector3(-4, 0, 0)
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._homing_target(origin) == first, "entering the shielded phase replaces the cached boss lock")
	for shot: Variant in arena._shots:
		arena._update_homing(shot, shot.view.position, 1.0 / 60.0)
		_check(shot.target == first and shot.target_life == first.combat_id(), "each in-flight homing bolt switches to the vulnerable echo")
		_check(shot.direction.dot(Vector3.BACK) > 0.0 and shot.direction.dot(Vector3.RIGHT) > 0.95, "retargeting turns at the normal speed instead of teleporting the trajectory")
	arena._damage_enemy(first, 800)
	for shot: Variant in arena._shots:
		arena._update_homing(shot, shot.view.position, 1.0 / 60.0)
		_check(shot.target == second, "destroying the highlighted echo invalidates old locks")
	_defeat_elements(arena, boss)
	await process_frame
	await process_frame
	_check(not is_instance_valid(second), "removed targets are freed while their bolts are still in flight")
	for shot: Variant in arena._shots:
		arena._update_homing(shot, shot.view.position, 1.0 / 60.0)
		_check(shot.target == boss, "after the last echo, an orphaned projectile can reacquire the now-exposed body")
	await _cleanup(arena)


func _homing_ignores_petrified_gargoyles(dense: bool) -> void:
	var arena := _fixture("homing-stone-%s" % dense, false, Biomes.WOODS)
	for enemy: Node3D in arena._enemies:
		enemy.position += Vector3.BACK * 40.0
	var gargoyle: Node3D = arena._spawn(&"gargoyle", Vector3.RIGHT * 2.0)
	if dense:
		for i in range(40):
			arena._spawn(&"skeleton", Vector3(50 + i, 0, 60))
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._enemy_grid.ready == dense and arena._homing_target(Vector3.ZERO) == gargoyle, "a flying gargoyle is a valid lock in dense=%s" % dense)
	arena._spawn_shot(Build.ARCANE, gargoyle, Vector3.RIGHT)
	arena._spawn_shot(Build.HOLY, gargoyle, Vector3.RIGHT)
	gargoyle.ai_mode = &"stone"
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 2 and arena._player.cooldown == 0.0, "only seeing an invulnerable statue does not fire or spend cooldown in dense=%s" % dense)

	var alternate: Node3D = arena._spawn(&"troll", Vector3.BACK * 4.0)
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._spell_target(Vector3.ZERO, 8.2) == alternate, "fresh aim skips the nearer statue in dense=%s" % dense)
	for shot: Variant in arena._shots:
		arena._update_homing(shot, shot.view.position, 1.0 / 60.0)
		_check(shot.target == alternate and shot.direction.dot(Vector3.BACK) > 0.0 and shot.direction.dot(Vector3.RIGHT) > 0.95, "a cached in-flight lock retargets smoothly in dense=%s" % dense)

	var before_water: int = arena._shots.size()
	arena._crowd_static_rays = dense
	arena._spawn_shot(Build.WATER, null, Vector3.RIGHT)
	var water: Variant = arena._shots.back()
	water.view.position = gargoyle.position + Vector3.UP * 0.58
	var old_end: float = gargoyle.ai_until
	arena._tick_shots(0.0)
	_check(arena._shots.size() == before_water and gargoyle.hp == gargoyle.max_hp and gargoyle.ai_until == old_end + 2.0, "a water arrow can still physically hit and lengthen petrification in dense=%s" % dense)
	await _cleanup(arena)


func _abyss(reach_limit := true) -> void:
	var arena := _fixture("abyss" if reach_limit else "abyss-death", true, Biomes.FROST)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	if not _check(is_instance_valid(boss), "abyss also spawns the final boss at 20:00"):
		await _cleanup(arena)
		return
	arena._update_hud()
	var status: Label = arena._hud.status
	_check(status.text.contains("击败最终首领 · 余 10:00") and status.text.contains("20:00"), "abyss shows the remaining time and still asks for the final kill")
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	arena._damage_enemy(boss, 100000)
	_check(arena._final_cleared and not arena._run_finished and not paused, "abyss continues after final boss death")
	arena._update_hud()
	_check(status.text.contains("最终首领已败 · 余 10:00"), "the live objective changes after a qualified kill without claiming victory")
	var font := status.get_theme_font("font")
	_check(font.get_string_size(status.text.split("\n")[0], HORIZONTAL_ALIGNMENT_LEFT, -1, status.get_theme_font_size("font_size")).x <= arena._hud._left_status_panel.size.x - 6.0, "the full objective fits the regular battle width")
	await process_frame
	_check(arena._hud.guide.get_global_rect().end.y <= arena._hud._left_status_panel.get_global_rect().end.y, "the abyss objective leaves guidance inside the status panel")
	arena._time = 1799.99 if reach_limit else 1260.0
	if not reach_limit:
		arena._player.hp = 0
	arena._physics_process(0.1)
	var reloaded := Profile.new()
	reloaded.load_from(arena.profile_path)
	var wins := int(reloaded.career.get("total.wins", 0))
	if reach_limit:
		_check(arena._time == 1800.0 and arena._hud._result_title.text == "深渊  ·  通关" and wins == 1, "abyss clamps timer at 30:00 and settles")
		_check(reloaded.stardust == 3603 and arena._hud._result_award.text.contains("+500%"), "ten whole overtime minutes produce +500 percent")
		var award: Label = arena._hud._result_award
		_check(award.text.contains("存活与击败 150  ·  首领 50")
			and award.text.contains("通关 100  ·  最终首领奖励 300  ·  深渊加成 3003"),
			"the visible reward items add up to the deposit, including the Abyss multiplier")
		await process_frame
		var panel: PanelContainer = arena._hud._result
		var bounds := panel.get_global_rect()
		_check(Rect2(0, 0, 480, 270).encloses(bounds), "the long Abyss settlement fits the logical canvas")
	else:
		_check(arena._hud._result_title.text == "深渊  ·  挑战结束" and wins == 0, "abyss death before thirty minutes remains a loss")
		_check(reloaded.true_ending and reloaded.gareth_armor, "a previously qualified final kill retains its rewards")
	_check(not status.text.contains("· 余 "), "completed and failed runs both remove the live abyss objective")
	await _cleanup(arena)


func _abyss_without_final_kill() -> void:
	var arena := _fixture("abyss-incomplete", true, Biomes.FROST)
	arena._time = 1799.99
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(arena._hud.status.text.contains("击败最终首领 · 余 00:01"), "surviving the last second cannot replace the unfinished final boss objective")
	arena._physics_process(0.1)
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._run_finished and not arena._settlement_won and arena._player.hp == 100 and not saved.true_ending, "reaching thirty minutes alive without the final kill does not unlock victory")
	_check(arena._hud._result_stats.text.contains("已达时限 · 未击败最终首领") and not arena._hud._result_stats.text.contains("倒下原因"), "an incomplete abyss run explains the missing objective rather than inventing a death")
	await _cleanup(arena)


func _reflection_settlement_stops_weather(abyss: bool, flood := false) -> void:
	var arena := _fixture("reflection-stops-%s-%s" % [abyss, flood], abyss, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 500
	boss.position = Vector3(48, 0, 48)
	arena._companion_started = true
	arena._rage_opened = true
	arena._storm.next_kind = Storm.TORNADO
	arena._storm.next_impact = 1202.0
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	var impact_time: float = arena._time
	arena._time = impact_time - 3.01
	var pending: Node = arena._add_meteor(Vector3(60, 0, 60))
	var expected_hp := 73
	var water: Variant = null
	if flood:
		arena._time = impact_time
		arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
		water = arena._volumes._floods[0]
		water.starts = 1170.0
		arena._volumes._next_flood_player_hit = arena._time
		arena._player.position = Vector3.RIGHT * 15.0
		expected_hp = 96
	else:
		arena._add_meteor(arena._player.position)
		arena._time = impact_time
		arena._journal.add("max.meteor_hits", 19)
	arena._tick_storm(0.02)
	_check(arena._player.hp == expected_hp and arena._final_cleared, "actual weather damage reflects into the last 500 HP and leaves the player alive")
	if abyss:
		_check(not arena._run_finished and pending.has_landed() and arena._storm.guide_offset.is_zero_approx(), "Abyss keeps the second impact and uses guidance after the final boss falls")
		if flood:
			_check(water.surface.is_visible_in_tree() and water.front.is_visible_in_tree(), "Abyss keeps the existing flood after the final boss falls")
	else:
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(arena._settlement_won and saved.true_ending and saved.career.get("total.wins", 0) == 1, "the reflection grants one valid standard victory")
		_check(not pending.has_landed() and arena._volumes._twisters.is_empty(), "settlement halts the remaining impact and the scheduled tornado")
		_check(arena._storm.next_impact == 1202.0 and arena._storm.guide_offset == Vector3.RIGHT * 5.0, "no new warning or guidance use is recorded after the victory")
		if not flood:
			_check(saved.career.get("max.meteor_hits", 0) == 20 and saved.achievement_states.get("meteor_hit", 0) == 1, "the winning reflection records the twentieth meteor before saving")
			_check(arena._knockback_time == 0.0, "the finishing meteor cannot apply a new knockback after settlement")
		else:
			_check(arena._volumes._floods.is_empty() and not water.surface.is_visible_in_tree() and not water.front.is_visible_in_tree(),
				"the finishing flood immediately removes its surface, waterline and water coverage")
			_check(saved.career.get("max.flood", 0) == 30.0, "the final second of flood survival is saved before retirement")
	await _cleanup(arena)


func _meteor_stops_after_settlement(abyss: bool, finisher: String) -> void:
	var arena := _fixture("meteor-end-%s-%s" % [abyss, finisher], abyss, Biomes.WOODS)
	var center := Vector3(96, 0, 96)
	var direct := finisher == "impact_direct"
	var hits_at_impact := finisher == "impact_reflect"
	var troll: Node = arena._spawn(&"troll", center + Vector3.RIGHT)
	troll.elite = &"swift"
	if finisher == "burn_reflect":
		troll.position += Vector3.RIGHT * 10.0
	var boss := _rage_boss(arena)
	boss.hp = 150 if direct else 500
	boss.position = center if direct else center + Vector3.FORWARD * 15.0
	arena._player.position = center if hits_at_impact else center + Vector3.BACK * 15.0
	var existing_fire: Node = arena._add_meteor(center + Vector3.RIGHT * 30.0)
	existing_fire.advance(existing_fire.started_at + existing_fire._age + 3.0)
	_check(existing_fire.is_burning(), "a second meteor is already burning before the decisive hit")
	var incoming: Node = arena._add_meteor(center + Vector3.RIGHT * 40.0)
	incoming.advance(incoming.started_at + incoming._age + 2.5)
	_check(incoming.get_child_count() == 2 and incoming.get_child(1).is_visible_in_tree(), "another meteor has entered its visible descent animation")
	var later_impacts: Array[int] = []
	incoming.impact_at.connect(func(_at: Vector3) -> void: later_impacts.append(1))
	var meteor: Node = arena._add_meteor(center)
	var burns: Array[int] = []
	meteor.burn_at.connect(func(_at: Vector3) -> void: burns.append(1))
	arena._hud.flash_meteor(arena._time)
	arena._update_hud()
	_check(arena._hud._meteor_flash.visible, "an impact flash was active before the decisive hit")
	if finisher == "burn_reflect":
		meteor.advance(meteor.started_at + meteor._age + 3.0)
		arena._player.position = center
		troll.position = center + Vector3.RIGHT
		meteor.advance(meteor.started_at + meteor._age + 2.0)
	else:
		meteor.advance(meteor.started_at + meteor._age + 5.0)
	_check(arena._final_cleared and meteor.has_landed(), "the meteor's damage defeats the final boss: " + finisher)
	_check(existing_fire.is_burning() == abyss, "settlement clears earlier meteor fires only when the run ends")
	if abyss:
		_check(not arena._run_finished and meteor.is_burning() and burns.size() == 2, "Abyss keeps the active meteor fire and both due ticks: " + finisher)
		_check(troll.hp == (284 if finisher == "burn_reflect" else 89), "Abyss still applies the meteor's remaining damage to live targets")
		_check(existing_fire.is_visible_in_tree() and incoming.is_visible_in_tree() and incoming.warning_left(arena._time) > 0.0, "Abyss keeps both the current effects and an in-flight meteor")
		_check(arena._hud._meteor_flash.visible, "Abyss does not clear the active flash")
		incoming.advance(incoming.started_at + incoming._age + 0.5)
		_check(later_impacts.size() == 1, "Abyss still resolves the next meteor normally")
	else:
		_check(arena._settlement_won and not meteor.is_burning() and burns.size() == (1 if finisher == "burn_reflect" else 0), "settlement stops meteor fire and all remaining burn ticks: " + finisher)
		_check(troll.hp == 300 and arena._player.hp == (100 if direct else (73 if hits_at_impact else 93)), "only the hit that won the run is applied")
		_check(not meteor.is_visible_in_tree() and not existing_fire.is_visible_in_tree() and not incoming.is_visible_in_tree(), "real settlement retracts the finishing effect, existing flames, and incoming meteor immediately")
		_check(not arena._hud._meteor_flash.visible, "the settlement background does not freeze the impact flash")
		_check(incoming.warning_left(arena._time) == 0.0 and incoming.warning_ring(arena._time) == null, "a cancelled meteor no longer supplies a warning")
		incoming.advance(incoming.started_at + incoming._age + 0.5)
		_check(later_impacts.is_empty() and not incoming.has_landed(), "a cancelled descent can never emit another impact")
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(saved.hazard_kills.get(Storm.METEOR, 0) == int(direct) and saved.career.get("total.hazard_hits", 0) == int(not direct), "meteor win still persists the decisive kill or damage")
	await _cleanup(arena)


func _tornado_settlement_stops_captures(abyss: bool) -> void:
	var arena := _fixture("tornado-settlement-%s" % abyss, abyss, Biomes.WOODS)
	var center := Vector3(20, 0, 20)
	var troll: Node3D = arena._spawn(&"troll", center + Vector3.RIGHT * 2.0)
	var boss := _rage_boss(arena)
	boss.position = center + Vector3.LEFT
	boss.hp = 10
	arena._volumes.start(arena, Storm.TORNADO, center)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.tick_at
	arena._volumes.advance(arena, 0.0)
	_check(arena._final_cleared and arena._player.hp == 100, "the tornado itself defeats the final boss without hurting the player")
	if abyss:
		_check(not arena._run_finished and arena._volumes.holds(troll) and troll.hp == troll.max_hp - 20, "abyss still captures and damages other enemies after the boss falls")
		_check(event.fx.is_visible_in_tree() and event.ring.is_visible_in_tree(), "Abyss keeps the active tornado visuals")
	else:
		_check(arena._settlement_won and not arena._volumes.holds(troll) and troll.spell_push == Vector3.ZERO and troll.hp == troll.max_hp, "a winning tornado tick does not add a new capture or pull after settlement")
		_check(arena._volumes._twisters.is_empty() and event.links.is_empty()
			and not event.fx.is_visible_in_tree() and not event.ring.is_visible_in_tree(),
			"the finishing tornado immediately removes the vortex, its marker and captures")
	await _cleanup(arena)


func _last_pull_reflection_settlement(whole_event_ends: bool) -> void:
	var arena := _fixture("last-pull-reflect-%s" % whole_event_ends, false, Biomes.WOODS)
	var boss := _rage_boss(arena)
	boss.hp = 500
	boss.position = Vector3(48, 0, 48)
	var center := Vector3(160, 0, 160)
	arena._player.position = center
	var troll: Node3D = arena._spawn(&"troll", center + Vector3.RIGHT * 1.5)
	arena._volumes.start(arena, Storm.TORNADO, center)
	var wind: Variant = arena._volumes._twisters[0]
	arena._time = wind.starts
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes.holds(arena._player) and arena._volumes.holds(troll), "both actors are held before the last reflection pulse")
	var due: float = wind.tick_at
	if whole_event_ends:
		wind.ends = due + 0.004
	else:
		wind.links[arena._player.combat_id()].release_at = due + 0.004
	arena._time = due + 0.008
	arena._tick_storm(0.016)
	_check(arena._settlement_won and arena._player.hp == 82 and troll.hp == troll.max_hp,
		"the last pull can reflect to win; the later captured enemy is not damaged after settlement")
	_check(arena._volumes._twisters.is_empty() and arena._player.wind_throw_until == 0.0 and not wind.ring.visible,
		"winning on the last pull clears the vortex without starting a new throw")
	await _cleanup(arena)


func _tornado_escape_reflection_settlement() -> void:
	var arena := _fixture("tornado-escape-win", false, Biomes.WOODS)
	var boss := _rage_boss(arena)
	boss.hp = 500
	boss.position = Vector3(48, 0, 48)
	var center := Vector3(160, 0, 160)
	arena._player.position = center
	arena._volumes.start(arena, Storm.TORNADO, center)
	var event: Variant = arena._volumes._twisters[0]
	arena._time = event.starts
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes.holds(arena._player) and arena._player.hp == 100, "the tornado captures before its first damage tick")
	arena._boss_intro = 0.0
	await process_frame
	arena.set_physics_process(true)
	Input.action_press(&"move_east")
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(&"move_east")
	_check(arena._settlement_won and arena._player.hp == 95 and not arena._volumes.holds(arena._player), "the escape damage reflects to win the run")
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(saved.career.get("total.escapes", 0) == 1 and saved.achievement_states.get("wind_eye", 0) == 1, "victory records the successful escape and its achievement before saving")
	await _cleanup(arena)


func _fire_trail_settlement(abyss: bool, fire_finisher: bool) -> void:
	var arena := _fixture("fire-trail-%s-%s" % [abyss, fire_finisher], abyss, Biomes.WASTES)
	var center := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	var troll: Node3D = arena._spawn(&"troll", center + Vector3.BACK * 9.0)
	var boss := _rage_boss(arena)
	boss.hp = 500
	boss.position = center + Vector3.FORWARD * 20.0
	arena._player.position = center + Vector3.RIGHT * 12.0
	arena._build.perks.append(Build.FIRE_TWISTER)
	arena._volumes.start(arena, Storm.TORNADO, center)
	var vortex: Variant = arena._volumes._twisters.back()
	arena._volumes._scorch_tick = INF
	arena._time = vortex.starts
	arena._volumes.advance(arena, 0.0)
	arena._time = vortex.next_trail
	arena._volumes.advance(arena, 0.0)
	var patches: Array = arena._volumes._scorches.duplicate()
	_check(vortex.fire and patches.size() == 2 and patches.all(func(patch: Variant) -> bool: return patch.ring.visible and patch.flame.visible), "a real fire tornado leaves two burning ground patches")
	troll.position = center + Vector3.BACK * 0.4
	if fire_finisher:
		arena._player.position = center
	vortex.ends = arena._time + 0.02
	arena._time = vortex.ends
	arena._volumes._scorch_tick = arena._time
	if not fire_finisher:
		arena._damage_enemy(boss, 500)
	# Normal battle advancement stops before the storm phase if a prior hit ended the run.
	if not arena._run_finished:
		arena._volumes.advance(arena, 0.0)
	_check(arena._final_cleared and arena._player.hp == (77 if fire_finisher else 100), "ground fire reflects a real hit, or the boss is defeated separately before the next fire tick")
	if abyss:
		_check(not arena._run_finished and arena._volumes._scorches.size() == 2 and troll.hp == 275 and troll.burning_until > arena._time, "Abyss keeps the active trails and finishes this tick")
		arena._player.hp = 0
		arena._finish_run()
		_check(arena._run_finished and not arena._settlement_won and arena._volumes._scorches.is_empty(), "an actual Abyss loss retires the still-burning trails")
	else:
		_check(arena._settlement_won and troll.hp == 300 and troll.burning_until == 0.0, "standard settlement stops damage to the remaining enemy")
		_check(arena._volumes._scorches.is_empty() and patches.all(func(patch: Variant) -> bool: return not patch.ring.visible and not patch.flame.visible), "the fire-trail flames and outlines clear immediately at settlement")
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(saved.career.get("total.hazard_hits", 0) == int(fire_finisher) and saved.true_ending, "settlement preserves the decisive hit and final victory")
	await _cleanup(arena)


func _lightning_reflection_settlement(abyss: bool) -> void:
	var arena := _fixture("lightning-reflect-%s" % abyss, abyss, Biomes.WOODS)
	var boss := _rage_boss(arena)
	boss.hp = 500
	boss.position = Vector3(48, 0, 48)
	var at: Vector3 = Ruins.PUDDLES[0]
	arena._player.position = at + Vector3.LEFT * 0.4
	arena._build.perks.assign([Build.ICE_RESONANCE, Build.WATER_NET])
	var frozen: Node = arena._spawn(&"troll", at + Vector3.RIGHT * 0.4)
	frozen.frozen_until = arena._time + 2.0
	var remote: Node = arena._spawn(&"troll", at + Vector3.FORWARD * 8.0)
	remote.frozen_until = arena._time + 2.0
	var earlier_strike: Node = arena._add_lightning(remote.position)
	earlier_strike.advance(earlier_strike.started_at + earlier_strike.LEAD)
	_check(arena._combos._splinters.size() == 1, "an earlier real bolt has a pending ice burst when the winning bolt lands")
	arena._journal.add("max.thunder_hits", 9)
	var strike: Node = arena._add_lightning(at)
	strike.advance(strike.started_at + strike.LEAD)
	_check(arena._player.hp == 77 and arena._final_cleared, "the actual bolt reflects a direct hit to defeat the boss")
	if abyss:
		_check(not arena._run_finished and frozen.hp < frozen.max_hp and frozen.frozen_until == 0.0 and frozen.stun_time == 2.0, "abyss still applies the water net, paralysis and ice resonance")
		_check(arena._combos._splinters.size() == 2 and arena._hud.water_net_arcs.get_child_count() > 0, "abyss keeps both pending ice bursts and publishes water arcs")
	else:
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(arena._settlement_won and saved.career.get("max.thunder_hits", 0) == 10 and saved.achievement_states.get("thunder_hit", 0) == 1, "the winning reflection records the tenth lightning hit before saving")
		_check(frozen.hp == frozen.max_hp and frozen.stun_time == 0.0 and frozen.frozen_until > arena._time and arena._player.stun_time == 0.0, "the finishing bolt starts no paralysis or shattering after settlement")
		_check(arena._combos._splinters.is_empty() and arena._hud.water_net_arcs.get_child_count() == 0, "there is no late ice burst or water arc after settlement")
		_check(not strike.is_visible_in_tree() and not earlier_strike.is_visible_in_tree(),
			"settlement hides the winning strike and earlier lightning visuals immediately")
	await _cleanup(arena)


func _lightning_direct_settlement() -> void:
	var arena := _fixture("lightning-direct-win", false, Biomes.WOODS)
	var center := Vector3(160, 0, 160)
	var frozen: Node = arena._spawn(&"troll", center + Vector3.RIGHT * 0.4)
	var boss := _rage_boss(arena)
	boss.hp = 13
	boss.position = center
	frozen.frozen_until = arena._time + 2.0
	arena._build.perks.append(Build.ICE_RESONANCE)
	var strike: Node = arena._add_lightning(center)
	strike.advance(strike.started_at + strike.LEAD)
	_check(arena._settlement_won and arena._player.hp == 100, "direct lightning defeats the boss without player damage")
	_check(frozen.hp == frozen.max_hp and frozen.stun_time == 0.0 and frozen.frozen_until > arena._time and arena._combos._splinters.is_empty(), "direct victory stops the strike before later targets or frost effects")
	await _cleanup(arena)


func _judgment_clears_lightning(abyss: bool) -> void:
	var arena := _fixture("judgment-lightning-%s" % abyss, abyss, Biomes.WOODS)
	var boss := _rage_boss(arena)
	for enemy in arena._enemies:
		if enemy != boss:
			enemy.position = Vector3(160, 0, 160)
	boss.position = arena._player.position.slide(Vector3.UP)
	boss.hp = 5
	if not arena._elemental._cast_judgment_bolt(arena):
		_check(false, "fixture must expose the real Judgment target")
		await _cleanup(arena)
		return
	var bolt: Node3D = arena._elemental._bolts.back()
	arena._time = bolt.started_at + bolt.LEAD
	arena._elemental._advance_bolts(arena)
	_check(arena._final_cleared and bolt.has_struck(), "Judgment itself defeats the final boss")
	_check(bolt.is_visible_in_tree() == abyss and arena._elemental._bolts.is_empty() == not abyss,
		"Judgment can settle while iterating its own bolt list, but continues in Abyss")
	await _cleanup(arena)


func _acid_settlement(abyss: bool, direct: bool) -> void:
	var arena := _fixture("acid-settlement-%s-%s" % [abyss, direct], abyss, Biomes.WOODS)
	var center := Vector3(96, 0, 96)
	# The boss is last in the enemy array and is checked before this cultist.
	var cultist: Node = arena._spawn(&"cultist", center + Vector3.RIGHT)
	var boss := _rage_boss(arena)
	boss.hp = 100 if direct else 500
	boss.position = center if direct else center + Vector3.FORWARD * 15.0
	arena._player.position = center + Vector3.BACK * 15.0 if direct else center
	var rain: Node = arena._add_acid(center, true)
	var ticks: Array[int] = []
	rain.damage_tick.connect(func(_rain: Node) -> void: ticks.append(1))
	rain.advance(rain.started_at + rain._age + rain.WARNING + 2.0)
	_check(arena._final_cleared, "acid itself or its reflected damage defeats the boss")
	if abyss:
		_check(not arena._run_finished and ticks.size() == 2 and cultist.hp == 29 and is_equal_approx(cultist.acid_damage_remainder, 0.8), "Abyss continues to resolve both acid ticks against other enemies")
		_check(arena._player.hp == (100 if direct else 95), "the second acid tick still resolves in Abyss")
	else:
		_check(arena._settlement_won and ticks.size() == 1 and cultist.hp == 30 and cultist.acid_damage_remainder == 0.0, "standard victory stops acid before later targets or a second tick")
		_check(arena._player.hp == (100 if direct else 98) and is_equal_approx(arena._player.acid_damage_remainder, 0.0 if direct else 0.7), "the post-victory tick does not modify player health or fractional damage")
		var saved := Profile.new()
		saved.load_from(arena.profile_path)
		_check(saved.career.get("total.hazard_hits", 0) == (0 if direct else 1), "standard settlement retains the actual acid hit that caused reflection")
		_check(saved.hazard_kills.get(Storm.ACID, 0) == (1 if direct else 0), "a direct killing acid tick still records its codex kill")
		_check(not rain.is_visible_in_tree() and arena._rains.is_empty(), "settlement hides the rain itself, not only its outline")
	await _cleanup(arena)


func _combo_cloud_settlement(abyss: bool) -> void:
	var arena := _fixture("combo-cloud-%s" % abyss, abyss, Biomes.WOODS)
	var boss := _rage_boss(arena)
	var center := Vector3(160, 0, 160)
	boss.position = center
	boss.hp = 5
	arena._build.perks.assign([Build.STEAM_BURST, Build.TOXIC_FUME])
	arena._combos.steam_at_contact(arena, arena._player.position)
	arena._combos.extinguished_fire(arena, center)
	var steam_view: Node3D = arena._combos._clouds.front().view
	var fume_view: Node3D = arena._combos._clouds.back().view
	arena._update_hud()
	_check(steam_view.is_visible_in_tree() and fume_view.is_visible_in_tree()
		and arena._hud.has_visibility_mask(), "both plumes are live and steam obscures vision before settlement")
	arena._time += 1.0
	arena._combos.advance(arena)
	_check(arena._final_cleared, "the real corrosive cloud tick defeats the boss")
	if abyss:
		_check(not arena._run_finished and steam_view.is_visible_in_tree() and fume_view.is_visible_in_tree(),
			"Abyss leaves both plumes live while continuing")
	else:
		_check(arena._settlement_won and arena._combos._clouds.is_empty() and not steam_view.is_visible_in_tree()
			and not fume_view.is_visible_in_tree() and not arena._hud.has_visibility_mask(),
			"settlement removes both plumes and the steam vision mask immediately")
	await _cleanup(arena)


func _resonance_settlement_stops_second_jump(abyss: bool) -> void:
	var arena := _fixture("resonance-win-%s" % abyss, abyss, Biomes.WOODS)
	var boss := _rage_boss(arena)
	var center := Vector3(160, 0, 160)
	boss.hp = 8
	boss.position = center + Vector3.RIGHT * 1.5
	var frozen: Node = arena._spawn(&"troll", center)
	var second: Node = arena._spawn(&"troll", center + Vector3.RIGHT * 2.25)
	frozen.frozen_until = arena._time + 2.0
	arena._build.perks.append(Build.ICE_RESONANCE)
	var strike: Node = arena._add_lightning(center)
	strike.advance(strike.started_at + strike.LEAD)
	_check(boss.hp == 8 and arena._combos._splinters.size() == 1, "the distant first bounce, not the original bolt, will finish the boss")
	arena._combos.advance(arena)
	_check(arena._final_cleared and arena._combos._splinters.is_empty(), "the first shard defeats the boss and leaves no pending burst")
	if abyss:
		_check(not arena._run_finished and second.hp == second.max_hp - 15 and arena._hud.ice_resonance_arcs.get_child_count() == 2, "abyss applies both jumps and publishes their links")
	else:
		_check(arena._settlement_won and second.hp == second.max_hp and arena._hud.ice_resonance_arcs.get_child_count() == 0, "once the first shard wins, nobody receives the second hit or a late arc")
	await _cleanup(arena)


func _split_avoids_obstacles() -> void:
	var arena := _fixture("split-clearance", false, Biomes.WOODS)
	var center := Vector3(96, 0, 96)
	arena._player.position = center + Vector3.BACK * 5.0
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.position = center
	arena._world.block(center + Vector3(3.0, 0.6, 0.0), Vector3(0.4, 1.2, 0.6), Color.WHITE, true)
	arena._world.block(center + Vector3(0.0, 0.6, 0.5), Vector3(0.4, 1.2, 4.7), Color.WHITE, true)
	arena._damage_enemy(boss, 3000)
	_check(boss._elements.size() == 4 and boss.invulnerable(), "the wall does not change the boss phase or echo count")
	_check(boss._elements[0].position.is_equal_approx(center + Vector3.RIGHT * 1.5), "the blocked fire echo uses the clear half-distance slot")
	_check(boss._elements[2].position.is_equal_approx(center + Vector3.LEFT * 3.0), "the open lightning echo keeps its original slot")
	for echo: Node3D in boss._elements:
		_check(not arena._world.crowd_walls.contains(echo.position), "an echo is not placed inside an obstacle even if the boss center is blocked")
	_defeat_elements(arena, boss)
	_check(not boss.invulnerable(), "relocated echoes still unlock the boss in the required order")
	await _cleanup(arena)


func _final_hit_bounty(revive: bool) -> void:
	var arena := _fixture("final-hit-bounty-%s" % revive, false, Biomes.WOODS)
	if revive:
		arena._hero.meta.configure({&"gold": 3}, {})
	var boss := _rage_boss(arena)
	arena._kills = 999
	arena._economy.advance(arena)
	var before := 552 if revive else 425
	_check(arena._coins == before, "the final bounty remains unpaid at 999 kills")
	if revive:
		arena._player.hp = 0
		arena._has_revival = true
	arena._damage_enemy(boss, 100000)
	if revive:
		_check(not arena._run_finished and arena._coins == before, "neither reward is paid while downed")
		arena._resolve_downed_player()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	var total := 910 if revive else 700
	_check(arena._settlement_won and arena._kills == 1000 and arena._coins == total and saved.career.get("max.gold") == total,
		"victory saves both the last bounty and the boss coins with the gold bonus (revive=%s)" % revive)
	_check(arena._coin_drops.is_empty(), "a terminal boss cannot leave a duplicate coin pickup after victory")
	arena._economy.advance(arena)
	arena._finish_run()
	_check(arena._coins == total, "settlement does not pay either reward twice")
	await _cleanup(arena)


func _final_gold_without_victory() -> void:
	var arena := _fixture("final-gold-defeat", false, Biomes.WOODS)
	var boss := _rage_boss(arena)
	arena._player.hp = 0
	arena._damage_enemy(boss, 100000)
	arena._resolve_downed_player()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._run_finished and not arena._settlement_won and arena._coins == 0 and saved.achievement_progress("max.gold") == 0,
		"simultaneous defeat without revival cannot earn the terminal boss coins")
	_check(arena._coin_drops.is_empty(), "no terminal coin pickup remains in a simultaneous defeat")
	await _cleanup(arena)


func _abyss_final_gold_drop() -> void:
	var arena := _fixture("abyss-final-gold-drop", true, Biomes.WOODS)
	var boss := _rage_boss(arena)
	boss.position = arena._player.position
	arena._damage_enemy(boss, 100000)
	_check(arena._final_cleared and not arena._run_finished and arena._coins == 0 and arena._coin_drops.size() == 1,
		"Abyss still drops the final boss coins while play continues")
	arena._tick_coins()
	arena._tick_coins()
	_check(arena._coins == 100 and arena._coin_drops.is_empty(), "the Abyss pickup pays exactly once")
	arena._time = 1800.0
	arena._finish_run()
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._settlement_won and arena._coins == 100 and saved.achievement_progress("max.gold") == 100,
		"Abyss settlement does not pay again for a collected drop")
	await _cleanup(arena)


func _rage_boss(arena: Node) -> Wrath:
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	return boss


func _abyss_victory_bounty(tag: String, kills: int, gold_rank: int, bonus: int, opening_gold := 900, expected_total := -1) -> void:
	var arena := _fixture("abyss-bounty-" + tag, true, Biomes.WOODS)
	arena._hero.meta.configure({&"gold": gold_rank}, {})
	if tag != "no-final-kill":
		arena._damage_enemy(_rage_boss(arena), 100000)
		_check(arena._final_cleared and not arena._run_finished and arena._abyss_bounty_paid == 0,
			"Abyss kill never pays the new bounty during combat")
	arena._kills = kills
	arena._credit_coins(opening_gold)
	arena._time = 1200.0
	arena._economy.pay_bounties(arena)
	var before: int = arena._coins
	arena._boss_intro = 0.0
	arena._time = arena.ABYSS_LIMIT - 1.0 / 120.0
	if tag == "early-death":
		arena._player.hp = 0
	if tag == "retry":
		_check(DirAccess.make_dir_absolute(arena.profile_path + ".tmp") == OK, "obstruct the settlement write only")
	arena._physics_process(1.0 / 60.0)
	_check(arena._run_finished and arena._abyss_bounty_paid == bonus and arena._coins == before + bonus,
		"Abyss bounty requires the mode, deadline, boss clear and kill count (%s)" % tag)
	if tag == "retry":
		_check(not arena._journal.committed and not arena._hud._result_award.text.contains("深渊赏金"),
			"failed save does not report a saved bounty")
		_check(DirAccess.remove_absolute(arena.profile_path + ".tmp") == OK, "unblock settlement write")
		_check(arena._save_before_leaving(false), "retry saves the original result")
	arena._finish_run(false)
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._coins == before + bonus and saved.achievement_progress("max.gold") == before + bonus,
		"settlement and retry add the bounty exactly once to the wallet and career total")
	_check(saved.achievement_states.has("rich") == (before + bonus >= 5000), "the achievement still requires 5000 total gold")
	if expected_total >= 0:
		var state := int(saved.achievement_states.get("rich", 0))
		_check(arena._coins == expected_total and state == int(expected_total == 5000),
			"rank-zero wealth boundary records 4999 as locked and 5000 as claimable")
		print("WEALTH_BOUNDARY gold=%d paid=%d rich=%d" % [arena._coins, arena._abyss_bounty_paid, state])
	_check(FileAccess.get_file_as_bytes(arena.profile_path) == FileAccess.get_file_as_bytes(arena.profile_path + ".bak"),
		"Abyss bounty survives primary and backup reload")
	_check(arena._hud._result_award.text.contains("深渊赏金 +%d 金币" % bonus) if bonus > 0 else not arena._hud._result_award.text.contains("深渊赏金"),
		"only a saved and earned bounty gets a settlement line")
	await _cleanup(arena)


func _timed_finish_survival(abyss: bool, reaches_goal: bool) -> void:
	var label := "abyss=%s, reaches_goal=%s" % [abyss, reaches_goal]
	var arena := _fixture("weather-limit-%s-%s" % [abyss, reaches_goal], abyss, Biomes.WOODS)
	arena._rush = not abyss
	arena._final_cleared = abyss
	var deadline: float = arena.ABYSS_LIMIT if abyss else arena.RUSH_LIMIT
	var from := deadline - (0.010 if reaches_goal else 0.008)
	var at: Vector3 = arena._player.position
	arena._time = deadline - 3.5
	arena._regional_weather.start(arena, Storm.BLIZZARD, at)
	arena._add_acid(at, false)
	arena._time = deadline - 0.756
	var bolt: Node = arena._add_lightning(at)
	arena._time = from
	arena._journal.values["max.snow"] = 179.990
	arena._journal.values["max.rain"] = 19.990
	arena._journal._streaks["max.rain"] = 19.990
	arena._physics_process(0.016)
	_check(arena._run_finished and arena._settlement_won == abyss and arena._time == deadline
		and arena._player.hp == 100 and not bolt.has_struck(),
		"the time limit clamps combat; attacks beyond it do not fire: " + label)
	var elapsed := deadline - from
	_check(absf(arena._journal.values["max.snow"] - 179.990 - elapsed) < 0.000001
		and absf(arena._journal.values["max.rain"] - 19.990 - elapsed) < 0.000001,
		"only the surviving fraction before the deadline reaches the weather journal: " + label)
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check((saved.achievement_states.get("snow", 0) == 1) == reaches_goal
		and (saved.achievement_states.get("acid", 0) == 1) == reaches_goal,
		"exact survival thresholds are saved without granting progress beyond the limit: " + label)
	await _cleanup(arena)


func _boss_finish_survival(finisher: String, reaches_goal: bool) -> void:
	var label := "%s, reaches_goal=%s" % [finisher, reaches_goal]
	var arena := _fixture("weather-boss-%s-%s" % [finisher, reaches_goal], false, Biomes.WOODS)
	var boss := _rage_boss(arena)
	var center := Vector3(160, 0, 160)
	boss.position = center
	boss.hp = 5
	arena._boss_intro = 0.0
	var from: float = arena._time + 0.8
	var weather_end := from + (0.010 if reaches_goal else 0.008)
	var duration_scale: float = arena._hero.disaster_duration()
	arena._time = weather_end - 3.0 - 30.0 * duration_scale
	arena._regional_weather.start(arena, Storm.BLIZZARD, center)
	arena._time = weather_end - 2.0 - 20.0 * duration_scale
	arena._add_acid(center, false)
	arena._time = from - 0.75
	if finisher == "lightning":
		arena._add_lightning(center)
	else:
		var fire := SpellFireZone.new()
		fire.configure(1.0, 20, from - 0.99)
		fire.position = center
		arena.add_child(fire)
		arena._fire_zones.append(fire)
	arena._time = from
	arena._journal.values["max.snow"] = 179.990
	arena._journal.values["max.rain"] = 19.990
	arena._journal._streaks["max.rain"] = 19.990
	arena._physics_process(0.016)
	_check(arena._settlement_won, "scheduled final hit wins while the player survives: " + label)
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	var elapsed := weather_end - from
	_check(absf(float(saved.career.get("max.snow", 0.0)) - 179.990 - elapsed) < 0.000001
		and absf(float(saved.career.get("max.rain", 0.0)) - 19.990 - elapsed) < 0.000001,
		"settlement saves the expiring weather overlap exactly once: " + label)
	_check((saved.achievement_states.get("snow", 0) == 1) == reaches_goal
		and (saved.achievement_states.get("acid", 0) == 1) == reaches_goal,
		"weather achievements unlock only at their thresholds: " + label)
	await _cleanup(arena)


func _lava_reflection_stops_casting(abyss: bool) -> void:
	var arena := _fixture("lava-reflect-%s" % abyss, abyss, Biomes.WASTES)
	await physics_frame
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 500
	boss.position = Vector3(48, 0, 48)
	arena._boss_intro = 0.0
	arena._build.weapons.assign({Build.ICE: 1})
	var lava := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	arena._player.position = lava
	arena._spawn(&"troll", lava + Vector3.RIGHT * 2.0)
	arena._physics_process(1.0 / 60.0)
	_check(arena._player.hp == 89 and arena._final_cleared, "terrain lava reflects actual damage and finishes the last 500 HP")
	if abyss:
		_check(not arena._run_finished and arena._shots.size() == 3, "abyss continues to fire after terrain reflection clears the boss")
	else:
		_check(arena._settlement_won and arena._shots.is_empty(), "standard victory from lava reflection does not publish a new ice volley")
	await _cleanup(arena)


func _spell_settlement_stops_pending_work(abyss: bool) -> void:
	var arena := _fixture("spell-stops-%s" % abyss, abyss, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	var impact: Vector3 = Ruins.PUDDLES[0]
	boss.hp = 40
	boss.position = impact
	boss.stun_time = 5.0
	arena._boss_intro = 0.0
	arena._player.hp = 50
	arena._player.stun_time = 1.0
	arena._build.weapons[Build.FIRE] = 8
	arena._build.passives[Build.CORE] = 6
	arena._build.passives[Build.FANG] = 5
	arena._build.perks.append(Build.STEAM_BURST)
	var distant := Vector3(120, 0, 120)
	arena._spawn_shot(Build.ARCANE, null, Vector3.RIGHT)
	var waiting: Variant = arena._shots.back()
	waiting.view.position = distant + Vector3.UP * 0.57
	var friendly_view: Node3D = waiting.view
	var launch: Vector3 = waiting.view.position
	_check(arena._enemy_director.launch_bolt(arena, distant, Vector3.RIGHT, 9, Color.RED), "a hostile bolt is already airborne")
	var hostile_view: Node3D = arena._enemy_director._bolts.back().view
	arena._fire_burst.append(arena._time + 0.5)
	arena._spawn_shot(Build.FIRE, boss, Vector3.RIGHT)
	arena._shots.back().view.position = impact + Vector3(-0.10, 0.57, 0.0)
	var fire := SpellFireZone.new()
	fire.configure(8.0, 15, arena._time - 1.0)
	fire.position = distant
	arena.add_child(fire)
	arena._fire_zones.append(fire)
	arena._elemental._add_field(arena, distant, 1.0, 2.0, 10)
	var field: Variant = arena._elemental._fields.back()
	field.tick_at = arena._time
	var next_tick: float = field.tick_at
	arena._physics_process(1.0 / 60.0)
	_check(arena._final_cleared, "the actual fireball collision defeats Wrath")
	if abyss:
		_check(not arena._run_finished and arena._player.hp == 54, "the finishing hit still heals if Abyss continues")
		_check(waiting.view.position != launch and field.tick_at > next_tick and fire._next_tick == 2.0, "Abyss continues advancing pending spells")
		_check(friendly_view.is_visible_in_tree() and hostile_view.is_visible_in_tree()
			and not arena._fire_burst.is_empty(), "unfinished Abyss preserves both flying projectiles and the scheduled burst")
		_check(arena._fire_zones.size() == 2 and not arena._combos._clouds.is_empty(), "Abyss can still create fire and steam")
	else:
		_check(arena._settlement_won and arena._player.hp == 54 and arena._hud.status.text.contains("生命 54"), "the standard settlement and HUD include healing from the finishing hit exactly once")
		_check(arena._shots.is_empty() and arena._enemy_director._bolts.is_empty() and arena._fire_burst.is_empty()
			and not friendly_view.is_visible_in_tree() and not hostile_view.is_visible_in_tree(),
			"the finishing projectile retires all flying shots and offloads the unsent burst")
		_check(field.tick_at == next_tick and fire._next_tick == 1.0, "settlement stops the pending fire and holy fields")
		_check(arena._fire_zones.is_empty() and not fire.is_visible_in_tree() and arena._combos._clouds.is_empty(), "settlement hides the existing fire and does not create fire or steam")
	await _cleanup(arena)


func _holy_field_settlement(abyss: bool) -> void:
	var arena := _fixture("holy-field-finish-%s" % abyss, abyss, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.phase = 3
	boss.hp = 5
	boss.position = Vector3(140.0, 0.0, 140.0)
	var puddle := Vector3(150.0, 0.0, 140.0)
	var spells: Variant = arena._elemental
	spells._add_field(arena, puddle, 1.2, 4.0, 0, 100)
	var water: Node3D = spells._fields.back().view
	var previous := arena.get_children()
	spells._cast_holy_zone(arena, boss.position)
	var holy: Variant = spells._fields.back()
	var zone: Node3D = holy.view
	var pillar: Node3D
	for child in arena.get_children():
		if child is Sprite3D and child not in previous:
			pillar = child
	arena._build.weapons[Build.CURSE] = 1
	spells._cast_curses(arena)
	var curse: Node3D = spells._curses.back()
	arena._tick_orbiters()
	var arcane: Node3D = arena._orbiters.back()
	_check(is_instance_valid(pillar) and spells.is_spell_water(puddle, arena._time), "the fixture creates the real holy pillar and conductive water")
	arena._time = holy.tick_at
	spells.advance(arena, 0.0)
	_check(arena._final_cleared and arena._run_finished != abyss, "a real holy-zone tick defeats the final boss")
	_check(spells.is_spell_water(puddle, arena._time) == abyss, "temporary water still conducts only while the battle continues")
	for view in [water, zone, pillar, curse, arcane]:
		if is_instance_valid(view):
			_check(view.is_visible_in_tree() == abyss, "persistent spell art follows battle settlement rather than the boss defeat alone")
	if not abyss:
		_check(arena._settlement_won and arena._journal.committed, "the damaging tick still records the victory")
		_check(spells._fields.is_empty() and spells._curses.is_empty() and arena._orbiters.is_empty(),
			"settlement retires persistent field and orbit state")
	await _cleanup(arena)


func _shatter_settlement() -> void:
	var arena := _fixture("shatter-finisher", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.phase = 3
	boss.hp = 5
	boss.position = arena._player.position
	arena._update_camera(1.0)
	var spells: Variant = arena._elemental
	_check(spells._freeze_screen(arena) and spells._frozen.size() >= 2, "absolute zero schedules the boss and other shatters")
	arena._time += 2.0
	spells.advance(arena, 0.0)
	_check(arena._settlement_won and arena._journal.committed and spells._frozen.is_empty(),
		"the first finishing shatter still saves victory and cancels every pending shatter")
	await _cleanup(arena)


func _fireball_indirect_impact_settles(wall: bool) -> void:
	var arena := _fixture("fireball-wall" if wall else "fireball-expiry", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	boss.phase = 3
	boss.hp = 5
	var at := Vector3(120.0, 0.0, 120.0)
	boss.position = at + Vector3.RIGHT * 0.9
	arena._build.weapons[Build.FIRE] = 8
	arena._build.passives[Build.CORE] = 6
	arena._spawn_shot(Build.FIRE, boss, Vector3.BACK)
	var shot: Variant = arena._shots.back()
	var view: Node3D = shot.view
	view.position = at + Vector3.UP * 0.57
	if wall:
		arena._crowd_static_rays = true
		arena._world.block(at + Vector3(0, 0.6, 0.36), Vector3(0.7, 1.2, 0.10), Color.DIM_GRAY, true)
		_check(arena._wall_contact(view.position, view.position + Vector3.BACK * 0.575).is_finite(),
			"wall branch hits static cover before the end of flight")
	else:
		shot.remaining = 0.02
	arena._tick_shots(0.05)
	_check(arena._settlement_won and arena._journal.committed and arena._shots.is_empty()
		and not view.is_visible_in_tree() and arena._fire_zones.is_empty(),
		"an indirect fireball kill recycles the already-finishing shot once and leaves no new fire")
	await _cleanup(arena)


func _last_fire_tick_settles() -> void:
	var arena := _fixture("last-fire-tick", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 5
	var last := SpellFireZone.new()
	last.configure(1.0, 20, arena._time)
	last.position = boss.position
	arena.add_child(last)
	arena._fire_zones.append(last)
	arena._time += 1.0
	arena._tick_fire_zones()
	_check(arena._settlement_won and arena._fire_zones.is_empty() and not last.is_visible_in_tree(), "the final tick can end the run while retiring its own fire area")
	await _cleanup(arena)


func _chain_settlement_stops_jumps() -> void:
	var arena := _fixture("chain-stops", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 10
	boss.position = Vector3(120, 0, 120)
	var nearby: Node = arena._spawn(&"troll", boss.position + Vector3.RIGHT * 2.0)
	arena._build.weapons[Build.CHAIN] = 8
	arena._elemental._cast_chain(arena, boss)
	_check(arena._settlement_won and nearby.hp == nearby.max_hp and nearby.stun_time == 0.0, "a finishing chain stops before applying crowd control to its next target")
	await _cleanup(arena)


func _timed_meshes_settlement(abyss: bool) -> void:
	var arena := _fixture("timed-meshes-%s" % abyss, abyss, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 10
	var at := Vector3(100, 0, 100)
	arena._elemental._draw_arc(arena, at, at + Vector3.RIGHT * 2.0)
	var chain := arena.get_child(-1) as MeshInstance3D
	arena._show_water_net(at)
	var water_net := arena.get_child(-1) as MeshInstance3D
	arena._enemy_director._add_attack(arena, at, 0.9, 0.0, 0.0, 30, false)
	arena._enemy_director.advance_attacks(arena, 0.0)
	var rock := arena.get_child(-1) as MeshInstance3D
	_check(chain.visible and water_net.visible and rock.visible and rock != water_net,
		"real chain beam, water-net ring and troll impact are still live before the last blow")
	var campfire: Node3D = arena._campfire_fx
	arena._damage_enemy(boss, 100)
	if abyss:
		_check(arena._final_cleared and not arena._run_finished and chain.visible and water_net.visible and rock.visible,
			"an Abyss boss kill leaves battle visuals running until the expedition really ends")
		arena._time = arena.ABYSS_LIMIT
		arena._physics_process(0.0)
	_check(arena._settlement_won and not chain.visible and not water_net.visible and not rock.visible,
		"settlement hides live chain, water-net and troll impact meshes immediately (abyss=%s)" % abyss)
	_check(chain.is_queued_for_deletion() and water_net.is_queued_for_deletion() and rock.is_queued_for_deletion(),
		"retired meshes do not wait for their paused timers to be freed")
	_check(campfire.visible and not campfire.is_queued_for_deletion(), "retiring timed impact meshes does not remove the permanent campfire")
	await _cleanup(arena)


func _final_trade(revive: bool, leave := "") -> void:
	var arena := _fixture(("trade-revive" if revive else "trade") + leave, false, Biomes.WOODS)
	arena._daily_day = "2026-11-22"
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	arena._damage_enemy(boss, 100000)
	_defeat_elements(arena, boss)
	arena._damage_enemy(boss, 100000)
	boss.hp = 100
	boss.position = arena._player.position
	arena._player.hp = 1
	arena._has_revival = revive
	var meteor: Node = arena._add_meteor(arena._player.position)
	meteor.advance(meteor.started_at + meteor._age + 3.0)
	_check(boss.hp == 0 and arena._player.hp == 0, "the same real meteor downs both the player and the final boss")
	_check(arena._final_defeated and not arena._run_finished and not arena._final_cleared, "the final kill remains unqualified until player death is resolved")
	var survivor: Node = arena._spawn(&"skeleton", Vector3(3, 0, 0))
	arena._build.passives[Build.FANG] = 5
	arena._build.weapons[Build.HOLY] = Build.WEAPON_CAP
	arena._deal_spell_damage(survivor, 100, Build.HOLY)
	_check(arena._player.hp == 0, "neither holy kill healing nor life steal can revive a downed player")
	if leave.is_empty():
		arena._physics_process(0.1)
	else:
		_check(arena._save_before_leaving(leave == "menu") == (leave == "close"), "early desktop closure saves without opening the ending; navigation waits for the ending")
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	var won := int(saved.career.get("total.wins", 0)) == 1
	_check(won == revive and bool(saved.daily_results.get(arena._daily_day, {}).get("won", false)) == revive, "career and daily result agree with revival")
	_check(saved.true_ending == revive and saved.gareth_armor == revive and arena._ending.visible == (revive and leave != "close"), "a qualified defeat unlocks the ending, and only desktop closure skips playback")
	_check(saved.stardust == (550 if revive else 150) and saved.revivals == int(revive), "both unlock bonus and cross use are settled once")
	_check(arena._run_finished and arena._settlement_won == revive and arena._player.hp == (50 if revive else 0) and arena._hud._result_title.text.contains("通关") == revive, "settlement panel follows actual surviving player state")
	_check(arena._hud._result_stats.text.contains("倒下原因 · 陨石直击") == not revive, "lethal impact is shown only when revival did not save the player")
	_check(arena._journal.damage_taken.get(&"meteor_impact", 0) == 1, "a lethal meteor records one point of actual damage even if the player revives")
	if leave.is_empty():
		await _save_warning(4 + int(revive))
	await _cleanup(arena)


func _rush_result(beats_timer: bool) -> void:
	var arena := _fixture("rush-win" if beats_timer else "rush-timeout", false, Biomes.WOODS)
	arena._rush = true
	arena._time = arena.RUSH_ARRIVAL - 0.01
	arena._tick_boss(0.0)
	arena._update_hud()
	var status: Label = arena._hud.status
	_check(arena._final_boss == null and status.text.contains("用时 09:59 · 剩余 05:01"), "rush shows the deadline before the boss arrives")
	arena._time = arena.RUSH_ARRIVAL
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(arena._final_boss != null and status.text.contains("用时 10:00 · 剩余 05:00"), "rush marks the real ten-minute arrival with five minutes remaining")
	var visible_width: float = arena._hud._left_status_panel.size.x - 6.0
	var font := status.get_theme_font("font")
	for line: String in status.text.split("\n"):
		_check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, status.get_theme_font_size("font_size")).x <= visible_width, "rush status fits the regular left panel")
	await process_frame
	var guide_bottom: float = arena._hud.guide.get_global_rect().end.y
	var panel_bottom: float = arena._hud._left_status_panel.get_global_rect().end.y
	_check(guide_bottom <= panel_bottom, "the extra rush line leaves guidance inside the panel (%s <= %s)" % [guide_bottom, panel_bottom])
	arena._hud.set_shadow_step(true, 0.0, false, true)
	await process_frame
	_check(arena._hud._shadow_step.get_global_rect().end.y <= arena._hud._left_status_panel.get_global_rect().end.y and arena._hud._shelter_panel.get_global_rect().end.y < arena._hud._waiting_chest_panel.get_global_rect().position.y, "speed trial can fit Shadow Step, shelter and a waiting chest without overlap")
	arena._time = arena.RUSH_LIMIT - 0.01
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(status.text.contains("剩余 00:01"), "a still-playable final fraction never displays zero remaining")
	if beats_timer:
		var boss: Wrath = arena._final_boss
		arena._damage_enemy(boss, 100000)
		_defeat_elements(arena, boss)
		arena._damage_enemy(boss, 100000)
		arena._damage_enemy(boss, 100000)
	else:
		arena._hurt_player(7)
		arena._physics_process(0.1)
		_check(arena._time == arena.RUSH_LIMIT, "rush settlement clamps the 15-minute deadline")
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(arena._run_finished and arena._settlement_won == beats_timer and saved.true_ending == beats_timer, "rush requires a qualified kill before the deadline")
	_check(int(saved.career.get("max.win_rush", 0)) == int(beats_timer), "rush achievement matches actual settlement")
	_check(not arena._hud._result_stats.text.contains("倒下原因"), "a timeout does not attribute the loss to a previous hit")
	_check(arena._hud._result_title.text.contains("超时") == not beats_timer and not status.text.contains("剩余"), "only a deadline loss shows timeout and settlement removes the live clock")
	await _cleanup(arena)


func _rush_frost_unlock(biome: StringName, alive: bool, block_save: bool) -> void:
	var arena := _fixture("rush-survival-%s-%s-%s" % [biome, alive, block_save], false, biome)
	arena._rush = true
	arena._time = arena.RUSH_LIMIT - 1.0 / 120.0
	arena._player.hp = 1 if alive else 0
	var saved := Profile.new()
	saved.load_from(arena.profile_path)
	_check(Characters.AISHA not in saved.unlocked_characters, "the reserve roster starts without Aisha")
	var staging: String = arena.profile_path + ".tmp"
	if block_save:
		_check(DirAccess.make_dir_absolute(staging) == OK, "force a timeout settlement write failure")
	arena._physics_process(1.0 / 60.0)
	_check(arena._run_finished and not arena._settlement_won and not arena._dragon_started,
		"surviving a Rush timeout is still a loss and never spawns a new dragon")
	if block_save:
		saved.load_from(arena.profile_path)
		_check(not arena._journal.committed and Characters.AISHA not in saved.unlocked_characters,
			"the survivor unlock is not persisted independently of its failed settlement")
		_check(DirAccess.remove_absolute(staging) == OK and arena._save_before_leaving(false), "retry the exact timeout settlement")
	saved.load_from(arena.profile_path)
	var backup := Profile.new()
	backup.load_from(arena.profile_path + Profile.BACKUP_SUFFIX)
	var qualifies := biome == Biomes.FROST and alive
	_check(arena._journal.committed and (Characters.AISHA in saved.unlocked_characters) == qualifies
		and (Characters.AISHA in backup.unlocked_characters) == qualifies,
		"only a Frost survivor unlocks Aisha in both saves at Rush timeout (%s, alive=%s, retry=%s)" % [biome, alive, block_save])
	_check(not saved.true_ending and int(saved.career.get("max.win_rush", 0)) == 0,
		"the survivor unlock does not grant victory progress")
	await _cleanup(arena)


func _simultaneous() -> void:
	var arena := _fixture("two-bosses", false, Biomes.WOODS)
	arena._time = 480.0
	arena._tick_boss(0.0)
	var early: Node = arena._boss
	arena._time = 1200.0
	arena._tick_boss(0.0)
	_check(arena._active_bosses.size() == 3 and arena._boss == arena._final_boss, "unbeaten earlier boss does not prevent final spawn")
	arena._damage_enemy(early, 10000)
	_check(arena._active_bosses.size() == 2 and arena._profile.stardust == 50, "earlier boss pays its immediate reward while final remains active")
	var final: Wrath = arena._final_boss
	arena._damage_enemy(final, 3000)
	arena._wet_cultist_kills = arena.RAIN_HUNT_GOAL
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(arena._boss == arena._witch and arena._hud._boss_banner.text.contains("瘟疫女巫"), "late witch still gets an arrival banner")
	_check(arena._hud._boss_title.text.contains("荒野之怒") and arena._hud._boss_hint.text.contains("依序击破"), "the final boss retains its bar and element objective while another boss arrives")
	arena._player.hp = 0
	arena._physics_process(0.1)
	_check(arena._profile.stardust == 150 and not arena._profile.true_ending, "defeat includes base dust without paying the earlier boss twice")
	await _cleanup(arena)


func _shared_arrival() -> void:
	var arena := _fixture("shared-arrival", false, Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	arena._boss_intro = 0.0
	arena._wet_cultist_kills = arena.RAIN_HUNT_GOAL
	arena._time = 1200.0
	arena._tick_boss(0.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var banner: Label = hud._boss_banner
	_check(banner.visible and banner.text == "瘟疫女巫  ·  降临\n荒野之怒  ·  降临", "simultaneous introductions name both newcomers and omit the earlier dragon")
	_check(hud._boss_title.text.contains("荒野之怒") and arena._boss_intro == 1.0, "shared banner does not replace the final boss bar or extend slow motion")
	var font := banner.get_theme_font("font")
	_check(font.get_multiline_string_size(banner.text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, banner.get_theme_font_size("font_size")).y <= banner.size.y, "both banner lines fit the layout")
	arena._boss_intro = 0.60
	arena._update_camera(1.0)
	arena._update_hud()
	await _save_warning(3)
	arena._damage_enemy(arena._witch, 2000)
	arena._damage_enemy(arena._witch, 2000)
	arena._update_hud()
	_check(banner.visible and banner.text == "荒野之怒  ·  降临", "defeating one newcomer removes only their name from the shared banner")
	arena._boss_intro = 0.0
	arena._update_hud()
	_check(not banner.visible and hud._boss_title.text.contains("荒野之怒"), "end of introduction hides the banner but keeps the final boss bar")
	await _cleanup(arena)


func _last_newcomer_defeated() -> void:
	var arena := _fixture("newcomer-defeated", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	arena._boss_intro = 0.0
	arena._time += 1.0
	arena._wet_cultist_kills = arena.RAIN_HUNT_GOAL
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(arena._hud._boss_banner.text == "瘟疫女巫  ·  降临", "late newcomer does not repeat earlier introductions")
	arena._damage_enemy(arena._witch, 2000)
	arena._damage_enemy(arena._witch, 2000)
	arena._update_hud()
	_check(not arena._hud._boss_banner.visible and arena._hud._boss_title.text.contains("荒野之怒"), "defeating the only newcomer does not relabel an existing boss as arriving")
	await _cleanup(arena)


func _meteor_phase_limit() -> void:
	var arena := _fixture("meteor-phase", false, Biomes.WOODS)
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var boss: Wrath = arena._final_boss
	var center := Vector3(6, 0, 0)
	boss.position = center
	boss.hp = 7075
	var first: Node = arena._add_meteor(center)
	first.advance(first.started_at + first._age + 3.0)
	_check(boss.hp == 7000 and boss.phase == 2, "meteor stops at the 70 percent phase floor")
	var second: Node = arena._add_meteor(center)
	second.advance(second.started_at + second._age + 3.0)
	_check(boss.hp == 7000 and boss.invulnerable(), "an overlapping meteor cannot bypass the protected phase")
	await _cleanup(arena)


func _defeat_elements(arena: Node, boss: Wrath) -> void:
	for index in boss._order:
		var echo: Node = boss._elements[index]
		_check(echo.vulnerable, "next element is marked as vulnerable")
		arena._damage_enemy(echo, 800)


func _settlement_clears_boss_ground_effects(abyss: bool) -> void:
	var arena := _fixture("boss-ground-effects-%s" % abyss, abyss, Biomes.WASTES)
	var fire := BossFire.new()
	arena.add_child(fire)
	fire.configure(1.15, 5.0, 9, arena._time)
	arena._boss_fires.append(fire)
	var director: RefCounted = arena._enemy_director
	director._add_attack(arena, Vector3(6, 0, 0), 0.62, 0.0, 2.0, 8, true)
	var flame_ring: MeshInstance3D = director._attacks.back().view
	director._add_attack(arena, Vector3(8, 0, 0), 1.0, 1.0, 0.0, 8, false)
	var rock_ring: MeshInstance3D = director._attacks.back().view
	var pending := PoisonBottle.new()
	var active := PoisonBottle.new()
	for bottle in [pending, active]:
		bottle.position = Vector3(6, 0, 0)
		arena.add_child(bottle)
		bottle.configure(Vector3(2, 1, 0), arena._time if bottle == pending else arena._time - PoisonBottle.WARNING)
		arena._poison_bottles.append(bottle)
	active.advance(arena)
	_check(pending._bottle.is_visible_in_tree() and active._marker.is_visible_in_tree() and fire.active_ring().is_visible_in_tree(), "pending bottle, poison field and boss fire are live before settlement")
	arena._confirm_final_clear(false)
	if abyss:
		_check(not arena._run_finished and pending._bottle.is_visible_in_tree() and active._marker.is_visible_in_tree() and fire.active_ring().is_visible_in_tree(), "Abyss final kill alone leaves active encounters intact")
		_check(flame_ring.is_visible_in_tree() and rock_ring.is_visible_in_tree(), "Abyss keeps ordinary enemy ground attacks while the run continues")
		arena._player.hp = 0
		arena._finish_run(false)
	_check(arena._run_finished and arena._boss_fires.is_empty() and arena._poison_bottles.is_empty(), "actual settlement retires both kinds of ground effect")
	_check(not pending._bottle.is_visible_in_tree() and not active._marker.is_visible_in_tree() and not fire.is_visible_in_tree(), "actual settlement immediately hides all three world visuals")
	_check(director._attacks.is_empty() and not flame_ring.is_visible_in_tree() and not rock_ring.is_visible_in_tree(),
		"settlement hides elite fire and pending troll rock markers in the world viewport")
	await _cleanup(arena)


func _settlement_clears_live_boss_warnings(abyss: bool) -> void:
	var arena := _fixture("live-boss-warnings-%s" % abyss, abyss, Biomes.WASTES)
	var target: Vector3 = arena._player.position
	arena._spawn_boss(target + Vector3.RIGHT * 2.0)
	var demon: Node = arena._boss
	demon._begin_cone(target)
	var cone: Node3D = demon._cone
	arena._time = demon._breath_start
	demon._tick_cone(target)

	var lord := preload("res://game/gargoyle_lord.gd").new()
	lord.setup(arena)
	arena._register_boss(lord, target + Vector3.LEFT * 2.0)
	lord._aim = target
	lord._show_dive_ring()
	var dive: Node3D = lord._telegraph

	var colossus := preload("res://game/bosses/earth_colossus.gd").new()
	colossus.setup(arena)
	arena._register_boss(colossus, target + Vector3.FORWARD * 3.0)
	colossus._warn(target + Vector3.FORWARD * 5.0, 3.0, 0.0)
	colossus._impact_stomp()
	var shockwave: Node3D = colossus._stomp_wave
	colossus._warn(target, 3.0, 0.85)
	var stomp: Node3D = colossus._marker

	var witch := preload("res://game/bosses/plague_witch.gd").new()
	witch.setup(arena)
	arena._register_boss(witch, target + Vector3.RIGHT * 5.0)
	witch._blink_behind(target)
	var ambush: Node3D = witch.ambush_warning(arena._time)
	if ambush == null:
		_check(false, "fixture needs a clear spot for the Witch ambush")
		await _cleanup(arena)
		return

	var wrath := Wrath.new()
	wrath.setup(arena)
	arena._register_boss(wrath, target + Vector3.BACK * 3.0)
	_check(wrath._begin_barrage(target), "barrage has a live bolt reservation")
	var lanes: Node3D = wrath._barrage
	var markers: Array[Node3D] = [cone, dive, stomp, shockwave, ambush, lanes]
	_check(markers.all(func(mark: Node3D) -> bool: return mark.is_visible_in_tree()),
		"boss telegraphs and the burning cone are visible before settlement")
	arena._confirm_final_clear(false)
	if abyss:
		_check(markers.all(func(mark: Node3D) -> bool: return mark.is_visible_in_tree())
			and arena._enemy_director._reserved_bolts > 0, "Abyss does not cancel attacks before settlement")
		arena._player.hp = 0
		arena._finish_run(false)
	_check(markers.all(func(mark: Node3D) -> bool: return not mark.is_visible_in_tree())
		and arena._enemy_director._reserved_bolts == 0, "settlement immediately hides all live boss warnings and releases reserved bolts")
	await _cleanup(arena)


func _fixture(tag: String, abyss: bool, biome: StringName) -> Node:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://final-smoke-%s-%d.cfg" % [tag, OS.get_process_id()]
	DirAccess.remove_absolute(arena.profile_path)
	arena.abyss = abyss
	arena.biome = biome
	arena.run_seed_override = 2026
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._rng.seed = 2026
	return arena


func _cleanup(arena: Node) -> void:
	for suffix in ["", Profile.BACKUP_SUFFIX]:
		DirAccess.remove_absolute(arena.profile_path + suffix)
	arena.queue_free()
	paused = false
	await process_frame


func _preview(arena: Node, boss: Wrath) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	var offset := Vector3(4.0, 0, -1.2) - boss.position
	boss.position += offset
	for echo in boss._elements:
		echo.position += offset
	boss._update_focus()
	arena._boss_intro = 0.0
	arena._update_hud()
	arena._update_camera(1.0)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(args[0]) == OK, "final preview saved")


func _preview_barrage(arena: Node) -> void:
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	await _save_warning(1)


func _save_warning(slot: int) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[slot]) == OK, "boss warning preview saved")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition
