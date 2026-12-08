extends RefCounted

const Actor = preload("res://game/actor.gd")
const ActorRef = preload("res://game/actor_ref.gd")
const World = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const Motion = preload("res://game/painted_motion.gd")
const BossActor = preload("res://game/boss_actor.gd")
const PROFILE_PATH := "user://art-preview.cfg"
const CLI_FLAG := "--art-preview"
const LAB_FLAG := "--motion-lab"
const LAB_PROFILE_PATH := "user://art-motion-lab.cfg"
const MAUD_SHEET := preload("res://assets/art_preview/maud-cast.png")
const WOLF_SHEET := preload("res://assets/art_preview/werewolf-charge.png")
const WoodlandShadow = preload("res://game/woodland_shadow.gd")
# The artist's pose cells have different widths; all Maud poses share the y=630 baseline.
const MAUD_REGIONS := [
	Rect2i(12, 100, 481, 534), Rect2i(497, 45, 426, 589),
	Rect2i(1021, 85, 645, 549), Rect2i(1673, 44, 461, 590),
]
const WOLF_REGIONS := [
	Rect2i(26, 293, 474, 323), Rect2i(521, 232, 439, 384),
	Rect2i(980, 217, 633, 303), Rect2i(1634, 215, 528, 401),
]
# Center at the hips, independent of weapons, claws and tails.
const MAUD_X := [281.0, 730.0, 1252.0, 1926.0]
const WOLF_X := [287.0, 738.0, 1306.0, 1903.0]
const WOLF_BASELINE := 609.0
const MAUD_BASELINE := 630.0
const MAUD_SCALE := 0.0031
const WOLF_SCALE := 0.0052
const SOURCE_GROUND_CENTER := 0.62
const FOOT_CLEARANCE := 0.04
const RELEASE := 2
const RECOVERY := 3
const STAND := 3
const CROUCH := 0
const LAUNCH := 1
const DASH := 2
const BRAKE := 3

class WolfView:
	var sprite: Sprite3D
	var shadow: WoodlandShadow
	var life := 0
	var mode: StringName = &""
	var mode_since := 0.0
	var brake_until := -INF
	var flip := false

var _wrath: Sprite3D
var _maud: Sprite3D
var woodland_sun: DirectionalLight3D
var _maud_shadow: WoodlandShadow
var _other_hero: Sprite3D
var _hero_id: StringName
var _hero_idle: Texture2D
var _skin_tint := Color.WHITE
var _maud_frames: Array[AtlasTexture] = []
var _wolf_frames: Array[AtlasTexture] = []
var _hero_release_at := -INF
var _cast_at := -INF
var _cast_target: ActorRef
var _cast_forward := Vector3.ZERO


static func requested() -> bool:
	return CLI_FLAG in OS.get_cmdline_user_args() or lab_requested()


static func lab_requested() -> bool:
	return LAB_FLAG in OS.get_cmdline_user_args()


func attach(player: Actor, hero: StringName, skin: StringName = &"") -> bool:
	Motion.prime()
	_hero_id = hero
	_wolf_frames = _atlas(WOLF_SHEET, WOLF_REGIONS)
	_skin_tint = ArtStyle.SKIN_TINT.get(skin, Color.WHITE)
	if hero == &"maud":
		_maud_frames = _atlas(MAUD_SHEET, MAUD_REGIONS)
		_maud = _player_sprite(player, MAUD_SCALE)
		_maud_shadow = _woodland_shadow(player)
		_apply_pose(_maud, _maud_frames[STAND], MAUD_X[STAND], MAUD_BASELINE, false)
		return true
	var art := ArtStyle.hero(hero)
	if art == null:
		return false
	_other_hero = _player_sprite(player, 1.76 / art.get_height())
	_maud_shadow = _woodland_shadow(player)
	_hero_idle = art
	_other_hero.texture = art
	_other_hero.offset.y = art.get_height() * 0.5 - 4.0
	return true


func _player_sprite(player: Actor, world_pixel: float) -> Sprite3D:
	var sprite := _new_sprite(player, world_pixel)
	sprite.no_depth_test = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.44
	sprite.render_priority = 20
	return sprite


func style_boss(boss: BossActor) -> void:
	if boss.encounter_id == &"wild_wrath":
		var apparition := ArtStyle.wrath()
		if apparition != null:
			_wrath = _new_sprite(boss, 2.9 / apparition.get_height())
			_wrath.texture = apparition
			_wrath.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		return
	var art := ArtStyle.boss(boss.encounter_id)
	if art == null:
		return
	var source := boss.sprite
	var world_height := source.pixel_size * source.texture.get_height()
	boss.set_meta(&"paint_legacy_portrait", source.texture)
	source.texture = art
	boss.set_meta(&"paint_height", world_height)
	source.pixel_size = world_height / art.get_height()
	source.texture_filter = StandardMaterial3D.TEXTURE_FILTER_LINEAR


func sync_boss(boss: BossActor, now: float) -> String:
	var cue := boss.painted_telegraph(now)
	var pose := Motion.locomotion(boss, 1.16)
	if not cue.is_empty():
		pose = Motion.WINDUP
	elif now < boss.hit_flash_until or boss.hurt_time > 0.095:
		pose = Motion.HURT
	elif boss.paint_is_releasing(now):
		pose = Motion.RELEASE
	var frame := Motion.frame(boss.encounter_id, pose)
	if boss.encounter_id == &"wild_wrath":
		boss.sprite.hide()
		if is_instance_valid(_wrath):
			_wrath.visible = not boss.invulnerable()
			_wrath.position.y = 1.74
			_wrath.modulate = Color("#ffd4bb") if boss.phase == 3 else Color.WHITE
			_swap_centered(_wrath, frame if frame != null else ArtStyle.wrath(), 2.9)
		return cue
	if not boss.has_meta(&"paint_height"):
		return cue
	# These phase changes replace the original boss body with a real encounter objective.
	if boss.phase == 2 and boss.encounter_id == &"scorch_demon":
		boss.sprite.hide()
		return cue
	var source := boss.sprite
	if boss.phase == 2 and boss.encounter_id == &"earth_colossus":
		source = boss.get("_shell") as Sprite3D
	if source == null:
		return cue
	if frame == null:
		pose = Motion.IDLE
		frame = ArtStyle.boss(boss.encounter_id)
	var heading := boss.painted_heading()
	if absf(heading.x) > 0.05:
		boss.set_meta(&"paint_right", heading.x > 0.0)
	source.flip_h = bool(boss.get_meta(&"paint_right", false)) != Motion.boss_art_faces_right(boss.encounter_id, pose)
	_swap_centered(source, frame, float(boss.get_meta(&"paint_height")))
	var planted_y := (float(frame.get_height()) - Motion.units(frame)) * 0.5 if Motion.is_gait(frame) else 0.0
	source.offset = Vector2(Motion.pivot(frame) * (-1.0 if source.flip_h else 1.0), planted_y)
	return cue


func _swap_centered(sprite: Sprite3D, frame: Texture2D, height: float) -> void:
	if frame == null or sprite.texture == frame:
		return
	sprite.texture = frame
	sprite.pixel_size = height / Motion.units(frame)


func _play_feet_frame(sprite: Sprite3D, frame: Texture2D, height: float, left: bool, lift := 0.0) -> void:
	_swap_centered(sprite, frame, height)
	sprite.offset = Vector2(Motion.pivot(frame) * (-1.0 if left else 1.0), frame.get_height() * 0.5 - 3.0 + lift)
	sprite.flip_h = left


func note_hero_release(now: float) -> void:
	_hero_release_at = now


func sync_player(player: Actor, camera: Camera3D, now: float, can_prepare: bool, prepare_other := false) -> void:
	if _maud != null:
		sync_maud(player, camera, now, can_prepare)
	elif _other_hero != null:
		var pose := Motion.locomotion(player)
		if player.hurt_time > 0.095:
			pose = Motion.HURT
		elif not player.paint_moving and prepare_other:
			pose = Motion.WINDUP
		elif not player.paint_moving and now - _hero_release_at < 0.16:
			pose = Motion.RELEASE
		var frame := Motion.frame(_hero_id, pose)
		_other_hero.position.y = player.sprite.position.y - SOURCE_GROUND_CENTER + FOOT_CLEARANCE
		_other_hero.modulate = player.sprite.modulate * _skin_tint
		if _maud_shadow != null:
			_other_hero.modulate *= _woodland_tint()
			_sync_woodland_shadow(_maud_shadow, 0.78, 1.56, _foot_weight(player))
		_play_feet_frame(_other_hero, frame if frame != null else _hero_idle, 1.76, player.paint_left if Motion.is_gait(frame) else player.sprite.flip_h)


func note_cast(target: Actor, forward: Vector3, now: float) -> void:
	_cast_at = now
	_cast_target = ActorRef.new(target)
	_cast_forward = forward


func sync_maud(player: Actor, camera: Camera3D, now: float, can_prepare: bool) -> void:
	var age := now - _cast_at
	var pose := STAND
	var direction := _cast_forward
	if age < 0.095:
		pose = RELEASE
	elif age < 0.19:
		pose = RECOVERY
	elif can_prepare and player.cooldown > 0.0 and player.cooldown <= 0.20 and _cast_target != null:
		var target := _cast_target.get_ref()
		if target != null and player.position.distance_squared_to(target.position) <= 8.2 * 8.2:
			pose = 0 if player.cooldown > 0.10 else 1
			direction = target.position - player.position
	var flip := player.sprite.flip_h
	if pose != STAND or age < 0.19:
		var side := camera.global_basis.x.dot(direction)
		if absf(side) > 0.015:
			flip = side < 0.0
	# The original motion supplies foot lift without affecting collisions.
	_maud.position.y = player.sprite.position.y - SOURCE_GROUND_CENTER + FOOT_CLEARANCE
	_maud.modulate = player.sprite.modulate * _skin_tint
	if _maud_shadow != null:
		_maud.modulate *= _woodland_tint()
		_sync_woodland_shadow(_maud_shadow, 0.83, 1.56, _foot_weight(player))
	var other := Motion.IDLE
	if age >= 0.095 and player.hurt_time > 0.095:
		other = Motion.HURT
	elif player.paint_moving:
		# Auto-casting in motion keeps its spell effect without restarting the legs.
		other = Motion.locomotion(player)
	var frame := Motion.frame(&"maud", other)
	if frame != null:
		_play_feet_frame(_maud, frame, 1.78, player.paint_left if Motion.is_gait(frame) else flip)
	else:
		_maud.pixel_size = MAUD_SCALE
		_apply_pose(_maud, _maud_frames[pose], MAUD_X[pose], MAUD_BASELINE, flip)


func sync_wolves(enemies: Array[Actor], camera: Camera3D, now: float) -> void:
	for wolf in enemies:
		if not is_instance_valid(wolf) or wolf.kind != &"werewolf" or wolf.hp <= 0:
			continue
		var view: WolfView = wolf.get_meta(&"art_preview_view", null) if wolf.has_meta(&"art_preview_view") else null
		wolf.preview_replaces_sprite = wolf.elite != &"split" or World.elite(&"werewolf") != null
		if not wolf.preview_replaces_sprite:
			if view != null:
				view.sprite.hide()
				if view.shadow != null:
					view.shadow.hide()
			continue
		if view == null:
			view = WolfView.new()
			view.sprite = _new_sprite(wolf, WOLF_SCALE)
			view.sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			view.shadow = _woodland_shadow(wolf)
			wolf.set_meta(&"art_preview_view", view)
		if view.life != wolf.combat_id():
			view.life = wolf.combat_id()
			view.mode = &""
			view.brake_until = -INF
		var mode := wolf.ai_mode
		if wolf.elite_stage == 1:
			mode = &"windup"
		elif wolf.elite_stage == 2:
			mode = &"charge"
		if mode != view.mode:
			if view.mode == &"charge":
				view.brake_until = now + 0.14
			view.mode = mode
			view.mode_since = now
		var pose := LAUNCH
		match mode:
			&"windup": pose = CROUCH
			&"charge": pose = LAUNCH if now - view.mode_since < 0.08 else DASH
			_:
				if now < view.brake_until:
					pose = BRAKE
		if mode == &"windup" or mode == &"charge":
			var side := camera.global_basis.x.dot(wolf.elite_aim if wolf.elite_stage != 0 else wolf.aim_direction)
			if absf(side) > 0.015:
				view.flip = side > 0.0
			elif pose == CROUCH:
				view.flip = not wolf.sprite.flip_h
		elif pose != BRAKE:
			view.flip = not wolf.sprite.flip_h
		view.sprite.position.y = wolf.sprite.position.y - SOURCE_GROUND_CENTER + FOOT_CLEARANCE
		var tint := wolf.sprite.modulate
		if now < wolf.frozen_until:
			tint *= Color("#a3d3ff")
		if now < wolf.hit_flash_until:
			tint = tint.lerp(Color("#ffe9d6"), 0.63)
		if view.shadow != null:
			tint *= _woodland_tint()
			if mode == &"windup":
				var build := 0.5 + 0.5 * sin((now - view.mode_since) * TAU * 2.2)
				tint = tint.lerp(Color("#ffbd75"), 0.10 + 0.19 * build)
			_sync_woodland_shadow(view.shadow, 1.12, 2.10 if pose == DASH else 1.78,
				0.61 if mode == &"charge" else _foot_weight(wolf, float(Motion.ENEMY_STEP[&"werewolf"])))
			view.shadow.show()
		view.sprite.modulate = tint
		var other := Motion.IDLE
		if mode != &"windup" and mode != &"charge" and pose != BRAKE:
			other = Motion.split_enemy_pose(wolf, now) if wolf.elite == &"split" else Motion.enemy_pose(wolf, now)
		var frame := Motion.frame(&"werewolf", other)
		if wolf.elite == &"split":
			var moving := Motion.split_frame(&"werewolf", other)
			var locked := mode == &"windup" or mode == &"charge" or pose == BRAKE
			var charge := Motion.Gait.split_wolf_charge(pose) if locked else null
			var split_art := moving if moving != null else (charge if charge != null else World.elite(&"werewolf"))
			var lift := Motion.body_padding(charge) if charge != null else 0.0
			_play_feet_frame(view.sprite, split_art, 2.25, not wolf.paint_left if moving != null else view.flip, lift)
		elif frame != null:
			_play_feet_frame(view.sprite, frame, 1.94, not wolf.paint_left if Motion.is_gait(frame) else view.flip)
		else:
			view.sprite.pixel_size = WOLF_SCALE
			_apply_pose(view.sprite, _wolf_frames[pose], WOLF_X[pose], WOLF_BASELINE, view.flip)
		view.sprite.show()


func _woodland_tint() -> Color:
	# Keep the painted sprite legible while picking up a little of the current sky tint.
	return Color(0.96, 0.96, 0.91) * Color.WHITE.lerp(woodland_sun.light_color, 0.17)


func _woodland_shadow(parent: Actor) -> WoodlandShadow:
	if woodland_sun == null:
		return null
	var view := WoodlandShadow.new()
	parent.add_child(view)
	return view


func _sync_woodland_shadow(view: WoodlandShadow, width: float, length: float, weight: float) -> void:
	view.place(Vector3.ZERO, -woodland_sun.global_basis.z, width, length, weight)


func sync_woodland_units(enemies: Array[Actor], camera: Camera3D) -> void:
	if woodland_sun == null:
		return
	for actor in enemies:
		if not is_instance_valid(actor) or actor.kind == &"werewolf":
			continue
		var shadow: WoodlandShadow = actor.get_meta(&"woodland_footprint", null) if actor.has_meta(&"woodland_footprint") else null
		if actor.hp <= 0 or not camera.is_position_in_frustum(actor.global_position):
			if shadow != null:
				shadow.hide()
			continue
		if shadow == null:
			shadow = _woodland_shadow(actor)
			actor.set_meta(&"woodland_footprint", shadow)
		var airborne := actor.kind in [&"bat", &"gargoyle"] and actor.ai_mode != &"stone"
		var girth := 1.37 if actor is BossActor or actor.kind == &"troll" else (0.82 if airborne else 0.69)
		_sync_woodland_shadow(shadow, girth, girth * 1.65, 0.47 if airborne else _foot_weight(actor))
		shadow.show()


static func _foot_weight(actor: Actor, stride := 1.04) -> float:
	if not actor.paint_moving:
		return 1.0
	var phase := fposmod(actor.paint_distance, stride) / stride
	return lerpf(1.0, 0.63, smoothstep(0.12, 0.62, phase))


func _new_sprite(parent: Actor, world_pixel: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.billboard = StandardMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = StandardMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.pixel_size = world_pixel
	sprite.position.y = FOOT_CLEARANCE
	parent.add_child(sprite)
	return sprite


func _atlas(source: Texture2D, regions: Array) -> Array[AtlasTexture]:
	var frames: Array[AtlasTexture] = []
	for region: Rect2i in regions:
		var frame := AtlasTexture.new()
		frame.atlas = source
		frame.region = region
		frame.filter_clip = true
		frames.append(frame)
	return frames


func _apply_pose(sprite: Sprite3D, frame: AtlasTexture, anchor_x: float, baseline: float, flip: bool) -> void:
	if sprite.texture == frame and sprite.flip_h == flip:
		return
	var local_x := frame.region.get_center().x - anchor_x
	sprite.texture = frame
	sprite.flip_h = flip
	sprite.offset = Vector2(-local_x if flip else local_x, baseline - frame.region.get_center().y)
