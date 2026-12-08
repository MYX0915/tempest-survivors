extends Control

const Soundscape = preload("res://game/soundscape.gd")
const EndingView = preload("res://game/ending_view.gd")
const Daily = preload("res://game/daily_challenge.gd")
const DailyPreview = preload("res://game/daily_preview.gd")
const AchievementMenu = preload("res://game/achievement_menu.gd")
const MetaMenu = preload("res://game/meta_menu.gd")
const Characters = preload("res://game/characters.gd")
const CharacterSelect = preload("res://game/character_select.gd")
const Expedition = preload("res://game/expedition.gd")
const Biomes = preload("res://game/biomes.gd")
const PixelUi = preload("res://game/pixel_ui.gd")
const Profile = preload("res://game/profile.gd")
const LOBBY_HINT := "按 1–4、点击或按手柄 A；解锁后再选一次进入"
const RECOVERY_HINT := "已从备用存档恢复 · 下次保存时重建主存档"

const Painted = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const ArtPreview = preload("res://game/art_preview.gd")
const Chronicle := preload("res://game/chronicle/palette.gd")
const ChronicleEmblem := preload("res://game/chronicle/emblem.gd")
const LEDGER := preload("res://game/chronicle/ledger.gdshader")

var profile_path := Profile.DEFAULT_PATH
var _abyss := false
var _mode: Button
var _home := Control.new()
var _return_focus: Control
var _character := Characters.MAUD
var _holy_armor := false
var _skin: StringName = &""
var _rush := false
var _character_label: Button
var _character_select: CharacterSelect
var _meta_menu: MetaMenu
var _growth_button: Button
var _achievements: AchievementMenu
var _achievement_button: Button
var _daily: DailyPreview
var _daily_button: Button
var _daily_day := ""
var _sound := Soundscape.new()
var _ending: EndingView
var _ending_button: Button
var _audio_control: Button
var _title_seconds := 0.0
var _title_recorded := false
var _profile := Profile.new()
var _buttons: Array[Button] = []
var _wallet: Label
var _backup_warning: Label
var _hint: Label
var _changing_scene := false
var _painted := false
var _chronicle := false


func _ready() -> void:
	get_window().min_size = Vector2i(480, 270)
	var route := Expedition.take_menu()
	profile_path = route.get("profile_path", profile_path)
	var preview := ArtPreview.requested()
	_chronicle = not preview and not "--classic-art" in OS.get_cmdline_user_args()
	_painted = preview or _chronicle
	if ArtPreview.lab_requested():
		profile_path = ArtPreview.LAB_PROFILE_PATH
	elif profile_path == Profile.DEFAULT_PATH and preview:
		profile_path = ArtPreview.PROFILE_PATH
	_abyss = route.get("abyss", _abyss)
	_rush = route.get("rush", false)
	_profile.load_from(profile_path)
	if ArtPreview.lab_requested():
		_profile.unlocked_maps.assign(Biomes.ORDER)
		_profile.unlocked_characters.assign(Characters.ORDER)
	add_child(_sound)
	_sound.start_map(Biomes.WOODS)
	var returning: StringName = route.get("character", Characters.MAUD)
	if returning in _profile.unlocked_characters:
		_character = returning
	var skin: StringName = route.get("skin", &"")
	if skin == &"" and route.get("holy_armor", false):
		skin = &"holy_armor"
	_skin = skin if _profile.valid_skin(_character, skin) else &""
	_holy_armor = _skin == &"holy_armor"
	add_child(_home)
	_home.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#202727")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _chronicle:
		var ledger := ShaderMaterial.new()
		ledger.shader = LEDGER
		backdrop.material = ledger
	_home.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label("天灾幸存者", Vector2(28, 16 if _chronicle else 20), 16, Chronicle.PAPER if _chronicle else Color("#f2d4a3"))
	var mode_title := "封印地图志" if _chronicle else ("2.5D 美术预览" if _painted else "选择封印地")
	_label("动作测试场" if ArtPreview.lab_requested() else mode_title, Vector2(28, 43), 8 if _chronicle else 12, Chronicle.BRASS if _chronicle else Color("#c8d4b8"))
	_backup_warning = _label("主存档可用 · 备用存档未更新", Vector2(28, 2), 8, Color("#ffc58a"))
	_backup_warning.hide()
	_achievement_button = _menu_button("A 成就", Vector2(146, 36), _open_achievements)
	_daily_button = _menu_button("D 每日挑战", Vector2(219, 36), _open_daily)
	_wallet = _label("", Vector2(310, 18), 8, Color("#edcf90"))
	_growth_button = Button.new()
	_growth_button.position = Vector2(309, 34)
	_growth_button.custom_minimum_size = Vector2(139, 22)
	_growth_button.text = "P  永久成长与图鉴"
	PixelUi.style(_growth_button, 8)
	_growth_button.add_theme_stylebox_override("normal", _style(Color("#333d35"), Color("#66705b")))
	_growth_button.pressed.connect(_open_meta)
	_home.add_child(_growth_button)
	var grid := GridContainer.new()
	grid.position = Vector2(28, 67)
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_home.add_child(grid)
	for index in range(Biomes.ORDER.size()):
		var id := Biomes.ORDER[index]
		var card := Button.new()
		card.custom_minimum_size = Vector2(208, 68)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		PixelUi.style(card, 8)
		card.add_theme_font_size_override("font_size", 12)
		card.add_theme_color_override("font_color", Color("#fff0d3"))
		card.add_theme_stylebox_override("normal", _style(Color(Biomes.DATA[id]["ground"]).darkened(0.35), Color("#626e62")))
		card.add_theme_stylebox_override("hover", _style(Color(Biomes.DATA[id]["ground"]).darkened(0.12), Color("#cfb889")))
		card.add_theme_stylebox_override("pressed", _style(Color(Biomes.DATA[id]["ground"]), Color("#e6c287")))
		if _chronicle:
			_style_chronicle_card(card, index, id)
		elif _painted:
			_style_map_card(card, id)
		card.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, Color("#d8c088")))
		card.pressed.connect(_select.bind(index))
		grid.add_child(card)
		_buttons.append(card)
	_mode = _menu_button("", Vector2(28, 241), _cycle_mode)
	_mode.custom_minimum_size.x = 210
	_hint = _label(LOBBY_HINT, Vector2(28, 222), 8, Color("#c8c3ae"))
	if _profile.recovered_from_backup:
		_hint.text = RECOVERY_HINT
	elif _profile.load_error != OK:
		_show_save_error()
	_character_label = Button.new()
	_character_label.position = Vector2(308, 239)
	_character_label.custom_minimum_size = Vector2(140, 22)
	PixelUi.style(_character_label, 8)
	_character_label.add_theme_stylebox_override("normal", _style(Color("#333d35"), Color("#66705b")))
	_character_label.pressed.connect(_open_character_select)
	_home.add_child(_character_label)
	_ending_button = _menu_button("T 真结局", Vector2(309, 214), _replay_ending)
	_ending_button.visible = _profile.true_ending
	_audio_control = _menu_button("", Vector2(382, 214), _change_sound)
	_label_sound()
	_character_select = CharacterSelect.new()
	_character_select.painted = _painted
	add_child(_character_select)
	_character_select.chosen.connect(_choose_character)
	_character_select.closed.connect(_close_character_select)
	_meta_menu = MetaMenu.new()
	add_child(_meta_menu)
	_meta_menu.closed.connect(_close_meta)
	_meta_menu.purchased.connect(_refresh)
	_achievements = AchievementMenu.new()
	add_child(_achievements)
	_achievements.closed.connect(_close_achievements)
	_achievements.claimed.connect(_refresh)
	_daily = DailyPreview.new()
	add_child(_daily)
	_daily.confirmed.connect(_start_daily)
	_ending = EndingView.new()
	add_child(_ending)
	if _chronicle:
		for overlay in [_character_select, _meta_menu, _achievements, _daily, _ending]:
			Chronicle.bind_overlay(overlay)
	_ending.closed.connect(func() -> void: _sound.start_map(Biomes.WOODS))
	for panel in [_character_select, _meta_menu, _achievements, _daily, _ending]:
		panel.visibility_changed.connect(_sync_lobby_focus)
	_refresh()
	_buttons[0].grab_focus()


func _overlay_visible() -> bool:
	return _character_select.visible or _meta_menu.visible or _achievements.visible or _daily.visible or _ending.visible


func _sync_lobby_focus() -> void:
	if _overlay_visible():
		_home.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	elif _home.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
		_home.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
			_return_focus.grab_focus()
		else:
			_buttons[0].grab_focus()
		_return_focus = null


func _begin_modal(opener: Control) -> bool:
	if _changing_scene or _overlay_visible():
		return false
	_return_focus = opener
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton) or not event.is_action_pressed(&"ui_cancel"):
		return
	if _character_select.visible:
		_close_character_select()
	elif _meta_menu.visible:
		_close_meta()
	elif _achievements.visible:
		_close_achievements()
	elif _daily.visible:
		_daily.hide()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _changing_scene or _title_recorded:
		return
	if _overlay_visible():
		_title_seconds = 0.0
		return
	_title_seconds += delta
	if _title_seconds >= 300.0:
		_title_recorded = _profile.record_wastes_kills(0, {}, {"max.title": _title_seconds}) == OK
		_title_seconds = 0.0
		if _title_recorded:
			_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if _daily.visible:
		if event.is_action_pressed(&"ui_cancel"):
			_daily.hide()
		get_viewport().set_input_as_handled()
		return
	if _ending.visible:
		return
	if _character_select.visible:
		if _character_select.handle_key(event.physical_keycode):
			get_viewport().set_input_as_handled()
		return
	if _meta_menu.visible:
		if _meta_menu.handle_key(event.physical_keycode):
			get_viewport().set_input_as_handled()
		return
	if _achievements.visible:
		if _achievements.handle_key(event.physical_keycode):
			get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_V:
		_change_sound()
	elif event.physical_keycode == KEY_T:
		_replay_ending()
	elif event.physical_keycode == KEY_A:
		_open_achievements()
	elif event.physical_keycode == KEY_D:
		_open_daily()
	elif event.physical_keycode == KEY_P:
		_open_meta()
	elif event.physical_keycode == KEY_C:
		_open_character_select()
	elif event.physical_keycode == KEY_M:
		_cycle_mode()
	elif event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
		# A successful selection removes this lobby from the viewport immediately.
		get_viewport().set_input_as_handled()
		_select(event.physical_keycode - KEY_1)
		return
	else:
		return
	get_viewport().set_input_as_handled()


func _select(index: int) -> void:
	if _changing_scene or _overlay_visible():
		return
	if _profile.load_error != OK:
		_show_save_error()
		return
	var id := Biomes.ORDER[index]
	if id not in _profile.unlocked_maps:
		var result := _profile.unlock_map(id)
		if result == OK:
			_hint.text = "已解锁%s，选择地图开始战斗。" % Biomes.DATA[id]["name"]
			_refresh()
		elif result == ERR_UNAVAILABLE:
			_hint.text = "粉尘不足：解锁%s需要 %d。" % [Biomes.DATA[id]["name"], Biomes.DATA[id]["price"]]
		else:
			_hint.text = "未能写入存档，地图仍未解锁。"
		return
	_changing_scene = Expedition.start(get_tree(), id, _abyss, profile_path, _character, _holy_armor, "", _skin, _rush, _chronicle) == OK
	if not _changing_scene:
		_hint.text = "地图场景载入失败，请重试。"


func _menu_button(text: String, at: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.position = at
	button.custom_minimum_size = Vector2(69, 22)
	button.text = text
	PixelUi.style(button, 8)
	button.add_theme_stylebox_override("normal", _style(Color("#333d35"), Color("#66705b")))
	button.pressed.connect(action)
	_home.add_child(button)
	return button


func _cycle_mode() -> void:
	if _changing_scene or _overlay_visible():
		return
	if _abyss:
		_abyss = false
		_rush = true
	elif _rush:
		_rush = false
	else:
		_abyss = true
	_refresh()


func _replay_ending() -> void:
	if not _profile.true_ending or not _begin_modal(_ending_button):
		return
	var portrait: Texture2D = Characters.SKINS[_skin][2] if _skin != &"" else Characters.DATA[_character]["art"]
	var art := ArtStyle.hero(_character) if _painted else null
	_ending.present(art if art != null else portrait, art != null)
	_sound.ending()


func _change_sound() -> void:
	Soundscape.cycle_level()
	_label_sound()


func _label_sound() -> void:
	_audio_control.text = "V %s" % Soundscape.LEVELS[Soundscape.level()]


func _open_achievements() -> void:
	if _begin_modal(_achievement_button):
		_achievements.display(_profile)


func _close_achievements() -> void:
	_achievements.hide()


func _open_daily() -> void:
	if _changing_scene or _overlay_visible():
		return
	if _profile.load_error != OK:
		_show_save_error()
		return
	if _begin_modal(_daily_button):
		_show_daily(Daily.today())


func _show_daily(day: String, refreshed := false) -> void:
	_daily_day = day
	var id := Daily.map_for(_daily_day)
	var record: Dictionary = _profile.daily_results.get(_daily_day, {})
	var best := "今日暂无纪录"
	if not record.is_empty():
		var duration := Daily.format_time(int(record["seconds"]), int(record.get("elapsed_cs", -1)))
		best = "最佳：%s  %s  ·  击败 %d" % ["通关" if record["won"] else "存活", duration, record["kills"]]
	var details := "%s (UTC)  /  种子 %d\n地图：%s\n固定茉德，不携带局外强化\n%s" % [_daily_day, Daily.seed_for(_daily_day), Biomes.DATA[id]["name"], best]
	if refreshed:
		details = "UTC 日期已更新，请再次确认。\n" + details
	_daily.display(details)


func _start_daily() -> void:
	if _changing_scene or not _daily.visible or _daily_day.is_empty():
		return
	if _profile.load_error != OK:
		_daily.hide()
		_show_save_error()
		return
	var today := Daily.today()
	if _daily_day != today:
		_show_daily(today, true)
		return
	_changing_scene = Expedition.start(get_tree(), Daily.map_for(_daily_day), false, profile_path, Characters.MAUD, false, _daily_day, &"", false, _chronicle) == OK
	if not _changing_scene:
		_daily.hide()
		_hint.text = "每日挑战载入失败"


func _show_save_error() -> void:
	_hint.text = "存档与备份均不可读 · 请先检查存档目录"


func _open_meta() -> void:
	if _begin_modal(_growth_button):
		_meta_menu.display(_profile)


func _close_meta() -> void:
	_meta_menu.hide()


func _open_character_select() -> void:
	if _begin_modal(_character_label):
		_character_select.display(_profile, _character, _skin)


func _close_character_select() -> void:
	_character_select.hide()


func _choose_character(id: StringName, skin: StringName) -> void:
	_character = id
	_skin = skin
	_holy_armor = skin == &"holy_armor"
	_refresh()


func _refresh() -> void:
	_character_label.text = "C  角色：%s" % Characters.DATA[_character]["name"]
	_mode.text = "M 切换难度：%s" % ("深渊 · 击败最终首领并活到 30:00" if _abyss else ("极速试炼 · 15:00 前通关" if _rush else "标准 · 击败最终首领"))
	_wallet.text = "星辰粉尘 %d" % _profile.stardust
	if _hint.text == RECOVERY_HINT and not _profile.recovered_from_backup:
		_hint.text = LOBBY_HINT
	_backup_warning.visible = _profile.backup_needs_refresh and _profile.load_error == OK and not _profile.recovered_from_backup
	for i in range(_buttons.size()):
		var id := Biomes.ORDER[i]
		var record: Dictionary = Biomes.DATA[id]
		var access := "出发" if id in _profile.unlocked_maps else "解锁  %d 粉尘" % record["price"]
		_buttons[i].text = "%d  %s\n%s\n%s" % [i + 1, record["name"], record["detail"], access]


func _label(text: String, at: Vector2, size: int, color: Color) -> Label:
	var item := Label.new()
	item.position = at
	item.text = text
	PixelUi.style(item, size)
	item.add_theme_color_override("font_color", color)
	_home.add_child(item)
	return item


func _style_chronicle_card(card: Button, index: int, id: StringName) -> void:
	var colors: Array = Chronicle.MAPS[id]
	card.add_theme_color_override(&"font_color", Chronicle.PAPER)
	card.add_theme_stylebox_override(&"normal", Chronicle.panel(colors[0], colors[1], 10))
	card.add_theme_stylebox_override(&"hover", Chronicle.panel(colors[0].lightened(0.06), colors[3], 10))
	card.add_theme_stylebox_override(&"pressed", Chronicle.panel(colors[1].darkened(0.36), colors[3], 10))
	var mark := ChronicleEmblem.new()
	mark.region = index
	mark.ink = colors[3]
	mark.position = Vector2(133, 4)
	mark.size = Vector2(64, 60)
	mark.modulate.a = 0.52
	card.add_child(mark)


func _style_map_card(card: Button, id: StringName) -> void:
	var art := Painted.map_panel(id)
	if art == null:
		art = ArtStyle.floor_for(id)
	if art == null:
		return
	card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for state in [&"normal", &"hover", &"pressed"]:
		var panel := StyleBoxTexture.new()
		panel.texture = art
		panel.modulate_color = Color("#646c6c") if state == &"normal" else Color("#8a9890")
		panel.content_margin_left = 10.0
		panel.content_margin_right = 8.0
		card.add_theme_stylebox_override(state, panel)


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	if _chronicle:
		return Chronicle.panel(Color(fill.lerp(Chronicle.INK, 0.68), fill.a), border.lerp(Chronicle.FRAME, 0.46) if fill.a > 0.0 else border, 10.0)
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.content_margin_left = 10
	return box
