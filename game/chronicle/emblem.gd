extends Control

const Atlas = preload("res://game/chronicle/palette.gd")

var region := 0
var ink := Atlas.BRASS


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.44
	for i in range(3):
		draw_arc(center, radius - i * 3.0, 0.0, TAU, 48, Color(ink, 0.19 if i != 1 else 0.36), 0.65, true)
	for i in range(16):
		var ray := Vector2.from_angle(i * TAU / 16.0)
		draw_line(center + ray * (radius - 3.0), center + ray * radius, Color(ink, 0.48), 0.65, true)
	var accent := Color(ink, 0.68)
	match region:
		0:
			for i in range(3):
				var base := center + Vector2((i - 1) * 8.0, 12.0 - i * 1.5)
				_mark(base, [Vector2(-7, -3), Vector2(0, -23), Vector2(7, -3), Vector2(2, -4), Vector2(0, 0), Vector2(-2, -4), Vector2(-7, -3)], accent)
		1:
			_mark(center, [Vector2(-16, 10), Vector2(-9, 3), Vector2(-4, -9), Vector2(0, 3), Vector2(7, -14), Vector2(16, 10), Vector2(-16, 10)], accent)
			draw_arc(center + Vector2(-6, -9), 5.0, PI, TAU, 20, accent, 0.8, true)
		2:
			for i in range(6):
				var axis := Vector2.from_angle(i * TAU / 6.0)
				var stem := center + axis * 10.0
				draw_line(center, center + axis * 16.0, accent, 1.1, true)
				draw_line(stem, stem - axis.rotated(0.72) * 5.0, accent, 0.9, true)
				draw_line(stem, stem - axis.rotated(-0.72) * 5.0, accent, 0.9, true)
		_:
			_mark(center, [Vector2(-15, -8), Vector2(-8, -3), Vector2(0, -13), Vector2(8, -3), Vector2(15, -8),
				Vector2(12, 8), Vector2(-12, 8), Vector2(-15, -8)], accent)
	for x in [-1.0, 1.0]:
		draw_line(center + Vector2(x * radius, 0), center + Vector2(x * (radius + 6.0), 0), accent, 0.65, true)


func _mark(origin: Vector2, shape: Array[Vector2], tint: Color) -> void:
	var path := PackedVector2Array()
	for p in shape:
		path.append(origin + p)
	draw_polyline(path, tint, 1.0, true)
