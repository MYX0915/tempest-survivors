extends Control

signal confirmed

const PixelUi = preload("res://game/pixel_ui.gd")

var _body: Label
var _confirm: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.06, 0.09, 0.08, 0.73)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 304
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#2a322e")
	style.border_color = Color("#7e806a")
	style.set_border_width_all(1)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	panel.add_child(content)
	var title := Label.new()
	title.name = "DailyTitle"
	title.text = "每日挑战"
	title.add_theme_color_override("font_color", Color("#f2d4a3"))
	PixelUi.style(title, 16)
	content.add_child(title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_color_override("font_color", Color("#f2e7d2"))
	PixelUi.style(_body, 8)
	content.add_child(_body)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	var back := _button("返回")
	back.pressed.connect(hide)
	actions.add_child(back)
	_confirm = _button("开始挑战")
	_confirm.pressed.connect(func() -> void: confirmed.emit())
	actions.add_child(_confirm)
	_confirm.focus_neighbor_left = _confirm.get_path_to(back)
	back.focus_neighbor_right = back.get_path_to(_confirm)
	hide()


func display(details: String) -> void:
	_body.text = details
	show()
	_confirm.grab_focus()


func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(80, 24)
	PixelUi.style(button, 8)
	return button
