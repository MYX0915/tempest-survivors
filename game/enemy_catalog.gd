extends RefCounted

# [HP, 接触伤害, 基础移速(px/s), XP, 首次出现秒数, 精灵]
const PROFILES := {
	&"skeleton": [20, 8, 45, 1, 0.0, preload("res://assets/actors/skeleton.svg")],
	&"goblin": [12, 6, 80, 1, 30.0, preload("res://assets/actors/goblin.svg")],
	&"bat": [15, 5, 90, 1, 60.0, preload("res://assets/actors/bat.svg")],
	&"werewolf": [45, 15, 60, 3, 180.0, preload("res://assets/actors/werewolf.svg")],
	&"cultist": [30, 12, 40, 4, 240.0, preload("res://assets/actors/cultist.svg")],
	&"gargoyle": [120, 18, 55, 8, 360.0, preload("res://assets/actors/gargoyle.svg")],
	&"troll": [300, 25, 30, 15, 420.0, preload("res://assets/actors/troll.svg")],
}
const WAVES: Array[StringName] = [&"bat", &"werewolf", &"cultist", &"gargoyle", &"troll"]
const INTERVAL := {&"bat": 18.0, &"werewolf": 22.0, &"cultist": 19.0, &"gargoyle": 24.0, &"troll": 36.0}
# [登场时间, 敌人阵容, 是否固定掉落宝箱]
const ELITE_WAVES := [
	[240.0, [&"werewolf"], false],
	[360.0, [&"gargoyle"], true],
	[366.0, [&"cultist"], true],
	[372.0, [&"gargoyle"], true],
	[720.0, [&"gargoyle", &"cultist", &"gargoyle", &"cultist"], true],
]
const ELITE_TAGS: Array[StringName] = [&"flame", &"charge", &"split", &"swift", &"steel", &"leech", &"summon", &"resistant"]
const ELITE_TINT := {
	&"flame": Color("#ef7b50"), &"charge": Color("#efab79"), &"split": Color("#eac782"),
	&"swift": Color("#a6e690"), &"steel": Color("#c4d6ee"), &"leech": Color("#c487e9"),
	&"summon": Color("#a6a4b3"), &"resistant": Color("#91e8eb"),
}
const HEAD_REGIONS := {
	&"skeleton": Rect2i(5, 4, 21, 19),
	&"goblin": Rect2i(1, 6, 30, 18),
	&"bat": Rect2i(10, 6, 12, 15),
	&"werewolf": Rect2i(2, 1, 27, 23),
	&"cultist": Rect2i(4, 3, 24, 21),
	&"gargoyle": Rect2i(16, 9, 18, 23),
	&"troll": Rect2i(8, 4, 32, 27),
}

static var _split_sprites: Dictionary[StringName, Texture2D] = {}


static func split_sprite(kind: StringName) -> Texture2D:
	if _split_sprites.has(kind):
		return _split_sprites[kind]
	var art: Texture2D = PROFILES[kind][5]
	var body := art.get_image()
	body.convert(Image.FORMAT_RGBA8)
	var crop: Rect2i = HEAD_REGIONS[kind]
	var head := body.get_region(crop)
	var size := Vector2i(head.get_size() * 0.72)
	head.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	var margin := maxi(3, size.x - 8)
	var canvas := Image.create_empty(body.get_width() + margin * 2, body.get_height(), false, Image.FORMAT_RGBA8)
	canvas.blit_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), Vector2i(margin, 0))
	# Paint the extra heads in front of wings so flying enemies keep the same cue.
	var y := crop.position.y + 5
	canvas.blend_rect(head, Rect2i(Vector2i.ZERO, size), Vector2i(0, y))
	head.flip_x()
	canvas.blend_rect(head, Rect2i(Vector2i.ZERO, size), Vector2i(canvas.get_width() - size.x, y))
	var variant := ImageTexture.create_from_image(canvas)
	_split_sprites[kind] = variant
	return variant


static func band(seconds: float) -> Vector3:
	if seconds >= 1200: return Vector3(8.0, 3.0, 3.0)
	if seconds >= 900: return Vector3(5.0, 2.0, 2.5)
	if seconds >= 600: return Vector3(3.0, 1.5, 2.0)
	if seconds >= 300: return Vector3(1.8, 1.2, 1.5)
	return Vector3.ONE
