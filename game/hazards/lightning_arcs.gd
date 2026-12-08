extends Node2D

const PixelCamera = preload("res://game/camera_snap.gd")

const MAX_PER_STRIKE := 8
const MAX_VISIBLE := 16
const SECONDS := 0.32
const SURFACE_HEIGHT := Vector3.UP * 0.06

class Arc extends Line2D:
	var origin: Vector3
	var target: Vector3
	var ends := -INF

var _next := 0
var _latest_end := -INF
var tint := Color("#a0eaff")


func emit_strike(origin: Vector3, targets: PackedVector3Array, now: float) -> void:
	for i in range(mini(MAX_PER_STRIKE, targets.size())):
		var target := targets[i]
		if origin.is_equal_approx(target):
			continue
		if _next == get_child_count():
			var line := Arc.new()
			line.width = 2.0
			line.default_color = tint
			line.hide()
			add_child(line)
		var arc := get_child(_next) as Arc
		arc.origin = origin
		arc.target = target
		arc.ends = now + SECONDS
		_latest_end = maxf(_latest_end, arc.ends)
		_next = (_next + 1) % MAX_VISIBLE


func project(camera: Camera3D, now: float, live: bool) -> void:
	if not live or now >= _latest_end:
		hide()
		return
	var active := false
	for arc: Arc in get_children():
		var left := arc.ends - now
		arc.visible = left > 0.0
		if not arc.visible:
			continue
		active = true
		arc.points = _points(camera, arc.origin, arc.target)
		arc.modulate.a = clampf(left / SECONDS * 1.55, 0.0, 1.0)
	visible = active


func _points(camera: Camera3D, a: Vector3, b: Vector3) -> PackedVector2Array:
	var motion := b - a
	var side := motion.cross(Vector3.UP).normalized() * minf(0.27, motion.length() * 0.12)
	return PackedVector2Array([
		PixelCamera.project_ui(camera, a + SURFACE_HEIGHT).round(),
		PixelCamera.project_ui(camera, a + motion * 0.24 + side + SURFACE_HEIGHT).round(),
		PixelCamera.project_ui(camera, a + motion * 0.50 - side + SURFACE_HEIGHT).round(),
		PixelCamera.project_ui(camera, a + motion * 0.74 + side * 0.65 + SURFACE_HEIGHT).round(),
		PixelCamera.project_ui(camera, b + SURFACE_HEIGHT).round(),
	])
