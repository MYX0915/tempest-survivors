extends Control

signal closed

const Painted = preload("res://game/painted_world.gd")
const PixelUi = preload("res://game/pixel_ui.gd")
const PORTRAIT := preload("res://assets/actors/mage.svg")
const TEXT := [
	["封印之后", "三百年前，议会筑起四座法师塔，将荒野锁在封印地之下。", "封印破碎时，他们只听到了怒吼。你却听见了呼吸。"],
	["让荒野归于荒野", "最后一道闪电落下，四色灵光散回风中。", "你没有重铸枷锁。土地需要的不是主人，而是守望者。"],
	["四座塔的黎明", "林地再次有雨，荒原的火不再吞没村庄。", "黎明照进废墟和冰原。守望者的旅程还没有结束。"],
]
const THEMES := [
	[Color("#24283e"), Color("#464263"), Color("#202d3a"), Color("#82b4a7")],
	[Color("#263844"), Color("#395964"), Color("#223b38"), Color("#abe1bf")],
	[Color("#73536a"), Color("#ca8c81"), Color("#3c5350"), Color("#ffe4a7")],
]
const SPARK := [Color("#dc8b61"), Color("#8ecdba"), Color("#9eb5f4"), Color("#d1a262")]

var page := 0
var _elapsed := 0.0
var _title: Label
var _body: Label
var _next: Button
var _count: Label
var _portrait: Texture2D = PORTRAIT
var _painted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_title = _label(16, Vector2(35, 151))
	_body = _label(8, Vector2(35, 186))
	_body.add_theme_constant_override("line_spacing", 6)
	_count = _label(8, Vector2(35, 237))
	_next = _button("", Vector2(239, 229), 106.0, advance)
	_button("Esc / B · 跳过", Vector2(354, 229), 91.0, _close)
	hide()


func present(portrait: Texture2D = PORTRAIT, painted := false) -> void:
	_portrait = portrait
	_painted = painted
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if painted else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	page = 0
	_refresh()
	show()
	_next.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func advance() -> void:
	if page + 1 >= TEXT.size():
		_close()
		return
	page += 1
	_refresh()


func _close() -> void:
	hide()
	closed.emit()


func _refresh() -> void:
	_elapsed = 0.0
	_title.text = TEXT[page][0]
	_body.text = "%s\n%s" % [TEXT[page][1], TEXT[page][2]]
	_count.text = "真结局 · %02d / %02d" % [page + 1, TEXT.size()]
	_next.text = "Enter / A · 结束" if page + 1 == TEXT.size() else "Enter / A · 继续"
	queue_redraw()


func _process(delta: float) -> void:
	if visible:
		_elapsed += delta
		queue_redraw()


func _draw() -> void:
	if not visible:
		return
	var colors: Array = THEMES[page]
	draw_rect(Rect2(0, 0, 480, 270), Color("#1d2529"))
	var backdrop := Painted.map_panel([&"king", &"woods", &"frost"][page]) if _painted else null
	if backdrop != null:
		draw_texture_rect(backdrop, Rect2(0, 0, 480, 137), false, Color("#d4ccc0"))
		draw_rect(Rect2(0, 136, 480, 3), colors[3].darkened(0.28))
		draw_texture_rect(_portrait, Rect2(51, 91, 40, 45), false)
		return
	for strip in range(9):
		draw_rect(Rect2(0, strip * 16, 480, 16), colors[0].lerp(colors[1], strip / 8.0))
	for i in range(12):
		var x := i * 45 - 8
		var top := 68 + (i * 21 + page * 15) % 34
		draw_rect(Rect2(x, top, 56, 138 - top), colors[2].lightened(0.10))
	for i in range(4):
		_tower(Vector2(104 + i * 86, float(51 + (i * 21) % 24)), colors[2], colors[3])
	draw_rect(Rect2(0, 114, 480, 24), colors[2])
	draw_rect(Rect2(0, 132, 480, 3), colors[3].darkened(0.22))
	for i in range(46):
		var x := posmod(i * 73 + int(_elapsed * (2 + i % 4)), 480)
		var y := posmod(i * 19 - int(_elapsed * (3 + page)), 115) + 4
		var width := i % 3 + 1
		draw_rect(Rect2(x, y, width, width), SPARK[i % 4].darkened(0.18 if i % 2 == 0 else 0.0))
	draw_texture_rect(_portrait, Rect2(51, 91, 40, 45), false)


func _tower(at: Vector2, body: Color, light: Color) -> void:
	draw_rect(Rect2(at, Vector2(19, 114 - at.y)), body.darkened(0.12))
	for i in range(3):
		draw_rect(Rect2(at + Vector2(i * 7, -4), Vector2(5, 7)), body.darkened(0.12))
	draw_rect(Rect2(at + Vector2(7, 11), Vector2(4, 8)), light.darkened(0.26))


func _label(height: int, at: Vector2) -> Label:
	var item := Label.new()
	item.position = at
	PixelUi.style(item, height)
	item.add_theme_color_override("font_color", Color("#ebdabc"))
	add_child(item)
	return item


func _button(title: String, at: Vector2, width: float, action: Callable) -> Button:
	var item := Button.new()
	item.text = title
	item.position = at
	item.custom_minimum_size = Vector2(width, 22)
	PixelUi.style(item, 8)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#34463e")
	box.border_color = Color("#8ea392")
	box.set_border_width_all(1)
	item.add_theme_stylebox_override("normal", box)
	item.pressed.connect(action)
	add_child(item)
	return item
