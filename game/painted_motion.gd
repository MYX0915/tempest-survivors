extends RefCounted

const Gait = preload("res://game/painted_gait.gd")
const World = preload("res://game/painted_world.gd")
const Catalog = preload("res://game/art_style_catalog.gd")
const Actor = preload("res://game/actor.gd")
const Regions = preload("res://game/painted_motion_regions.gd")
const BASE := "res://assets/art_preview/motion/"
const HERO_IDS := [&"nyssa", &"kane", &"aisha", &"veyl", &"gareth", &"roland"]
const ENEMY_IDS := [&"skeleton", &"goblin", &"bat", &"cultist", &"gargoyle", &"troll"]
const PHASES := ["idle", "walk_a", "walk_b", "windup", "hurt", "release"]

enum {IDLE, STEP_A, STEP_B, WINDUP, HURT, RELEASE, PASS_A, PASS_B}
const GAIT_ORDER := [STEP_A, PASS_A, STEP_B, PASS_B]
const ENEMY_STEP := {
	&"skeleton": 0.72, &"goblin": 0.86, &"cultist": 0.82, &"werewolf": 0.86, &"troll": 1.10,
	&"bat": 0.48, &"gargoyle": 0.63,
}

static var _frames: Dictionary[StringName, Dictionary] = {}
static var _sheets: Dictionary = {}
static var _primed := false


static func prime() -> void:
	if _primed:
		return
	_primed = true
	var roster: Array = HERO_IDS + ENEMY_IDS + Catalog.BOSSES + [&"maud", &"werewolf", &"wild_wrath"]
	for id: StringName in roster:
		for pose in [STEP_A, STEP_B, WINDUP, HURT, RELEASE, PASS_A, PASS_B]:
			frame(id, pose)
	for id in Gait.SPLIT_ROSTER:
		split_frame(id, STEP_A)
	Gait.split_wolf_charge(0)
	_sheets.clear()
	Gait.discard_sources()


static func frame(id: StringName, pose: int) -> Texture2D:
	if pose == IDLE:
		return null
	if not _frames.has(id):
		_frames[id] = {}
	var states := _frames[id]
	if not states.has(pose):
		var index := GAIT_ORDER.find(pose)
		var draw := Gait.frame(id, index) if index >= 0 else null
		if draw == null:
			var legacy := STEP_A if pose == PASS_A else (STEP_B if pose == PASS_B else pose)
			draw = _load_frame(id, legacy)
		states[pose] = draw
	return states[pose]


static func split_frame(id: StringName, pose: int) -> Texture2D:
	return Gait.split_frame(id, GAIT_ORDER.find(pose))


static func boss_art_faces_right(id: StringName, pose: int) -> bool:
	match pose:
		IDLE: return id in [&"scorch_demon", &"snow_maiden"]
		STEP_A, PASS_A, STEP_B, PASS_B: return false
		WINDUP: return id != &"storm_dragon"
		HURT: return id != &"earth_colossus"
		RELEASE: return false
	return false


static func pivot(art: Texture2D) -> float:
	return float(art.get_meta(&"paint_pivot")) if art.has_meta(&"paint_pivot") else 0.0


static func units(art: Texture2D) -> float:
	if art.has_meta(&"paint_gait_units"):
		return float(art.get_meta(&"paint_gait_units"))
	return float(art.get_height())


static func body_padding(art: Texture2D) -> float:
	return float(art.get_meta(&"paint_body_pad")) if art.has_meta(&"paint_body_pad") else 0.0


static func is_gait(art: Texture2D) -> bool:
	return art != null and art.has_meta(&"paint_gait_index")


static func locomotion(actor: Actor, step_length := 1.04) -> int:
	if not actor.paint_moving:
		return IDLE
	var gait := fposmod(actor.paint_distance, step_length * 2.0) / step_length
	var passing := fposmod(gait, 1.0) >= 0.46
	if gait < 1.0:
		return PASS_A if passing else STEP_A
	return PASS_B if passing else STEP_B


static func enemy_pose(enemy: Actor, now: float) -> int:
	if enemy.stun_time <= 0.0 and now >= enemy.frozen_until and (
		enemy.ai_mode in [&"dive_windup", &"windup"] or enemy.elite_stage == 1 or now < enemy.paint_windup_until):
		return WINDUP
	if now < enemy.hit_flash_until or enemy.hurt_time > 0.095:
		return HURT
	if enemy.ai_mode == &"dive" or enemy.elite_stage == 2 or now - enemy.paint_release_at < 0.14:
		return RELEASE
	if enemy.ai_mode == &"stone" or now < enemy.frozen_until:
		return IDLE
	return _enemy_stride(enemy)


static func split_enemy_pose(enemy: Actor, now: float) -> int:
	var pose := enemy_pose(enemy, now)
	if pose == HURT and enemy.stun_time <= 0.0 and now >= enemy.frozen_until:
		# Keep feet moving under hit flash. The elite never reveals a single-headed reaction.
		return _enemy_stride(enemy)
	return pose


static func _enemy_stride(enemy: Actor) -> int:
	return locomotion(enemy, float(ENEMY_STEP.get(enemy.kind, 0.84)))


static func _load_frame(id: StringName, pose: int) -> Texture2D:
	var group := ""
	var index := -1
	if id == &"maud" or id == &"werewolf":
		if pose in [WINDUP, RELEASE]:
			return null
		group = "special"
		index = (0 if id == &"maud" else 3) + (2 if pose == HURT else pose - 1)
	elif id == &"wild_wrath":
		if pose == RELEASE:
			return World.part(&"wrath_release")
		group = "wrath"
		index = pose - 1
	else:
		index = HERO_IDS.find(id)
		group = "heroes"
		if index < 0:
			index = ENEMY_IDS.find(id)
			group = "enemies"
		if index < 0:
			index = Catalog.BOSSES.find(id)
			group = "bosses"
		if index < 0:
			return null
		group += "-" + PHASES[pose]
	var sheet := _sheet(group)
	if sheet == null:
		return null
	if not Regions.RECTS.has(group):
		return null
	var region: Array = Regions.RECTS[group][index]
	var rect: Rect2i = region[0]
	if not rect.has_area():
		return null
	var texture := ImageTexture.create_from_image(sheet.get_region(rect))
	texture.set_meta(&"paint_pivot", rect.size.x * 0.5 - float(region[1]))
	return texture


static func _sheet(name: String) -> Image:
	if not _sheets.has(name):
		var path := BASE + name + ".png"
		if not ResourceLoader.exists(path):
			return null
		var texture := load(path) as Texture2D
		_sheets[name] = texture.get_image()
	return _sheets[name]
