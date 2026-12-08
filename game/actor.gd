extends CharacterBody3D

const CrowdWalls = preload("res://game/crowd_walls.gd")
const EnemyCatalog = preload("res://game/enemy_catalog.gd")
const EnemySprite := preload("res://game/enemy_sprite.gdshader")
const PixelFx = preload("res://game/fx.gd")
const SUMMON_SMOKE := preload("res://assets/fx/smoke-bomb.png")
const HIT_FLASH_DURATION := 0.085
const BODY_RADIUS := 0.26
const CROWD_BODY_PADDING := 0.02
const MOTION_CLOCK_EPSILON := 0.000000001
const FROZEN_TINT := Color("#80d8ff")
const MAGE_ART := preload("res://assets/actors/mage.svg")
const IDLE_ART := preload("res://assets/actors/animation/mage-idle.svg")
const HURT_ART := preload("res://assets/actors/animation/mage-hurt.svg")
const WOLF_ART := preload("res://assets/actors/werewolf.svg")
const WOLF_WINDUP := preload("res://assets/actors/animation/werewolf-windup.svg")
const GARGOYLE_ART := preload("res://assets/actors/gargoyle.svg")
const GARGOYLE_DIVE := preload("res://assets/actors/animation/gargoyle-dive.svg")
const STRIDE_ART := {
	MAGE_ART: [preload("res://assets/actors/animation/mage-step-a.svg"), preload("res://assets/actors/animation/mage-step-b.svg")],
	preload("res://assets/actors/nyssa.svg"): [preload("res://assets/actors/animation/nyssa-step-a.svg"), preload("res://assets/actors/animation/nyssa-step-b.svg")],
	preload("res://assets/actors/kane.svg"): [preload("res://assets/actors/animation/kane-step-a.svg"), preload("res://assets/actors/animation/kane-step-b.svg")],
	preload("res://assets/actors/roland.svg"): [preload("res://assets/actors/animation/roland-step-a.svg"), preload("res://assets/actors/animation/roland-step-b.svg")],
	preload("res://assets/actors/aisha.svg"): [preload("res://assets/actors/animation/aisha-step-a.svg"), preload("res://assets/actors/animation/aisha-step-b.svg")],
	preload("res://assets/actors/veyl.svg"): [preload("res://assets/actors/animation/veyl-step-a.svg"), preload("res://assets/actors/animation/veyl-step-b.svg")],
	preload("res://assets/actors/gareth.svg"): [preload("res://assets/actors/animation/gareth-step-a.svg"), preload("res://assets/actors/animation/gareth-step-b.svg")],
	preload("res://assets/actors/skeleton.svg"): [preload("res://assets/actors/animation/skeleton-step-a.svg"), preload("res://assets/actors/animation/skeleton-step-b.svg")],
	preload("res://assets/actors/goblin.svg"): [preload("res://assets/actors/animation/goblin-step-a.svg"), preload("res://assets/actors/animation/goblin-step-b.svg")],
	preload("res://assets/actors/bat.svg"): [preload("res://assets/actors/animation/bat-wing-mid.svg"), preload("res://assets/actors/animation/bat-wing-down.svg")],
	WOLF_ART: [preload("res://assets/actors/animation/werewolf-step-a.svg"), preload("res://assets/actors/animation/werewolf-step-b.svg")],
	preload("res://assets/actors/cultist.svg"): [preload("res://assets/actors/animation/cultist-step-a.svg"), preload("res://assets/actors/animation/cultist-step-b.svg")],
	GARGOYLE_ART: [preload("res://assets/actors/animation/gargoyle-wing-mid.svg"), preload("res://assets/actors/animation/gargoyle-wing-down.svg")],
	preload("res://assets/actors/troll.svg"): [preload("res://assets/actors/animation/troll-step-a.svg"), preload("res://assets/actors/animation/troll-step-b.svg")],
}

static var _life_sequence := 0
static var _flash_materials: Dictionary[Texture2D, ShaderMaterial] = {}
static var _frozen_materials: Dictionary[Texture2D, ShaderMaterial] = {}
static var _summon_frames: SpriteFrames
static var _summon_offset_y := 0.0
var _summon_smoke: AnimatedSprite3D
var _recycled_life := 0
var _base_sprite_size := 0.044
var _base_sprite_height := 0.62
var _pose_base: Texture2D
var _pose_frame: Texture2D
var _pose_stride: Texture2D
var _pose_frames: Array = []
var _pose_cycle := 0.0
var _idle_cycle := 0.0

var crowd_walls: CrowdWalls
var crowd_ice_bounds := Rect2()
var grid_order := 0
var grid_position := Vector3.ZERO
var kind: StringName
var hp: int
var max_hp: int
var xp_reward := 0
var sprite: Sprite3D
var preview_replaces_sprite := false
var paint_moving := false
var paint_distance := 0.0
var paint_left := false
var _paint_stop_time := 0.0
var _paint_turn_distance := 0.0
var paint_windup_until := -INF
var paint_release_at := -INF
var cooldown := 0.0
var hurt_time := 0.0
var hit_flash_until := 0.0
var orbit_ready_at := 0.0
var combat_facing := Vector3.BACK
var player_attacked := false
var troll_follow_seconds := 0.0
var elemental_hits: Dictionary = {}
var stun_time := 0.0
var frozen_until := 0.0
var slow_time := 0.0
var slow_ratio := 0.0
var curse_time := 0.0
var shadow_ready_at := 0.0
var bleed_until := -INF
var bleed_tick_at := INF
var bleed_damage := 0
var spell_push := Vector3.ZERO
var wind_throw_until := 0.0
var wind_wall_hit := false
var wind_immune_until := 0.0
var flood_sample := -1
var flood_hit_at := INF
var lift_time := 0.0
var _paint_smoke: PixelFx
var _sprite_lift := 0.0
var acid_damage_remainder := 0.0
var mastery_damage_remainders: Dictionary[StringName, float] = {}
var turn_side := 1.0

var ai_mode := &"pursuit"
var ai_until := 0.0
var ai_ready := 0.0
var aim_direction := Vector3.ZERO
var ai_secondary := 0.0
var attack_scale := 1.0
var burning_until := 0.0
var stone_extended := false
var elite := &""
var elite_ready := 0.0
var elite_aim := Vector3.ZERO
var elite_stage := 0
var immunity := &""
var wave_chest := false
var base_tint := Color.WHITE


func configure(role: StringName) -> void:
	kind = role
	max_hp = 100 if kind == &"mage" else (2000 if kind == &"gargoyle_lord" else int(EnemyCatalog.PROFILES[kind][0]))
	hp = max_hp
	collision_layer = 0
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 0.95
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.48
	add_child(collider)
	sprite = Sprite3D.new()
	if kind == &"mage":
		sprite.texture = MAGE_ART
	elif kind == &"gargoyle_lord":
		sprite.texture = GARGOYLE_ART
	else:
		sprite.texture = EnemyCatalog.PROFILES[kind][5]
	sprite.pixel_size = 0.044
	sprite.position.y = 0.62
	if kind == &"gargoyle" or kind == &"bat":
		collision_mask = 0
		sprite.position.y = 1.2 if kind == &"gargoyle" else 1.05
		sprite.pixel_size = 0.031 if kind == &"gargoyle" else 0.033
	if kind == &"troll":
		sprite.position.y = 0.98
		sprite.pixel_size = 0.054
	sprite.billboard = StandardMaterial3D.BILLBOARD_ENABLED
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	if kind == &"mage":
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.no_depth_test = true
		sprite.render_priority = 20
	sprite.texture_filter = StandardMaterial3D.TEXTURE_FILTER_NEAREST
	_base_sprite_size = sprite.pixel_size
	_base_sprite_height = sprite.position.y
	add_child(sprite)


func combat_id() -> int:
	return get_instance_id() if _recycled_life == 0 else _recycled_life


func park() -> void:
	hp = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	set_summon_smoke(false)
	hide()
	position = Vector3(0, -20, 0)


func reset_life(at: Vector3) -> void:
	preview_replaces_sprite = false
	paint_moving = false
	paint_distance = 0.0
	paint_left = false
	_paint_stop_time = 0.0
	_paint_turn_distance = 0.0
	paint_windup_until = -INF
	paint_release_at = -INF
	_life_sequence -= 1
	_recycled_life = _life_sequence
	crowd_walls = null
	crowd_ice_bounds = Rect2()
	max_hp = int(EnemyCatalog.PROFILES[kind][0])
	hp = max_hp
	position = at
	velocity = Vector3.ZERO
	collision_mask = 0 if kind == &"bat" or kind == &"gargoyle" else 1
	cooldown = 0.0
	hurt_time = 0.0
	hit_flash_until = 0.0
	orbit_ready_at = 0.0
	combat_facing = Vector3.BACK
	player_attacked = false
	troll_follow_seconds = 0.0
	elemental_hits.clear()
	stun_time = 0.0
	frozen_until = 0.0
	slow_time = 0.0
	slow_ratio = 0.0
	curse_time = 0.0
	shadow_ready_at = 0.0
	bleed_until = -INF
	bleed_tick_at = INF
	bleed_damage = 0
	spell_push = Vector3.ZERO
	wind_throw_until = 0.0
	wind_wall_hit = false
	wind_immune_until = 0.0
	flood_sample = -1
	flood_hit_at = INF
	lift_time = 0.0
	_sprite_lift = 0.0
	acid_damage_remainder = 0.0
	mastery_damage_remainders.clear()
	turn_side = 1.0
	ai_mode = &"pursuit"
	ai_until = 0.0
	ai_ready = 0.0
	aim_direction = Vector3.ZERO
	ai_secondary = 0.0
	attack_scale = 1.0
	burning_until = 0.0
	stone_extended = false
	elite = &""
	set_summon_smoke(false)
	elite_ready = 0.0
	elite_aim = Vector3.ZERO
	elite_stage = 0
	immunity = &""
	wave_chest = false
	base_tint = Color.WHITE
	sprite.modulate = Color.WHITE
	sprite.material_override = null
	sprite.texture = EnemyCatalog.PROFILES[kind][5]
	_pose_base = null
	_pose_frame = null
	_pose_stride = null
	_pose_cycle = 0.0
	_idle_cycle = 0.0
	sprite.position = Vector3.UP * _base_sprite_height
	sprite.pixel_size = _base_sprite_size
	sprite.flip_h = false
	sprite.show()
	show()


func set_summon_smoke(active: bool, painted := false) -> void:
	if not active:
		if _paint_smoke != null:
			_paint_smoke.hide()
			_paint_smoke.set_process(false)
		if _summon_smoke != null:
			_summon_smoke.stop()
			_summon_smoke.hide()
		return
	if painted:
		if _paint_smoke == null:
			_paint_smoke = PixelFx.new()
			var cloud := PixelFx.metadata_for("smoke-bomb").duplicate()
			cloud["loop"] = true
			_paint_smoke.configure(SUMMON_SMOKE, cloud, 0.012, true)
			_paint_smoke.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_paint_smoke.process_mode = Node.PROCESS_MODE_PAUSABLE
			add_child(_paint_smoke)
		_paint_smoke.show()
		_paint_smoke.set_process(true)
		align_summon_smoke()
		return
	if _summon_smoke == null:
		if _summon_frames == null:
			var data := PixelFx.metadata_for("smoke-bomb")
			var source := PixelFx.frames_for(SUMMON_SMOKE, data)
			_summon_frames = SpriteFrames.new()
			_summon_frames.set_animation_speed(&"default", float(data["fps"]))
			_summon_offset_y = float(data["pivot"][1]) - float(data["frameSize"][1]) * 0.5
			# Skip the tossed bomb and flash; loop only the expanding and dissipating smoke.
			for index in range(23, 63):
				_summon_frames.add_frame(&"default", source[index])
		_summon_smoke = AnimatedSprite3D.new()
		_summon_smoke.name = "SummonSmoke"
		_summon_smoke.process_mode = Node.PROCESS_MODE_PAUSABLE
		_summon_smoke.sprite_frames = _summon_frames
		_summon_smoke.texture_filter = StandardMaterial3D.TEXTURE_FILTER_NEAREST
		_summon_smoke.billboard = StandardMaterial3D.BILLBOARD_ENABLED
		_summon_smoke.pixel_size = 0.010
		_summon_smoke.offset.y = _summon_offset_y
		add_child(_summon_smoke)
	align_summon_smoke()
	_summon_smoke.show()
	_summon_smoke.play(&"default")


func align_summon_smoke() -> void:
	var marker := sprite.position + Vector3.UP * (sprite.texture.get_height() * sprite.pixel_size * 0.28)
	if _paint_smoke != null and _paint_smoke.visible:
		_paint_smoke.position = marker
	elif _summon_smoke != null:
		_summon_smoke.position = marker


func advance(axis: Vector3, speed: float, delta: float, locomotion := true) -> void:
	var motion_scale := minf(1.0, delta * Engine.physics_ticks_per_second)
	var applied_speed := speed * (1.0 - slow_ratio if slow_time > 0.0 else 1.0)
	var steps := locomotion and stun_time <= 0.0 and applied_speed > 0.0 and axis.length_squared() > 0.04
	var before := position
	velocity = (Vector3.ZERO if stun_time > 0.0 else axis * applied_speed) + spell_push
	velocity *= motion_scale
	spell_push = spell_push.move_toward(Vector3.ZERO, 18.0 * delta)
	slow_time = maxf(0.0, slow_time - delta)
	curse_time = maxf(0.0, curse_time - delta)
	stun_time = maxf(0.0, stun_time - delta)
	_move_body()
	if axis.length_squared() > 0.04:
		combat_facing = axis.normalized()
	if absf(axis.x) > 0.05:
		sprite.flip_h = axis.x < 0.0
	cooldown = maxf(0.0, cooldown - delta)
	hurt_time = maxf(0.0, hurt_time - delta)
	var travel := (position - before).slide(Vector3.UP).length() if steps else 0.0
	_track_painted_stride(travel, position.x - before.x, delta)
	_advance_pose(travel, delta)
	var tint := base_tint
	if kind == &"mage" and hurt_time > 0.0:
		tint = Color(1.0, 0.48, 0.42)
	elif curse_time > 0.0:
		tint = Color("#c79ce8")
	elif slow_time > 0.0:
		tint = Color("#b6e6ff")
	if sprite.modulate != tint:
		sprite.modulate = tint
	# A residual below clock precision must not keep ground interactions disabled.
	lift_time = lift_time - delta if lift_time > delta + MOTION_CLOCK_EPSILON else 0.0
	var next_lift := sin(lift_time * PI) * 0.75
	if next_lift != _sprite_lift:
		sprite.position.y += next_lift - _sprite_lift
		_sprite_lift = next_lift


func _track_painted_stride(travel: float, horizontal: float, delta: float) -> void:
	if travel <= 0.0001:
		_paint_stop_time += delta
		# A single blocked tick holds the foot on the ground instead of flashing idle.
		if _paint_stop_time >= 0.065 or stun_time > 0.0:
			paint_moving = false
			_paint_turn_distance = 0.0
		if _paint_stop_time >= 0.14:
			paint_distance = 0.0
		return
	paint_moving = true
	_paint_stop_time = 0.0
	paint_distance += travel
	if absf(horizontal) < travel * 0.20 or paint_left == (horizontal < 0.0):
		_paint_turn_distance = 0.0
		return
	_paint_turn_distance += absf(horizontal)
	if _paint_turn_distance >= 0.055:
		paint_left = horizontal < 0.0
		_paint_turn_distance = 0.0


func _bind_pose_art() -> void:
	# Skins and elite art are set by their owners; do not replace them with base poses.
	if _pose_frame != sprite.texture:
		_pose_base = sprite.texture
		_pose_frame = _pose_base
		_pose_stride = _pose_base
		# The lord shares the regular gargoyle art but not its walk/flight poses.
		_pose_frames = STRIDE_ART.get(_pose_base, []) if kind != &"gargoyle_lord" else []
		_pose_cycle = 0.0
		_idle_cycle = 0.0


func _advance_pose(distance: float, delta: float) -> void:
	_bind_pose_art()
	if _pose_frames.is_empty():
		return
	var next := _pose_base
	if distance > 0.0001:
		var phase := floori(_pose_cycle)
		match phase:
			0: next = _pose_frames[0]
			2: next = _pose_frames[1]
		if kind == &"bat" or kind == &"gargoyle":
			next = _pose_frames[1] if phase == 2 else (_pose_base if phase == 0 else _pose_frames[0])
		var stride := distance / (0.45 if kind == &"troll" else 0.30)
		if kind == &"bat" or kind == &"gargoyle":
			stride = delta * (16.0 if kind == &"bat" else 10.0)
		_pose_cycle = fposmod(_pose_cycle + stride, 4.0)
		_idle_cycle = 0.0
	else:
		_pose_cycle = 0.0
		if _pose_base == MAGE_ART:
			_idle_cycle = fposmod(_idle_cycle + delta, 1.6)
			if _idle_cycle >= 0.95:
				next = IDLE_ART
	if _pose_base == MAGE_ART and hurt_time > 0.095:
		next = HURT_ART
	_pose_stride = next
	_apply_pose()


func refresh_combat_pose() -> void:
	# AI can change state after its last movement step, or without moving at all.
	_bind_pose_art()
	if not _pose_frames.is_empty():
		_apply_pose()


func _apply_pose() -> void:
	var next := _pose_stride
	if _pose_base == WOLF_ART and ai_mode == &"windup":
		next = WOLF_WINDUP
		if absf(aim_direction.x) > 0.05:
			sprite.flip_h = aim_direction.x < 0.0
	elif _pose_base == GARGOYLE_ART:
		if ai_mode == &"dive":
			next = GARGOYLE_DIVE
		elif ai_mode == &"stone" or ai_mode == &"dive_windup":
			next = _pose_base
	if next != _pose_frame:
		sprite.texture = next
		_pose_frame = next


func portrait_art() -> Texture2D:
	return _pose_base if _pose_frame == sprite.texture else sprite.texture


func uses_crowd_motion() -> bool:
	return crowd_walls != null and (ai_mode == &"pursuit" or ai_mode == &"evade" or (collision_mask == 0 and ai_mode != &"stone")) and elite != &"charge" and wind_throw_until == 0.0 and spell_push.length_squared() < 0.04 and lift_time <= 0.0


func _move_body() -> void:
	if wind_throw_until > 0.0:
		# The forced path uses physical walls even if ordinary flight ignores them.
		var normal_mask := collision_mask
		if (normal_mask & 1) == 0:
			collision_mask = normal_mask | 1
		move_and_slide()
		wind_wall_hit = wind_wall_hit or get_slide_collision_count() > 0
		if collision_mask != normal_mask:
			collision_mask = normal_mask
		return
	if not uses_crowd_motion():
		move_and_slide()
		return
	if crowd_ice_bounds.has_area():
		_move_with_ice_wall()
		return
	if velocity.is_zero_approx():
		return
	var at := position
	if collision_mask != 0 and crowd_walls.contains(at):
		move_and_slide() # Native solver recovers spawns that overlap a collider.
		return
	var motion := velocity / Engine.physics_ticks_per_second
	position = at + motion if collision_mask == 0 else crowd_walls.slide(at, motion)


func _move_with_ice_wall() -> void:
	var delta := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
	var from := position
	var to := from + velocity * delta
	var ice_min := crowd_ice_bounds.position
	var ice_max := crowd_ice_bounds.end
	var misses_ice := ((from.x < ice_min.x and to.x < ice_min.x) or (from.x > ice_max.x and to.x > ice_max.x)
		or (from.z < ice_min.y and to.z < ice_min.y) or (from.z > ice_max.y and to.z > ice_max.y))
	# Only completely open sweeps bypass recovery and sliding.
	if collision_mask == 0 or (misses_ice and safe_margin < CROWD_BODY_PADDING
			and crowd_walls.empty_body_cells(from, to, BODY_RADIUS + CROWD_BODY_PADDING)):
		if from != to:
			position = to
	else:
		move_and_slide()


func set_sprite_height(height: float) -> void:
	sprite.position.y = height + _sprite_lift


func take_hit(amount: int) -> void:
	hp = maxi(0, hp - amount)
	hurt_time = 0.17


func sync_sprite_effects(flashing: bool, frozen: bool = false) -> void:
	if not flashing and not frozen:
		if sprite.material_override != null:
			sprite.material_override = null
		return
	var materials := _flash_materials if flashing else _frozen_materials
	var material: ShaderMaterial = materials.get(sprite.texture)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = EnemySprite
		var painted := has_meta(&"paint_height")
		material.set_shader_parameter(&"paint", painted)
		material.set_shader_parameter(&"painted_art" if painted else &"art", sprite.texture)
		if flashing:
			material.set_shader_parameter(&"single_flash", true)
		else:
			material.set_shader_parameter(&"single_frozen", true)
			material.set_shader_parameter(&"frozen_tint", FROZEN_TINT)
		materials[sprite.texture] = material
	if sprite.material_override != material:
		sprite.material_override = material
