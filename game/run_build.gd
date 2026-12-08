extends RefCounted

const MAX_SLOTS := 6
const WEAPON_CAP := 8
const FOCUSED_OFFER_LEVEL := 5
const LAST_NEW_WEAPON_OFFER_LEVEL := 8
const WEAPON_FLOOR_OFFSET := 5
const ARCANE := &"arcane"
const FIRE := &"fire"
const ICE := &"ice"
const CHAIN := &"chain"
const WATER := &"water"
const BONE := &"bone"
const HOLY := &"holy"
const CURSE := &"curse"
const TOME := &"tome"
const CORE := &"core"
const BOOTS := &"boots"
const MAGNET := &"magnet"
const HOLY_BADGE := &"holy_badge"
const FROST := &"frost"
const STORM_EYE := &"storm_eye"
const TIDE := &"tide"
const TATTOO := &"tattoo"
const MASK := &"mask"
const FANG := &"fang"
const HORSESHOE := &"horseshoe"
const HEAL := &"heal"
const AFFINITY := &"affinity"
const STORM_CALLER := &"storm_caller"
const AFTERMATH := &"aftermath"
const FORESIGHT := &"foresight"
const FIRE_TWISTER := &"fusion_fire_twister"
const WATER_NET := &"fusion_water_net"
const STEAM_BURST := &"fusion_steam_burst"
const THERMAL_SHOCK := &"fusion_thermal_shock"
const SAND_BLIND := &"fusion_sand_blind"
const TOXIC_FUME := &"fusion_toxic_fume"
const ICE_RESONANCE := &"fusion_ice_resonance"
const EARTH_SURGE := &"fusion_earth_surge"

# [名称, 对应被动, 进化, Lv.1伤害, Lv.8伤害, Lv.1数量, Lv.8数量, 冷却秒数]
const WEAPONS := {
	ARCANE: ["奥术飞弹", TOME, "奥术风暴", 15, 22, 1, 6, 1.5],
	FIRE: ["火球", CORE, "超新星", 25, 40, 1, 3, 2.0],
	ICE: ["冰锥", FROST, "绝对零度", 12, 12, 3, 5, 1.8],
	CHAIN: ["雷电链", STORM_EYE, "天罚", 18, 18, 2, 5, 2.5],
	WATER: ["水箭", TIDE, "深渊海啸", 10, 10, 2, 5, 1.2],
	BONE: ["骨刺", TATTOO, "大地撕裂", 20, 20, 1, 4, 3.0],
	HOLY: ["圣光弹", HOLY_BADGE, "神圣审判", 18, 18, 1, 3, 2.0],
	CURSE: ["诅咒法球", MASK, "虚空吞噬", 15, 15, 1, 4, 4.0],
}
const WEAPON_COUNTS := {FIRE: "连发", CHAIN: "跳数", BONE: "骨刺", CURSE: "法球"}
const WEAPON_CAP_EFFECTS := {
	FIRE: "留下余火", ICE: "命中减速", CHAIN: "命中麻痹", WATER: "水花溅射",
	BONE: "命中流血", HOLY: "击杀回血", CURSE: "命中诅咒",
}
const EVOLUTION_EFFECTS := {
	ARCANE: "八发奥术弹持续环绕", FIRE: "爆炸后留下熔岩", ICE: "全屏冻结，随后碎冰",
	CHAIN: "周期性召唤天雷", WATER: "浪涌击退并留下水域", BONE: "全屏裂缝击飞敌人",
	HOLY: "降下持续伤害的光柱", CURSE: "扩大法球并吸附敌人",
}
const PASSIVES := {
	TOME: ["荒野宝典", "法术冷却 −5%", 6],
	CORE: ["焦热核心", "火焰伤害 +15%", 6],
	FROST: ["永霜结晶", "冰伤 +15% · 减速 +10%", 6],
	STORM_EYE: ["风暴之眼", "雷电伤害 +15%", 6],
	TIDE: ["潮汐符文", "水伤 +15% · 水域 +20%", 6],
	TATTOO: ["地脉纹身", "土系伤害 +15%", 6],
	HOLY_BADGE: ["圣徽", "光伤 +15% · 克制不死", 6],
	MASK: ["暗影面具", "暗伤 +15% · 暴击 +5%", 6],
	BOOTS: ["神速之靴", "移动速度 +5%", 6],
	FANG: ["吸血獠牙", "伤害的 2% 转化为生命", 5],
	MAGNET: ["磁力吊坠", "拾取范围 +20%", 6],
	HORSESHOE: ["幸运马蹄铁", "幸运 +10%", 6],
}
const PERKS := {
	AFFINITY: ["天灾亲和", "受到的天灾伤害 −40%"],
	STORM_CALLER: ["风暴召唤者", "天灾触发频率 +30%"],
	AFTERMATH: ["灾后余生", "每种活跃天灾结束时恢复 20% 最大生命"],
	FORESIGHT: ["逆天之瞳", "下一次计划天灾提前 3 秒显示范围"],
	FIRE_TWISTER: ["元素融合：火龙卷", "龙卷经过岩浆时触发"],
	WATER_NET: ["元素融合：链式雷网", "落雷命中水域时触发"],
	STEAM_BURST: ["元素融合：蒸汽爆", "火球或熔岩接触水时触发"],
	THERMAL_SHOCK: ["元素融合：冰火两重", "雪停五秒内遇陨石时触发"],
	SAND_BLIND: ["元素融合：沙暴盲", "沙暴期间风向改变时触发"],
	TOXIC_FUME: ["元素融合：酸雨蚀火", "酸雨熄灭火区时触发"],
	ICE_RESONANCE: ["元素融合：冰雷共振", "雷击命中冻结敌人时触发"],
	EARTH_SURGE: ["元素融合：大地涌动", "地震裂缝穿过水域时触发"],
}
# XP is spent between consecutive levels; extra XP carries forward.
const EARLY_COSTS := [5, 10, 20, 35, 55, 80, 110, 150, 200]

var level := 1
var xp := 0
var total_xp := 0
var weapons: Dictionary[StringName, int] = {ARCANE: 1}
var character_luck := 0.0
var character_cdr := 0.0
var passives: Dictionary[StringName, int] = {}
var perks: Array[StringName] = []
var choices: Array[StringName] = []
var focused_choice := &""


static func cost_for(target_level: int) -> int:
	if target_level <= 10:
		return EARLY_COSTS[maxi(0, target_level - 2)]
	if target_level <= 15:
		return 200 + (target_level - 10) * 80
	if target_level <= 20:
		return 600 + (target_level - 15) * 120
	return 1200 + (target_level - 20) * 200


func award(amount: int, rng: RandomNumberGenerator, can_heal := true) -> void:
	assert(amount > 0)
	xp += amount
	total_xp += amount
	_queue_level(rng, can_heal)


func choose(index: int, rng: RandomNumberGenerator, can_heal_next := true) -> StringName:
	if index < 0 or index >= choices.size():
		return &""
	var id := choices[index]
	for weapon in weapons:
		weapons[weapon] = _weapon_rank_after_choice(weapon, id)
	if WEAPONS.has(id):
		if not weapons.has(id):
			weapons[id] = 1
	elif PASSIVES.has(id):
		passives[id] = passives.get(id, 0) + 1
	elif PERKS.has(id):
		perks.append(id)
	choices.clear()
	focused_choice = &""
	_queue_level(rng, can_heal_next)
	return id


func _queue_level(rng: RandomNumberGenerator, can_heal: bool) -> void:
	var cost := cost_for(level + 1)
	if not choices.is_empty() or xp < cost:
		return
	xp -= cost
	level += 1
	var pool := eligible()
	if not can_heal and pool.size() == 1:
		# An exhausted build still earns its levels; it has no decision to block on.
		while xp >= cost_for(level + 1):
			xp -= cost_for(level + 1)
			level += 1
		return
	if level >= FOCUSED_OFFER_LEVEL:
		focused_choice = _focused_upgrade(pool, rng)
		if focused_choice != &"":
			choices.append(focused_choice)
			pool.erase(focused_choice)
	for index in range(mini(3 - choices.size(), pool.size())):
		var pick := _weighted_index(pool, index, rng)
		var previous := pool[index]
		pool[index] = pool[pick]
		pool[pick] = previous
		choices.append(pool[index])
	if level < FOCUSED_OFFER_LEVEL and weapons.size() == 1:
		_ensure_opening_weapon(pool, rng)
	if not can_heal:
		_replace_unusable_heal(pool, rng.state)
	if passives.is_empty():
		_ensure_non_passive_offer(pool, can_heal, rng.state)
	if level >= FOCUSED_OFFER_LEVEL and level <= LAST_NEW_WEAPON_OFFER_LEVEL:
		_ensure_new_weapon_offer(rng.state)


func _ensure_new_weapon_offer(draw_state: int) -> void:
	if weapons.size() >= MAX_SLOTS:
		return
	for id in choices:
		if WEAPONS.has(id) and not weapons.has(id):
			return
	var candidates: Array[StringName] = []
	for id: StringName in WEAPONS:
		if not weapons.has(id):
			candidates.append(id)
	for slot in range(choices.size() - 1, -1, -1):
		if choices[slot] == focused_choice or choices[slot] == HEAL:
			continue
		var replacement_rng := RandomNumberGenerator.new()
		replacement_rng.seed = draw_state
		choices[slot] = candidates[replacement_rng.randi_range(0, candidates.size() - 1)]
		return


func _replace_unusable_heal(pool: Array[StringName], draw_state: int) -> void:
	var slot := choices.find(HEAL)
	if slot < 0:
		return
	var candidates: Array[StringName] = []
	for id in pool:
		if id != HEAL and id not in choices:
			candidates.append(id)
	if candidates.is_empty():
		choices.remove_at(slot)
		return
	# Keep the other offers and combat random stream unchanged.
	var replacement_rng := RandomNumberGenerator.new()
	replacement_rng.seed = draw_state
	choices[slot] = candidates[_weighted_index(candidates, 0, replacement_rng)]


func _ensure_opening_weapon(pool: Array[StringName], rng: RandomNumberGenerator) -> void:
	# Keep natural weapon and rank-up offers; avoid a completely passive opening.
	for id in choices:
		if WEAPONS.has(id):
			return
	var candidates: Array[StringName] = []
	for id in pool:
		if WEAPONS.has(id):
			candidates.append(id)
	if not candidates.is_empty():
		choices[choices.size() - 1] = candidates[rng.randi_range(0, candidates.size() - 1)]


func _ensure_non_passive_offer(pool: Array[StringName], can_heal: bool, draw_state: int) -> void:
	for id in choices:
		if not PASSIVES.has(id):
			return
	var candidates: Array[StringName] = []
	for id in pool:
		if not PASSIVES.has(id) and (id != HEAL or can_heal):
			candidates.append(id)
	if candidates.is_empty() or choices.is_empty():
		return
	# Preserve the recommendation and the combat stream when an alternative exists.
	var replacement_rng := RandomNumberGenerator.new()
	replacement_rng.seed = draw_state
	choices[choices.size() - 1] = candidates[_weighted_index(candidates, 0, replacement_rng)]


func _focused_upgrade(pool: Array[StringName], rng: RandomNumberGenerator) -> StringName:
	var closest: Array[StringName] = []
	var unpaired: Array[StringName] = []
	var best := INF
	for weapon in weapons:
		var passive: StringName = WEAPONS[weapon][1]
		var needed := WEAPON_CAP - weapons[weapon]
		if not passives.has(passive) and passives.size() >= MAX_SLOTS:
			if needed > 0:
				unpaired.append(weapon)
			continue
		var upgrade := weapon if needed > 0 else passive
		if upgrade not in pool:
			continue
		var remaining := needed + int(PASSIVES[passive][2]) - passive_rank(passive)
		if remaining < best:
			best = remaining
			closest.clear()
		if remaining == best:
			closest.append(upgrade)
	var candidates := closest if not closest.is_empty() else unpaired
	return &"" if candidates.is_empty() else candidates[rng.randi_range(0, candidates.size() - 1)]


func _weighted_index(pool: Array[StringName], start: int, rng: RandomNumberGenerator) -> int:
	var luck := character_luck + passive_rank(HORSESHOE) * 0.10
	if luck == 0.0:
		return rng.randi_range(start, pool.size() - 1)
	var weights := PackedFloat32Array()
	for i in range(start, pool.size()):
		weights.append(1.0 + luck if PERKS.has(pool[i]) else 1.0)
	return start + rng.rand_weighted(weights)

func eligible() -> Array[StringName]:
	var pool: Array[StringName] = [HEAL]
	for id: StringName in WEAPONS:
		if _can_add_rank(weapons, id, WEAPON_CAP):
			pool.append(id)
	for id: StringName in PASSIVES:
		if _can_add_rank(passives, id, PASSIVES[id][2]):
			pool.append(id)
	for id: StringName in PERKS:
		if id not in perks:
			pool.append(id)
	return pool


func _can_add_rank(items: Dictionary[StringName, int], id: StringName, cap: int) -> bool:
	return items[id] < cap if items.has(id) else items.size() < MAX_SLOTS



func upgrade_owned_weapon(id: StringName) -> bool:
	if not weapons.has(id) or at_max(id):
		return false
	weapons[id] += 1
	return true


func grant_passive(id: StringName) -> bool:
	if not can_grant_passive(id):
		return false
	passives[id] = passives.get(id, 0) + 1
	return true


func can_grant_passive(id: StringName) -> bool:
	return PASSIVES.has(id) and _can_add_rank(passives, id, PASSIVES[id][2])

func evolved(id: StringName) -> bool:
	var requirement: StringName = WEAPONS[id][1]
	return weapons.get(id, 0) == WEAPON_CAP and passives.get(requirement, 0) == PASSIVES[requirement][2]


func evolution_using(passive: StringName) -> StringName:
	for id in weapons:
		if WEAPONS[id][1] == passive and evolved(id):
			return id
	return &""


func weapon_damage(id: StringName, rank := 0) -> int:
	var data: Array = WEAPONS[id]
	return elemental_damage(id, lerpf(data[3], data[4], _rank_fraction(id, rank)))


func elemental_damage(id: StringName, base: float) -> int:
	var bonus := 0.0 if id == ARCANE else 0.15 * passive_rank(WEAPONS[id][1])
	return roundi(base * (1.0 + bonus))


func fire_damage(base: float) -> int:
	return elemental_damage(FIRE, base)


func shot_count(id: StringName, rank := 0) -> int:
	var data: Array = WEAPONS[id]
	return floori(lerpf(data[5], data[6], _rank_fraction(id, rank)))


func cooldown(id: StringName) -> float:
	var seconds := float(WEAPONS[id][7])
	if id == CHAIN and evolved(CHAIN):
		seconds = 5.0
	return seconds * (1.0 - clampf(0.05 * passive_rank(TOME) + character_cdr, -0.4, 0.8))


func passive_rank(id: StringName) -> int:
	return passives.get(id, 0)


func at_max(id: StringName) -> bool:
	return weapons.get(id, 0) == WEAPON_CAP


func _rank_fraction(id: StringName, rank: int) -> float:
	var level_at_rank: int = rank if rank > 0 else weapons.get(id, 1)
	return float(level_at_rank - 1) / float(WEAPON_CAP - 1)


func move_multiplier() -> float:
	return 1.0 + 0.05 * passives.get(BOOTS, 0)


func pickup_multiplier() -> float:
	return 1.0 + 0.20 * passives.get(MAGNET, 0)


func disaster_damage_multiplier() -> float:
	return 0.60 if AFFINITY in perks else 1.0


func disaster_frequency_multiplier() -> float:
	return 1.30 if STORM_CALLER in perks else 1.0


func combo_allowed(id: StringName, rng: RandomNumberGenerator) -> bool:
	return id in perks or rng.randf() < 0.20


func title(id: StringName) -> String:
	if WEAPONS.has(id):
		return WEAPONS[id][2] if evolved(id) else WEAPONS[id][0]
	if PASSIVES.has(id):
		return PASSIVES[id][0]
	if PERKS.has(id):
		return PERKS[id][0]
	return "恢复生命"


func choice_text(id: StringName, healing := -1) -> String:
	if WEAPONS.has(id):
		return _weapon_choice_text(id)
	if PASSIVES.has(id):
		var rank := passive_rank(id) + 1
		var description := "%s  Lv.%d\n%s" % [title(id), rank, PASSIVES[id][1]]
		if rank == PASSIVES[id][2]:
			for weapon in weapons:
				if _weapon_rank_after_choice(weapon, id) == WEAPON_CAP and WEAPONS[weapon][1] == id:
					return description + "\n" + _evolution_preview(weapon)
		return description
	if PERKS.has(id):
		return "%s\n%s" % [title(id), PERKS[id][1]]
	if healing >= 0:
		return "%s\n立即回复 %d 点生命" % [title(id), healing]
	return "%s\n立即回复 30%% 最大生命" % title(id)


func _weapon_choice_text(id: StringName) -> String:
	var current: int = weapons.get(id, 0)
	var next := _weapon_rank_after_choice(id, id)
	var passive: StringName = WEAPONS[id][1]
	var heading := "%s\n%s Lv.%d" % [title(id), "获得" if current == 0 else "升级至", next]
	if next == WEAPON_CAP and passive_rank(passive) == PASSIVES[passive][2]:
		return heading + "\n" + _evolution_preview(id)
	if next == WEAPON_CAP and WEAPON_CAP_EFFECTS.has(id):
		heading += " · " + WEAPON_CAP_EFFECTS[id]
	return "%s\n%s\n进化需%s满级" % [heading, _weapon_rank_preview(id, current, next), title(passive)]


func weapon_rank_floor() -> int:
	return clampi(level - WEAPON_FLOOR_OFFSET, 1, WEAPON_CAP)


func pending_weapon_floor() -> int:
	var rank := weapon_rank_floor()
	for current: int in weapons.values():
		if current < rank:
			return rank
	return 0


func _weapon_rank_after_choice(weapon: StringName, selected: StringName) -> int:
	var current := int(weapons.get(weapon, 0))
	if current == 0:
		return 1
	return clampi(current + int(weapon == selected), weapon_rank_floor(), WEAPON_CAP)


func _weapon_rank_preview(id: StringName, current: int, next: int) -> String:
	var count_name: String = WEAPON_COUNTS.get(id, "弹数")
	var damage := weapon_damage(id, next)
	var count := shot_count(id, next)
	if current == 0:
		return "伤害 %d · %s %d" % [damage, count_name, count]
	var changes := PackedStringArray()
	var previous_damage := weapon_damage(id, current)
	var previous_count := shot_count(id, current)
	if previous_damage != damage:
		changes.append("伤害 %d→%d" % [previous_damage, damage])
	if previous_count != count:
		changes.append("%s %d→%d" % [count_name, previous_count, count])
	if not changes.is_empty():
		return " · ".join(changes)
	for rank in range(next + 1, WEAPON_CAP + 1):
		if shot_count(id, rank) != count:
			return "Lv.%d %s增至 %d" % [rank, count_name, shot_count(id, rank)]
		if weapon_damage(id, rank) != damage:
			return "Lv.%d 伤害增至 %d" % [rank, weapon_damage(id, rank)]
	return "武器等级推进"


func _evolution_preview(id: StringName) -> String:
	return "立即进化：%s\n%s" % [WEAPONS[id][2], EVOLUTION_EFFECTS[id]]
