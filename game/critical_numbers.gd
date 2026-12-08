extends Node2D

const PixelCamera = preload("res://game/camera_snap.gd")

const FONT := preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
const GOLD := Color("#ffe08a")
const CAPACITY := 24
const LIFETIME := 0.58

class Hit:
	var at: Vector3
	var amount: String
	var age := 0.0

var _camera: Camera3D
var _hits: Array[Hit] = []


func show_hit(camera: Camera3D, at: Vector3, amount: int) -> void:
	_camera = camera
	var hit: Hit
	if _hits.size() >= CAPACITY:
		hit = _hits.pop_front()
	else:
		hit = Hit.new()
	hit.at = at
	hit.amount = str(amount)
	hit.age = 0.0
	_hits.append(hit)
	queue_redraw()


func advance(delta: float) -> void:
	if _hits.is_empty():
		return
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i].age += delta
		if _hits[i].age >= LIFETIME:
			_hits.remove_at(i)
	queue_redraw()


func clear() -> void:
	_hits.clear()
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_camera):
		return
	for hit in _hits:
		var pixel := PixelCamera.project_ui(_camera, hit.at)
		pixel += Vector2(-FONT.get_string_size(hit.amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5, -hit.age * 24.0)
		pixel = pixel.round()
		if not get_viewport_rect().grow(16.0).has_point(pixel):
			continue
		var alpha := clampf((LIFETIME - hit.age) / 0.16, 0.0, 1.0)
		draw_string(FONT, pixel + Vector2(1, 1), hit.amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.12, 0.08, 0.12, alpha))
		draw_string(FONT, pixel, hit.amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(GOLD, alpha))
