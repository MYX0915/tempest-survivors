extends "res://game/boss_actor.gd"

const ART := preload("res://assets/actors/snow-maiden.svg")
const Storm = preload("res://game/storm.gd")
const Weather = preload("res://game/hazards/regional_weather.gd")
const FAN_WINDUP := 0.65
const FAN_SPEED := 7.0
const FAN_LIFETIME := 2.1
const FAN_OFFSETS := [-0.38, -0.19, 0.0, 0.19, 0.38]
const ICE_WALL_SIZE := Vector3(3.2, 1.3, 0.38)
const MIRAGE_RADII := [4.0, 3.15, 4.85, 2.5, 5.7, 6.55]
const MIRAGE_ANGLES := [0.0, -0.28, 0.28, -0.52, 0.52]

var _storm: Weather.Event
var _fan_at: float
var _fan_preview: Node3D
var _fan_origin: Vector3
var _fan_heading: Vector3
var _wall_at: float
var _swap_at: float
var _mirages: Array[Part] = []
var _wall: StaticBody3D
var _wall_end := 0.0
var _last_slot := -1


func setup(arena: Node) -> void:
	_arena = arena
	wear_portrait(ART, 1800, 0.071, 1.65)
	encounter_id = &"snow_maiden"
	title = "北境雪女"
	chest_items.assign([RunBuild.FROST])
	collision_mask = 0
	_fan_at = arena._time + 2.0
	_wall_at = arena._time + 4.5


func airborne() -> bool:
	return true


func incoming_limit(amount: int) -> int:
	return mini(amount, maxi(0, hp - 900)) if phase == 1 else amount


func after_damage() -> void:
	if hp <= 0:
		_clear_fan()
		_clear_wall()
		for mirage in _mirages:
			mirage.hp = 0
			_arena._enemies.erase(mirage)
			mirage.queue_free()
		_mirages.clear()
		return
	if phase != 1 or hp > 900:
		return
	_clear_fan()
	phase = 2
	hurt_time = 0.0
	sprite.modulate = base_tint
	if _storm != null:
		_storm.cancelled = true
	_wall_at = INF
	if _arena._time < frozen_until:
		_swap_at = frozen_until
	else:
		_shuffle_positions(_arena._player.position)


func objective_hint() -> String:
	if is_instance_valid(_fan_preview):
		return "冰锥即将发射 · 横移躲开"
	if phase != 2:
		return ""
	if _last_slot < 0:
		return "冻结中 · 分身尚未出现" if _arena._time < frozen_until else "正在寻找分身阵位"
	return "找到真身；假身一击即碎"


func tick(delta: float, target: Vector3) -> void:
	var frozen: bool = _arena._time < frozen_until
	expire_wall(_arena._time)
	if not frozen:
		if phase == 1 and _storm == null:
			_storm = _arena._regional_weather.start(_arena, Storm.BLIZZARD, position, true)
		if _arena._time >= _wall_at and not is_instance_valid(_wall):
			_build_wall(target)
		# Complete a deferred first formation before starting an overdue fan.
		if phase == 2 and _last_slot < 0 and _arena._time >= _swap_at and not is_instance_valid(_fan_preview):
			_shuffle_positions(target)
	if (not frozen or is_instance_valid(_fan_preview)) and _tick_fan(target):
		advance(Vector3.ZERO, 0.0, delta)
		return
	if frozen or phase == 2:
		if not frozen and _arena._time >= _swap_at:
			_shuffle_positions(target)
		advance(Vector3.ZERO, 0.0, delta)
		for mirage in _mirages:
			mirage.advance(Vector3.ZERO, 0.0, delta)
		return
	var to := position.direction_to(target)
	var tangent := to.cross(Vector3.UP)
	var adjustment := clampf((position.distance_to(target) - 5.0) * 0.6, -1.0, 1.0)
	advance((tangent + to * adjustment).normalized(), 2.8, delta)


func _tick_fan(target: Vector3) -> bool:
	if is_instance_valid(_fan_preview):
		if _arena._time + 0.0001 >= _fan_at:
			_release_fan()
		return true
	if _arena._time < _fan_at - FAN_WINDUP:
		return false
	if not reserve_attack_bolts(FAN_OFFSETS.size()):
		return false
	_fan_origin = position.slide(Vector3.UP)
	_fan_heading = _fan_origin.direction_to(target.slide(Vector3.UP))
	if _fan_heading.is_zero_approx():
		_fan_heading = Vector3.BACK
	_fan_at = _arena._time + FAN_WINDUP
	_fan_preview = make_attack_lanes(_fan_origin, _fan_heading, FAN_OFFSETS, FAN_SPEED * FAN_LIFETIME, Color("#9aeaff"))
	return true


func _release_fan() -> void:
	paint_release_at = _arena._time
	_fan_at = _arena._time + (4.5 if phase == 1 else 3.4)
	release_attack_bolts()
	for offset: float in FAN_OFFSETS:
		var direction := _fan_heading.rotated(Vector3.UP, offset)
		_arena._enemy_director.launch_bolt(_arena, _fan_origin, direction, 25, Color("#a7e9ff"), FAN_SPEED, FAN_LIFETIME, true, self, &"snow_fan")
	_clear_fan()


func _clear_fan() -> void:
	release_attack_bolts()
	if is_instance_valid(_fan_preview):
		_fan_preview.hide()
		_fan_preview.queue_free()
	_fan_preview = null


func clear_ground_attacks() -> void:
	_clear_fan()
	_clear_wall()


func expire_wall(now: float) -> void:
	if now >= _wall_end:
		_clear_wall()


func _clear_wall() -> void:
	if is_instance_valid(_wall):
		_wall.collision_layer = 0
		_wall.hide()
		_wall.queue_free()
	_wall = null


func _build_wall(target: Vector3) -> void:
	var axis := target.direction_to(position)
	if axis.is_zero_approx():
		axis = Vector3.FORWARD
	var at := target + axis * 1.55
	_wall = StaticBody3D.new()
	_wall.collision_layer = 1
	_wall.collision_mask = 0
	add_child(_wall)
	_wall.top_level = true
	_wall.global_position = at.slide(Vector3.UP) + Vector3.UP * 0.65
	_wall.rotation.y = atan2(axis.x, axis.z)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = ICE_WALL_SIZE
	collider.shape = shape
	_wall.add_child(collider)
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = ICE_WALL_SIZE
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#83c9df")
	box.material = paint
	view.mesh = box
	_wall.add_child(view)
	_wall_end = _arena._time + 5.0
	_wall_at = _arena._time + 10.5


func _create_mirages(spots: Array[Vector3], real_slot: int) -> void:
	for i in range(1, 3):
		var mirage := spawn_part(&"snow_mirage", spots[(real_slot + i) % 3], 1, sprite.pixel_size, true)
		mirage.set_sprite_height(sprite.position.y)
		mirage.broken.connect(_shatter)
		_mirages.append(mirage)


func _shatter(decoy: Node3D) -> void:
	_mirages.erase(decoy)
	_arena._show_spell_impact(decoy.position, Vector3.FORWARD)


func _shuffle_positions(target: Vector3) -> void:
	var spots: Array[Vector3] = []
	for i in range(3):
		var at := _mirage_spot(target, i)
		if not at.is_finite():
			_swap_at = _arena._time + 0.25
			return
		spots.append(at)
	var slot: int = _arena._rng.randi_range(0, 2) if _last_slot < 0 else (_last_slot + _arena._rng.randi_range(1, 2)) % 3
	position = spots[slot]
	if _last_slot < 0:
		_create_mirages(spots, slot)
	else:
		for i in range(_mirages.size()):
			_mirages[i].position = spots[(slot + i + 1) % 3]
	_last_slot = slot
	_swap_at = _arena._time + 3.0


func _mirage_spot(target: Vector3, slot: int) -> Vector3:
	var base := TAU * slot / 3.0 + 0.28
	var center := target.slide(Vector3.UP)
	# Each slot searches within its own sector, so an open slot never moves or overlaps another.
	for turn: float in MIRAGE_ANGLES:
		var direction := Vector3(cos(base + turn), 0, sin(base + turn))
		for radius: float in MIRAGE_RADII:
			var at := center + direction * radius
			if _mirage_spot_open(at):
				return at
	return Vector3.INF


func _mirage_spot_open(at: Vector3) -> bool:
	return not _arena._world.crowd_walls.contains(at) and not ice_wall_blocks_spawn(at)


func ice_wall_blocks_spawn(at: Vector3) -> bool:
	if not is_instance_valid(_wall) or _wall.is_queued_for_deletion() or _arena._time >= _wall_end:
		return false
	var local := _wall.to_local(at)
	return absf(local.x) <= ICE_WALL_SIZE.x * 0.5 + BODY_RADIUS and absf(local.z) <= ICE_WALL_SIZE.z * 0.5 + BODY_RADIUS


func painted_heading() -> Vector3:
	return _fan_heading if is_instance_valid(_fan_preview) else combat_facing


func painted_telegraph(now: float) -> String:
	return "雪女 · 扇形冰矛｜避开射线" if is_instance_valid(_fan_preview) and now < _fan_at else ""
