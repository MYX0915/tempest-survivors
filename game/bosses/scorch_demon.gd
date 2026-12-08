extends "res://game/boss_actor.gd"

const ART := preload("res://assets/actors/scorch-demon.svg")
const PATCH = preload("res://game/bosses/fire_patch.gd")
const FLAME_RANGE := 4.2
const FLAME_HALF := 0.49
const FLAME_SEGMENTS := 12
const FLAME_WINDUP := 0.65
const FLAME_DURATION := 3.0

var _track: Vector3
var _meteor_at: float
var _breath_at: float
var _breath_start := -1.0
var _breath_end := -1.0
var _burn_at := 0.0
var _flame_origin := Vector3.ZERO
var _heading := Vector3.BACK
var _cone: MeshInstance3D
var _cone_arc := PackedVector3Array()
var _embers: Array[Part] = []


func setup(arena: Node) -> void:
	_arena = arena
	wear_portrait(ART, 2500, 0.079, 1.42)
	encounter_id = &"scorch_demon"
	title = "荒原炎魔"
	chest_items.assign([RunBuild.CORE])
	_meteor_at = arena._time + 3.0
	_breath_at = arena._time + 5.0


func _ready() -> void:
	_track = position


func invulnerable() -> bool:
	return phase == 2


func incoming_limit(amount: int) -> int:
	return mini(amount, maxi(0, hp - 1250)) if phase == 1 else 0


func display_hp() -> int:
	if phase == 1:
		return hp
	var remaining := 0
	for part in _embers:
		remaining += part.hp
	return roundi(1250.0 * remaining / 900.0)


func objective_hint() -> String:
	if phase == 2:
		return "击破小火魔：%d / 3" % (3 - _embers.size())
	if _flame_marked(_arena._time):
		return "喷火中 · 离开扇形或躲到墙后" if flame_active(_arena._time) else "即将喷火 · 横移离开扇形"
	return ""


func flame_outline(now: float) -> PackedVector3Array:
	if not _flame_marked(now):
		return PackedVector3Array()
	var path := PackedVector3Array([_cone.global_position])
	for point in _cone_arc:
		path.append(_cone.to_global(point))
	path.append(path[0])
	return path


func flame_active(now: float) -> bool:
	return _flame_marked(now) and now >= _breath_start


func _flame_marked(now: float) -> bool:
	return is_instance_valid(_cone) and now < _breath_end


func flame_exposure(at: Vector3, now: float) -> float:
	if not _flame_marked(now):
		return 0.0
	var depth := _flame_depth(at)
	return depth + 0.15 if depth >= 0.0 and not _arena._wall_between(_flame_origin, at) else 0.0


func _flame_depth(at: Vector3) -> float:
	# The signed distance to the nearest arc or flank is negative outside the cone.
	var relative := (at - _flame_origin).slide(Vector3.UP)
	var forward := relative.dot(_heading)
	var sideways := absf(relative.dot(_heading.cross(Vector3.UP)))
	return minf(FLAME_RANGE - relative.length(), forward * sin(FLAME_HALF) - sideways * cos(FLAME_HALF))


func after_damage() -> void:
	if phase != 1 or hp > 1250:
		return
	phase = 2
	sprite.hide()
	_clear_cone()
	for i in range(3):
		var angle := TAU * i / 3.0
		var offset := Vector3(cos(angle), 0, sin(angle)) * 1.6
		var part := spawn_part(&"demon_ember", _arena._open_wave_position(position, offset), 300, 0.042, false)
		part.broken.connect(_explode_ember)
		_embers.append(part)


func tick(delta: float, target: Vector3) -> void:
	if phase == 2:
		for ember in _embers:
			var can_attack: bool = ember.stun_time <= 0.0 and _arena._time >= ember.frozen_until
			var toward: Vector3 = _arena._steer(ember, ember.position.direction_to(target)) if can_attack else Vector3.ZERO
			ember.advance(toward, 2.8, delta)
			if (can_attack and ember.cooldown <= 0.0 and ember.position.distance_squared_to(target) <= 0.8 * 0.8
				and not _arena._wall_between(ember.position, target)):
				ember.cooldown = 1.0
				_arena._hurt_player(13, ember)
		return
	var frozen: bool = _arena._time < frozen_until
	if not frozen and _arena._time >= _meteor_at:
		_summon_meteors(target)
	if is_instance_valid(_cone):
		advance(Vector3.ZERO, 0.0, delta)
		_tick_cone(target)
		return
	if frozen:
		advance(Vector3.ZERO, 0.0, delta)
		return
	if _arena._time >= _breath_at:
		_begin_cone(target)
	var toward := _arena._steer(self, position.direction_to(target)) as Vector3
	advance(toward if not is_instance_valid(_cone) else Vector3.ZERO, 2.3, delta)
	if position.distance_squared_to(_track) > 0.95 * 0.95:
		_track = position
		_make_fire(position, 0.62, 4.0, 8)


func _summon_meteors(target: Vector3) -> void:
	paint_release_at = _arena._time
	_meteor_at = _arena._time + 15.0
	_arena._add_meteor(target)
	for i in range(4):
		var angle := TAU * i / 4.0 + 0.78
		_arena._add_meteor(target + Vector3(cos(angle), 0, sin(angle)) * 1.9)


func _begin_cone(target: Vector3) -> void:
	_flame_origin = position
	_heading = (target - _flame_origin).slide(Vector3.UP).normalized()
	if _heading.is_zero_approx():
		_heading = Vector3.BACK
	_breath_at = _arena._time + 10.0
	_breath_start = _arena._time + FLAME_WINDUP
	_burn_at = _breath_start
	_breath_end = _breath_start + FLAME_DURATION
	_cone_arc.clear()
	for i in range(FLAME_SEGMENTS + 1):
		var angle := lerpf(-FLAME_HALF, FLAME_HALF, float(i) / FLAME_SEGMENTS)
		_cone_arc.append(_heading.rotated(Vector3.UP, angle) * FLAME_RANGE)
	var surface := ImmediateMesh.new()
	surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(FLAME_SEGMENTS):
		surface.surface_add_vertex(Vector3.ZERO)
		surface.surface_add_vertex(_cone_arc[i])
		surface.surface_add_vertex(_cone_arc[i + 1])
	surface.surface_end()
	_cone = MeshInstance3D.new()
	_cone.mesh = surface
	var paint := StandardMaterial3D.new()
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.96, 0.39, 0.16, 0.35)
	_cone.material_override = paint
	_cone.top_level = true
	add_child(_cone)
	_cone.global_position = global_position + Vector3.UP * 0.05


func _tick_cone(target: Vector3) -> void:
	if _arena._time >= _breath_end:
		_clear_cone()
	elif _arena._time >= _burn_at:
		paint_release_at = _arena._time
		_burn_at += 1.0
		_cone.material_override.albedo_color = Color(1.0, 0.38, 0.08, 0.72)
		if _flame_depth(target) >= 0.0 and not _arena._wall_between(_flame_origin, target):
			_arena._hurt_player(35, self, &"demon_breath")


func _clear_cone() -> void:
	if is_instance_valid(_cone):
		_cone.hide()
		_cone.queue_free()
	_cone = null


func clear_ground_attacks() -> void:
	_clear_cone()


func _make_fire(at: Vector3, radius: float, seconds: float, damage: int) -> void:
	if _arena._acid_extinguishes_fire(at):
		return
	var fire := PATCH.new()
	fire.position = at
	fire.configure(radius, seconds, damage, _arena._time)
	_arena.add_child(fire)
	_arena._boss_fires.append(fire)


func _explode_ember(part: Node3D) -> void:
	_arena._show_spell_impact(part.position, Vector3.UP)
	_arena._on_boss_hit(part.position, 1.15, 24, null, &"demon_burst")
	_make_fire(part.position, 1.15, 5.0, 9)
	_embers.erase(part)
	if _embers.is_empty():
		position = part.position
		hp = 0
		_arena._defeat(self)


func painted_heading() -> Vector3:
	return _heading if is_instance_valid(_cone) else combat_facing


func painted_telegraph(now: float) -> String:
	if _flame_marked(now) and now < _breath_start:
		return "焦灼恶魔 · 扇形吐息｜离开扇面"
	if phase == 1 and stun_time <= 0.0 and now >= frozen_until and now < _meteor_at and _meteor_at - now <= 0.42:
		return "焦灼恶魔 · 陨石雨｜保持移动"
	return ""
