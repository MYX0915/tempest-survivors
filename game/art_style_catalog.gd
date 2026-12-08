extends RefCounted

const Biomes = preload("res://game/biomes.gd")
const BASE := "res://assets/art_preview/"
const WOODLAND := preload("res://assets/art_preview/woodland-floor.png")
const HEROES := {
	&"nyssa": Rect2i(0, 0, 511, 510), &"kane": Rect2i(513, 0, 509, 510),
	&"aisha": Rect2i(1024, 0, 512, 510), &"veyl": Rect2i(0, 519, 465, 505),
	&"gareth": Rect2i(478, 516, 524, 508), &"roland": Rect2i(1017, 511, 519, 513),
}
const BOSSES := [&"gargoyle_lord", &"scorch_demon", &"snow_maiden", &"plague_witch", &"earth_colossus", &"storm_dragon"]
const ENEMIES := {
	&"skeleton": Rect2i(0, 0, 510, 510),
	&"goblin": Rect2i(511, 0, 484, 509),
	&"bat": Rect2i(996, 0, 540, 510),
	&"cultist": Rect2i(0, 510, 510, 514),
	&"gargoyle": Rect2i(511, 510, 473, 514),
	&"troll": Rect2i(985, 510, 551, 514),
}
const SCENERY := [&"tree", &"ridge", &"snow_tree", &"altar"]
const FLOOR_COLUMNS := {Biomes.WASTES: 0, Biomes.FROST: 1, Biomes.KING: 2}
const SKIN_TINT := {
	&"holy_armor": Color("#fff1a0"),
	&"verdigris": Color("#a3e4aa"),
	&"tide_deep": Color("#83c7ef"),
	&"storm_silver": Color("#d5e6ff"),
	&"ashes": Color("#d6bdb5"),
	&"true_gold": Color("#ffdb8b"),
}

static var _textures: Dictionary[StringName, Texture2D] = {}
static var _sources: Dictionary[String, Image] = {}


static func hero(id: StringName) -> Texture2D:
	if id == &"maud":
		return _cut(&"maud", "maud-cast", Rect2i(1673, 44, 461, 590))
	return _cut(id, "hero-roster", HEROES[id]) if HEROES.has(id) else null


static func enemy(id: StringName) -> Texture2D:
	if not ENEMIES.has(id):
		return null
	return _cut(id, "enemy-roster", ENEMIES[id])


static func boss(id: StringName) -> Texture2D:
	return _cell(id, "boss-roster", BOSSES.find(id))


static func scenery(id: StringName) -> Texture2D:
	var index := SCENERY.find(id)
	if index < 0:
		return null
	var image := _source("biome-props")
	if image == null:
		return null
	var size := Vector2i(image.get_size() / 2)
	@warning_ignore("integer_division")
	return _cut(id, "biome-props", Rect2i(Vector2i(index % 2, index / 2) * size, size))


static func wrath() -> Texture2D:
	var source := _source("wild-wrath")
	return _cut(&"wild_wrath", "wild-wrath", Rect2i(Vector2i.ZERO, source.get_size())) if source != null else null


static func floor_for(biome: StringName) -> Texture2D:
	if biome == Biomes.WOODS:
		return WOODLAND
	if not FLOOR_COLUMNS.has(biome):
		return null
	if not _textures.has(biome):
		var image := _source("biome-floors")
		if image == null:
			return null
		@warning_ignore("integer_division")
		var band := image.get_width() / 3
		@warning_ignore("integer_division")
		var y := (image.get_height() - band) / 2
		var tile := image.get_region(Rect2i(int(FLOOR_COLUMNS[biome]) * band + 3, y, band - 6, band - 6))
		tile.generate_mipmaps()
		_textures[biome] = ImageTexture.create_from_image(tile)
	return _textures[biome]


static func _cell(id: StringName, sheet: String, index: int) -> Texture2D:
	if index < 0:
		return null
	if _textures.has(id):
		return _textures[id]
	var image := _source(sheet)
	if image == null:
		return null
	@warning_ignore("integer_division")
	var size := Vector2i(image.get_width() / 3, image.get_height() / 2)
	@warning_ignore("integer_division")
	return _cut(id, sheet, Rect2i(Vector2i(index % 3, index / 3) * size, size))


static func _cut(id: StringName, sheet: String, rect: Rect2i) -> Texture2D:
	if _textures.has(id):
		return _textures[id]
	var source := _source(sheet)
	if source == null:
		return null
	var cell := source.get_region(rect)
	var bounds := cell.get_used_rect()
	if not bounds.has_area():
		return null
	# Keep a transparent border when possible, avoiding sampling neighbouring sprites.
	cell = cell.get_region(bounds.grow(4).intersection(Rect2i(Vector2i.ZERO, cell.get_size())))
	_textures[id] = ImageTexture.create_from_image(cell)
	return _textures[id]


static func _source(sheet: String) -> Image:
	if not _sources.has(sheet):
		var path := BASE + sheet + ".png"
		if not ResourceLoader.exists(path):
			return null
		var texture := load(path) as Texture2D
		_sources[sheet] = texture.get_image()
	return _sources[sheet]
