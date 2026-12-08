extends RefCounted

const Regions = preload("res://game/painted_gait_regions.gd")
const BASE := "res://assets/art_preview/gait/"
const ROSTER := {
	&"maud": ["maud-wolf", 0], &"werewolf": ["maud-wolf", 4],
	&"nyssa": ["nyssa-kane", 0], &"kane": ["nyssa-kane", 4],
	&"aisha": ["aisha-veyl", 0], &"veyl": ["aisha-veyl", 4],
	&"gareth": ["gareth-roland", 0], &"roland": ["gareth-roland", 4],
	&"skeleton": ["skeleton-goblin", 0], &"goblin": ["skeleton-goblin", 4],
	&"cultist": ["cultist-troll", 0], &"troll": ["cultist-troll", 4],
	&"bat": ["winged-enemies", 0], &"gargoyle": ["winged-enemies", 4],
	&"gargoyle_lord": ["lord-demon", 0], &"scorch_demon": ["lord-demon", 4],
	&"snow_maiden": ["maiden-witch", 0], &"plague_witch": ["maiden-witch", 4],
	&"earth_colossus": ["colossus-dragon", 0], &"storm_dragon": ["colossus-dragon", 4],
}

const SPLIT_ROSTER := {
	&"skeleton": ["split-skeleton-goblin", 0], &"goblin": ["split-skeleton-goblin", 4],
	&"cultist": ["split-cultist-troll", 0], &"troll": ["split-cultist-troll", 4],
	&"bat": ["split-winged", 0], &"gargoyle": ["split-winged", 4],
	&"werewolf": ["split-wolf", 0],
}
const SPLIT_CHARGE := &"split_wolf_charge"

static var _clips: Dictionary[StringName, Array] = {}
static var _sheets: Dictionary[String, Image] = {}


static func frame(id: StringName, index: int) -> Texture2D:
	return _frame_in(id, ROSTER.get(id, []), index)


static func split_frame(id: StringName, index: int) -> Texture2D:
	return _frame_in(StringName("split_" + String(id)), SPLIT_ROSTER.get(id, []), index)


static func split_wolf_charge(index: int) -> Texture2D:
	return _frame_in(SPLIT_CHARGE, ["split-wolf", 4], index)


static func _frame_in(key: StringName, record: Array, index: int) -> Texture2D:
	if record.is_empty() or index < 0 or index >= 4:
		return null
	if not _clips.has(key):
		_clips[key] = _load_clip(record)
	var clip := _clips[key]
	return clip[index] if clip.size() == 4 else null


static func discard_sources() -> void:
	_sheets.clear()


static func _load_clip(record: Array) -> Array:
	var group: String = record[0]
	if not Regions.SHEETS.has(group):
		return []
	if not _sheets.has(group):
		var source := load(BASE + group + ".png") as Texture2D
		if source == null:
			return []
		_sheets[group] = source.get_image()
	var clip: Array[Texture2D] = []
	for j in range(4):
		var part: Array = Regions.SHEETS[group][int(record[1]) + j]
		var rect: Rect2i = part[0]
		var art := ImageTexture.create_from_image(_sheets[group].get_region(rect))
		art.set_meta(&"paint_pivot", rect.size.x * 0.5 - float(part[1]))
		art.set_meta(&"paint_gait_units", float(part[2]))
		art.set_meta(&"paint_gait_index", j)
		if int(part[3]) > 0:
			art.set_meta(&"paint_body_pad", float(part[3]))
		clip.append(art)
	return clip
