extends Control

signal closed
signal claimed

const Characters = preload("res://game/characters.gd")
const Catalog = preload("res://game/achievements.gd")
const PixelUi = preload("res://game/pixel_ui.gd")
const Profile = preload("res://game/profile.gd")

var _profile: Profile
var _pages := Catalog.pages()
var _page := 0
var _tabs: Array[Button] = []
var _scroll: ScrollContainer
var _list: VBoxContainer
var _heading: Label
var _notice: Label
var _claim: Button
var _back: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var tint := ColorRect.new()
	tint.color = Color("#21282a")
	add_child(tint)
	tint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label("成就记录", Vector2(24, 12), 16)
	_heading = _label("", Vector2(290, 18), 8)
	for i in range(Catalog.CATEGORIES.size()):
		var button := _button(Catalog.CATEGORIES[i], Vector2(24 + i * 73, 42), Vector2(67, 22))
		button.pressed.connect(_show_page.bind(i))
		_tabs.append(button)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(24, 71)
	_scroll.size = Vector2(432, 145)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)
	_notice = _label("", Vector2(24, 240), 8)
	_claim = _button("领取奖励", Vector2(258, 230), Vector2(93, 24))
	_claim.pressed.connect(_claim_rewards)
	_back = _button("Esc / B 返回", Vector2(360, 230), Vector2(96, 24))
	_back.pressed.connect(func() -> void: closed.emit())
	hide()


func display(profile: Profile) -> void:
	_profile = profile
	_show_page(_page)
	show()
	_tabs[_page].grab_focus()


func handle_key(key: int) -> bool:
	match key:
		KEY_A, KEY_ESCAPE: closed.emit()
		KEY_Q: _show_page(posmod(_page - 1, _pages.size()))
		KEY_E: _show_page(posmod(_page + 1, _pages.size()))
		_: return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventJoypadButton) or not event.pressed:
		return
	if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
		_scroll.scroll_vertical -= 120
	elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		_scroll.scroll_vertical += 120
	else:
		return
	get_viewport().set_input_as_handled()


func _show_page(index: int) -> void:
	_page = index
	_scroll.scroll_vertical = 0
	_refresh("选择分类；滚轮 / LB / RB 翻阅")


func _claim_rewards() -> void:
	var amount := _profile.claim_achievements()
	_refresh("已领取 %d 星辰粉尘" % amount if amount >= 0 else "领取失败，未扣除可领奖励")
	if amount > 0:
		claimed.emit()


func _refresh(message: String) -> void:
	for row in _list.get_children():
		_list.remove_child(row)
		row.queue_free()
	for i in range(_tabs.size()):
		_tabs[i].modulate = Color.WHITE if i == _page else Color("#aeb7af")
	var unlocked := 0
	var payable := 0
	for state in _profile.achievement_states.values():
		unlocked += int(state > 0)
		payable += int(state == 1)
	_heading.text = "已解锁  %d/%d   粉尘 %d" % [unlocked, Catalog.total(), _profile.stardust]
	var claim_focused := _claim.has_focus()
	_claim.disabled = payable == 0
	_claim.focus_mode = Control.FOCUS_NONE if _claim.disabled else Control.FOCUS_ALL
	if claim_focused and _claim.disabled:
		_back.grab_focus()
	_claim.text = "领取奖励 ×%d" % payable
	_notice.text = message
	for entry in _pages[_page]:
		_list.add_child(_row(entry))


func _row(entry: Array) -> Label:
	var row := Label.new()
	PixelUi.style(row, 8)
	row.custom_minimum_size = Vector2(380, 30)
	var state := int(_profile.achievement_states.get(String(entry[0]), 0))
	var count := mini(int(entry[5]), _profile.achievement_progress(entry[4]))
	if _page == 5 and state == 0:
		row.text = "？？？\n隐藏条件"
	else:
		var status := "%d/%d" % [count, entry[5]] if state == 0 else ("可领取" if state == 1 else "已领取")
		row.text = "%s   ·   %s   ·   %d 粉尘\n%s" % [entry[1], status, entry[3], entry[2]]
		for skin: Array in Characters.SKINS.values():
			if skin[3] == entry[0]:
				row.text += "  ·  外观：" + String(skin[1])
				break
	row.add_theme_color_override("font_color", Color("#edd799") if state == 1 else Color("#b5bfb5"))
	return row


func _label(text: String, at: Vector2, height: int) -> Label:
	var item := Label.new()
	item.text = text
	item.position = at
	PixelUi.style(item, height)
	add_child(item)
	return item


func _button(text: String, at: Vector2, size: Vector2) -> Button:
	var item := Button.new()
	item.text = text
	item.position = at
	item.custom_minimum_size = size
	PixelUi.style(item, 8)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color.TRANSPARENT if state == "focus" else Color("#323b31")
		style.border_color = Color("#dfc390") if state == "hover" or state == "focus" else Color("#65725e")
		style.set_border_width_all(1)
		item.add_theme_stylebox_override(state, style)
	add_child(item)
	return item
