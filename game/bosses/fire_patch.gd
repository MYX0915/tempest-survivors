extends Node3D

const Ring = preload("res://game/hazards/danger_ring.gd")
const CLOCK_EPSILON := 0.0001
var _ends_at: float
var _next_hit_at: float
var _radius: float
var _damage: int
var _ring: Ring


func configure(radius: float, duration: float, damage: int, now: float) -> void:
	_radius = radius
	_ends_at = now + duration
	_next_hit_at = now
	_damage = damage
	_ring = Ring.new()
	_ring.configure(radius, Color("#ef6d2c"))
	add_child(_ring)


func active_ring() -> Ring:
	return _ring if not is_queued_for_deletion() else null


func expired(now: float) -> bool:
	return now + CLOCK_EPSILON >= _ends_at


func retire() -> void:
	hide()
	queue_free()


func retire_if_spent(arena: Node, include_expiry := true) -> bool:
	if not arena._acid_extinguishes_fire(position, _ends_at - CLOCK_EPSILON) and not (include_expiry and expired(arena._time)):
		return false
	retire()
	return true


func advance(arena: Node) -> void:
	if retire_if_spent(arena):
		return
	var now: float = arena._time
	if now + CLOCK_EPSILON >= _next_hit_at and position.distance_squared_to(arena._player.position) <= _radius * _radius and arena._is_grounded(arena._player):
		_next_hit_at = now + 1.0
		if not arena._immune_to_ground_fire():
			arena._hurt_player(_damage, null, &"demon_fire")
