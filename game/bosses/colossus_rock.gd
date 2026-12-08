extends Node3D

const Painted = preload("res://game/painted_world.gd")
const Actor = preload("res://game/actor.gd")
const ActorRef = preload("res://game/actor_ref.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const RADIUS := 1.75
const FLIGHT_SECONDS := 1.1

var _source: ActorRef
var origin: Vector3
var landing: Vector3
var launched_at: float
var lands_at: float
var view: Node3D
var _marker: Ring


func launch(arena: Node, source: Actor, from: Vector3, target: Vector3) -> void:
	_source = ActorRef.new(source)
	origin = from
	landing = target
	launched_at = arena._time
	lands_at = launched_at + FLIGHT_SECONDS
	_marker = Ring.new()
	_marker.configure(RADIUS, Color("#efbe78"))
	_marker.position = landing + Vector3.UP * 0.035
	add_child(_marker)
	var art := Painted.part(&"colossus_rock") if arena._art_preview != null else null
	if art != null:
		var rock := Sprite3D.new()
		rock.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rock.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		Painted.style_sprite(rock, art, 0.96)
		rock.position = origin
		add_child(rock)
		view = rock
	else:
		view = arena._gem(origin, Color("#9b8c70"), 0.62)
		view.reparent(self)


func has_live_source() -> bool:
	return _source.get_ref() != null


func warning(now: float) -> Ring:
	return _marker if now < lands_at and not is_queued_for_deletion() else null


func advance(arena: Node) -> bool:
	if is_queued_for_deletion():
		return true
	var progress := clampf((arena._time - launched_at) / FLIGHT_SECONDS, 0.0, 1.0)
	view.global_position = origin.lerp(landing, progress) + Vector3.UP * sin(progress * PI) * 1.7
	view.rotation.x = progress * TAU
	if arena._time < lands_at:
		return false
	arena._sound.cue(&"impact")
	arena._shake_until = maxf(arena._shake_until, arena._time + 0.23)
	arena._show_spell_impact(landing, Vector3.UP)
	arena._on_boss_hit(landing, RADIUS, 40, _source.get_ref(), &"colossus_rock")
	cancel()
	return true


func cancel() -> void:
	_marker.hide()
	hide()
	queue_free()
