extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Economy = preload("res://game/run_economy.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Meta = preload("res://game/meta_progression.gd")
const Forecast = preload("res://game/storm_foresight.gd")
const Ruins = preload("res://game/ruins.gd")
const Biomes = preload("res://game/biomes.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_stardust_breakdown()
	await _test_merchant()
	await _test_merchant_defers_unsafe_arrival()
	await _test_merchant_avoids_narrow_approach()
	await _test_merchant_steps_out_of_lava()
	await _test_merchant_hint()
	await _test_bounties()
	await _test_altar()
	await _test_frontier_altar()
	await _test_altar_thunder()
	await _test_altar_thunder_before_natural()
	await _test_field_items()
	await _test_field_item_capacity()
	await _test_compass_acid_warning()
	await _test_pickup_feedback()
	for message in failures:
		printerr("FAIL: ", message)
	if failures.is_empty():
		print("PASS: merchant and bounties, streamed altars and shared limit, independent thunder, compass preserves acid warnings, magnet and pickup effects.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_stardust_breakdown() -> void:
	var failure := Economy.stardust_reward(300.0, 0, 0, 0, false, false, 0)
	_check(failure[&"base"] == 25 and failure[&"total"] == 25, "five minutes without kills still pays 25")
	var victory := Economy.stardust_reward(1200.0, 0, 1, 0, true, true, 0)
	_check(victory[&"base"] == 100 and victory[&"boss"] == 50 and victory[&"victory"] == 100
		and victory[&"final_clear"] == 300 and victory[&"abyss"] == 0 and victory[&"total"] == 550,
		"standard victory separates its original 550 dust into reward categories")
	var early_clear := Economy.stardust_reward(1260.0, 1, 2, 100, false, true, 1)
	_check(early_clear[&"boss"] == 200 and early_clear[&"victory"] == 0
		and early_clear[&"final_clear"] == 300 and early_clear[&"abyss"] > 0,
		"an Abyss loss with the boss cleared retains the final clear and Abyss bonus without awarding a win")
	var rng := RandomNumberGenerator.new()
	rng.seed = 30276
	for i in range(2000):
		var elapsed := rng.randf_range(0.0, 1800.0)
		var kills := rng.randi_range(0, 9000)
		var bosses := rng.randi_range(0, 7)
		var bonus := rng.randi_range(0, 3) * 50
		var extra := rng.randi_range(0, 10)
		var won := i % 3 == 0
		var cleared := won or i % 2 == 0
		var legacy := elapsed / 60.0 * 5.0 + kills * 0.1 + bosses * 50 + bonus
		legacy += (100 if won else 0) + (300 if cleared else 0)
		var reward := Economy.stardust_reward(elapsed, kills, bosses, bonus, won, cleared, extra)
		var displayed_total := reward[&"base"] + reward[&"boss"] + reward[&"victory"] + reward[&"final_clear"] + reward[&"abyss"]
		if reward[&"total"] != floori(legacy * (1.0 + 0.5 * extra)) or displayed_total != reward[&"total"]:
			_check(false, "all stardust categories must sum to the unchanged settlement formula")
			return


func _test_merchant() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	arena._time = 299.99
	economy.advance(arena)
	_check(is_instance_valid(economy.altar) and economy.merchant == null, "altar exists and merchant does not arrive early")
	arena._time = 300.0
	economy.advance(arena)
	var first := economy.merchant
	if not is_instance_valid(first):
		_check(false, "merchant arrives at 5:00")
		await _cleanup(arena)
		return
	_check(economy.next_merchant == 600.0 and economy.nearby(arena) != &"merchant", "merchant has 5-minute cadence and requires proximity")
	_check(economy.buy(arena, Economy.HEAL) == "不在商人附近", "remote purchase is refused")
	arena._player.position = first.position
	await process_frame
	Input.action_press(&"interact")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(&"interact")
	if not arena._shop.visible:
		_check(false, "E opens shop")
		await _cleanup(arena)
		return
	arena._physics_process(1.0)
	_check(paused and arena._time == 300.0 and arena._shop._buttons.size() == 6, "shop pauses the world")
	arena._player.hp = 42
	arena._coins = 99
	arena._purchase(Economy.HEAL)
	_check(arena._coins == 99 and arena._player.hp == 42 and arena._shop._status.text == "金币不足", "insufficient funds cannot change HP or wallet")
	var coin: Node3D = null
	arena._drop_coins(first.position, 2401)
	coin = arena._coin_drops.back()
	arena._tick_coins()
	_check(not coin.visible and not arena._coin_drops.has(coin) and arena._coins == 2500, "shop spends real picked-up coins")
	arena._shop.refresh(arena, "选择商品，或按 1–6 购买")
	await _capture(arena)
	arena._shop._buttons[0].pressed.emit()
	_check(arena._coins == 2400 and arena._player.hp == 92 and arena._healing_item_used, "purchased potion heals and counts as a healing item")
	arena._player.hp = 100
	arena._purchase(Economy.HEAL)
	_check(arena._coins == 2400 and arena._shop._status.text == "生命已满", "full health does not waste money")
	arena._purchase(Economy.DOUBLE_XP)
	arena._purchase(Economy.DOUBLE_XP)
	_check(arena._coins == 2200 and economy.xp_bonus_until == 330.0, "XP potion lasts 30 seconds and cannot be wasted while active")
	arena._build.weapons[Build.ARCANE] = Build.WEAPON_CAP - 1
	arena._build.passives[Build.TOME] = Build.PASSIVES[Build.TOME][2]
	arena._purchase(Economy.WEAPON)
	_check(arena._coins == 1900 and arena._build.evolved(Build.ARCANE), "weapon purchase raises an owned rank and can evolve it")
	arena._purchase(Economy.WEAPON)
	_check(arena._coins == 1900 and arena._shop._status.text == "没有可升级的项目", "all-maxed weapons cannot be charged")
	arena._purchase(Economy.PASSIVE)
	_check(arena._coins == 1600 and arena._build.passives.size() == 2, "passive purchase grants a valid item")
	arena._purchase(Economy.TICKET)
	arena._purchase(Economy.REVIVAL)
	arena._purchase(Economy.REVIVAL)
	_check(arena._coins == 300 and economy.tickets == 1 and arena._has_revival, "ticket and revival sell at listed prices; revival is unique")
	arena._close_shop()
	_check(not paused and not arena._shop.visible, "closing the shop resumes play")
	arena._award_xp(1)
	_check(arena._build.total_xp == 2, "real XP award doubles during the window")
	arena._time = 330.0
	arena._award_xp(1)
	_check(arena._build.total_xp == 3, "XP is no longer doubled at expiry")
	arena._time = 600.0
	economy.advance(arena)
	_check(economy.merchant != first and first.is_queued_for_deletion() and economy.next_merchant == 900.0, "merchant refreshes at 10:00")
	await _cleanup(arena)


func _test_merchant_defers_unsafe_arrival() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	economy.advance(arena)
	var blocked := Vector3(96, 0, 96)
	arena._world.block(blocked + Vector3.UP, Vector3(24, 2, 24), Color.WHITE, true)
	arena._player.position = blocked
	arena._kills = 100
	arena._time = 300.0
	economy.advance(arena)
	_check(economy.merchant == null and arena._coins == 125, "an unsafe arrival pays the bounty without placing the merchant in a collider")
	arena._player.position = Vector3.ZERO
	arena._time = 300.99
	economy.advance(arena)
	_check(economy.merchant == null, "merchant placement does not retry every frame")
	arena._time = 301.0
	economy.advance(arena)
	var first := economy.merchant
	_check(is_instance_valid(first) and arena._coins == 125 and economy.next_merchant == 600.0, "retry places the merchant without duplicating the bounty or moving the next time slot")
	if is_instance_valid(first):
		arena._player.position = blocked
		arena._kills = 300
		arena._time = 600.0
		economy.advance(arena)
		_check(economy.merchant == first and not first.is_queued_for_deletion() and arena._coins == 275, "a failed replacement leaves the existing merchant available")
		arena._player.position = Vector3.ZERO
		arena._time = 601.0
		economy.advance(arena)
		var replacement := economy.merchant
		_check(is_instance_valid(replacement) and replacement != first and first.is_queued_for_deletion() and arena._coins == 275, "the old merchant departs only after finding a valid replacement")
		if is_instance_valid(replacement):
			_check(not arena._world.crowd_walls.contains(replacement.position) and not arena._terrain.lava_at(replacement.position) and not arena._wall_between(Vector3.ZERO, replacement.position), "the new shop is on traversable, non-lava ground with an open approach")
	await _cleanup(arena)


func _test_merchant_avoids_narrow_approach() -> void:
	var arena := await _fixture(71342)
	var economy: Economy = arena._economy
	economy.advance(arena)
	var player: CharacterBody3D = arena._player
	var origin := Vector3(96, 0, 96)
	player.position = origin
	var rng := RandomNumberGenerator.new()
	rng.state = arena._loot_rng.state
	var heading := Vector3.BACK.rotated(Vector3.UP, rng.randf_range(0, TAU))
	var sideways := heading.cross(Vector3.UP)
	var gap := origin + heading * 2.0 + Vector3.UP * 0.5
	for side in [-1.0, 1.0]:
		arena._world.block(gap + sideways * side * 0.345, Vector3(0.2, 1, 0.2), Color.WHITE, true)
	await physics_frame
	var first := origin + heading * Economy.MERCHANT_DISTANCES[0]
	_check(not arena._wall_between(origin, first) and player.test_move(player.global_transform, first - origin), "a clear center ray does not make the narrow opening passable")
	arena._time = 300.0
	economy.advance(arena)
	var merchant := economy.merchant
	_check(is_instance_valid(merchant), "a blocked approach does not prevent arrival on another heading")
	if is_instance_valid(merchant):
		_check(not merchant.position.is_equal_approx(first) and not player.test_move(player.global_transform, merchant.position - origin), "the merchant selects a position reachable by the actual player collider")
	_check(player.position == origin, "testing merchant approaches does not move the player")
	await _cleanup(arena)


func _test_merchant_steps_out_of_lava() -> void:
	var arena := await _fixture(71342, Biomes.WASTES)
	var center := Vector3(128, 0, 128)
	var lava := Ruins.FrontierSite.new()
	lava.at = center
	lava.cell = Ruins.chunk_at(center)
	lava.radius = 4.0
	arena._world._frontier_sites[lava.cell] = lava
	arena._player.position = center
	arena._time = 300.0
	arena._economy.advance(arena)
	var merchant: Node3D = arena._economy.merchant
	_check(arena._terrain.lava_at(center) and is_instance_valid(merchant), "an area of lava does not stop the merchant from trying the next search ring")
	if is_instance_valid(merchant):
		_check(is_equal_approx(center.distance_to(merchant.position), 5.5) and not arena._terrain.lava_at(merchant.position), "the merchant stands on the first dry ring")
	await _cleanup(arena)


func _test_merchant_hint() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	arena._update_hud()
	var marker: Label = arena._hud._merchant_hint
	_check(not marker.visible, "merchant navigation is hidden before the first arrival")
	arena._time = 300.0
	economy.advance(arena)
	var shop_at := economy.merchant.position
	arena._player.position = shop_at + Vector3(-3, 0, 4)
	arena._update_hud()
	_check(marker.visible and marker.text == "流浪商人 · 东北 5 米", "merchant bearing uses planar distance and the shared compass")
	var rain: Node = arena._add_acid(arena._player.position, false)
	rain.advance(rain.started_at + rain._age + rain.WARNING)
	arena._update_hud()
	var acid: Label = arena._hud._full_rain_timer
	_check(acid.visible and not acid.get_rect().intersects(marker.get_rect()), "merchant navigation and live acid countdown occupy separate rows")
	await _capture(arena, 2)
	arena._player.position = shop_at + Vector3.LEFT * 25.0
	arena._update_hud()
	_check(not marker.visible, "merchant navigation is hidden beyond 24 meters")
	arena._player.position = shop_at
	arena._update_hud()
	_check(not marker.visible and arena._hud._landmark_hint.text.contains("交易"), "interaction replaces navigation when the merchant is reachable")
	arena._player.position = Vector3(96, 0, 96)
	economy.merchant.position = arena._player.position + Vector3.RIGHT
	arena._world.block(arena._player.position + Vector3(0.5, 0.5, 0), Vector3(0.2, 1, 0.7), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._update_hud()
	_check(marker.text == "流浪商人 · 暂不可交易" and economy.buy(arena, Economy.HEAL) == "不在商人附近", "nearby walls still block actual trade")
	arena._run_finished = true
	arena._update_hud()
	_check(not marker.visible, "settlement hides the navigation hint")
	await _cleanup(arena)


func _test_bounties() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	arena._kills = 100
	arena._time = 299.99
	economy.advance(arena)
	_check(arena._coins == 0, "combat alone does not unlock the bounty early")
	arena._time = 300.0
	arena._kills = 99
	economy.advance(arena)
	_check(arena._coins == 0 and is_instance_valid(economy.merchant), "survival without enough kills earns no bounty")
	arena._damage_enemy(arena._spawn(&"skeleton", Vector3.RIGHT), 999)
	_check(arena._kills == 100 and arena._coins == 125, "the qualifying kill pays the first bounty immediately")
	economy.advance(arena)
	economy.advance(arena)
	_check(arena._coins == 125 and arena._journal.values.get("max.gold") == 125, "first bounty is paid into both wallet and cumulative income once")
	arena._player.position = economy.merchant.position
	arena._player.hp = 42
	_check(economy.buy(arena, Economy.HEAL) == "已购买血瓶" and arena._player.hp == 92 and arena._coins == 25, "first bounty alone funds a real transaction")
	arena._time = 1200.0
	arena._kills = 1000
	arena._player.hp = 0
	economy.advance(arena)
	_check(arena._coins == 25, "dead players do not receive newly qualified tiers")
	arena._player.hp = 92
	arena._hero.meta.configure({Meta.GOLD: 1}, {})
	economy.advance(arena)
	economy.advance(arena)
	_check(arena._coins == 547 and arena._journal.values.get("max.gold") == 647, "remaining tiers pay once with the ordinary gold multiplier")
	arena._drop_coins(arena._player.position, 5)
	arena._tick_coins()
	_check(arena._coins == 553 and arena._journal.values.get("max.gold") == 653, "fractional gold carries between bounty and world pickups")
	await _cleanup(arena)


func _test_altar() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	economy.advance(arena)
	arena._storm.next_kind = Storm.METEOR
	arena._player.position = economy.altar.position
	arena._coins = 499
	_check(not economy.activate_altar(arena) and arena._coins == 499 and arena._meteors.is_empty(), "unaffordable sacrifice does nothing")
	economy.tickets = 1
	_check(economy.activate_altar(arena) and arena._coins == 499 and economy.tickets == 0 and arena._meteors.size() == 3, "ticket is consumed and summons the forecast hazard")
	arena._coins = 1500
	_check(economy.activate_altar(arena) and economy.activate_altar(arena), "gold also activates the altar")
	_check(not economy.activate_altar(arena) and economy.altar_uses == 3 and arena._coins == 500 and arena._meteors.size() == 9, "a fourth use is blocked without losing gold")
	await _cleanup(arena)


func _test_frontier_altar() -> void:
	var arena := await _fixture(71342)
	var economy: Economy = arena._economy
	var world: Ruins = arena._world
	economy.advance(arena)
	var loot_state: int = arena._loot_rng.state
	var combat_state: int = arena._rng.state
	var point := Vector3(-320, 0, 320)
	world.follow(point)
	var altar := world.closest_frontier_altar(point, 64.0)
	if altar == null:
		_check(false, "fixed seed contains a frontier altar")
		await _cleanup(arena)
		return
	var target := altar.position
	var key := Ruins.chunk_at(target)
	var site := world.frontier_site_at(target)
	_check(key != Vector2i.ZERO and altar.get_parent() == world._chunks[key], "altar belongs to the streamed chunk, not the permanent world")
	_check(not site.contains(target, Economy.RANGE) and not world.crowd_walls.contains(target), "altar is off the environmental site and outside collision")
	_check(arena._loot_rng.state == loot_state and arena._rng.state == combat_state, "streaming altars does not advance combat or loot RNG")
	await _test_frontier_hint(arena, target)
	arena._player.position = target
	arena._storm.next_kind = Storm.METEOR
	arena._update_hud()
	_check(economy.nearby(arena) == &"altar" and arena._hud._landmark_hint.text.contains("陨石雨 · 使用券×1"), "outer altar shows the forecast and ticket cost before sacrifice")
	await process_frame
	Input.action_press(&"interact")
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(&"interact")
	_check(economy.tickets == 0 and arena._coins == 0 and arena._meteors.size() == 3 and arena._meteors[0].position == target, "ticket summons a forecast disaster at the frontier")
	world.follow(Vector3.ZERO)
	await process_frame
	_check(not is_instance_valid(altar) and world.frontier_altar_at(target) == null, "leaving the streaming radius frees the old altar")
	arena._coins = 1500
	arena._player.position = economy.altar.position
	_check(economy.activate_altar(arena) and economy.altar_uses == 2, "starting altar shares the frontier usage count")
	world.follow(target)
	var returned := world.frontier_altar_at(target)
	_check(returned != null and returned.position == target, "returning regenerates the altar at an identical location")
	arena._player.position = target
	_check(economy.activate_altar(arena) and not economy.activate_altar(arena), "reloading a chunk cannot bypass the shared use limit")
	_check(arena._coins == 500 and economy.altar_uses == 3 and arena._meteors.size() == 9, "fourth use does not spend gold or create a disaster")
	_check(arena._journal.values.get("total.altars") == 3 and arena._journal.values.get("total.coupon") == 1, "frontier uses count toward the same journal and achievements")
	await _cleanup(arena)


func _test_frontier_hint(arena: Node, at: Vector3) -> void:
	arena._player.position = at + Vector3.LEFT * 5.0
	arena._update_hud()
	var marker: Label = arena._hud._landmark_hint
	_check(not marker.visible, "unaffordable altars do not add navigation noise")
	arena._economy.tickets = 1
	arena._update_hud()
	_check(marker.visible and marker.text == "荒野祭坛 · 东 5 米", "holding a ticket reveals the nearest altar bearing")
	await _capture(arena, 4)
	arena._player.position = at + Vector3.RIGHT * 1.25
	var wall: MeshInstance3D = arena._world.block(at + Vector3(0.62, 0.50, 0.0), Vector3(0.16, 1.0, 0.55), Color.WHITE, true)
	await physics_frame
	await physics_frame
	arena._update_hud()
	_check(marker.text == "荒野祭坛 · 暂不可献祭" and not arena._economy.activate_altar(arena), "walls still block altar interaction even inside its radius")
	_check(arena._economy.tickets == 1, "blocked interaction does not consume the ticket")
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()


func _test_altar_thunder() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	economy.advance(arena)
	arena._player.position = economy.altar.position
	arena._time = 178.0
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.next_impact = 180.0
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	var planned := Forecast.new()
	planned.kind = Storm.THUNDER
	planned.impact_at = 180.0
	planned.anchor = Vector3(-7, 0, -8)
	arena.add_child(planned)
	arena._foresight = planned
	arena._start_scheduled_disaster()
	var next_natural: float = arena._storm.next_impact
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.guide_offset = Vector3.LEFT * 5.0
	economy.tickets = 1
	arena._coins = 500
	arena._time = 178.25
	arena._update_hud()
	_check(arena._hud._landmark_hint.visible and arena._hud._landmark_hint.text.contains("雷暴") and arena._hud._landmark_hint.text.contains("使用券"), "altar previews the exact hazard and payment before confirmation")
	_check(economy.activate_altar(arena) and economy.tickets == 0, "ticket buys an independent thunder volley")
	arena._time = 178.60
	_check(economy.activate_altar(arena) and arena._coins == 0 and economy.altar_uses == 2, "gold buys a second independent volley")
	_check(arena._storm.next_impact == next_natural and arena._storm.guide_offset == Vector3.LEFT * 5.0, "the altar does not change the natural schedule or spend a pending guide")
	_check(arena._bolts_left == 10 and arena._extra_thunder.size() == 2, "all three volley schedules coexist")
	_check(is_equal_approx(arena._pending_thunder_outlook().x, 1.4), "the outlook presents the earliest first strike")
	await _capture(arena, 3)
	arena._time = 179.25
	arena._tick_storm(0.0)
	_check(arena._strikes.size() == 1 and arena._strikes[0].position == Vector3(-2, 0, -8), "the original guided first strike keeps its locked point and cadence")
	arena._time = 180.05
	_check(is_equal_approx(arena._pending_thunder_outlook().x, 0.2), "after the natural first strike the next altar countdown is shown")
	arena._player.position = Vector3(-60, 0, 60)
	arena._strikes[0].advance(arena._strikes[0].started_at + arena._strikes[0].LEAD)
	arena._build.perks.append(Build.AFTERMATH)
	arena._player.hp = 50
	var launched := 1
	for step in range(18):
		arena._time = 180.06 + step
		arena._player.position = Vector3(-60.0 if step % 2 == 0 else 60.0, 0, 60)
		arena._tick_storm(0.0)
		launched += arena._strikes.filter(func(bolt: Node) -> bool: return bolt.started_at == arena._time).size()
		if launched == 30:
			break
	_check(launched == 30 and arena._extra_thunder.is_empty() and arena._bolts_left == 0, "each paid and natural volley delivers all ten lightning bolts")
	_check(arena._has_disaster(Storm.THUNDER) and arena._player.hp == 50, "the first volley to finish does not trigger recovery while others are in flight")
	arena._player.position = Vector3(0, 0, 99)
	arena._time += 3.1
	arena._tick_storm(3.1)
	_check(not arena._has_disaster(Storm.THUNDER) and arena._player.hp == 70, "the overlapping volleys give one aftermath recovery when the last strike is gone")
	await _cleanup(arena)


func _test_altar_thunder_before_natural() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	economy.advance(arena)
	arena._player.position = economy.altar.position
	arena._time = 175.5
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.next_impact = 180.0
	arena._storm.guide_offset = Vector3.RIGHT * 5.0
	arena._build.perks.append(Build.FORESIGHT)
	economy.tickets = 1
	_check(economy.activate_altar(arena) and arena._extra_thunder.size() == 1, "altar starts its own warning before the natural lock")
	arena._time = 176.0
	arena._refresh_foresight()
	var forecast: Node3D = arena._foresight
	_check(is_instance_valid(forecast), "an already warned altar volley does not hide natural foresight")
	var natural_first := forecast.position if is_instance_valid(forecast) else Vector3.INF
	arena._time = 176.74
	arena._tick_storm(0.0)
	arena._time = 178.0
	arena._start_scheduled_disaster()
	_check(arena._bolts_left == 10 and arena._extra_thunder.size() == 1, "an already active altar volley does not suppress the natural volley")
	_check(arena._storm.guide_offset == Vector3.ZERO and arena._journal.values.get("total.guides", 0) == 1, "the scheduled natural volley spends the pending guide once")
	arena._player.position = Vector3(99, 0, 99)
	arena._time = 178.24
	arena._tick_storm(0.0)
	arena._time = 179.24
	arena._tick_storm(0.0)
	_check(arena._strikes.size() == 3 and arena._strikes.any(func(strike: Node3D) -> bool: return strike.position == natural_first), "the guided natural strike keeps its previewed point while the altar series continues")
	var launched := 3
	for step in range(1, 10):
		arena._time = 179.24 + step * 1.5
		arena._player.position = Vector3(99.0 if step % 2 == 0 else -99.0, 0, 99)
		arena._tick_storm(0.0)
		launched += arena._strikes.filter(func(bolt: Node) -> bool: return bolt.started_at == arena._time).size()
	_check(launched == 20 and arena._bolts_left == 0 and arena._extra_thunder.is_empty(), "both series launch all ten bolts")
	arena._storm.next_kind = Storm.THUNDER
	arena._storm.next_impact = arena._time + 2.0
	arena._storm.guide_offset = Vector3.LEFT * 5.0
	arena._start_scheduled_disaster()
	_check(arena._bolts_left == 0 and arena._storm.guide_offset == Vector3.LEFT * 5.0, "a natural strike still in flight blocks only another natural volley and retains its guide")
	await _cleanup(arena)


func _test_field_items() -> void:
	var arena := await _fixture()
	arena._revival_used = true
	arena._loot_rng.seed = _seed_for([0.10])
	arena._roll_chest_item(Vector3.ZERO)
	arena._tick_field_items()
	_check(arena._economy.compasses == 1, "a chest can drop a compass, stored on pickup")
	_check(arena._economy.use_compass(arena) and arena._in_active_acid(arena._player.position), "compass starts actual rain")
	arena._drop_field_item(Vector3.ZERO, arena.WEATHER_COMPASS)
	arena._tick_field_items()
	_check(arena._economy.use_compass(arena) and arena._rains.is_empty() and arena._economy.compasses == 0, "another compass ends rain and is consumed")
	_check(not arena._economy.use_compass(arena), "empty inventory cannot switch weather")

	var elite: Node = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._enemy_director.make_elite(arena, elite, &"swift")
	arena._loot_rng.seed = _seed_for([1.0, 0.20])
	arena._drop_xp(Vector3(14.2, 0, 14.2), 5)
	var distant: Node3D = arena._orbs[0]
	arena._damage_enemy(elite, elite.hp)
	arena._tick_field_items()
	_check(distant.has_meta("magnetized"), "a real elite drop magnetizes XP far beyond normal range")
	var original := distant.position
	arena._tick_orbs(1.0)
	_check(arena._particles.active >= 1 and arena._particles._positions[0] == original and arena._particles._colors[0].is_equal_approx(arena.XP_COLORS[5]), "magnet trail records the gem's previous position and color")
	arena._tick_orbs(0.0)
	_check(not distant.visible and not arena._orbs.has(distant) and arena._build.total_xp >= 5, "distant XP flies to player and is awarded")
	await _cleanup(arena)


func _test_field_item_capacity() -> void:
	var arena := await _fixture()
	var at: Vector3 = arena._player.position
	var distant := at + Vector3.RIGHT * 15.0
	var compass: Node3D = arena._drop_field_item(at, arena.WEATHER_COMPASS)
	var cross: Node3D = arena._drop_field_item(at, arena.REVIVAL_CROSS)
	var flower: Node3D = arena._drop_field_item(at, arena.MAGNET_FLOWER)
	var first_potion: Node3D = arena._drop_field_item(distant, arena.HEAL_POTION)
	for i in range(arena.MAX_DROPS - 4):
		arena._drop_field_item(distant + Vector3.BACK * float(i), arena.HEAL_POTION)
	var newer_potion: Node3D = arena._drop_field_item(distant, arena.HEAL_POTION)
	_check(arena._field_items.size() == arena.MAX_DROPS and arena._field_items.has(newer_potion),
		"late health drops keep the field item budget")
	_check(first_potion.is_queued_for_deletion() and not first_potion.visible,
		"overflow retires the oldest health potion instead of a rare pickup")
	_check([compass, cross, flower].all(func(item: Node3D) -> bool: return arena._field_items.has(item) and not item.is_queued_for_deletion()),
		"field overflow preserves the compass, cross and magnet flower")
	arena._xp_cache.bank(distant, 5)
	arena._tick_field_items()
	_check(arena._economy.compasses == 1 and arena._has_revival and arena._build.total_xp == 5,
		"preserved rare drops can still be collected and take effect")
	for item: Node3D in arena._field_items:
		item.queue_free()
	arena._field_items.clear()
	for i in range(arena.MAX_DROPS):
		arena._drop_field_item(distant + Vector3.BACK * float(i), arena.WEATHER_COMPASS)
	var first_rare: Node3D = arena._field_items.front()
	_check(arena._drop_field_item(distant, arena.HEAL_POTION) == null and arena._field_items.size() == arena.MAX_DROPS
		and arena._field_items.front() == first_rare and not first_rare.is_queued_for_deletion(),
		"when no health potion can be retired, a new drop cannot replace existing rare pickups")
	await _cleanup(arena)


func _test_compass_acid_warning() -> void:
	var arena := await _fixture()
	var economy: Economy = arena._economy
	var at: Vector3 = arena._player.position
	var active := arena._add_acid(at, false) as Node3D
	active.advance(active.started_at + active._age + active.WARNING)
	var remote := arena._add_acid(at + Vector3(12, 0, 0), true) as Node3D
	remote.advance(remote.started_at + remote._age + remote.WARNING)
	var pending := arena._add_acid(at, true) as Node3D
	pending.advance(pending.started_at + pending._age + 0.5)
	economy.compasses = 2
	_check(economy.use_compass(arena) and economy.compasses == 1, "compass consumes one charge to end local rain")
	_check(active.is_queued_for_deletion() and not arena._in_active_acid(at), "the rain covering the player stops immediately")
	_check(not remote.is_queued_for_deletion() and arena._in_active_acid(remote.position), "distant live acid is not removed")
	var warning_left: float = pending.warning_left()
	_check(pending in arena._rains and not pending.is_queued_for_deletion() and is_equal_approx(warning_left, 1.5), "stopping the rain preserves the locked local forecast")
	_check(not economy.use_compass(arena) and economy.compasses == 1, "dry weather with acid about to start does not waste a compass")
	_check(arena._hud.evolution.text.contains("酸雨即将生效"), "the refused activation explains the pending acid")
	arena._update_hud()
	_check(arena._hud.warning.text.contains("局部酸雨") and pending.warning_ring().visible, "the original acid countdown and ring stay visible")
	await _capture(arena, 5)
	pending.advance(pending.started_at + pending._age + 1.5)
	var hp: int = arena._player.hp
	pending.advance(pending.started_at + pending._age + 1.0)
	_check(not pending.is_queued_for_deletion() and arena._in_active_acid(at) and arena._player.hp < hp, "the retained forecast lands on schedule and still damages the player")
	_check(economy.use_compass(arena) and economy.compasses == 0 and not arena._in_active_acid(at), "the retained charge can stop the acid once it starts")
	var full_warning := arena._add_acid(at, false) as Node3D
	economy.compasses = 1
	_check(not economy.use_compass(arena) and economy.compasses == 1 and full_warning.warning_left() == full_warning.WARNING, "a dry activation also preserves a full-map warning")
	await _cleanup(arena)


func _test_pickup_feedback() -> void:
	var arena := await _fixture()
	var at := Vector3(-2.0, 0, 0)
	for i in range(arena.XP_TRAIL_BUDGET + 5):
		arena._drop_xp(at, 1)
	arena._tick_orbs(0.016)
	var trails: int = arena._particles.active
	_check(trails == arena.XP_TRAIL_BUDGET, "many normal gems share the per-sample trail budget")
	_check(arena._orbs[0].position.x > at.x, "budget does not affect gem movement")
	arena._tick_orbs(0.016)
	_check(arena._particles.active == trails, "trail sampling has a cooldown")
	arena._drop_xp(Vector3.ZERO, 1)
	arena._drop_xp(Vector3.ZERO, 1)
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == 2 and arena._particles.active == trails + 6, "two simultaneous pickups award both gems and share one sparkle")
	await _test_pickup_wall(arena)
	await _capture_pickup(arena)
	await _cleanup(arena)


func _test_pickup_wall(arena: Node) -> void:
	arena._player.position = Vector3(3.8, 0, 3.55)
	var at := Vector3(3.8, 0, 1.75)
	arena._drop_xp(at, 1)
	var gem: Node3D = arena._orbs.back()
	var before := gem.position
	arena._time += arena.XP_TRAIL_INTERVAL
	var particles: int = arena._particles.active
	arena._tick_orbs(0.016)
	_check(gem.position == before and arena._particles.active == particles, "a wall blocks ordinary attraction and its trail")
	gem.set_meta("magnetized", true)
	arena._tick_orbs(0.016)
	_check(gem.position != before and arena._particles.active == particles + 1, "full-map magnet attraction and its trail still pass through the wall")
	arena._player.position = Vector3.ZERO


func _capture_pickup(arena: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	for orb: Node in arena._orbs:
		orb.queue_free()
	arena._orbs.clear()
	arena._particles.advance(1.0)
	arena._drop_xp(Vector3(-9.0, 0, -2.4), 1)
	arena._drop_xp(Vector3(-9.0, 0, 0.0), 5)
	arena._drop_xp(Vector3(-9.0, 0, 2.4), 20)
	arena._drop_field_item(arena._player.position, arena.MAGNET_FLOWER)
	arena._tick_field_items()
	for _step in range(12):
		arena._time += 1.0 / 60.0
		arena._tick_orbs(1.0 / 60.0)
		arena._particles.advance(1.0 / 60.0)
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(image.save_png(args[1]) == OK, "pickup trail preview was saved")


func _seed_for(limits: Array) -> int:
	var rng := RandomNumberGenerator.new()
	for seed in range(10000):
		rng.seed = seed
		var matches := true
		for limit in limits:
			matches = rng.randf() < limit and matches
		if matches:
			return seed
	return 0


func _fixture(seed_value := 0, map_id := Biomes.WOODS) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = map_id
	arena.run_seed_override = seed_value
	arena.profile_path = "user://economy-smoke-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._loot_rng.seed = 722
	await physics_frame
	return arena


func _capture(arena: Node, index := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= index or DisplayServer.get_name() == "headless":
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(args[index]) == OK, "economy preview was saved")


func _cleanup(arena: Node) -> void:
	paused = false
	DirAccess.remove_absolute(arena.profile_path)
	arena.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
