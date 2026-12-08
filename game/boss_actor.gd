extends "res://game/actor.gd"

const Painted = preload("res://game/painted_world.gd")
const Part = preload("res://game/bosses/encounter_part.gd")
const Telegraph = preload("res://game/hazards/danger_ring.gd")
const RunBuild = preload("res://game/run_build.gd")
const DISASTER_DAMAGE_SCALE := 0.50

var _arena: Node
var phase := 1
var encounter_id: StringName = &"gargoyle_lord"
var title := "石像鬼领主"
var dust_reward := 50
var character_reward: StringName = &""
var chest_items: Array[StringName] = [RunBuild.HOLY_BADGE, RunBuild.TOME]
var _reserved_attack_bolts := 0


func invulnerable() -> bool:
	return false


func airborne() -> bool:
	return false


func incoming_limit(amount: int) -> int:
	return amount


func after_damage() -> void:
	pass


func paint_is_releasing(now: float) -> bool:
	return now - paint_release_at < 0.23


func painted_heading() -> Vector3:
	return combat_facing


func painted_telegraph(_now: float) -> String:
	return ""


func objective_hint() -> String:
	return ""


func tick(_delta: float, _target: Vector3) -> void:
	pass


func clear_ground_attacks() -> void:
	pass


func display_hp() -> int:
	return hp


func reserve_attack_bolts(count: int) -> bool:
	if _reserved_attack_bolts != 0 or not _arena._enemy_director.reserve_bolts(_arena, count):
		return false
	_reserved_attack_bolts = count
	return true


func release_attack_bolts() -> void:
	if _reserved_attack_bolts > 0:
		_arena._enemy_director.release_bolts(_reserved_attack_bolts)
		_reserved_attack_bolts = 0


func wear_portrait(art: Texture2D, health: int, scale: float, height: float) -> void:
	configure(&"gargoyle_lord")
	max_hp = health
	hp = health
	sprite.texture = art
	sprite.pixel_size = scale
	set_sprite_height(height)


func spawn_part(role: StringName, at: Vector3, health: int, scale: float, flying: bool) -> Part:
	var part := Part.new()
	var old_art: Texture2D = get_meta(&"paint_legacy_portrait") if has_meta(&"paint_legacy_portrait") else sprite.texture
	part.setup(role, old_art, health, scale, flying)
	if _arena._art_preview != null:
		var height := 1.42 if role == &"snow_mirage" else 0.87
		Painted.style_sprite(part.sprite, Painted.part(role), height)
	part.position = at.slide(Vector3.UP)
	_arena.add_child(part)
	_arena._enemies.append(part)
	return part


func make_marker(at: Vector3, radius: float, tint: Color) -> Telegraph:
	var ring := Telegraph.new()
	ring.configure(radius, tint)
	add_child(ring)
	ring.top_level = true
	ring.global_position = at + Vector3.UP * 0.035
	return ring


func make_attack_lanes(at: Vector3, heading: Vector3, offsets: Array, reach: float, tint: Color) -> Node3D:
	var lanes := Node3D.new()
	add_child(lanes)
	lanes.top_level = true
	lanes.global_position = at + Vector3.UP * 0.055
	var lane := PlaneMesh.new()
	lane.size = Vector2(0.18, reach)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.no_depth_test = true
	paint.render_priority = 9
	paint.albedo_color = Color(tint, 0.70)
	for offset: float in offsets:
		var direction := heading.rotated(Vector3.UP, offset)
		var stripe := MeshInstance3D.new()
		stripe.mesh = lane
		stripe.material_override = paint
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stripe.position = direction * reach * 0.5
		stripe.rotation.y = atan2(direction.x, direction.z)
		lanes.add_child(stripe)
	return lanes
