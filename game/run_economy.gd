extends RefCounted

const Build = preload("res://game/run_build.gd")
const Biomes = preload("res://game/biomes.gd")
const Landmark = preload("res://game/landmark_view.gd")
const Storm = preload("res://game/storm.gd")

const MERCHANT_ART := preload("res://assets/actors/merchant.svg")
const HEAL := &"heal"
const DOUBLE_XP := &"double_xp"
const WEAPON := &"weapon"
const PASSIVE := &"passive"
const TICKET := &"altar_ticket"
const REVIVAL := &"revival"
const ORDER: Array[StringName] = [HEAL, DOUBLE_XP, WEAPON, PASSIVE, TICKET, REVIVAL]
const GOODS := {
	HEAL: ["血瓶", 100, "恢复 50% 最大生命"],
	DOUBLE_XP: ["双倍药水", 200, "30 秒内获得双倍经验"],
	WEAPON: ["随机武器升级", 300, "已有武器随机提升一级"],
	PASSIVE: ["随机被动", 300, "随机取得或提升一项被动"],
	TICKET: ["荒野祭坛使用券", 500, "下次祭坛免扣金币"],
	REVIVAL: ["复活十字架", 800, "本局首次死亡时复活"],
}
const ALTAR_PRICE := 500
const ALTAR_LIMIT := 3
const RANGE := 1.55
const MERCHANT_HINT_RANGE := 24.0
const ALTAR_HINT_RANGE := 24.0
const INTERVAL := 300.0
const MERCHANT_RETRY_SECONDS := 1.0
const MERCHANT_DISTANCES: Array[float] = [3.5, 3.5 * 0.65, 1.65, 5.5, 7.0, 9.0]
# [ earliest time, cumulative kills, gold ]
const BOUNTIES := [[300.0, 100, 125], [600.0, 300, 150], [900.0, 600, 150], [1200.0, 1000, 175]]
const ABYSS_BOUNTY_KILLS := 5000
const ABYSS_BOUNTY_GOLD := 3000

var merchant: Node3D
var altar: Node3D
var next_merchant := INTERVAL
var altar_uses := 0
var tickets := 0
var compasses := 0
var xp_bonus_until := 0.0
var _next_bounty := 0
var _merchant_retry_at := 0.0


static func stardust_reward(seconds: float, kills: int, bosses: int, extra_boss_dust: int,
		won: bool, final_cleared: bool, abyss_minutes: int) -> Dictionary[StringName, int]:
	var base := seconds / 60.0 * 5.0 + kills * 0.1
	var boss := bosses * 50 + extra_boss_dust
	var victory := 100 if won else 0
	var final_clear := 300 if final_cleared else 0
	# Apply the multiplier before rounding, so fractional base income still counts in Abyss.
	var subtotal := base + bosses * 50 + extra_boss_dust + (victory + final_clear)
	var whole_subtotal := floori(subtotal)
	var total := floori(subtotal * (1.0 + 0.5 * abyss_minutes))
	return {
		&"base": whole_subtotal - boss - victory - final_clear,
		&"boss": boss, &"victory": victory, &"final_clear": final_clear,
		&"abyss": total - whole_subtotal, &"total": total,
	}


func advance(arena: Node) -> void:
	if altar == null:
		var at := _find_point(arena, Vector3.ZERO, [6.1, 6.1 * 0.65, 1.65])
		altar = Landmark.create(arena, at if at.is_finite() else Vector3.ZERO, Landmark.ALTAR_ART, Landmark.ALTAR_COLOR, arena._art_preview != null)
	var bounty := pay_bounties(arena)
	if arena._time >= next_merchant and arena._time >= _merchant_retry_at and _try_arrive(arena):
		var notice := "流浪商人抵达 · 赏金 +%d" % bounty if bounty > 0 else "流浪商人抵达 · 靠近后按 E / X"
		arena._hud.show_notice(notice, arena._time)
	elif bounty > 0:
		arena._hud.show_notice("战斗赏金 +%d 金币" % bounty, arena._time)


func _try_arrive(arena: Node) -> bool:
	var player: CharacterBody3D = arena._player
	var at := _find_point(arena, player.position, MERCHANT_DISTANCES, player)
	if not at.is_finite():
		_merchant_retry_at = arena._time + MERCHANT_RETRY_SECONDS
		return false
	if is_instance_valid(merchant):
		merchant.queue_free()
	merchant = Landmark.create(arena, at, MERCHANT_ART, Color("#e9ba71"), arena._art_preview != null)
	next_merchant = (floorf(arena._time / INTERVAL) + 1.0) * INTERVAL
	return true


func pay_bounties(arena: Node) -> int:
	if arena._run_finished or arena._player.hp <= 0:
		return 0
	var base := 0
	while _next_bounty < BOUNTIES.size():
		var tier: Array = BOUNTIES[_next_bounty]
		if arena._time < tier[0] or arena._kills < tier[1]:
			break
		base += int(tier[2])
		_next_bounty += 1
	if base == 0:
		return 0
	return arena._credit_coins(base)


func nearby(arena: Node) -> StringName:
	var at: Vector3 = arena._player.position
	var merchant_dist := _distance(arena, merchant, at)
	var altar_dist := _distance(arena, altar, at)
	if altar_dist > RANGE:
		altar_dist = _distance(arena, arena._world.frontier_altar_at(at), at)
	if merchant_dist <= RANGE and merchant_dist <= altar_dist:
		return &"merchant"
	return &"altar" if altar_dist <= RANGE else &""


func hint(landmark: StringName, forecast: StringName) -> String:
	match landmark:
		&"merchant": return "E / X 交易 · 流浪商人"
		&"altar":
			if altar_uses >= ALTAR_LIMIT:
				return "荒野祭坛 · 本局次数已用完"
			return "E / X 献祭 · %s · %s · %d/%d" % [Storm.NAMES[forecast], "使用券×%d" % tickets if tickets > 0 else "500 金币", altar_uses, ALTAR_LIMIT]
	return ""


func altar_direction(arena: Node) -> String:
	if altar_uses >= ALTAR_LIMIT or (tickets == 0 and arena._coins < ALTAR_PRICE):
		return ""
	var at: Vector3 = arena._player.position
	var target: Node3D = arena._world.closest_frontier_altar(at, ALTAR_HINT_RANGE)
	if is_instance_valid(altar):
		var distance := altar.position.distance_to(at)
		if distance <= ALTAR_HINT_RANGE and (target == null or distance < target.position.distance_to(at)):
			target = altar
	if target == null:
		return ""
	var offset := (target.position - at).slide(Vector3.UP)
	if offset.length_squared() <= RANGE * RANGE:
		return "荒野祭坛 · 暂不可献祭"
	return "荒野祭坛 · " + Biomes.bearing_text(offset, offset.length())


func merchant_hint(at: Vector3, landmark: StringName) -> String:
	if not is_instance_valid(merchant) or merchant.is_queued_for_deletion() or landmark == &"merchant":
		return ""
	var offset := (merchant.position - at).slide(Vector3.UP)
	var distance := offset.length()
	if distance > MERCHANT_HINT_RANGE:
		return ""
	if distance <= RANGE:
		return "流浪商人 · 暂不可交易"
	return "流浪商人 · " + Biomes.bearing_text(offset, distance)


func refusal(arena: Node, id: StringName) -> String:
	if not GOODS.has(id):
		return "商品不存在"
	match id:
		HEAL:
			if arena._player.hp >= arena._player.max_hp:
				return "生命已满"
		DOUBLE_XP:
			if arena._time < xp_bonus_until:
				return "双倍经验尚未结束"
		WEAPON, PASSIVE:
			if _rank_candidates(arena, id).is_empty():
				return "没有可升级的项目"
		TICKET:
			if tickets + altar_uses >= ALTAR_LIMIT:
				return "本局祭坛额度不足"
		REVIVAL:
			if arena._has_revival or arena._revival_used:
				return "本局复活额度已占用"
	if arena._coins < int(GOODS[id][1]):
		return "金币不足"
	return ""


func buy(arena: Node, id: StringName) -> String:
	if arena._run_finished or arena._player.hp <= 0 or nearby(arena) != &"merchant":
		return "不在商人附近"
	var blocked := refusal(arena, id)
	if not blocked.is_empty():
		return blocked
	var price := int(GOODS[id][1])
	var message := "已购买%s" % GOODS[id][0]
	match id:
		HEAL: arena._use_healing_potion()
		DOUBLE_XP: xp_bonus_until = arena._time + 30.0
		WEAPON, PASSIVE:
			var choices := _rank_candidates(arena, id)
			var selected := choices[arena._loot_rng.randi_range(0, choices.size() - 1)]
			if not arena._apply_shop_rank(selected, id == WEAPON):
				return "无法提升等级"
			message = "已提升%s" % arena._build.title(selected)
		TICKET:
			tickets += 1
			arena._journal.peak("max.tickets", tickets)
		REVIVAL: arena._has_revival = true
	arena._coins -= price
	arena._journal.add("total.purchases")
	return message


func activate_altar(arena: Node) -> bool:
	if arena._run_finished or arena._player.hp <= 0 or nearby(arena) != &"altar":
		return false
	if altar_uses >= ALTAR_LIMIT:
		arena._hud.show_notice("本局祭坛次数已用完", arena._time)
		return false
	if tickets > 0:
		tickets -= 1
		arena._journal.add("total.coupon")
	elif arena._coins >= ALTAR_PRICE:
		arena._coins -= ALTAR_PRICE
	else:
		arena._hud.show_notice("祭坛需要 500 金币", arena._time)
		return false
	altar_uses += 1
	arena._journal.add("total.altars")
	arena._journal.peak("max.altars", altar_uses)
	var kind: StringName = arena._storm.next_kind
	arena._start_altar_disaster(kind)
	arena._hud.show_notice("献祭成功 · 召来%s" % Storm.NAMES[kind], arena._time)
	return true


func use_compass(arena: Node) -> bool:
	if compasses == 0 or arena._run_finished or arena._player.hp <= 0:
		return false
	var at: Vector3 = arena._player.position
	var cleared_drizzle: bool = arena._ambient_weather.clear_rain(arena.biome, arena._time)
	var stopped_acid := false
	var pending := false
	for index in range(arena._rains.size() - 1, -1, -1):
		var rain: Node3D = arena._rains[index]
		if rain.is_queued_for_deletion() or not rain.contains(at):
			continue
		if rain.active_left() <= 0.0:
			pending = pending or rain.warning_left() > 0.0
			continue
		stopped_acid = true
		rain.cancel()
		arena._rains.remove_at(index)
	var was_raining := cleared_drizzle or stopped_acid
	if not was_raining and pending:
		arena._hud.show_notice("气象罗盘 · 酸雨即将生效，未消耗", arena._time)
		return false
	compasses -= 1
	if not was_raining:
		var fresh: Node = arena._add_acid(at, false)
		fresh.begin_now(arena._time)
		arena._journal.add("total.start_rain")
	elif stopped_acid:
		arena._journal.add("total.stop_rain")
	arena._hud.show_notice("气象罗盘 · %s" % ("停止降雨" if was_raining else "酸雨开始"), arena._time)
	return true


func _rank_candidates(arena: Node, id: StringName) -> Array[StringName]:
	var choices: Array[StringName] = []
	var build: Build = arena._build
	if id == WEAPON:
		for owned in build.weapons:
			if not build.at_max(owned):
				choices.append(owned)
	else:
		for available in build.eligible():
			if Build.PASSIVES.has(available):
				choices.append(available)
	return choices


func _distance(arena: Node, land: Node3D, from: Vector3) -> float:
	if not is_instance_valid(land):
		return INF
	var distance := land.position.distance_to(from)
	return INF if distance > RANGE or (distance > 0.05 and arena._wall_between(from, land.position)) else distance


func _find_point(arena: Node3D, origin: Vector3, distances: Array[float], player: CharacterBody3D = null) -> Vector3:
	var turn: float = arena._loot_rng.randf_range(0, TAU)
	for distance in distances:
		for index in range(20):
			var at := origin + Vector3.BACK.rotated(Vector3.UP, turn + TAU * index / 20.0) * distance
			if arena._world.crowd_walls.contains(at) or arena._terrain.lava_at(at):
				continue
			if is_instance_valid(altar) and at.distance_squared_to(altar.position) < 3.2 * 3.2:
				continue
			if arena._wall_between(origin, at + origin.direction_to(at) * 0.42):
				continue
			if player == null or not player.test_move(player.global_transform, arena.to_global(at) - player.global_position):
				return at
	return Vector3.INF


