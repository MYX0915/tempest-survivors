extends RefCounted

const WOODS := &"woods"
const WASTES := &"wastes"
const FROST := &"frost"
const KING := &"king"
const ORDER: Array[StringName] = [WOODS, WASTES, FROST, KING]
const DATA := {
	WOODS: {"name": "枯萎林地", "price": 0, "ground": "#303f35", "path": "#514f43", "stone": "#697465", "sun": "#ffdfab", "detail": "废修道院 / 雷雨水洼 / 回血圣像"},
	WASTES: {"name": "焦热荒原", "price": 1000, "ground": "#79513c", "path": "#9d714a", "stone": "#70524d", "sun": "#ffcc99", "detail": "骸骨沙海 / 熔岩河 / 绿洲庇护"},
	FROST: {"name": "北境冰原", "price": 2000, "ground": "#779ba7", "path": "#a5b6b9", "stone": "#536d82", "sun": "#d7eaff", "detail": "冰封长屋 / 易碎薄冰 / 篝火取暖"},
	KING: {"name": "王之废墟", "price": 3500, "ground": "#434656", "path": "#676778", "stone": "#747284", "sun": "#e1d1ff", "detail": "城堡广场 / 地下河涨潮 / 王座宝箱"},
}

const HEAL_STATUE := Vector3(8.0, 0, -5.0)
const HEAL_STATUE_RADIUS := 2.05
const OASIS := Vector3(-7.5, 0, 4.25)
const OASIS_RADIUS := 2.0
const THRONE_LOOT := Vector3(0, 0, -9.5)
const THIN_ICE := [Vector3(-6.8, 0, 1.8), Vector3(6.7, 0, 4.2)]
const THIN_RADIUS := 2.35
const CHANNEL_X := 12.4
const CHANNEL_WIDTH := 2.4
const TIDE_WIDTH := 4.5
const RIVER_DEPTH := 32.0
const LAVA_STEP := 1.7
const LAVA_COUNT := 20
const LAVA_WIDTH := 1.30


static func lava_x(index: int) -> float:
	return 4.8 + sin(index * 0.61) * 1.4


static func lava_z(index: int) -> float:
	return (float(index) - (LAVA_COUNT - 1) * 0.5) * LAVA_STEP


static func lava_at(point: Vector3) -> bool:
	var i := roundi(point.z / LAVA_STEP + (LAVA_COUNT - 1) * 0.5)
	return i >= 0 and i < LAVA_COUNT and absf(point.x - lava_x(i)) < LAVA_WIDTH * 0.5


static func circle_at(point: Vector3, center: Vector3, radius: float) -> bool:
	return (point - center).slide(Vector3.UP).length_squared() <= radius * radius


static func bearing_text(offset: Vector3, distance: float) -> String:
	var direction := "东" if offset.x >= 0.0 else "西"
	if absf(offset.z) >= absf(offset.x) * 0.45:
		direction = ("" if absf(offset.x) < absf(offset.z) * 0.45 else direction) + ("南" if offset.z >= 0.0 else "北")
	return "%s %d 米" % [direction, ceili(distance)]
