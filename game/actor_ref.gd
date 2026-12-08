extends RefCounted

const Actor = preload("res://game/actor.gd")

var _weak: WeakRef
var _life: int


func _init(actor: Actor) -> void:
	_weak = weakref(actor)
	_life = actor.combat_id()


func get_ref() -> Actor:
	var actor := _weak.get_ref() as Actor
	return actor if is_instance_valid(actor) and actor.hp > 0 and actor.combat_id() == _life and not actor.is_queued_for_deletion() else null
