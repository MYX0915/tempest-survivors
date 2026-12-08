extends RefCounted

const Characters = preload("res://game/characters.gd")
const Profile = preload("res://game/profile.gd")
const ARENA_PATH := "res://game/arena.tscn"

static var _pending: Dictionary = {}
static var _menu: Dictionary = {}


static func start(tree: SceneTree, biome: StringName, abyss := false, profile_path := Profile.DEFAULT_PATH, character := Characters.MAUD, holy_armor := false, daily_day := "", skin: StringName = &"", rush := false, chronicle := false) -> Error:
	_pending = {"biome": biome, "abyss": abyss, "profile_path": profile_path, "character": character, "holy_armor": holy_armor, "daily_day": daily_day, "skin": skin, "rush": rush, "chronicle": chronicle}
	var result := tree.change_scene_to_file(ARENA_PATH)
	if result != OK:
		_pending.clear()
	return result


static func take() -> Dictionary:
	var selected := _pending
	_pending = {}
	return selected


static func return_to_menu(tree: SceneTree, abyss: bool, profile_path: String, character: StringName, holy_armor: bool, skin: StringName = &"", rush := false) -> Error:
	_menu = {"abyss": abyss, "profile_path": profile_path, "character": character, "holy_armor": holy_armor, "skin": skin, "rush": rush}
	var result := tree.change_scene_to_file("res://game/expedition_menu.tscn")
	if result != OK:
		_menu.clear()
	return result


static func take_menu() -> Dictionary:
	var selected := _menu
	_menu = {}
	return selected
