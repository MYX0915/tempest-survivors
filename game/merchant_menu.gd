extends Control

signal requested(id: StringName)
signal closed

const PixelUi = preload("res://game/pixel_ui.gd")
const Economy = preload("res://game/run_economy.gd")

var _buttons: Array[Button] = []
var _wallet: Label
var _status: Label
var _close_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.10, 0.12, 0.93)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label("流浪商人", Vector2(24, 15), 16, Color("#f4d19a"))
	_wallet = _label("", Vector2(302, 19), 8, Color("#edc17d"))
	var grid := GridContainer.new()
	grid.position = Vector2(24, 48)
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for id in Economy.ORDER:
		var card := _button(Vector2(212, 52))
		card.pressed.connect(func() -> void: requested.emit(id))
		_buttons.append(card)
		grid.add_child(card)
	_status = _label("", Vector2(24, 226), 8, Color("#eadcc1"))
	_close_button = _button(Vector2(120, 24))
	_close_button.position = Vector2(336, 226)
	_close_button.text = "E / Esc / B  离开"
	_close_button.pressed.connect(func() -> void: closed.emit())
	add_child(_close_button)
	hide()


func open_for(arena: Node) -> void:
	refresh(arena, "选择商品，或按 1–6 购买")
	show()
	_focus_available()


func _focus_available() -> void:
	for button in _buttons:
		if not button.disabled:
			button.grab_focus()
			return
	_close_button.grab_focus()


func refresh(arena: Node, message: String) -> void:
	_wallet.text = "持有金币  %d" % arena._coins
	_status.text = message
	var focused := get_viewport().gui_get_focus_owner()
	for i in range(Economy.ORDER.size()):
		var id := Economy.ORDER[i]
		var entry: Array = Economy.GOODS[id]
		var blocked: String = arena._economy.refusal(arena, id)
		var card := _buttons[i]
		card.disabled = not blocked.is_empty()
		card.focus_mode = Control.FOCUS_NONE if card.disabled else Control.FOCUS_ALL
		card.text = "%d  %s  ·  %d 金币\n%s%s" % [
			i + 1, entry[0], entry[1], entry[2], "" if blocked.is_empty() else "\n" + blocked,
		]
	if visible and (focused == null or (focused in _buttons and focused.disabled)):
		_focus_available()


func _label(value: String, at: Vector2, height: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.add_theme_color_override("font_color", tint)
	PixelUi.style(label, height)
	add_child(label)
	return label


func _button(minimum: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = minimum
	PixelUi.style(button, 8)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#34372f") if state == "normal" else Color("#414435")
		if state == "disabled":
			style.bg_color = Color("#2a2c2c")
		elif state == "focus":
			style.bg_color = Color.TRANSPARENT
		style.border_color = Color("#d8b477") if state == "hover" or state == "focus" else Color("#656754")
		style.set_border_width_all(1)
		button.add_theme_stylebox_override(state, style)
	return button
