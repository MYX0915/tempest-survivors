extends RefCounted

const Storm = preload("res://game/storm.gd")
const FUNDAMENTALS := [40, 60, 80, 100, 120]
const WEATHER := [100, 150, 250]
const ECONOMY := [75, 125, 200]
const HP := &"hp"
const SPEED := &"speed"
const ATTACK := &"attack"
const ARMOR := &"armor"
const REGEN := &"regen"
const RESISTANCE := &"resistance"
const FREQUENCY := &"frequency"
const DURATION := &"duration"
const PICKUP := &"pickup"
const GOLD := &"gold"
const LUCK := &"luck"
const GROUPS := [[HP, SPEED, ATTACK, ARMOR, REGEN], [RESISTANCE, FREQUENCY, DURATION], [PICKUP, GOLD, LUCK]]
const TRACKS := {
	HP: ["生命", "最大生命 +10", FUNDAMENTALS],
	SPEED: ["迅捷", "移速 +3%", FUNDAMENTALS],
	ATTACK: ["法力", "攻击伤害 +5%", FUNDAMENTALS],
	ARMOR: ["护甲", "护甲 +1", FUNDAMENTALS],
	REGEN: ["活力", "每秒回血 +0.5", FUNDAMENTALS],
	RESISTANCE: ["灾害防护", "承受天灾伤害 −5%", WEATHER],
	FREQUENCY: ["灾害频率", "天灾频率 +10%", WEATHER],
	DURATION: ["灾害持续", "天灾持续 +10%", WEATHER],
	PICKUP: ["吸附范围", "经验吸附范围 +15%", ECONOMY],
	GOLD: ["金币收益", "获得金币 +10%", ECONOMY],
	LUCK: ["幸运", "幸运 +5%", ECONOMY],
}
const KILL_GOAL := 100
const DAMAGE_BONUSES := {Storm.THUNDER: 0.05, Storm.QUAKE: 0.10, Storm.MAGMA: 0.05, Storm.ACID: 0.05, Storm.FLOOD: 0.05}
const CODEX := {
	Storm.METEOR: "陨石留下的火区伤害 +5%",
	Storm.QUAKE: "裂缝伤害 +10%",
	Storm.THUNDER: "雷击伤害 +5%",
	Storm.BLIZZARD: "暴风雪对敌人额外减速 10%",
	Storm.TORNADO: "龙卷可额外卷入一名边缘敌人",
	Storm.MAGMA: "火系法术与熔岩伤害 +5%",
	Storm.ACID: "酸雨与毒雾伤害 +5%",
	Storm.FLOOD: "水系法术与洪水伤害 +5%",
}

var _ranks: Dictionary = {}
var _hazard_totals: Dictionary = {}


func configure(ranks: Dictionary, hazard_totals: Dictionary) -> void:
	_ranks = ranks.duplicate()
	_hazard_totals = hazard_totals.duplicate()


func rank(id: StringName) -> int:
	return int(_ranks.get(id, 0))


func mastered(kind: StringName) -> bool:
	return int(_hazard_totals.get(kind, 0)) >= KILL_GOAL


static func max_rank(id: StringName) -> int:
	return TRACKS[id][2].size()


static func cost(id: StringName, current: int) -> int:
	if not TRACKS.has(id) or current < 0 or current >= max_rank(id):
		return 0
	return int(TRACKS[id][2][current])
