extends Node3D

const Actor = preload("res://game/actor.gd")
const LIMIT := 560

var created := 0
var reused := 0
var _count := 0
var _inactive: Dictionary = {}


func take(kind: StringName, at: Vector3) -> Actor:
	var bucket: Variant = _inactive.get(kind)
	if bucket != null:
		while not bucket.is_empty():
			var actor: Actor = bucket.pop_back()
			_count -= 1
			if not is_instance_valid(actor) or actor.is_queued_for_deletion():
				continue
			actor.reset_life(at)
			reused += 1
			return actor
	var actor := Actor.new()
	actor.configure(kind)
	actor.position = at
	created += 1
	add_child(actor)
	return actor


func recycle(actor: Actor) -> void:
	if actor.get_parent() != self or actor.is_queued_for_deletion():
		actor.queue_free()
		return
	if _count >= LIMIT:
		actor.queue_free()
		return
	actor.park()
	_count += 1
	_hold.call_deferred(actor)


func _hold(actor: Actor) -> void:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		_count -= 1
		return
	if not _inactive.has(actor.kind):
		_inactive[actor.kind] = []
	_inactive[actor.kind].append(actor)
