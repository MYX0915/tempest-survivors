extends Node3D

const Ring = preload("res://game/hazards/danger_ring.gd")
const TINT := Color("#79e4d3")

var kind: StringName
var impact_at := 0.0
var anchor := Vector3.ZERO
var meteor_offsets: Array[Vector3] = []
var flood_side := 0.0
var rings: Array[MeshInstance3D] = []
var strips: Array[MeshInstance3D] = []
var centerlines: Array[MeshInstance3D] = []


func ring(at: Vector3, radius: float) -> void:
	var mark := Ring.new()
	mark.configure(radius, TINT)
	mark.layers = 0
	mark.position += at
	add_child(mark)
	rings.append(mark)


func strip(at: Vector3, size: Vector2, angle := 0.0, centerline := false) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = TINT
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	mark.layers = 0
	mark.material_override = paint
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = at
	mark.rotation.y = angle
	add_child(mark)
	if centerline:
		centerlines.append(mark)
	else:
		strips.append(mark)
