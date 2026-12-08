extends Control

signal selected(index: int)

const PixelUi = preload("res://game/pixel_ui.gd")
const RunBuild = preload("res://game/run_build.gd")
const PANEL_AT := Vector2(30, 62)
const POPUP_SECONDS := 0.16

var _buttons: Array[Button] = []
var _heading: Label
var _panel := VBoxContainer.new()
var _popup: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.09, 0.10, 0.89)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_panel.custom_minimum_size = Vector2(420, 142)
	_panel.position = PANEL_AT
	_panel.add_theme_constant_override("separation", 12)
	add_child(_panel)
	_heading = Label.new()
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PixelUi.style(_heading, 16)
	_heading.add_theme_color_override("font_color", Color("#efcf91"))
	_panel.add_child(_heading)
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 7)
	_panel.add_child(cards)
	for i in range(3):
		var card := _make_card(i)
		_buttons.append(card)
		cards.add_child(card)
	var hint := Label.new()
	hint.text = "按 1、2、3 或点击   /   手柄方向键选择，A 确认"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PixelUi.style(hint, 8)
	_panel.add_child(hint)
	visibility_changed.connect(_stop_hidden_popup)
	hide()


func display(build: RunBuild, healing := -1) -> void:
	_heading.text = "选择升级  ·  Lv.%d" % build.level
	var rank_floor := build.pending_weapon_floor()
	if rank_floor > 0:
		_heading.text += "  ·  选卡后已有武器至少 Lv.%d" % rank_floor
	for i in range(_buttons.size()):
		_buttons[i].visible = i < build.choices.size()
		if _buttons[i].visible:
			var id := build.choices[i]
			var number := "%d · 推荐强化" % (i + 1) if build.focused_choice == id else str(i + 1)
			_buttons[i].text = "%s\n\n%s" % [number, build.choice_text(id, healing)]
	var count := build.choices.size()
	for i in range(count):
		_buttons[i].focus_neighbor_left = _buttons[(i + count - 1) % count].get_path()
		_buttons[i].focus_neighbor_right = _buttons[(i + 1) % count].get_path()
	show()
	_buttons[0].grab_focus()
	if _popup != null:
		_popup.kill()
	_set_popup_offset(9.0)
	_popup = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_popup.tween_method(_set_popup_offset, 9.0, 0.0, POPUP_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_popup_offset(pixels: float) -> void:
	_panel.position = PANEL_AT + Vector2(0.0, roundf(pixels))


func _stop_hidden_popup() -> void:
	if not visible and _popup != null:
		_popup.kill()
		_popup = null


func _make_card(index: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(132, 92)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PixelUi.style(button, 8)
	button.add_theme_color_override("font_color", Color("#f3dfba"))
	button.add_theme_stylebox_override("normal", _card_style(Color("#232923"), Color("#626343")))
	button.add_theme_stylebox_override("hover", _card_style(Color("#363b2b"), Color("#d9b36b")))
	button.add_theme_stylebox_override("pressed", _card_style(Color("#47432e"), Color("#f5cf82")))
	var focus := _card_style(Color.TRANSPARENT, Color("#dba960"))
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(func() -> void: selected.emit(index))
	return button


func _card_style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	return style
