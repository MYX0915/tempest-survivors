extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Profile = preload("res://game/profile.gd")
const Dragon = preload("res://game/bosses/storm_dragon.gd")
const Witch = preload("res://game/bosses/plague_witch.gd")
const Poison = preload("res://game/bosses/poison_bottle.gd")
const Storm = preload("res://game/storm.gd")

var failures: Array[String] = []
var captures: Array[Image] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_dragon()
	await _test_dragon_lightning_source()
	await _test_frozen_dragon()
	await _test_dragon_dive_interrupt()
	await _test_dragon_dive_paralysis()
	await _test_dragon_dive_without_contact()
	await _test_dragon_dive_takeoff()
	await _test_dragon_dive_travel_deadline()
	await _test_dragon_back_hits()
	await _test_dragon_cues_with_final_boss()
	await _test_rite_region()
	await _test_rite_schedule_contention()
	await _test_rite_blocked_formation()
	await _test_witch()
	await _test_poison_boundaries_on_upgrade()
	await _test_witch_freeze_deadline(false)
	await _test_witch_freeze_deadline(true)
	await _test_frozen_rat()
	await _test_stunned_rat()
	await _test_witch_blink_cover()
	await _test_curse_with_final_boss()
	_write_montage()
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: dragon and rat freeze gates, ten independent strikes, bat summons, dive and breath, rain-rite spawns, witch attacks and rewards, correct settlement.")
	quit(0 if failures.is_empty() else 1)


func _test_dragon() -> void:
	var arena := await _fixture(Biomes.FROST)
	arena._time = 899.99
	arena._tick_boss(0.0)
	_check(not arena._dragon_started, "dragon does not appear early")
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon: Dragon = arena._boss
	if dragon == null:
		_check(false, "dragon spawns at 15:00 in Frost")
		await _cleanup(arena)
		return
	_check(dragon.hp == 5000 and arena._active_bosses.size() == 2 and dragon.airborne(), "dragon shares the field with an unbeaten regional boss")
	var old_speed := dragon._flight_speed()
	dragon.position = Vector3(-5.6, 0, 4.2)
	arena._player.position = Vector3(-3.0, 0, 4.2)
	arena._time = 904.0
	arena._tick_boss(0.0)
	_check(is_instance_valid(dragon._dive_marker) and dragon._dive_target == arena._player.position, "dive locks a large warning ring")
	dragon.position = dragon._dive_target
	arena._player.position += Vector3.BACK * 3.1
	arena._time = 905.3
	arena._tick_boss(1.0 / 60.0)
	_check(arena._player.hp == 100 and dragon._dive_marker == null, "leaving the warning dodges the dive")
	arena._time = 906.0
	arena._tick_boss(0.0)
	var bats := 0
	for enemy in arena._enemies:
		if enemy.kind == &"bat":
			bats += 1
	_check(bats == 4, "dragon summons four bats")
	for i in range(12):
		arena._time = 907.0 + i * 1.5
		dragon._tick_lightning()
	_check(arena._strikes.size() == 10 and dragon._bolts_left == 0, "dragon completes exactly ten independent random strikes per volley")
	_check(not arena._strikes[0].position.is_equal_approx(arena._strikes[1].position), "lightning comes down at distinct positions")
	arena._damage_enemy(dragon, 9000)
	_check(dragon.phase == 2 and dragon.hp == 2500 and is_equal_approx(dragon._flight_speed(), old_speed * 1.5), "enrage threshold and speed")
	arena._time = 930.0
	dragon._tick_lightning()
	_check(dragon._bolts_left == 9 and is_equal_approx(dragon._bolt_at, 930.75), "phase-two strikes are twice as frequent")
	arena._time = 931.0
	dragon.position = Vector3(-5.0, 0, 3.6)
	arena._player.position = dragon.position + Vector3.RIGHT * 4.0
	arena._tick_boss(0.0)
	_check(is_instance_valid(dragon._beam) and is_equal_approx(dragon._beam_end - dragon._beam_ignite, 2.0), "beam has a fixed two-second damage window")
	await _capture(arena)
	arena._time = dragon._beam_ignite + 0.01
	arena._tick_boss(0.0)
	_check(arena._player.hp == 55 and arena._journal.last_hit == &"dragon_breath", "beam deals 45 damage and identifies the actual attack")
	arena._player.position.z += 1.6
	arena._player.hurt_time = 0.0
	arena._time += 0.75
	arena._tick_boss(0.0)
	_check(arena._player.hp == 55, "lateral movement escapes a beam in progress")
	arena._damage_enemy(dragon, 2500)
	_check(_reward(arena, Build.STORM_EYE, 100, &"roland"), "dragon saves 100 dust and unlocks Roland")
	arena._player.hp = 0
	arena._physics_process(0.0)
	_check(arena._profile.stardust == 177, "settlement retains the full 100 dust without paying twice")
	await _cleanup(arena)


func _test_dragon_lightning_source() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon: Dragon = arena._boss
	arena._time = dragon._sweep_at
	dragon._tick_lightning()
	var strike: Node = arena._strikes.back()
	arena._damage_enemy(dragon, 99999)
	arena._damage_enemy(dragon, 99999)
	await process_frame
	_check(not is_instance_valid(dragon), "the dragon is freed before its warned lightning lands")
	arena._player.position = strike.position
	arena._player.hp = 1
	strike.advance(strike.started_at + strike.LEAD)
	_check(arena._player.hp == 0 and arena._journal.last_hit == &"dragon_lightning" and arena._journal.values.get("max.thunder_hits") == 1, "dragon's landing bolt keeps its source and still counts as a thunder hit")
	arena._resolve_downed_player()
	_check(arena._hud._result_stats.text.contains("倒下原因 · 风暴巨龙落雷"), "settlement distinguishes dragon lightning from natural thunder")
	await _cleanup(arena)


func _test_frozen_dragon() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	dragon.position = Vector3(2, 0, 0)
	arena._time = 906.0
	_check(arena._elemental._freeze_screen(arena) and dragon.frozen_until == 908.0, "Absolute Zero freezes the dragon")
	arena._tick_boss(1.0 / 60.0)
	_check(arena._strikes.is_empty() and dragon._bats_at == 906.0 and dragon._dive_marker == null, "a frozen dragon neither starts a lightning volley nor summons or dives")
	var frozen_position := dragon.position
	dragon.advance(Vector3.ZERO, 0.0, 2.0)
	arena._time = dragon.frozen_until - 0.01
	arena._tick_boss(1.0 / 60.0)
	_check(dragon.position == frozen_position, "the dragon does not resume flight before thaw when stun has expired")
	arena._time = 908.0
	dragon.stun_time = 0.0
	arena._tick_boss(1.0 / 60.0)
	_check(arena._strikes.size() == 1 and dragon._bats_at == 927.0 and is_instance_valid(dragon._dive_marker), "dragon resumes normal attacks on thaw")
	arena._elemental._freeze_screen(arena)
	arena._time = 909.5
	arena._tick_boss(1.0 / 60.0)
	_check(arena._strikes.size() == 2 and dragon._bolts_left == 8, "an already started lightning volley keeps its cadence during freeze")
	await _cleanup(arena)


func _test_dragon_dive_interrupt() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	dragon.position = Vector3.RIGHT * 4.0
	arena._time = 904.0
	dragon.tick(0.0, arena._player.position)
	var original: Node3D = dragon._dive_marker
	var original_deadline := dragon._dive_arrive
	arena._time = 904.5
	_check(arena._elemental._freeze_screen(arena) and dragon.frozen_until == 906.5, "the dragon is frozen after it locks the dive warning")
	dragon.tick(0.0, arena._player.position)
	_check(dragon._dive_marker == null and original.is_queued_for_deletion() and not original.visible and dragon.attack_hint().is_empty(), "an interrupted dive clears its terrain warning and attack hint immediately")
	arena._time = original_deadline + 1.06
	dragon.tick(1.0 / 60.0, arena._player.position)
	_check(arena._player.hp == 100 and dragon.position == Vector3.RIGHT * 4.0, "the old deadline cannot damage the player while the dragon is frozen away from the warning center")
	arena._time = dragon.frozen_until
	dragon.advance(Vector3.ZERO, 0.0, 2.0)
	arena._player.position = Vector3.BACK * 1.1
	dragon.tick(0.0, arena._player.position)
	_check(is_instance_valid(dragon._dive_marker) and dragon._dive_target == arena._player.position and is_equal_approx(dragon._dive_arrive, arena._time + 1.25), "thaw locks the player's new position and gives a full warning")
	await _cleanup(arena)


func _test_dragon_dive_paralysis() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	var takeoff := Vector3.RIGHT * 4.0
	dragon.position = takeoff
	arena._time = 904.0
	dragon.tick(0.0, arena._player.position)
	arena._time = dragon._dive_arrive + 1.0 / 60.0
	dragon.tick(1.0 / 60.0, arena._player.position)
	var interrupted_at := dragon.position
	_check(interrupted_at.x < takeoff.x and is_instance_valid(dragon._dive_marker), "the dive is already moving when the bolt lands")
	var strike: Node = arena._add_lightning(interrupted_at)
	strike.advance(strike.started_at + strike.LEAD)
	_check(dragon.stun_time == 1.0 and dragon.frozen_until == 0.0, "the bolt inflicts ordinary paralysis, not freeze")
	arena._time += 1.0 / 60.0
	dragon.tick(1.0 / 60.0, arena._player.position)
	_check(dragon._dive_marker == null and dragon.position == interrupted_at and arena._player.hp == 100, "paralysis interrupts the dive already in flight without moving it or damaging the player")
	await _cleanup(arena)


func _test_dragon_dive_without_contact() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	dragon.position = Vector3.RIGHT * 40.0
	arena._time = 904.0
	dragon.tick(0.0, arena._player.position)
	var deadline := dragon._dive_arrive
	for i in range(64):
		arena._time = deadline + i / 60.0
		dragon.tick(1.0 / 60.0, arena._player.position)
	_check(dragon.position.distance_to(arena._player.position) > 10.0 and dragon._dive_marker == null and arena._player.hp == 100, "an unreachable dive expires with no impact at the locked point")
	dragon.position = Vector3.RIGHT * 4.0
	arena._time = dragon._dive_at
	dragon.tick(0.0, arena._player.position)
	deadline = dragon._dive_arrive
	for i in range(30):
		arena._time = deadline + i / 60.0
		dragon.tick(1.0 / 60.0, arena._player.position)
		if dragon._dive_marker == null:
			break
	_check(dragon._dive_marker == null and arena._player.hp == 55 and arena._journal.last_hit == &"dragon_dive", "a dive that actually reaches the locked point still deals its original damage once")
	await _cleanup(arena)


func _test_dragon_dive_takeoff() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	var target: Vector3 = arena._player.position
	var origin := target + Vector3.RIGHT * 4.0
	const STEP := 1.0 / 60.0
	dragon.position = origin
	dragon._warn_dive(target)
	arena._time = dragon._dive_arrive
	dragon.tick(STEP, target)
	_check(dragon.position.is_equal_approx(origin) and is_instance_valid(dragon._dive_marker),
		"the step ending at takeoff is still all warning, with no dive travel")
	dragon.position = origin
	arena._time = dragon._dive_arrive + STEP * 0.5
	dragon.tick(STEP, target)
	_check(dragon.position.is_equal_approx(origin + Vector3.LEFT * (18.0 * STEP * 0.5)),
		"the takeoff step advances only the portion after warning")
	await _cleanup(arena)


func _test_dragon_dive_travel_deadline() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	var target: Vector3 = arena._player.position
	const STEP := 1.0 / 60.0
	for scenario in [
		[0.0, 0.35, STEP, true],
		[STEP - 0.004, 0.25, 0.004, false],
		[STEP - 0.004, 0.17, 0.004, true],
		[STEP + 0.004, 0.09, 0.0, false],
	]:
		arena._time = dragon._dive_at
		dragon._warn_dive(target)
		var distance: float = scenario[1]
		dragon.position = target + Vector3.RIGHT * distance
		var marker := dragon._dive_marker
		arena._player.hp = 100
		arena._player.hurt_time = 0.0
		arena._time = dragon._dive_arrive + Dragon.DIVE_TRAVEL_SECONDS + scenario[0]
		dragon.tick(STEP, target)
		var expected_hp := 55 if scenario[3] else 100
		_check(arena._player.hp == expected_hp, "the dragon only hits if the unexpired part of the step reaches the dive target")
		_check(dragon._dive_marker == null and not marker.visible and marker.is_queued_for_deletion(), "the final dive step clears the warning at contact or timeout")
		var travelled := distance - dragon.position.distance_to(target)
		_check(absf(travelled - scenario[2] * 18.0) < 0.001, "only the portion of the final step inside the flight window adds dive travel")
	await _cleanup(arena)


func _test_witch_freeze_deadline(second_phase: bool) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var witch := Witch.new()
	witch.setup(arena)
	arena._register_boss(witch, Vector3.RIGHT * 2.0)
	if second_phase:
		arena._damage_enemy(witch, 2000)
		witch._fog_at = INF
		witch._blink_behind(arena._player.position)
		_check(is_instance_valid(witch._ambush), "an ambush was locked before freezing")
		arena._player.position = witch._ambush.position.slide(Vector3.UP)
	_check(arena._elemental._freeze_screen(arena) and witch.frozen_until > arena._time, "Absolute Zero freezes the witch")
	witch.advance(Vector3.ZERO, 0.0, 2.0)
	arena._time = witch.frozen_until - 0.01
	var origin := witch.position
	witch._rats_at = arena._time
	witch._bottle_at = arena._time
	witch._blink_at = arena._time
	witch.tick(1.0 / 60.0, arena._player.position)
	_check(witch.position == origin and witch._rats.is_empty() and arena._poison_bottles.is_empty()
		and witch._ambush == null, "an active freeze stops new spells and relocation even after stun runs down")
	if second_phase:
		_check(arena._player.hp == 70, "the already locked ambush resolves once while frozen")
	else:
		_check(arena._player.hp == 100, "a first-stage frozen Witch starts no attacks")
	arena._time = witch.frozen_until
	witch.tick(0.0, arena._player.position)
	if second_phase:
		_check(is_instance_valid(witch._ambush) and is_equal_approx(witch._ambush_at - arena._time, 0.52), "thaw allows a fresh full blink telegraph")
	else:
		_check(not witch._rats.is_empty() and arena._poison_bottles.size() == 1, "thaw releases the due summons and poison bottle")
	await _cleanup(arena)


func _test_frozen_rat() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var witch := Witch.new()
	witch.setup(arena)
	arena._register_boss(witch, Vector3(2, 0, 0))
	witch._summon_rats()
	var rat := witch._rats[0]
	rat.position = arena._player.position
	arena._elemental._freeze_screen(arena)
	_check(rat.frozen_until == 2.0, "the close plague rat is frozen before contact")
	witch.tick(1.0 / 60.0, arena._player.position)
	_check(arena._player.hp == 100 and rat.cooldown == 0.0, "a frozen plague rat neither bites nor spends its attack cooldown")
	rat.advance(Vector3.ZERO, 0.0, 2.0)
	rat.position = arena._player.position + Vector3.RIGHT * 0.4
	var frozen_position := rat.position
	arena._time = rat.frozen_until - 0.01
	witch.tick(1.0 / 60.0, arena._player.position)
	_check(rat.position == frozen_position and arena._player.hp == 100 and rat.cooldown == 0.0, "plague rat waits for thaw before walking or biting")
	rat.position = arena._player.position
	arena._time = rat.frozen_until
	witch.tick(1.0 / 60.0, arena._player.position)
	_check(arena._player.hp == 95, "the plague rat can bite again on thaw")
	await _cleanup(arena)


func _test_stunned_rat() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var witch := Witch.new()
	witch.setup(arena)
	arena._register_boss(witch, Vector3(8, 0, 0))
	witch._summon_rats()
	var rat := witch._rats[0]
	rat.position = arena._player.position
	arena._build.perks.append(Build.EARTH_SURGE)
	var centers: Array[Vector3] = [rat.position]
	arena._combos.quake_water(arena, centers)
	_check(rat.hp == 5 and rat.stun_time == 1.5 and rat.frozen_until == 0.0, "the geyser stuns the rat without damage or freeze")
	arena._time = 0.75
	witch._tick_rats(0.75, arena._player.position)
	_check(arena._player.hp == 100 and rat.cooldown == 0.0, "a stunned rat cannot bite in reach or spend its cooldown")
	arena._time = 1.5
	witch._tick_rats(0.75, arena._player.position)
	_check(rat.stun_time == 0.0 and arena._player.hp == 100 and rat.cooldown == 0.0, "the last controlled step does not bite")
	arena._time += 1.0 / 60.0
	witch._tick_rats(1.0 / 60.0, arena._player.position)
	_check(arena._player.hp == 95 and rat.cooldown == 0.8, "after the stun the rat resumes biting")
	await _cleanup(arena)


func _test_dragon_back_hits() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	dragon.position = Vector3(128, 0, 128)
	dragon.combat_facing = Vector3.RIGHT
	var front := dragon.position + Vector3.RIGHT * 1.5
	var rear := dragon.position + Vector3.LEFT * 1.5
	_dragon_projectile(arena, dragon, front, rear)
	_check(dragon.hp == 4985 and arena._journal.values.get("total.dragon_back", 0) == 0, "a front hit does not count after the caster moves behind")
	var prior: int = arena._journal.values.get("total.dragon_back", 0)
	_dragon_projectile(arena, dragon, rear, front)
	_check(dragon.hp == 4970 and arena._journal.values.get("total.dragon_back", 0) == prior + 1, "a rear hit counts after the caster moves in front")
	arena._damage_area(dragon.position + Vector3.LEFT, 1.25, 5, Build.FIRE)
	_check(arena._journal.values.get("total.dragon_back", 0) == 2, "an area hit uses its rear blast center while the caster is in front")
	arena._player.position = rear
	arena._damage_area(dragon.position + Vector3.RIGHT, 1.25, 5, Build.FIRE)
	arena._damage_area(dragon.position, 1.25, 5, Build.FIRE)
	arena._damage_enemy(dragon, 10, true, &"thunder")
	_check(dragon.hp < 4970 and arena._journal.values.get("total.dragon_back", 0) == 2, "front blasts, centered areas and natural disasters are not rear hits")
	arena._build.weapons[Build.FIRE] = 1
	prior = arena._journal.values.get("total.dragon_back", 0)
	_dragon_projectile(arena, dragon, rear, front, Build.FIRE)
	_check(arena._journal.values.get("total.dragon_back", 0) == prior + 1, "a direct fireball retains its approach even though its blast is centered on the dragon")
	for i in range(47):
		arena._damage_area(dragon.position + Vector3.LEFT, 1.25, 1, Build.FIRE)
	arena._finish_run()
	var rebuilt := Profile.new()
	rebuilt.load_from(arena.profile_path)
	_check(rebuilt.achievement_states.get("dragon_scale", 0) == 1, "50 actual rear hits unlock Dragon Scale in the reloaded profile")
	await _cleanup(arena)


func _dragon_projectile(arena: Node, dragon: Dragon, launch: Vector3, caster_at_impact: Vector3, id := Build.ARCANE) -> void:
	arena._player.position = launch
	arena._spawn_shot(id, dragon, launch.direction_to(dragon.position))
	arena._player.position = caster_at_impact
	for i in range(10):
		arena._tick_shots(1.0 / 60.0)


func _test_dragon_cues_with_final_boss() -> void:
	var arena := await _fixture(Biomes.FROST)
	arena._time = 900.0
	arena._tick_boss(0.0)
	var dragon := arena._boss as Dragon
	arena._time = 1200.0
	arena._tick_boss(0.0)
	var wrath: Node3D = arena._final_boss
	arena._damage_enemy(wrath, 5000)
	dragon.position = Vector3(-5.0, 0.0, 3.6)
	arena._player.position = dragon.position + Vector3.RIGHT * 4.0
	dragon._warn_dive(arena._player.position)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var cue := hud.find_child("SecondaryBossAttack", true, false) as Label
	if not is_instance_valid(cue):
		_check(false, "a concurrent dragon attack has a secondary warning label")
		await _cleanup(arena)
		return
	_check(hud._boss_title.text.contains("荒野之怒") and hud._boss_hint.text.contains("依序击破"), "the main boss keeps its health and current objective")
	_check(cue.visible and cue.text == "风暴巨龙 · 俯冲：离开落点圈", "the dragon dive tells the player how to dodge")
	arena._time = dragon._dive_arrive + 0.01
	dragon.position = dragon._dive_target
	arena._player.position += Vector3.BACK * 3.1
	dragon._tick_dive(0.01)
	arena._update_hud()
	_check(not cue.visible, "the dive text disappears when the landing resolves")
	arena._damage_enemy(dragon, 2500)
	dragon._begin_beam(arena._player.position)
	arena._boss_intro = 0.0
	arena._update_hud()
	_check(cue.visible and cue.text == "风暴巨龙 · 吐息：横向离开光束", "breath warning identifies its boss and direction to dodge")
	_check(cue.get_rect().end.y <= hud._boss_hint.get_rect().position.y, "the dragon cue uses a separate row above the main objective")
	await _capture_dragon_cue(arena, "regular")
	Input.action_press(&"build")
	arena._update_hud()
	_check(not cue.visible and hud._boss_compact.text.contains("横向离开光束") and hud._boss_compact.text.contains("依序击破"), "equipment view keeps both instructions")
	_check(hud._boss_compact.get_minimum_size().x <= 472.0, "both compact instructions fit within the 480-pixel layout")
	await _capture_dragon_cue(arena, "equipment")
	Input.action_release(&"build")
	arena._time = dragon._beam_ignite
	dragon._tick_beam(arena._player.position)
	arena._update_hud()
	_check(cue.visible, "the warning remains useful during the active beam")
	arena._time = dragon._beam_end
	dragon._tick_beam(arena._player.position)
	arena._update_hud()
	_check(not cue.visible, "beam warning expires without leaving a stale secondary instruction")
	dragon._begin_beam(arena._player.position)
	arena._damage_enemy(dragon, 2500)
	arena._update_hud()
	_check(not cue.visible and hud._boss_hint.text.contains("依序击破"), "dragon defeat removes only its own warning")
	await _cleanup(arena)


func _capture_dragon_cue(arena: Node, variant: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("%s-%s.png" % [args[1], variant]) == OK, "saved concurrent boss warning preview")


func _test_rite_region() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var origin := Vector3.ZERO
	arena._player.position = origin
	arena._time = 360.0
	var natural: Node = arena._add_acid(origin, false)
	arena._schedule_rain_rite()
	_check(arena._ritual_index == 0, "an existing whole-arena rain postpones the ritual")
	arena._rains.erase(natural)
	natural.queue_free()
	arena._schedule_rain_rite()
	var rite: Node = arena._ritual_rain
	_check(rite.radius == arena.RITUAL_RADIUS and rite.position == origin and not rite.live, "ritual opens a locked local warning")
	arena._update_hud()
	_check(arena._hud._witch_status.text.contains("将至"), "hunt HUD distinguishes the windup from active rain")
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[1]) == OK, "localized rite preview saved")
	arena._player.position = Vector3.RIGHT * 9.0
	arena._time = 362.0
	rite.advance(arena._time)
	arena._spawn_ritual_cultists()
	arena._update_hud()
	_check(arena._hud._witch_status.text.contains("西 9 米") and not arena._hud._witch_status.text.contains("暂停"), "outside the rain but inside the spawn leash, the HUD shows the route and waves stay active")
	var cultists: Array = arena._enemies.filter(func(enemy: Node) -> bool: return enemy.kind == &"cultist")
	_check(not cultists.is_empty() and cultists.all(func(enemy: Node) -> bool: return rite.contains(enemy.position)), "waves remain in the ceremony even when the player leaves")
	if not cultists.is_empty():
		var target: Node = cultists[0]
		var hp: int = target.hp
		rite.advance(arena._time + 1.0)
		_check(arena._player.hp == 100 and target.hp < hp, "acid can still hurt a cultist in the circle while the player outside takes no damage")
	arena._player.position = Vector3.RIGHT * 15.0
	arena._time = 366.0
	var count: int = arena._enemies.size()
	arena._spawn_ritual_cultists()
	_check(arena._enemies.size() == count, "a player traveling away does not spawn another remote wave")
	arena._update_hud()
	var label: Label = arena._hud._witch_status
	_check(label.text.contains("暂停") and label.text.contains("西 15 米") and label.text.contains("/100") and label.text.contains("%ds" % ceili(rite.active_left())), "paused spawning shows the route, progress and remaining rain time")
	var font := label.get_theme_font("font")
	_check(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x < label.size.x, "paused status fits the output-sized Chinese label")
	if args.size() > 2 and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[2]) == OK, "offscreen route captured")
	arena._player.position = Vector3.RIGHT * 9.0
	arena._spawn_ritual_cultists()
	arena._update_hud()
	_check(arena._enemies.size() > count and not label.text.contains("暂停"), "returning inside the leash resumes the same ceremony")
	rite.queue_free()
	arena._update_hud()
	_check(label.visible and not label.text.contains("米"), "an expired ceremony no longer offers a route")
	arena._run_finished = true
	arena._update_hud()
	_check(not label.visible, "hunt guidance is hidden on the settlement screen")
	await _cleanup(arena)


func _test_rite_schedule_contention() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._player.position = Vector3.ZERO
	arena._time = 360.0
	arena._storm.next_kind = Storm.ACID
	arena._storm.next_impact = 362.0
	arena._tick_storm(0.0)
	_check(arena._rains.size() == 1 and arena._has_full_acid() and arena._ritual_index == 0, "natural acid warning takes priority when both start on the same frame")
	for zone: Node3D in arena._rains:
		zone.queue_free()
	arena._rains.clear()

	arena._time = 650.0
	arena._schedule_rain_rite()
	var first: Node = arena._ritual_rain
	first.advance(first.started_at + 2.0)
	arena._time = 660.0
	arena._player.position = Vector3.RIGHT * 2.0
	arena._schedule_rain_rite()
	_check(arena._ritual_rain == first and arena._rains.size() == 1 and arena._ritual_index == 1, "a delayed first rite keeps its rain, guide and wave schedule when the second milestone arrives")
	if arena._ritual_rain == first:
		var before: int = arena._enemies.size()
		arena._spawn_ritual_cultists()
		_check(arena._enemies.size() > before and arena._ritual_wave_at > arena._time, "the active rite still spawns from its locked center")
	first.advance(first.started_at + 33.0)
	arena._time = 683.0
	arena._schedule_rain_rite()
	_check(arena._ritual_rain != first and arena._ritual_index == 2 and arena._ritual_rain.position == arena._player.position and not arena._ritual_rain.live, "the deferred second rite begins only after expiry and locks the current position")
	await _cleanup(arena)


func _test_rite_blocked_formation() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var origin := Vector3(-224, 0, 227)
	arena._player.position = origin
	arena._time = 360.0
	arena._schedule_rain_rite()
	var rite: Node = arena._ritual_rain
	arena._time = 362.0
	rite.advance(arena._time)

	var rng := RandomNumberGenerator.new()
	rng.seed = 70412
	arena._rng.seed = rng.seed
	var rotation := rng.randf_range(0.0, TAU)
	var open: Array[Vector3] = []
	for i in range(15):
		var angle := rotation + TAU * i / 15.0
		var at := origin + Vector3(cos(angle), 0, sin(angle)) * 4.8
		if i < 13:
			arena._world.block(at + Vector3.UP * 0.65, Vector3(0.20, 1.3, 0.20), Color.WHITE, true)
		else:
			open.append(at)
	await physics_frame
	await physics_frame
	var before: int = arena._enemies.size()
	arena._spawn_ritual_cultists()
	var joined: Array = arena._enemies.slice(before)
	_check(joined.size() == 9, "terrain only blocks outer slots, not viable cultist wave capacity")
	_check(arena._rng.state == rng.state and arena._ritual_wave_at == 366.0, "using inner slots preserves RNG and the four-second cadence")
	for i in range(joined.size()):
		var enemy: Node3D = joined[i]
		_check(enemy.kind == &"cultist" and rite.contains(enemy.position) and not arena._world.crowd_walls.contains(enemy.position) and not arena._wall_between(origin, enemy.position), "each cultist spawns in the rain and on the accessible side of walls")
		if i < open.size():
			_check(enemy.position.is_equal_approx(open[i]), "clear outer cultist slot remains at its original position")
		for j in range(i):
			_check(enemy.position.distance_squared_to(joined[j].position) > 0.52 * 0.52, "fallback cultists do not overlap")
	await _cleanup(arena)


func _test_witch() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._player.position = Vector3.ZERO
	var dry: Node = arena._spawn(&"cultist", Vector3.ZERO)
	arena._damage_enemy(dry, dry.hp)
	_check(arena._wet_cultist_kills == 0, "dry kills do not count")
	var warning: Node = arena._add_acid(Vector3.ZERO, true)
	var before_rain: Node = arena._spawn(&"cultist", Vector3.ZERO)
	arena._damage_enemy(before_rain, before_rain.hp)
	_check(arena._wet_cultist_kills == 0, "a pending warning is not rain yet")
	warning.advance(warning.started_at + warning._age + 2.0)
	var outside: Node = arena._spawn(&"cultist", Vector3(9, 0, 0))
	arena._damage_enemy(outside, outside.hp)
	_check(arena._wet_cultist_kills == 0, "kills outside local rain do not count")
	warning.queue_free()
	var total := _hunt_in_rites(arena)
	_check(total >= 100 and arena._wet_cultist_kills == 99, "actual three authored ceremonies supply 100 or more kills, with no counter injection")
	arena._time = 1080.0
	arena._tick_boss(0.0)
	_check(arena._witch == null, "18:00 alone is not sufficient")
	var live: Node = arena._add_acid(Vector3.ZERO, false)
	live.advance(live.started_at + live._age + 2.0)
	var last: Node = arena._spawn(&"cultist", Vector3.ZERO)
	arena._damage_enemy(last, last.hp)
	arena._time = 1079.99
	arena._tick_boss(0.0)
	arena._update_hud()
	_check(arena._hud._witch_status.text.contains("18:00"), "full hunt progress tells players when the encounter can begin")
	_check(arena._witch == null and arena._wet_cultist_kills == 100, "100 wet kills cannot spawn the witch before 18:00")
	arena._time = 1080.0
	arena._tick_boss(0.0)
	var witch: Witch = arena._witch
	if witch == null:
		_check(false, "witch spawns after both gates are satisfied")
		await _cleanup(arena)
		return
	_check(arena._active_bosses.size() == 3 and witch.hp == 4000, "witch does not replace older bosses")
	_test_poison_and_rats(arena, witch)
	arena._damage_enemy(witch, 10000)
	var phase_at: float = arena._time
	_check(witch.phase == 2 and witch.hp == 2000, "half HP starts fog and ambush phase")
	arena._player.position = Vector3.ZERO
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	arena._time = phase_at + 1.1
	arena._tick_boss(0.0)
	_check(arena._player.hp == 96, "poison fog ticks outside bottles and rats")
	arena._time = phase_at + 3.2
	arena._tick_boss(0.0)
	_check(witch.position.dot(arena._move_direction) < 0.0 and is_instance_valid(witch._ambush), "witch blinks behind player with an avoidable follow-up")
	arena._update_hud()
	var mask: ShaderMaterial = arena._hud._field_mask.material
	_check(arena._hud._field_mask.visible and mask.get_shader_parameter("haze").g > 0.3, "poison fog is visible in the HUD shader")
	await _capture(arena)
	arena._damage_enemy(witch, 2000)
	_check(arena._witch == null, "witch death ends the curse and fog")
	var dummy: Node = arena._spawn(&"troll", Vector3.ZERO)
	var baseline: int = dummy.hp
	arena._deal_spell_damage(dummy, 100, Build.ARCANE)
	_check(dummy.hp == baseline - 100, "damage reduction is removed immediately")
	_check(_reward(arena, Build.MASK, 150, &"veyl"), "witch saves 150 dust and unlocks Veyl")
	arena._tick_boss(0.0)
	_check(arena._witch == null, "witch cannot respawn in this run")
	await _cleanup(arena)


func _test_curse_with_final_boss() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = arena.WITCH_ARRIVAL
	arena._wet_cultist_kills = arena.RAIN_HUNT_GOAL
	arena._tick_boss(0.0)
	arena._update_hud()
	var witch: Witch = arena._witch
	var hud: CanvasLayer = arena._hud
	var status: Label = hud._witch_status
	_check(status.visible and status.text == "女巫诅咒 · 攻击力 −30%", "witch appearance replaces the hunt count with a persistent curse status")
	arena._time = arena.FINAL_ARRIVAL
	arena._tick_boss(0.0)
	arena._damage_enemy(arena._final_boss, 3000)
	arena._damage_enemy(witch, 2000)
	var active_rain: Node = arena._add_acid(Vector3.ZERO, false)
	active_rain.advance(active_rain.started_at + active_rain._age + active_rain.WARNING)
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	_check(status.visible and status.text.contains("攻击力 −30%") and hud._boss_title.text.contains("荒野之怒"), "final boss can be featured without hiding a surviving witch's curse")
	_check(hud._boss_hint.text.contains("依序击破") and hud._full_rain_timer.visible and not status.get_global_rect().intersects(hud._full_rain_timer.get_global_rect()), "curse leaves the final boss objective and the acid timer unobstructed")
	var dummy: Node = arena._spawn(&"troll", Vector3.ZERO)
	var baseline: int = dummy.hp
	arena._deal_spell_damage(dummy, 100, Build.ARCANE)
	_check(dummy.hp == baseline - 70, "the displayed curse still matches spell damage while both bosses are alive")
	var font := status.get_theme_font("font")
	_check(font.get_string_size(status.text, HORIZONTAL_ALIGNMENT_LEFT, -1, status.get_theme_font_size("font_size")).x <= status.size.x, "the persistent status fits the right column")
	var args := OS.get_cmdline_user_args()
	if args.size() > 4 and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[4]) == OK, "saved the two-boss curse preview")
	arena._run_finished = true
	arena._update_hud()
	_check(not status.visible, "settlement hides the active curse status")
	arena._run_finished = false
	arena._damage_enemy(witch, 2000)
	arena._update_hud()
	_check(not status.visible and hud._boss_title.text.contains("荒野之怒") and hud._full_rain_timer.visible, "defeating the witch strips only her curse; the other HUD states remain")
	arena._deal_spell_damage(dummy, 100, Build.ARCANE)
	_check(dummy.hp == baseline - 170, "spell damage returns to normal even while the final boss remains")
	await _cleanup(arena)


func _test_witch_blink_cover() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var player := Vector3(160, 0, -160)
	arena._player.position = player
	arena._world.follow(player)
	arena._move_direction = Vector3.BACK
	arena._crowd_static_rays = true
	arena._time = 1083.0
	var witch := Witch.new()
	witch.setup(arena)
	arena._register_boss(witch, player + Vector3.RIGHT * 5.0)
	arena._witch = witch
	arena._boss_intro = 0.0
	witch.phase = 2
	witch.hp = 2000
	arena._world.block(player + Vector3(0, 0.8, -1.65), Vector3(0.6, 1.6, 0.65), Color("#514842"), true)
	var blocked := player + Vector3.FORWARD * 1.8
	_check(arena._world.crowd_walls.contains(blocked), "original blink position is inside the test wall")
	witch._blink_behind(player)
	var landing := witch.position
	var marker := witch.ambush_warning(arena._time)
	_check(landing != blocked and (landing - player).dot(arena._move_direction) < 0.0 and not arena._wall_between(player, landing), "blocked blink picks an open side behind the player")
	if marker != null:
		_check(marker.global_position.slide(Vector3.UP).is_equal_approx(landing), "warning and strike are tied to the real landing spot")
		_check(witch.objective_hint().contains("离开警示圈"), "active warning supplies an actionable dodge hint")
		var args := OS.get_cmdline_user_args()
		if args.size() > 3 and DisplayServer.get_name() != "headless":
			arena._update_camera(1.0)
			arena._update_hud()
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(args[3]) == OK, "blocked blink and its replacement landing captured")
		arena._player.position = player + Vector3.BACK * 2.6
		arena._time = witch._ambush_at + 0.01
		witch.tick(0.0, arena._player.position)
		_check(arena._player.hp == 100 and witch.ambush_warning(arena._time) == null, "leaving the fallback circle dodges without changing its center")
	arena._player.position = player
	arena._time += 3.0
	witch._blink_behind(player)
	arena._time = witch._ambush_at + 0.01
	witch.tick(0.0, arena._player.position)
	_check(arena._player.hp == 70, "remaining inside the fallback circle still takes 30 damage")
	arena._world.block(player + Vector3(0, 0.8, -1.31), Vector3(4.6, 1.6, 1.44), Color("#514842"), true)
	arena._player.position = player
	arena._time += 3.0
	witch._blink_behind(player)
	_check(witch.position == landing and witch.ambush_warning(arena._time) == null and is_equal_approx(witch._blink_at, arena._time + 3.0), "fully blocked rear cancels the attempt and keeps the normal cooldown")
	await _cleanup(arena)


func _hunt_in_rites(arena: Node) -> int:
	var found := 0
	for opening in arena.RITUAL_TIMES:
		arena._time = opening
		arena._schedule_rain_rite()
		var rain: Node = arena._ritual_rain
		rain.advance(rain.started_at + rain._age + 2.0)
		for i in range(6):
			arena._time = opening + 2.0 + i * 4.0
			arena._spawn_ritual_cultists()
			for enemy in arena._enemies.duplicate():
				if enemy.kind == &"cultist":
					found += 1
					if arena._wet_cultist_kills == 99:
						return found
					arena._damage_enemy(enemy, enemy.hp)
			arena._player.hp = 100
			rain.advance(rain.started_at + rain._age + 4.0)
	return found


func _test_poison_and_rats(arena: Node, witch: Witch) -> void:
	var dummy: Node = arena._spawn(&"troll", Vector3.ZERO)
	var baseline: int = dummy.hp
	arena._deal_spell_damage(dummy, 100, Build.ARCANE)
	_check(dummy.hp == baseline - 70, "witch curse reduces actual weapon damage by 30 percent")
	witch.position = Vector3(0, 0, -4)
	arena._player.position = Vector3.ZERO
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	arena._time = 1084.0
	witch.tick(0.0, arena._player.position)
	_check(witch._rats.size() == 8 and witch._rats[0].hp == 5, "witch summons a pack of 5 HP rats")
	_check(arena._poison_bottles.size() == 1, "witch throws a persistent poison bottle")
	var bottle: Node = arena._poison_bottles[0]
	arena._time += 1.9
	bottle.advance(arena)
	_check(arena._player.hp == 100, "bottle warns before the first poison tick")
	arena._time += 0.1
	bottle.advance(arena)
	_check(arena._player.hp == 90, "poison removes 10 HP per tick")
	arena._player.position = Vector3(7.0, 0, 0)
	arena._time += 8.9
	bottle.advance(arena)
	_check(arena._player.hp == 90 and not bottle.is_queued_for_deletion(), "ten-second poison patch persists but has an avoidable radius")
	arena._time += 0.1
	bottle.advance(arena)
	_check(bottle.is_queued_for_deletion(), "patch expires after ten seconds")


func _test_poison_boundaries_on_upgrade() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._time = 80.0
	var hit_point: Vector3 = arena._player.position
	arena._player.position = hit_point + Vector3.RIGHT * 4.0
	var expiring := _throw_poison_fixture(arena, hit_point, arena._time - Poison.WARNING - Poison.DURATION + 0.008)
	expiring.advance(arena) # All earlier seconds pass while the player is out of range.
	var landed := _throw_poison_fixture(arena, hit_point, arena._time - Poison.WARNING + 0.008)
	var pending: Array[MeshInstance3D] = []
	var active: Array[MeshInstance3D] = []
	arena._collect_masked_ground_warnings(pending, active)
	_check(landed._marker in pending and expiring._marker in active, "the airborne and active bottles are initially on their own layers")
	arena._player.position = hit_point
	arena._drop_xp(hit_point, 5)
	arena._advance_battle_step(0.016)
	_check(paused and arena._pending_weather_step > 0.0 and arena._player.hp == 100,
		"a real upgrade defers the final poison tick")
	pending.clear()
	active.clear()
	arena._collect_masked_ground_warnings(pending, active)
	_check(not landed._bottle.is_visible_in_tree() and landed._marker not in pending and landed._marker in active,
		"a bottle due to land sheds its airborne preview and already shows the poison outline during upgrade")
	_check(expiring._marker not in active and not expiring.is_visible_in_tree() and not expiring.is_queued_for_deletion(),
		"the expired pool is no longer visible while its final tick is still owed")
	if not arena._build.choices.is_empty():
		arena._choose_upgrade(0)
	arena._physics_process(0.0)
	_check(not paused and arena._player.hp == 90 and arena._poison_bottles == [landed],
		"resuming settles only the expired pool's last damage; landing itself deals no damage")
	arena._physics_process(0.0)
	_check(arena._player.hp == 90, "the last damage is not repeated when the same time is sampled again")
	await _cleanup(arena)


func _throw_poison_fixture(arena: Node, at: Vector3, thrown_at: float) -> Poison:
	var bottle := Poison.new()
	bottle.position = at
	bottle.configure(at + Vector3.LEFT * 2.0, thrown_at)
	arena.add_child(bottle)
	arena._poison_bottles.append(bottle)
	return bottle


func _reward(arena: Node, item: StringName, dust: int, character: StringName) -> bool:
	var reloaded := Profile.new()
	reloaded.load_from(arena.profile_path)
	if reloaded.stardust != dust or character not in reloaded.unlocked_characters or arena._boss_treasures.is_empty():
		return false
	arena._player.position = arena._boss_treasures[0].position.slide(Vector3.UP)
	arena._tick_treasures()
	return arena._build.passive_rank(item) == 1


func _fixture(map: StringName) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = map
	arena.profile_path = "user://late-boss-%s-%d.cfg" % [map, OS.get_process_id()]
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._rng.seed = 812
	await physics_frame
	return arena


func _cleanup(arena: Node) -> void:
	paused = false
	DirAccess.remove_absolute(arena.profile_path)
	DirAccess.remove_absolute(arena.profile_path + Profile.BACKUP_SUFFIX)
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


func _write_montage() -> void:
	if captures.size() != 2:
		return
	var sheet := Image.create_empty(960, 270, false, Image.FORMAT_RGBA8)
	for i in range(2):
		sheet.blit_rect(captures[i], Rect2i(0, 0, 480, 270), Vector2i(i * 480, 0))
	_check(sheet.save_png(OS.get_cmdline_user_args()[0]) == OK, "saved late boss montage")


func _check(condition: bool, issue: String) -> void:
	if not condition:
		failures.append(issue)
