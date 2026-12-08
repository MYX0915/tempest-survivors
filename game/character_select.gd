extends Control

signal chosen(id: StringName, skin: StringName)
signal closed

const Characters = preload("res://game/characters.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const Build = preload("res://game/run_build.gd")
const PixelUi = preload("res://game/pixel_ui.gd")

var _buttons: Array[Button] = []
var _details: Label
var _portrait: TextureRect
var _confirm: Button
var _appearance: Button
var painted := false
var _skin: StringName = &""
var _selected_skin: StringName = &""
var _profile: RefCounted
var _preview: StringName
var _choice: StringName


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#202728")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label("选择角色", Vector2(22, 15), 16)
	var roster := VBoxContainer.new()
	roster.position = Vector2(22, 45)
	roster.add_theme_constant_override("separation", 3)
	add_child(roster)
	for i in range(Characters.ORDER.size()):
		var id := Characters.ORDER[i]
		var button := _button(Vector2(158, 24))
		button.pressed.connect(_inspect.bind(id))
		roster.add_child(button)
		_buttons.append(button)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(200, 48)
	_portrait.size = Vector2(64, 72)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_portrait)
	_details = _label("", Vector2(192, 121), 8)
	_details.add_theme_font_size_override("font_size", 12)
	_details.add_theme_constant_override("line_spacing", 0)
	_appearance = _button(Vector2(146, 22))
	_appearance.position = Vector2(306, 75)
	_appearance.pressed.connect(_toggle_armor)
	add_child(_appearance)
	_confirm = _button(Vector2(122, 24))
	_confirm.position = Vector2(200, 234)
	_confirm.pressed.connect(_choose)
	add_child(_confirm)
	var back := _button(Vector2(115, 24))
	back.position = Vector2(338, 234)
	back.text = "C / B 返回选图"
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)
	hide()


func display(profile: RefCounted, selected: StringName, skin: StringName) -> void:
	_profile = profile
	_choice = selected
	_selected_skin = skin
	_inspect(selected)
	show()
	_buttons[Characters.ORDER.find(selected)].grab_focus()


func handle_key(keycode: int) -> bool:
	if keycode == KEY_ESCAPE or keycode == KEY_C:
		closed.emit()
		return true
	if keycode >= KEY_1 and keycode <= KEY_7:
		var index := keycode - KEY_1
		_inspect(Characters.ORDER[index])
		_buttons[index].grab_focus()
		return true
	return false


func _inspect(id: StringName) -> void:
	_preview = id
	_skin = _selected_skin if id == _choice else &""
	_refresh()



func _refresh() -> void:
	for i in range(_buttons.size()):
		var id := Characters.ORDER[i]
		var suffix := "已选" if id == _choice else ("已解锁" if id in _profile.unlocked_characters else "锁定")
		_buttons[i].text = "%d  %s  ·  %s" % [i + 1, Characters.DATA[id]["name"], suffix]
	var record: Dictionary = Characters.DATA[_preview]
	_appearance.visible = _skins().size() > 1
	_appearance.text = "外观：%s" % (Characters.SKINS[_skin][1] if _skin != &"" else "默认")
	var art := ArtStyle.hero(_preview) if painted else null
	_portrait.texture = art if art != null else (Characters.SKINS[_skin][2] if _skin != &"" else record["art"])
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if art != null else CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.modulate = ArtStyle.SKIN_TINT.get(_skin, Color.WHITE) if art != null else Color.WHITE
	var state := _unlock_text(record["unlock"])
	_details.text = "%s · %s\n初始武器：%s\n生命 %d   移速 %d%%   攻击 %d%%   护甲 %d\n拾取 %d   幸运 %d%%   回血 %.1f%%/秒   冷却缩减 %d%%\n%s\n%s" % [
		record["title"], record["name"], Build.new().title(record["weapon"]),
		record["hp"], roundi(record["speed"] * 100), roundi(record["attack"] * 100), record["armor"],
		record["pickup"], roundi(record["luck"] * 100), record["regen"] * 100, roundi(record["cdr"] * 100),
		record["trait"], state,
	]
	_confirm.disabled = _preview not in _profile.unlocked_characters or _preview == _choice
	_confirm.text = "已选用" if _preview == _choice else "选用该角色"


func _unlock_text(requirement: String) -> String:
	if _preview in _profile.unlocked_characters:
		return "已解锁"
	match _preview:
		Characters.NYSSA: return "累计粉尘  %d / 5000" % _profile.lifetime_stardust
		Characters.KANE: return "焦热荒原击败数  %d / 5000" % _profile.wastes_kills
		Characters.GARETH: return "累计复活  %d / 5" % _profile.revivals
		_: return requirement


func _choose() -> void:
	if _preview in _profile.unlocked_characters:
		_choice = _preview
		_selected_skin = _skin
		chosen.emit(_choice, _skin)
		_refresh()


func _skins() -> Array[StringName]:
	var result: Array[StringName] = [&""]
	for id: StringName in _profile.unlocked_skins:
		if _profile.valid_skin(_preview, id):
			result.append(id)
	return result


func _toggle_armor() -> void:
	var choices := _skins()
	_skin = choices[(choices.find(_skin) + 1) % choices.size()]
	if _choice == _preview:
		_selected_skin = _skin
		chosen.emit(_choice, _skin)
	_refresh()


func _label(value: String, at: Vector2, height: int) -> Label:
	var item := Label.new()
	item.position = at
	item.text = value
	PixelUi.style(item, height)
	item.add_theme_color_override("font_color", Color("#f1dfb9"))
	item.add_theme_constant_override("line_spacing", 3)
	add_child(item)
	return item


func _button(minimum: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = minimum
	PixelUi.style(button, 8)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#303731") if state == "normal" else Color("#4c5140")
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
		elif state == "disabled":
			style.bg_color = Color("#292e2d")
		style.border_color = Color("#d3af77") if state == "focus" or state == "hover" else Color("#68725c")
		style.set_border_width_all(1)
		button.add_theme_stylebox_override(state, style)
	return button
