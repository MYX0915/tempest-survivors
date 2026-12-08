extends RefCounted

const Regions = preload("res://game/painted_world_regions.gd")
const GROUP := &"painted_battle"
const RING := preload("res://assets/art_preview/world/ward-ring.svg")
const ROOT := "res://assets/art_preview/world/"
const STRUCTURES := [&"monastery", &"waste_arch", &"longhouse", &"throne", &"wall", &"column"]
const SITES := [&"healing_statue", &"oasis", &"hearth", &"ritual_altar", &"wood_chest", &"merchant"]
const SURFACES := [&"pond", &"lava", &"ice", &"river", &"flood", &"masonry"]
const PARTS := [&"plague_rat", &"witch_cat", &"demon_ember", &"snow_mirage", &"wrath_element", &"colossus_rock"]
const ITEMS := [&"coin", &"experience", &"heal_potion", &"revival_cross", &"chest", &"grimoire"]
const UTILITY := [&"magnet_flower", &"weather_compass", &"scorched-bones", &"star_chart", &"coin_pouch", &"ward_plate"]
const ELITES := [&"skeleton", &"goblin", &"bat", &"werewolf", &"cultist", &"gargoyle", &"troll"]
const PANELS := [&"woods", &"wastes", &"frost", &"king"]
const FX := {
	"fx-heat": [&"fireball", &"flame-pillar", &"meteor", &"holy-pillar", &"campfire", &"fire-tornado"],
	"fx-water": [&"water-orb", &"wave-crash", &"geyser", &"ice-lance", &"ice-shatter", &"blizzard"],
	"fx-storm": [&"acid-rain", &"lightning-strike", &"tornado", &"poison-cloud", &"smoke-bomb", &"earth-spike"],
	"fx-arcane": [&"arcane-orb", &"void-orb", &"hit-spark", &"quake", &"scorched-bones", &"weather-wind"],
}

static var _sheets: Dictionary[String, Image] = {}
static var _textures: Dictionary[StringName, Texture2D] = {}


static func active_at(node: Node) -> bool:
	var cursor := node
	while cursor != null:
		if cursor.is_in_group(GROUP):
			return true
		cursor = cursor.get_parent()
	return false


static func prop(id: StringName) -> Texture2D:
	if STRUCTURES.has(id):
		return _texture(id, "map-structures", STRUCTURES.find(id))
	return _texture(id, "map-sites", SITES.find(id))


static func surface(id: StringName) -> Texture2D:
	return _texture(id, "terrain-surfaces", SURFACES.find(id), false)


static func part(id: StringName) -> Texture2D:
	if id == &"wrath_release":
		var sheet := _load_sheet("wrath-release")
		if sheet == null:
			return null
		return _texture(id, "wrath-release", 0, true, 1, 1)
	return _texture(id, "encounter-parts", PARTS.find(id))


static func item(id: StringName) -> Texture2D:
	if UTILITY.has(id):
		return _texture(id, "utility-items", UTILITY.find(id))
	return _texture(id, "world-items", ITEMS.find(id))


static func elite(id: StringName) -> Texture2D:
	return _texture(StringName("split_" + String(id)), "elite-roster", ELITES.find(id), true, 4)


static func map_panel(id: StringName) -> Texture2D:
	return _texture(StringName("panel_" + String(id)), "map-panels", PANELS.find(id), false, 2)


static func effect(id: StringName) -> Texture2D:
	if id == &"scorched-bones":
		return item(id)
	for sheet: String in FX:
		var index: int = FX[sheet].find(id)
		if index >= 0:
			return _texture(id, sheet, index)
	return null


static func coat(material: StandardMaterial3D, id: StringName, tiling := Vector3.ONE) -> void:
	var ink := surface(id)
	if ink == null:
		return
	material.albedo_texture = ink
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.uv1_scale = tiling


static func style_sprite(view: Sprite3D, art: Texture2D, height: float) -> void:
	if art == null:
		return
	view.texture = art
	view.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	view.pixel_size = height / float(art.get_height())


static func _texture(id: StringName, sheet: String, index: int, cutout := true, columns := 3, rows := 2) -> Texture2D:
	if index < 0:
		return null
	if _textures.has(id):
		return _textures[id]
	var image := _load_sheet(sheet)
	if image == null:
		return null
	@warning_ignore("integer_division")
	var size := Vector2i(image.get_width() / columns, image.get_height() / rows)
	@warning_ignore("integer_division")
	var origin := Vector2i(index % columns, index / columns) * size
	var region := Rect2i(origin, size).grow(-3)
	if cutout and Regions.RECTS.has(sheet):
		region = Regions.RECTS[sheet][index][0]
	elif sheet == "map-panels":
		var height := roundi(region.size.x / 2.6)
		@warning_ignore("integer_division")
		region.position.y += (region.size.y - height) / 2
		region.size.y = height
	if not region.has_area():
		return null
	var cell := image.get_region(region)
	if not cutout:
		cell.generate_mipmaps()
	_textures[id] = ImageTexture.create_from_image(cell)
	return _textures[id]


static func _load_sheet(id: String) -> Image:
	if not _sheets.has(id):
		var path := ROOT + id + ".png"
		if not ResourceLoader.exists(path):
			return null
		var imported := load(path) as Texture2D
		if imported == null:
			return null
		_sheets[id] = imported.get_image()
	return _sheets[id]
