extends "res://game/boss_actor.gd"

const ART := preload("res://assets/actors/storm-dragon.svg")
const SPEED := 4.9
const DIVE_RADIUS := 2.75
const DIVE_TRAVEL_SECONDS := 1.05
const BEAM_LENGTH := 13.0
const BEAM_WIDTH := 1.45
const BEAM_WORLD_LAYER := 1

var _dive_at: float
var _dive_arrive := INF
var _dive_target: Vector3
var _dive_marker: Telegraph
var _bats_at: float
var _sweep_at: float
var _bolt_at := INF
var _bolts_left := 0
var _breath_at := INF
var _beam: MeshInstance3D
var _beam_start: Vector3
var _beam_direction: Vector3
var _beam_ignite: float
var _beam_end: float
var _beam_tick: float


func setup(arena: Node) -> void:
	_arena = arena
	wear_portrait(ART, 5000, 0.081, 2.14)
	encounter_id = &"storm_dragon"
	title = "风暴巨龙"
	dust_reward = 100
	character_reward = &"roland"
	chest_items.assign([RunBuild.STORM_EYE])
	collision_mask = 0
	_sweep_at = arena._time + 2.0
	_dive_at = arena._time + 4.0
	_bats_at = arena._time + 6.0


func airborne() -> bool:
	return true


func incoming_limit(amount: int) -> int:
	return mini(amount, maxi(0, hp - 2500)) if phase == 1 else amount


func after_damage() -> void:
	if phase != 1 or hp > 2500:
		return
	phase = 2
	base_tint = Color("#ebe1ff")
	_sweep_at = minf(_sweep_at, _arena._time + 4.0)
	_bolt_at = minf(_bolt_at, _arena._time + 0.75)
	_breath_at = _arena._time + 1.8


func objective_hint() -> String:
	var cue := attack_hint()
	if not cue.is_empty():
		return cue
	return "吐息锁定方向：横向离开光束" if phase == 2 else ""


func attack_hint() -> String:
	if is_instance_valid(_dive_marker):
		return "俯冲：离开落点圈"
	if is_instance_valid(_beam) and _arena._time < _beam_end:
		return "吐息：横向离开光束"
	return ""


func collect_ground_cues(now: float, rings: Array[MeshInstance3D], pending: Array[MeshInstance3D], active: Array[MeshInstance3D]) -> void:
	if is_instance_valid(_dive_marker):
		rings.append(_dive_marker)
	if is_instance_valid(_beam) and now < _beam_end:
		if now < _beam_ignite:
			pending.append(_beam)
		else:
			active.append(_beam)


func has_ground_cues(now: float) -> bool:
	return is_instance_valid(_dive_marker) or (is_instance_valid(_beam) and now < _beam_end)


func clear_ground_attacks() -> void:
	if is_instance_valid(_dive_marker):
		_clear_dive()
	if is_instance_valid(_beam):
		_clear_beam()


func tick(delta: float, target: Vector3) -> void:
	_tick_lightning()
	if _arena._time >= _bats_at and phase == 1 and _arena._time >= frozen_until:
		_summon_bats()
	if is_instance_valid(_beam):
		advance(Vector3.ZERO, 0.0, delta)
		_tick_beam(target)
		return
	if is_instance_valid(_dive_marker):
		if stun_time > 0.0 or _arena._time < frozen_until:
			_clear_dive()
			_dive_at = _arena._time
			advance(Vector3.ZERO, 0.0, delta)
		else:
			_tick_dive(delta)
		return
	if _arena._time < frozen_until:
		advance(Vector3.ZERO, 0.0, delta)
		return
	if stun_time <= 0.0:
		if _arena._time >= _breath_at:
			_begin_beam(target)
			advance(Vector3.ZERO, 0.0, delta)
			return
		if _arena._time >= _dive_at:
			_warn_dive(target)
			return
	var to := position.direction_to(target)
	var correction := clampf((position.distance_to(target) - 6.3) * 0.72, -1.0, 1.25)
	advance((to.cross(Vector3.UP) + to * correction).normalized(), _flight_speed(), delta)


func _flight_speed() -> float:
	return SPEED * (1.5 if phase == 2 else 1.0)


func _tick_lightning() -> void:
	if _arena._time >= _sweep_at and _bolts_left == 0 and _arena._time >= frozen_until:
		_bolts_left = 10
		_bolt_at = _arena._time
		_sweep_at = _arena._time + (13.0 if phase == 2 else 26.0)
	if _bolts_left > 0 and _arena._time >= _bolt_at:
		var at := Vector3(_arena._rng.randf_range(-15.0, 15.0), 0, _arena._rng.randf_range(-15.0, 15.0))
		_arena._add_lightning(_arena._player.position + at, false, &"dragon_lightning")
		_bolts_left -= 1
		_bolt_at += 0.75 if phase == 2 else 1.5


func _summon_bats() -> void:
	_bats_at = _arena._time + 19.0
	if _arena._ordinary_enemy_slots() < 4:
		return
	for i in range(4):
		var angle := TAU * i / 4.0
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * 1.35
		_arena._spawn(&"bat", _arena._open_wave_position(position, offset))


func _warn_dive(target: Vector3) -> void:
	_dive_target = target
	combat_facing = position.direction_to(target)
	_dive_marker = make_marker(target, DIVE_RADIUS, Color("#cfadff"))
	_dive_marker.layers = 0
	_dive_at = _arena._time + 10.0
	_dive_arrive = _arena._time + 1.25


func _tick_dive(delta: float) -> void:
	var now: float = _arena._time
	var flight_end := _dive_arrive + DIVE_TRAVEL_SECONDS
	# The battle clock is at the end of the step; move only within the flight window.
	var travel := minf(now, flight_end) - maxf(now - delta, _dive_arrive)
	var expired := now >= flight_end
	if travel <= 0.000001:
		if expired:
			_clear_dive()
		advance(Vector3.ZERO, 0.0, delta)
		return
	advance(position.direction_to(_dive_target), minf(18.0, position.distance_to(_dive_target) / travel), travel)
	if position.distance_squared_to(_dive_target) <= 0.12 * 0.12:
		_arena._show_spell_impact(_dive_target, Vector3.UP)
		_arena._on_boss_hit(_dive_target, DIVE_RADIUS, 45, self, &"dragon_dive")
		_clear_dive()
	elif expired:
		_clear_dive()


func _clear_dive() -> void:
	_dive_marker.hide()
	_dive_marker.queue_free()
	_dive_marker = null


func _begin_beam(target: Vector3) -> void:
	_arena._sound.cue(&"roar")
	_beam_start = position
	_beam_direction = position.direction_to(target)
	if _beam_direction.is_zero_approx():
		_beam_direction = Vector3.BACK
	combat_facing = _beam_direction
	_breath_at = _arena._time + 8.0
	_beam_ignite = _arena._time + 0.8
	_beam_end = _beam_ignite + 2.0
	_beam_tick = _beam_ignite
	var plane := PlaneMesh.new()
	plane.size = Vector2(BEAM_WIDTH, BEAM_LENGTH)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.no_depth_test = true
	paint.render_priority = 9
	paint.albedo_color = Color(0.63, 0.46, 0.94, 0.38)
	_beam = MeshInstance3D.new()
	_beam.mesh = plane
	# Before ignition this is only the shape used by the HUD.
	_beam.layers = 0
	_beam.material_override = paint
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_beam.top_level = true
	_beam.global_position = _beam_start + _beam_direction * (BEAM_LENGTH * 0.5) + Vector3.UP * 0.05
	_beam.rotation.y = atan2(_beam_direction.x, _beam_direction.z)


func _tick_beam(target: Vector3) -> void:
	if _arena._time >= _beam_end:
		_clear_beam()
		return
	if _arena._time < _beam_tick:
		return
	_beam_tick += 0.7
	_beam.layers = BEAM_WORLD_LAYER
	_beam.material_override.albedo_color = Color(0.86, 0.76, 1.0, 0.88)
	var offset := target - _beam_start
	var lengthwise := offset.dot(_beam_direction)
	var sideways := offset - _beam_direction * lengthwise
	if lengthwise >= 0.0 and lengthwise <= BEAM_LENGTH and sideways.length_squared() <= (BEAM_WIDTH * 0.5) ** 2:
		_arena._hurt_player(45, self, &"dragon_breath")


func _clear_beam() -> void:
	_beam.hide()
	_beam.queue_free()
	_beam = null


func paint_is_releasing(now: float) -> bool:
	return (is_instance_valid(_beam) and now >= _beam_ignite and now < _beam_end) or (
		is_instance_valid(_dive_marker) and now >= _dive_arrive) or super.paint_is_releasing(now)


func painted_heading() -> Vector3:
	if is_instance_valid(_beam):
		return _beam_direction
	return position.direction_to(_dive_target) if is_instance_valid(_dive_marker) else combat_facing


func painted_telegraph(now: float) -> String:
	if is_instance_valid(_beam) and now < _beam_ignite:
		return "风暴巨龙 · 吐息｜横向躲开"
	if is_instance_valid(_dive_marker) and now < _dive_arrive:
		return "风暴巨龙 · 俯冲｜离开落点"
	return ""
