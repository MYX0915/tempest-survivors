extends RefCounted

const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const BossActor = preload("res://game/boss_actor.gd")
const Actor = preload("res://game/actor.gd")
const Achievements = preload("res://game/achievements.gd")
const Characters = preload("res://game/characters.gd")
const AcidRain = preload("res://game/hazards/acid_rain.gd")
const ACID_SURVIVAL := "max.rain"
const INTERVAL_EPSILON := 0.000000001

var values: Dictionary = {}
var _kill_times: Array[float] = []
var _streaks: Dictionary = {}
var _seen_combos: Dictionary = {}
var _cast_at := -INF
var committed := false
var damage_taken: Dictionary = {}
var last_hit: StringName = &""
var _bat_hits := 0
var _alive_since := 0.0
var _passives: Dictionary = {}
var _contacts: Dictionary = {}
const ELEMENTS := {
	Build.FIRE: &"fire", Build.ICE: &"ice", Build.CHAIN: &"lightning", Build.BONE: &"earth",
	Build.WATER: &"water", Build.HOLY: &"light", Build.CURSE: &"shadow",
	Storm.METEOR: &"fire", Storm.MAGMA: &"fire", Storm.BLIZZARD: &"ice", Storm.THUNDER: &"lightning",
	Storm.QUAKE: &"earth", Storm.FLOOD: &"water", Storm.TORNADO: &"wind", Storm.ACID: &"acid",
}
const DAMAGE_NAMES := {
	&"skeleton": "骷髅兵", &"goblin": "哥布林", &"bat": "暗影蝙蝠", &"werewolf": "狼人",
	&"cultist": "邪教徒法师", &"gargoyle": "石像鬼", &"troll": "巨魔",
	&"gargoyle_dive": "石像鬼俯冲",
	&"troll_rock": "巨魔落石", &"elite_fire": "精英火焰护甲",
	&"demon_ember": "小火魔", &"plague_rat": "瘟疫鼠", &"wrath_element": "荒野之怒的元素分身",
	&"meteor_impact": "陨石直击", &"meteor_fire": "陨石余火",
	&"tornado_pull": "龙卷吸入", &"fire_tornado_pull": "火龙卷吸入", &"tornado_escape": "龙卷挣脱",
	&"tornado_collision": "龙卷甩飞碰撞", &"fire_tornado_trail": "火龙卷地火",
	&"thin_ice": "薄冰破裂", &"ice_collapse": "冰崩", &"ice_fire": "冰火两重",
	&"steam": "蒸汽爆", &"acid_fume": "酸雨蚀火", &"witch_fog": "瘟疫女巫的毒雾",
	&"witch_bottle": "瘟疫女巫的毒区", &"demon_fire": "荒原炎魔的火区",
	&"demon_burst": "小火魔爆炸", &"unattributed": "未知伤害", &"disaster": "天灾",
	&"lord_dive": "石像鬼领主俯冲", &"lord_charge": "石像鬼领主冲撞",
	&"demon_breath": "荒原炎魔喷火", &"snow_fan": "北境雪女的冰锥",
	&"colossus_stomp": "地震巨像重踏", &"colossus_rock": "地震巨像抛岩",
	&"dragon_dive": "风暴巨龙俯冲", &"dragon_breath": "风暴巨龙吐息", &"dragon_lightning": "风暴巨龙落雷",
	&"witch_ambush": "瘟疫女巫闪现伏击", &"wrath_strike": "荒野之怒重击", &"wrath_barrage": "荒野之怒元素弹幕",
}


static func actor_source(attacker: Actor) -> StringName:
	if not is_instance_valid(attacker):
		return &"unattributed"
	return attacker.encounter_id if attacker is BossActor else attacker.kind


static func damage_name(source: StringName) -> String:
	return DAMAGE_NAMES.get(source, Storm.NAMES.get(source, Achievements.BOSS_NAMES.get(source, "未知伤害")))


func record_damage(source: StringName, amount: int, attacker: Actor = null) -> void:
	if amount <= 0:
		return
	last_hit = source
	damage_taken[source] = int(damage_taken.get(source, 0)) + amount
	if is_instance_valid(attacker) and attacker.kind == &"bat":
		_bat_hits += 1
		peak("max.feed_bat", _bat_hits)
	else:
		_bat_hits = 0


func add(key: String, amount := 1) -> void:
	values[key] = int(values.get(key, 0)) + amount


func peak(key: String, amount: float) -> void:
	values[key] = maxf(float(values.get(key, 0)), amount)


func see(key: String) -> void:
	values["seen." + key] = 1


func kill(now: float, kind: StringName, boss: StringName = &"") -> void:
	add("total.mob." + String(kind))
	if boss != &"":
		add("total.bosses")
		see("boss." + String(boss))
	_kill_times.append(now)
	while now - _kill_times.front() > 10.0:
		_kill_times.pop_front()
	peak("max.kill_burst", _kill_times.size())


func directional_hit(enemy: Actor, attack_from: Vector3) -> void:
	if enemy is BossActor and enemy.encounter_id == &"storm_dragon":
		var angle := (attack_from - enemy.position).slide(Vector3.UP).normalized()
		if angle.dot(enemy.combat_facing) < -0.55:
			add("total.dragon_back")


func hit_enemy(arena: Node, enemy: Actor, weapon: StringName, hazard: StringName, lethal: bool) -> void:
	if hazard == &"":
		enemy.player_attacked = true
		if enemy.kind == &"bat":
			_bat_hits = 0
	if enemy.elite == &"":
		return
	var element: StringName = ELEMENTS.get(weapon if hazard == &"" else hazard, &"")
	if element == &"":
		return
	enemy.elemental_hits[element] = arena._time
	if lethal:
		var recent := 0
		for time in enemy.elemental_hits.values():
			recent += int(arena._time - time <= 2.0)
		if recent >= 3:
			add("total.elite_elements")


func troll_follow(troll: Actor, following: bool, delta: float) -> void:
	if not following:
		troll.troll_follow_seconds = 0.0
		return
	troll.troll_follow_seconds += delta
	peak("max.troll_friend", troll.troll_follow_seconds)


func cast(now: float) -> void:
	_cast_at = now
	_streaks["max.rain_walk"] = 0.0


func combo(title: String) -> void:
	if not _seen_combos.has(title):
		_seen_combos[title] = true
		add("max.combos")


func interrupt_continuous_progress(enemies: Array[Actor], now: float) -> void:
	_streaks.clear()
	_bat_hits = 0
	_alive_since = now
	for enemy in enemies:
		if enemy.kind == &"troll":
			enemy.troll_follow_seconds = 0.0


func track_flood_survival(arena: Node) -> void:
	var elapsed := maxf(arena._terrain.tide_survival(arena._time, _alive_since), arena._volumes.flood_survival(arena._time, _alive_since))
	if elapsed > 0.0:
		peak("max.flood", elapsed)


func track_acid_survival(arena: Node, from: float, to: float) -> void:
	var spans: Array[AcidRain] = []
	for rain: AcidRain in arena._rains:
		if rain.is_queued_for_deletion() or not rain.contains(arena._player.position):
			continue
		var starts := rain.activation_at()
		var ends := rain.expiry_at()
		if starts <= from and ends >= to:
			_continuous(ACID_SURVIVAL, true, to - from)
			return
		if starts < to and ends > from:
			spans.append(rain)
	if spans.is_empty():
		_streaks.erase(ACID_SURVIVAL)
		return
	if spans.size() > 1:
		spans.sort_custom(func(a: AcidRain, b: AcidRain) -> bool: return a.activation_at() < b.activation_at())
	var streak := float(_streaks.get(ACID_SURVIVAL, 0.0))
	var covered_until := from
	for rain in spans:
		var end := minf(rain.expiry_at(), to)
		if end <= covered_until:
			continue
		var start := maxf(rain.activation_at(), from)
		if start - covered_until > INTERVAL_EPSILON:
			streak = 0.0
		streak += end - maxf(start, covered_until)
		peak(ACID_SURVIVAL, streak)
		covered_until = end
	_streaks[ACID_SURVIVAL] = streak if to - covered_until <= INTERVAL_EPSILON else 0.0


func track_blizzard_survival(seconds: float) -> void:
	if seconds > 0.0:
		values["max.snow"] = float(values.get("max.snow", 0.0)) + seconds


func exposure(arena: Node, delta: float) -> void:
	var point: Vector3 = arena._player.position
	var snow: bool = arena._regional_weather.blizzard_live(arena._time)
	var acid: bool = arena._in_active_acid(point)
	var moving: bool = arena._player.get_real_velocity().length_squared() > 0.15
	var grounded: bool = arena._is_grounded(arena._player)
	if snow and arena.character != Characters.AISHA and arena._player.hp > 0:
		contact(Storm.BLIZZARD)
	_continuous("max.lava", grounded and (arena._terrain.lava_at(point) or arena._regional_weather.magma_active_at(point, arena._time)), delta)
	var start_corner := absf(point.x) > 12 and absf(point.x) < 16 and absf(point.z) > 12 and absf(point.z) < 16
	_continuous("max.corner", grounded and not moving and start_corner, delta)
	_continuous("max.camp", grounded and not moving and arena._terrain.near_campfire(point, arena.CAMPFIRE_AT, 1.5), delta)
	_continuous("max.one_hp", arena._player.hp == 1, delta)
	if grounded and (arena._volumes.flooded(point) or (arena._terrain._tide and arena._terrain.natural_water_at(point))):
		contact(Storm.FLOOD)
	var raining: bool = acid or arena._ambient_weather.raining()
	_continuous("max.rain_walk", raining and moving and arena._time > _cast_at + 0.001, delta)


func _continuous(key: String, active: bool, delta: float) -> void:
	var amount := float(_streaks.get(key, 0.0)) + delta if active else 0.0
	_streaks[key] = amount
	peak(key, amount)


func observe_passives(build: Build) -> void:
	for id in build.passives:
		_passives[id] = true
	peak("max.passive_kinds", _passives.size())


func contact(kind: StringName) -> void:
	if not _contacts.has(kind) and Storm.NAMES.has(kind):
		_contacts[kind] = true
		peak("max.hazard_contacts", _contacts.size())


func report(arena: Node, won: bool) -> Dictionary:
	if committed:
		return {}
	if arena._player.hp > 0:
		track_flood_survival(arena)
	observe_passives(arena._build)
	var report := values.duplicate()
	report["total.combat_seconds"] = arena._time
	report["total.kills"] = arena._kills
	report["max.kills"] = arena._kills
	var hazard := 0
	for amount in arena._pending_hazard_kills.values():
		hazard += int(amount)
	report["total.hazard"] = hazard
	report["max.hazard"] = hazard
	report["max.guides"] = int(values.get("total.guides", 0))
	if arena.abyss:
		report["max.abyss_seconds"] = int(arena._time)
	if won:
		report["total.wins"] = 1
		report["seen.map." + String(arena.biome)] = 1
		report["seen.hero." + String(arena.character)] = 1
		report["max.win_no_heal"] = int(not arena._healing_item_used)
		report["max.win_no_revive"] = int(not arena._revival_used)
		report["max.win_low_level"] = int(arena._build.level < 15)
		report["max.win_no_passives"] = int(_passives.is_empty())
		report["max.win_solo_weapon"] = int(arena._build.weapons.size() == 1)
		report["max.win_no_guide"] = int(int(values.get("total.guides", 0)) == 0)
		report["max.win_rush"] = int(arena._rush and arena._time < arena.RUSH_LIMIT)
		report["max.win_no_altar"] = int(int(values.get("total.altars", 0)) == 0)
		report["max.win_no_trade"] = int(int(values.get("total.purchases", 0)) == 0)
		report["max.win_no_damage"] = int(int(values.get("total.damage_hits", 0)) == 0)
		report["max.win_no_hazard"] = int(int(values.get("total.hazard_hits", 0)) == 0)
		report["max.win_abyss"] = int(arena.abyss)
		report["max.win_daily"] = int(arena._daily_day != "")
		report["max.win_no_elite"] = int(int(values.get("total.elites", 0)) == 0)
	return report
