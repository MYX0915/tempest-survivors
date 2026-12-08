extends Control

signal closed
signal purchased

const Meta = preload("res://game/meta_progression.gd")
const Achievements = preload("res://game/achievements.gd")
const PixelUi = preload("res://game/pixel_ui.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")
const TAB_NAMES := ["基础属性", "天灾精通", "拾取与经济", "天灾图鉴", "首领图鉴"]
const BOSS_ENTRIES := {
	&"gargoyle_lord": ["枯萎林地 · 8:00", "横移躲过冲撞，引它撞墙后反击。"],
	&"scorch_demon": ["焦热荒原 · 8:00", "避开熔岩，击破三个小火魔；它们倒下时会爆炸。"],
	&"snow_maiden": ["北境冰原 · 8:00", "横移躲冰锥；假身一击即碎，真身蓄力时不换位。"],
	&"earth_colossus": ["王之废墟 · 8:00", "离开脚下的冲击圈，等核心外露后集中攻击。"],
	&"storm_dragon": ["全图 · 15:00", "避开落雷圈；吐息锁定后横向离开光束。"],
	&"plague_witch": ["隐藏遭遇 · 18:00 起", "在酸雨中击败 100 名邪教徒可触发；交战时绕开毒区。"],
	&"wild_wrath": ["全图 · 20:00（极速 10:00）", "依序击破高亮分身；狂暴时躲重击，天灾可反伤。"],
}

var _profile: Profile
var _wallet: Label
var _status: Label
var _tabs: Array[Button] = []
var _rows: Array[Button] = []
var _page := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#21282a")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label("永久成长", Vector2(24, 12), 16, Color("#efce98"))
	_wallet = _label("", Vector2(329, 19), 8, Color("#efce98"))
	for i in range(TAB_NAMES.size()):
		var tab := _button(Vector2(82, 23))
		tab.position = Vector2(24 + i * 87, 43)
		tab.text = TAB_NAMES[i]
		tab.pressed.connect(_switch.bind(i))
		_tabs.append(tab)
		add_child(tab)
	for i in range(Meta.CODEX.size()):
		var row := _button(Vector2(432, 17))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.position = Vector2(24, 73 + i * 19)
		row.pressed.connect(_buy.bind(i))
		_rows.append(row)
		add_child(row)
	_status = _label("", Vector2(24, 233), 8, Color("#dcc7a7"))
	var back := _button(Vector2(117, 22))
	back.position = Vector2(339, 230)
	back.text = "Esc / B 返回选图"
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)
	hide()


func display(profile: Profile) -> void:
	_profile = profile
	_switch(_page)
	show()
	_tabs[_page].grab_focus()


func handle_key(keycode: int) -> bool:
	match keycode:
		KEY_ESCAPE, KEY_P: closed.emit()
		KEY_Q: _switch(posmod(_page - 1, TAB_NAMES.size()))
		KEY_E: _switch(posmod(_page + 1, TAB_NAMES.size()))
		_:
			if keycode < KEY_1 or keycode > KEY_8:
				return false
			_buy(keycode - KEY_1)
	return true


func _switch(page: int) -> void:
	_page = page
	var message := "每次提升一级 · 下一局生效"
	if page == Meta.GROUPS.size():
		message = "各天灾累计 100 次最后一击 · 下一局生效"
	_refresh(message)
	if visible:
		_tabs[_page].grab_focus()


func _refresh(message: String) -> void:
	_wallet.text = "星辰粉尘  %d" % _profile.stardust
	_status.text = message
	for i in range(_tabs.size()):
		_tabs[i].modulate = Color("#ffeece") if i == _page else Color("#aebbb8")
	if _page == Meta.GROUPS.size():
		_refresh_codex()
		return
	if _page > Meta.GROUPS.size():
		_refresh_boss_codex()
		return
	var ids: Array = Meta.GROUPS[_page]
	var focused := get_viewport().gui_get_focus_owner()
	for i in range(_rows.size()):
		var row := _rows[i]
		row.visible = i < ids.size()
		if not row.visible:
			continue
		var id: StringName = ids[i]
		var entry: Array = Meta.TRACKS[id]
		var rank := int(_profile.upgrades.get(id, 0))
		var price := Meta.cost(id, rank)
		var status := "已满级" if price == 0 else "%d 粉尘%s" % [price, "（不足）" if _profile.stardust < price else ""]
		row.disabled = price == 0 or _profile.stardust < price
		row.focus_mode = Control.FOCUS_NONE if row.disabled else Control.FOCUS_ALL
		row.add_theme_color_override("font_disabled_color", Color("#b5b3a4"))
		row.text = "%d  %s  %d/%d      %s      %s" % [i + 1, entry[0], rank, Meta.max_rank(id), entry[1], status]
	if focused in _rows and (not focused.visible or focused.focus_mode == Control.FOCUS_NONE):
		_tabs[_page].grab_focus()


func _refresh_codex() -> void:
	var kinds := Meta.CODEX.keys()
	for i in range(_rows.size()):
		var row := _rows[i]
		var kind: StringName = kinds[i]
		var count := int(_profile.hazard_kills.get(kind, 0))
		var state := "已精通" if count >= Meta.KILL_GOAL else "%d/%d" % [count, Meta.KILL_GOAL]
		row.visible = true
		row.disabled = true
		row.focus_mode = Control.FOCUS_NONE
		row.add_theme_color_override("font_disabled_color", Color("#e9d28c") if count >= Meta.KILL_GOAL else Color("#b5b3a4"))
		row.text = "%s  ·  %s     %s" % [Storm.NAMES[kind], state, Meta.CODEX[kind]]


func _refresh_boss_codex() -> void:
	var ids := Achievements.BOSS_NAMES.keys()
	var recorded := 0
	for i in range(_rows.size()):
		var row := _rows[i]
		row.visible = i < ids.size()
		if not row.visible:
			continue
		var id: StringName = ids[i]
		var defeated := _profile.achievement_progress("seen.boss." + String(id)) > 0
		var entry: Array = BOSS_ENTRIES[id]
		var title: String = Achievements.BOSS_NAMES[id] if defeated or id != &"plague_witch" else "未知首领"
		row.disabled = true
		row.focus_mode = Control.FOCUS_NONE
		row.add_theme_color_override("font_disabled_color", Color("#e9d28c") if defeated else Color("#b5b3a4"))
		row.text = "%s  ·  %s     %s" % [title, entry[0], entry[1] if defeated else "未记录"]
		recorded += int(defeated)
	_status.text = "已记录 %d/%d · 首次击败后解锁战斗笔记" % [recorded, ids.size()]


func _buy(index: int) -> void:
	if _page >= Meta.GROUPS.size() or index >= Meta.GROUPS[_page].size():
		return
	var id: StringName = Meta.GROUPS[_page][index]
	var result := _profile.buy_upgrade(id)
	match result:
		OK:
			_refresh("已强化%s · 下一局生效" % Meta.TRACKS[id][0])
			purchased.emit()
		ERR_UNAVAILABLE:
			_refresh("已有最高等级，或余额不足")
		_:
			_refresh("写入失败 · 未能购买")


func _label(value: String, at: Vector2, height: int, tint: Color) -> Label:
	var label := Label.new()
	label.position = at
	label.text = value
	label.add_theme_color_override("font_color", tint)
	PixelUi.style(label, height)
	add_child(label)
	return label


func _button(minimum: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = minimum
	PixelUi.style(button, 8)
	button.add_theme_color_override("font_disabled_color", Color("#b5b3a4"))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#353e36") if state == "hover" or state == "pressed" else Color("#2e3430")
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
		style.border_color = Color("#d4b57e") if state == "hover" or state == "focus" else Color("#68745e")
		style.content_margin_left = 8.0
		style.set_border_width_all(1)
		button.add_theme_stylebox_override(state, style)
	return button
