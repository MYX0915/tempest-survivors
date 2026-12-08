extends "res://game/boss_actor.gd"

signal hit_area(center: Vector3, radius: float, damage: int, attack: StringName)
signal summon_children(center: Vector3)
signal summon_acid(center: Vector3)

const DangerRing = preload("res://game/hazards/danger_ring.gd")
const Director = preload("res://game/enemy_director.gd")
const GROUNDED := preload("res://assets/actors/gargoyle-grounded.svg")
const MAX_HP := 2000
const SPEED := 3.29
const DIVE_RADIUS := 1.35
const DIVE_TRAVEL_SECONDS := 1.1
const CHARGE_WINDUP := 0.90
const CHARGE_SECONDS := 0.82
const CHARGE_SPEED := 13.4
const CHARGE_RADIUS := 1.1
const CHARGE_TINT := Color("#ffae79")

enum {FLIGHT, DIVE_WARNING, DIVING, STONE, GROUND, CHARGE_WARNING, CHARGING, STAGGERED}

var mode := FLIGHT
var _clock := 0.0
var _until := 0.0
var _next_stone := 10.0
var _next_dive := 4.0
var _next_summons := 7.0
var _next_acid := 0.0
var _next_charge := 0.0
var _aim := Vector3.ZERO
var _charge_direction := Vector3.ZERO
var _charge_hit := false
var _charge_preview: Node3D
var _telegraph: DangerRing


func setup(arena: Node) -> void:
	_arena = arena
	character_reward = &"roland"
	configure(&"gargoyle_lord")
	max_hp = MAX_HP
	hp = MAX_HP
	collision_mask = 0
	sprite.pixel_size = 0.064
	set_sprite_height(1.6)


func invulnerable() -> bool:
	return mode == STONE


func airborne() -> bool:
	return phase == 1 and not invulnerable()


func dive_warning() -> DangerRing:
	if hp > MAX_HP / 2 and (mode == DIVE_WARNING or mode == DIVING) and is_instance_valid(_telegraph):
		return _telegraph
	return null


func objective_hint() -> String:
	if mode == CHARGE_WARNING:
		return "冲撞将至 · 横移或绕墙"
	if mode == STAGGERED:
		return "撞墙眩晕 · 趁机输出"
	return ""


func tick(delta: float, target: Vector3) -> void:
	_clock += delta
	if phase == 1 and hp <= MAX_HP / 2:
		_enter_phase_two()
	if stun_time > 0.0 or _arena._time < frozen_until:
		if mode == DIVE_WARNING or mode == DIVING:
			_finish_dive()
		elif mode == CHARGE_WARNING or mode == CHARGING:
			_clear_charge_preview()
			_next_charge = _clock + 5.0
			mode = GROUND
		advance(Vector3.ZERO, 0, delta)
		return
	match mode:
		FLIGHT: _tick_flight(delta, target)
		DIVE_WARNING: _tick_dive_warning(delta)
		DIVING: _tick_dive(delta)
		STONE: _tick_stone(delta)
		GROUND: _tick_ground(delta, target)
		CHARGE_WARNING: _tick_charge_warning(delta)
		CHARGING: _tick_charge(delta)
		STAGGERED: _tick_stagger(delta)
	if mode == STONE:
		sprite.modulate = Color("#777b82")
	elif mode == CHARGE_WARNING:
		sprite.modulate = Color("#ffb16f")
	elif phase == 2 and hurt_time <= 0.0:
		sprite.modulate = Color("#c4a4b1")


func _tick_flight(delta: float, target: Vector3) -> void:
	if _clock >= _next_stone:
		mode = STONE
		_until = _clock + 3.0
		_next_stone = _clock + 10.0
		set_sprite_height(0.9)
		advance(Vector3.ZERO, 0, delta)
		return
	if _clock >= _next_summons:
		_next_summons = _clock + 14.0
		summon_children.emit(position)
	if _clock >= _next_dive:
		mode = DIVE_WARNING
		_aim = target
		_until = _clock + 1.15
		_show_dive_ring()
		advance(Vector3.ZERO, 0, delta)
		return
	var radial := (position - target).normalized()
	if radial.is_zero_approx():
		radial = Vector3.RIGHT
	var tangent := radial.cross(Vector3.UP)
	var correction := clampf((target.distance_to(position) - 4.3) * 0.7, -1.0, 1.0)
	advance((tangent - radial * correction).normalized(), SPEED, delta)


func _tick_dive_warning(delta: float) -> void:
	if _clock < _until:
		advance(Vector3.ZERO, 0, delta)
		return
	mode = DIVING
	_until += DIVE_TRAVEL_SECONDS
	_tick_dive(delta)


func _tick_dive(delta: float) -> void:
	# The warning ends at a fixed time, even when the current step straddles it.
	var flight_start := _until - DIVE_TRAVEL_SECONDS
	var travel := minf(_clock, _until) - maxf(_clock - delta, flight_start)
	if travel <= 0.000001:
		if _clock >= _until:
			_finish_dive()
		else:
			advance(Vector3.ZERO, 0, delta)
		return
	advance(position.direction_to(_aim), minf(16.0, position.distance_to(_aim) / travel), travel)
	if position.distance_to(_aim) <= 0.13:
		hit_area.emit(_aim, DIVE_RADIUS, 30, &"lord_dive")
		_finish_dive()
	elif _clock >= _until:
		_finish_dive()


func _finish_dive() -> void:
	_clear_ring()
	_next_dive = _clock + 6.0
	mode = FLIGHT


func _tick_stone(delta: float) -> void:
	advance(Vector3.ZERO, 0, delta)
	if _clock >= _until:
		set_sprite_height(1.6)
		mode = FLIGHT


func _enter_phase_two() -> void:
	phase = 2
	sprite.texture = GROUNDED
	mode = GROUND
	collision_mask = 1
	set_sprite_height(0.9)
	_clear_ring()
	_next_acid = _clock + 0.75
	_next_charge = _clock + 2.5


func _tick_ground(delta: float, target: Vector3) -> void:
	if _clock >= _next_acid:
		_next_acid = _clock + 14.0
		summon_acid.emit(target)
	if _clock >= _next_charge:
		mode = CHARGE_WARNING
		_charge_direction = position.direction_to(target)
		if _charge_direction.is_zero_approx():
			_charge_direction = Vector3.BACK
		_charge_hit = false
		_until = _clock + CHARGE_WINDUP
		_charge_preview = make_attack_lanes(position.slide(Vector3.UP), _charge_direction, [0.0], CHARGE_SPEED * CHARGE_SECONDS, CHARGE_TINT)
		# The direction stays locked; external knockback can still move the launch point.
		_charge_preview.top_level = false
		_charge_preview.position = Vector3.UP * 0.055
		advance(Vector3.ZERO, 0, delta)
		return
	var distance := position.distance_to(target)
	advance(position.direction_to(target) if distance > 0.95 else Vector3.ZERO, SPEED, delta)
	if distance <= 0.95 and cooldown <= 0.0 and not _arena._wall_between(position, target):
		cooldown = 1.0
		hit_area.emit(position, 1.0, 22, &"")


func _tick_charge_warning(delta: float) -> void:
	if _clock < _until:
		advance(Vector3.ZERO, 0, delta)
		return
	var launch := clampf(_clock - _until, 0.0, delta)
	_clear_charge_preview()
	_until += CHARGE_SECONDS
	mode = CHARGING
	if launch <= 0.000001:
		advance(Vector3.ZERO, 0, delta)
	else:
		_tick_charge(launch)


func _tick_charge(delta: float) -> void:
	var travel := clampf(_until - _clock + delta, 0.0, delta)
	var moving := travel > 0.000001
	var before := position
	advance(_charge_direction if moving else Vector3.ZERO, CHARGE_SPEED, travel if moving else delta)
	if moving and not _charge_hit:
		var contact := Director.charge_contact(_arena, self, before, _charge_direction, CHARGE_RADIUS)
		if contact.is_finite():
			_charge_hit = true
			hit_area.emit(contact, CHARGE_RADIUS, 30, &"lord_charge")
	if moving and (get_slide_collision_count() > 0 or position.distance_to(before) < travel):
		_until = _clock + 3.0
		mode = STAGGERED
		return
	if _clock >= _until:
		_next_charge = _clock + 5.0
		mode = GROUND


func _tick_stagger(delta: float) -> void:
	advance(Vector3.ZERO, 0, delta)
	if _clock >= _until:
		_next_charge = _clock + 3.0
		mode = GROUND


func _show_dive_ring() -> void:
	_telegraph = DangerRing.new()
	_telegraph.configure(DIVE_RADIUS, Color("#ee956a"))
	_telegraph.top_level = true
	add_child(_telegraph)
	_telegraph.global_position = _aim + Vector3.UP * 0.035


func _clear_ring() -> void:
	if is_instance_valid(_telegraph):
		_telegraph.hide()
		_telegraph.queue_free()
	_telegraph = null


func clear_ground_attacks() -> void:
	_clear_ring()
	_clear_charge_preview()


func _clear_charge_preview() -> void:
	if is_instance_valid(_charge_preview):
		_charge_preview.hide()
		_charge_preview.queue_free()
	_charge_preview = null


func paint_is_releasing(now: float) -> bool:
	return mode == DIVING or mode == CHARGING or super.paint_is_releasing(now)


func painted_heading() -> Vector3:
	if mode == DIVE_WARNING or mode == DIVING:
		return position.direction_to(_aim)
	if mode == CHARGE_WARNING or mode == CHARGING:
		return _charge_direction
	return combat_facing


func painted_telegraph(_now: float) -> String:
	if mode == DIVE_WARNING:
		return "石像鬼领主 · 俯冲｜离开落点"
	if mode == CHARGE_WARNING:
		return "石像鬼领主 · 冲撞｜横移"
	return ""
