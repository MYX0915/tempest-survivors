extends Node3D

const Painted = preload("res://game/painted_world.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const RADIUS := 1.7
const WARNING := 1.0
const DURATION := 10.0
const CLOCK_EPSILON := 0.0001

var _origin: Vector3
var _thrown_at: float
var _next := WARNING + 1.0
var _marker: Ring
var _bottle: Node3D
var _impact_played := false


func configure(origin: Vector3, now: float, painted := false) -> void:
	_origin = origin
	_thrown_at = now
	_marker = Ring.new()
	_marker.configure(RADIUS, Color("#d6cc80"))
	add_child(_marker)
	var art := Painted.item(&"heal_potion") if painted else null
	if art != null:
		var flask := Sprite3D.new()
		flask.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		flask.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		Painted.style_sprite(flask, art, 0.39)
		flask.modulate = Color("#a8ed87")
		_bottle = flask
		_bottle.position = origin - position
		add_child(_bottle)
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.20, 0.28, 0.20)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color("#caf17d")
	var box := MeshInstance3D.new()
	box.mesh = mesh
	box.material_override = paint
	_bottle = box
	_bottle.position = origin - position
	add_child(_bottle)


func collect_outlines(pending: Array[MeshInstance3D], active: Array[MeshInstance3D]) -> void:
	if is_queued_for_deletion() or not visible:
		return
	if _bottle.visible:
		pending.append(_marker)
	else:
		active.append(_marker)


func sync_presentation(now: float) -> void:
	var age := now - _thrown_at
	if age + CLOCK_EPSILON >= WARNING + DURATION:
		hide()
		return
	if not _bottle.visible:
		return
	if age + CLOCK_EPSILON >= WARNING:
		_bottle.hide()
		_marker.set_tint(Color("#88bb45"))
	else:
		var progress := clampf(age / WARNING, 0.0, 1.0)
		_bottle.position = (_origin - position).lerp(Vector3.ZERO, progress) + Vector3.UP * sin(PI * progress) * 1.8


func advance(arena: Node) -> void:
	if is_queued_for_deletion():
		return
	sync_presentation(arena._time)
	var age: float = arena._time - _thrown_at
	if not _impact_played and age + CLOCK_EPSILON >= WARNING:
		_impact_played = true
		arena._show_spell_impact(position, Vector3.UP)
	while _next <= minf(age + CLOCK_EPSILON, WARNING + DURATION):
		_next += 1.0
		arena._on_boss_hit(position, RADIUS, 10, null, &"witch_bottle")
	if age + CLOCK_EPSILON >= WARNING + DURATION:
		queue_free()
