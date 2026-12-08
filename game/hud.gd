extends CanvasLayer

const PixelUi = preload("res://game/pixel_ui.gd")
const RunBuild = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const AmbientWeather = preload("res://game/ambient_weather.gd")
const Biomes = preload("res://game/biomes.gd")
const Actor = preload("res://game/actor.gd")
const EnemyDirector = preload("res://game/enemy_director.gd")
const PixelFx = preload("res://game/fx.gd")
const IceCollapse = preload("res://game/hazards/ice_collapse.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const LightningArcs = preload("res://game/hazards/lightning_arcs.gd")
const CriticalNumbers = preload("res://game/critical_numbers.gd")
const PlayerSilhouette = preload("res://game/player_silhouette.gd")
const PixelCamera = preload("res://game/camera_snap.gd")
const StormForesight = preload("res://game/storm_foresight.gd")
const BOSS_LETTERBOX := preload("res://game/boss_letterbox.gdshader")
const THUNDER_OUTLOOK := preload("res://game/hazards/thunder_outlook.gdshader")
const PIXEL_RING := preload("res://assets/hud/danger-ring.png")
const FIELD_MASK := preload("res://game/hazards/visibility.gdshader")
const EVOLUTION_GLOW := preload("res://game/evolution_burst.gdshader")
const EVOLUTION_SECONDS := 0.44
const Painted = preload("res://game/painted_world.gd")
const Chronicle := preload("res://game/chronicle/palette.gd")
const CHRONICLE_SEAL := preload("res://assets/chronicle/seal.svg")
const PAINTED_WEATHER := preload("res://game/hazards/painted_precipitation.gdshader")
const SNOW_SHEET := preload("res://assets/fx/blizzard.png")
const ACID_SHEET := preload("res://assets/fx/acid-rain.png")
const AMBIENT_PRECIPITATION := preload("res://game/hazards/ambient_precipitation.gdshader")
const AMBIENT_TINTS := {AmbientWeather.DRIZZLE: Color("#aaccf6"), AmbientWeather.FLURRY: Color("#e4f0ff"), AmbientWeather.DUST: Color("#d4ad7e")}
const INK := Color("#202522")
const CREAM := Color("#f7e5c4")
const MUTED := Color("#d6cca9")
const METEOR_FLASH_SECONDS := 0.12
const METEOR_FLASH_INTERVAL := 0.55
const COMBO_FLASH_SECONDS := 0.14
const COMBO_FLASH_INTERVAL := 0.55
const WEATHER_TEXT_WIDTH := 200.0

enum ControlMethod { UNKNOWN, DESKTOP, GAMEPAD }

static var _last_control_method := ControlMethod.UNKNOWN

var status: Label
var health := ProgressBar.new()
var prompt: Label
var warning: Label
var equipment: Label
var _equipment_spells: Label
var _equipment_hero := ""
var _equipment_trait := ""
var guide: Label
var pause_text: Label
var evolution: Label
var _evolution_ends := 0.0
var _evolution_at := -INF
var _evolution_notice_at := -INF
var _evolution_notice_frame := -1
var _evolution_burst := ColorRect.new()
var _meteor_flash := ColorRect.new()
var _meteor_warning_shade := ColorRect.new()
var _thunder_outlook := ColorRect.new()
var _blizzard_outlook := ColorRect.new()
var _acid_outlook := ColorRect.new()
var _meteor_flash_at := -INF
var _combo_tint := ColorRect.new()
var _combo_flash_at := -INF
var _combo_flash_color := Color.WHITE
var painted_mode := false
var chronicle := false
var painted_woodland := false
var _painted_weather := false
var _rain := TextureRect.new()
var _ambient_precipitation := TextureRect.new()
var _ambient_label: Label
var _storm_charge_label: Label
var _storm_charge := ProgressBar.new()
var _rain_frames: Array[AtlasTexture] = []
var _drizzle_frames: Array[AtlasTexture] = []
var _rain_fps := 12.0
var _boss_intro_shade := ColorRect.new()
var _boss_banner: Label
var _boss_bar := ProgressBar.new()
var _painted_boss_cues: Label
var _boss_backdrop := ColorRect.new()
var _boss_title: Label
var _boss_hint: Label
var _secondary_boss_attack: Label
var _boss_compact: Label
var _result := PanelContainer.new()
var _result_title: Label
var _result_stats: Label
var _result_award: Label
var _result_controls: Label
var _stardust: Label
var _coins: Label
var _landmark_hint: Label
var _waiting_chest_panel: ColorRect
var _waiting_chest_text: Label
var _recovery_hint: Label
var _flood_hint: Label
var _tornado_escape_hint: Label
var _inventory: Label
var _sand_blind_hint: Label
var _control_hint: Label
var _witch_status: Label
var _full_rain_timer: Label
var _guide_confirm_until := -INF
var _guide_confirm := ""
var _merchant_hint: Label
var _map_label: Label
var _has_warmth_hearths := false
var _shadow_step: Label
var _left_status_panel: ColorRect
var _field_mask := ColorRect.new()
var _field_center := Vector2.ZERO
var _field_clear_radius := Vector2.ONE
var _elite_resistance := ColorRect.new()
var _elite_resistance_text: Label
var _elite_resistance_kind := &""
var _snow := TextureRect.new()
var _snow_frames: Array[AtlasTexture] = []
var _snow_fps := 12.0
var _warmth: Label
var _guide_outlook: Label
var _shelter_panel: ColorRect
var _shelter_detail: Label
var _foresight_hint: Label
var _pending_weather: Label
var _pending_weather_entries := PackedStringArray()
var _ice_warning := Sprite2D.new()
var _ice_fan := Node2D.new()
var _lord_charge := Node2D.new()
var _wrath_lanes := Node2D.new()
var _wrath_ring := Sprite2D.new()
var _lightning_warnings := Node2D.new()
var _ground_warnings := Node2D.new()
var _recovery_rings := Node2D.new()
var water_net_arcs := LightningArcs.new()
var ice_resonance_arcs := LightningArcs.new()
var final_reflection_arcs := LightningArcs.new()
var _enemy_charge_warnings := Node2D.new()
var _ground_active_rings := Node2D.new()
var _ground_active_edges := Node2D.new()
var _boss_sector := Line2D.new()
var _forecast_ground := Node2D.new()
var _forecast_rings := Node2D.new()
var _forecast_edges := Node2D.new()
var _ground_rings := Node2D.new()
var _ground_edges := Node2D.new()
var player_silhouette := PlayerSilhouette.new()
var critical_numbers := CriticalNumbers.new()


func _ready() -> void:
	var ambient_material := ShaderMaterial.new()
	ambient_material.shader = AMBIENT_PRECIPITATION
	_ambient_precipitation.material = ambient_material
	_ambient_precipitation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ambient_precipitation.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ambient_precipitation.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ambient_precipitation)
	_ambient_precipitation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ambient_precipitation.hide()
	_meteor_warning_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meteor_warning_shade.color = Color(0.92, 0.23, 0.13, 0.10)
	add_child(_meteor_warning_shade)
	_meteor_warning_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meteor_warning_shade.hide()
	var thunder_material := ShaderMaterial.new()
	thunder_material.shader = THUNDER_OUTLOOK
	_thunder_outlook.material = thunder_material
	_thunder_outlook.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_thunder_outlook)
	_thunder_outlook.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_thunder_outlook.hide()
	_blizzard_outlook.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blizzard_outlook)
	_blizzard_outlook.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blizzard_outlook.hide()
	_acid_outlook.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_acid_outlook)
	_acid_outlook.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_acid_outlook.hide()
	var burst_material := ShaderMaterial.new()
	burst_material.shader = EVOLUTION_GLOW
	_evolution_burst.material = burst_material
	_evolution_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_evolution_burst)
	_evolution_burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_evolution_burst.hide()
	_meteor_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_meteor_flash)
	_meteor_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meteor_flash.hide()
	_combo_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_combo_tint)
	_combo_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combo_tint.hide()
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rain.modulate.a = 0.56
	add_child(_rain)
	_rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rain.hide()
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_snow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_snow.modulate.a = 0.58
	add_child(_snow)
	_snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow.hide()
	var field_material := ShaderMaterial.new()
	field_material.shader = FIELD_MASK
	_field_mask.material = field_material
	_field_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_field_mask)
	_field_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_field_mask.hide()
	_elite_resistance.color = Color(0.08, 0.10, 0.13, 0.87)
	_elite_resistance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elite_resistance.size = Vector2(82, 17)
	add_child(_elite_resistance)
	_elite_resistance_text = _label("", 8, CREAM)
	_elite_resistance_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elite_resistance_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_elite_resistance_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_elite_resistance.add_child(_elite_resistance_text)
	_elite_resistance_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elite_resistance.hide()
	var letterbox := ShaderMaterial.new()
	letterbox.shader = BOSS_LETTERBOX
	_boss_intro_shade.material = letterbox
	_boss_intro_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_intro_shade)
	_boss_intro_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_intro_shade.hide()
	add_child(water_net_arcs)
	water_net_arcs.hide()
	ice_resonance_arcs.tint = Color("#c7b6ff")
	add_child(ice_resonance_arcs)
	ice_resonance_arcs.hide()
	final_reflection_arcs.name = "FinalReflection"
	final_reflection_arcs.tint = Color("#ffce7a")
	add_child(final_reflection_arcs)
	final_reflection_arcs.hide()
	add_child(_recovery_rings)
	_recovery_rings.hide()
	add_child(_ground_warnings)
	_ground_warnings.add_child(_ground_active_rings)
	_ground_warnings.add_child(_ground_active_edges)
	_ground_warnings.add_child(_boss_sector)
	_boss_sector.width = 1.0
	_boss_sector.hide()
	_ground_warnings.add_child(_forecast_ground)
	_forecast_ground.modulate.a = 0.72
	_forecast_ground.add_child(_forecast_rings)
	_forecast_ground.add_child(_forecast_edges)
	_forecast_ground.hide()
	_ground_warnings.add_child(_ground_rings)
	_ground_warnings.add_child(_ground_edges)
	_ground_warnings.hide()
	add_child(_enemy_charge_warnings)
	_enemy_charge_warnings.hide()
	add_child(_ice_fan)
	_ice_fan.hide()
	add_child(_lord_charge)
	_lord_charge.hide()
	add_child(_wrath_lanes)
	_wrath_lanes.hide()
	_wrath_ring.texture = _warning_art()
	_wrath_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if painted_mode else CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_wrath_ring)
	_wrath_ring.hide()
	add_child(_lightning_warnings)
	_lightning_warnings.hide()
	_ice_warning.texture = _warning_art()
	_ice_warning.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if painted_mode else CanvasItem.TEXTURE_FILTER_NEAREST
	_ice_warning.modulate = IceCollapse.TINT
	add_child(_ice_warning)
	_ice_warning.hide()
	add_child(player_silhouette)
	critical_numbers.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(critical_numbers)
	_left_status_panel = _scrim(Vector2(8, 6), Vector2(125, 96 if chronicle else 104), false)
	_scrim(Vector2(-98 if chronicle else -111, 6), Vector2(90 if chronicle else 103, 38), true)
	var box := VBoxContainer.new()
	box.position = Vector2(11, 8)
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	box.add_child(_label("灾厄纪行" if chronicle else "天灾幸存者", 12 if chronicle else 16, Chronicle.BRASS if chronicle else CREAM))
	_map_label = _label("枯萎林地  /  茉德", 8, MUTED)
	box.add_child(_map_label)
	health.custom_minimum_size = Vector2(112, 5)
	health.max_value = 100
	health.show_percentage = false
	health.add_theme_stylebox_override("background", _bar_style(Chronicle.FRAME if chronicle else Color("#262c25")))
	health.add_theme_stylebox_override("fill", _bar_style(Color("#d85d50") if chronicle else Color("#ca694f")))
	box.add_child(health)
	status = _label("", 8, CREAM)
	box.add_child(status)
	guide = _label("", 8, Color("#bfb5ff"))
	box.add_child(guide)
	_shadow_step = _label("", 8, Color("#e2befd"))
	box.add_child(_shadow_step)
	_shadow_step.hide()

	warning = _banner("", 12, Color("#ffb181"), Control.PRESET_CENTER_TOP, 12)
	warning.offset_left = -WEATHER_TEXT_WIDTH * 0.5
	warning.offset_right = WEATHER_TEXT_WIDTH * 0.5
	warning.clip_text = true
	_warmth = _banner("", 8, Color("#ffe2a0"), Control.PRESET_CENTER_TOP, 48)
	_warmth.hide()
	_guide_outlook = _banner("", 8, Color("#d4cfff"), Control.PRESET_CENTER_TOP, 48)
	_guide_outlook.offset_left = -WEATHER_TEXT_WIDTH * 0.5
	_guide_outlook.offset_right = WEATHER_TEXT_WIDTH * 0.5
	_guide_outlook.clip_text = true
	_guide_outlook.hide()
	_shelter_panel = _scrim(Vector2(8, 113), Vector2(125, 34), false)
	var shelter_title := _label("庇护篝火", 12, Color("#9fe3a8"))
	shelter_title.position = Vector2(3, 0)
	_shelter_panel.add_child(shelter_title)
	_shelter_detail = _label("", 8, CREAM)
	_shelter_detail.position = Vector2(3, 18)
	_shelter_panel.add_child(_shelter_detail)
	_shelter_panel.hide()
	_waiting_chest_panel = _scrim(Vector2(8, 173), Vector2(125, 42), false)
	_waiting_chest_text = _label("", 8, Color("#ffe0a8"))
	_waiting_chest_text.position = Vector2(4, 3)
	_waiting_chest_panel.add_child(_waiting_chest_text)
	_waiting_chest_panel.hide()
	_recovery_hint = _right_notice(Color("#a9e3ac"), 160)
	_recovery_hint.hide()
	_flood_hint = _right_notice(Color("#a0e9ff"), 184)
	_flood_hint.text = "身处洪水 · 退到干地"
	_flood_hint.hide()
	_tornado_escape_hint = _banner("被龙卷卷住 · 按新方向挣脱", 12, Color("#ffe2a0"), Control.PRESET_CENTER_BOTTOM, -89)
	_tornado_escape_hint.hide()
	_ambient_label = _right_notice(Color("#d6e2e5"), 200)
	_ambient_label.hide()
	_storm_charge_label = _right_notice(Color("#b7cbdf"), 219)
	_storm_charge_label.text = "自然天灾蓄势"
	_storm_charge_label.hide()
	add_child(_storm_charge)
	_storm_charge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_storm_charge.offset_left = -81
	_storm_charge.offset_right = -11
	_storm_charge.offset_top = 239
	_storm_charge.offset_bottom = 242
	_storm_charge.max_value = 1.0
	_storm_charge.step = 0.0
	_storm_charge.show_percentage = false
	_storm_charge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_storm_charge.add_theme_stylebox_override("background", _bar_style(Color("#293443")))
	_storm_charge.add_theme_stylebox_override("fill", _bar_style(Color("#a6c5e3")))
	_storm_charge.hide()
	_foresight_hint = _right_notice(Color("#79e4d3"), 145)
	_foresight_hint.hide()
	_pending_weather = _banner("", 8, Color("#ffe3b1"), Control.PRESET_CENTER_TOP, 65)
	_pending_weather.offset_left = -WEATHER_TEXT_WIDTH * 0.5
	_pending_weather.offset_right = WEATHER_TEXT_WIDTH * 0.5
	_pending_weather.clip_text = true
	_pending_weather.add_theme_constant_override("line_spacing", 0)
	_pending_weather.hide()
	prompt = _banner("试炼失败 · 按 R 重开", 17, CREAM, Control.PRESET_CENTER, -10)
	equipment = _make_equipment_label(false)
	_equipment_spells = _make_equipment_label(true)
	pause_text = _banner("已暂停 · 按 Esc 继续", 15, CREAM, Control.PRESET_CENTER, -10)
	evolution = _banner("", 13, Color("#ffe3a0"), Control.PRESET_CENTER_TOP, 32)
	evolution.hide()
	_boss_banner = _banner("石像鬼领主  ·  降临", 19, Color("#ffe1a4"), Control.PRESET_CENTER, -19)
	_boss_banner.hide()
	_boss_backdrop.color = Color(0.095, 0.072, 0.084, 0.88)
	_boss_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_backdrop)
	_boss_backdrop.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_backdrop.offset_left = -116
	_boss_backdrop.offset_right = 116
	_boss_backdrop.offset_top = -47
	_boss_backdrop.offset_bottom = -23
	_boss_backdrop.hide()
	_boss_title = _banner("", 9, Color("#f0b48d"), Control.PRESET_CENTER_BOTTOM, -47)
	_boss_title.hide()
	_boss_hint = _banner("", 8, Color("#ffecb3"), Control.PRESET_CENTER_BOTTOM, -63)
	_boss_hint.hide()
	_secondary_boss_attack = _banner("", 8, Color("#e0c7ff"), Control.PRESET_CENTER_BOTTOM, -63)
	_secondary_boss_attack.name = "SecondaryBossAttack"
	_secondary_boss_attack.hide()
	_boss_compact = _banner("", 8, Color("#ffecb3"), Control.PRESET_CENTER_BOTTOM, -21)
	_boss_compact.hide()
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 2000
	_boss_bar.add_theme_stylebox_override("background", _bar_style(Color("#242427")))
	_boss_bar.add_theme_stylebox_override("fill", _bar_style(Color("#b86651")))
	add_child(_boss_bar)
	_boss_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_bar.offset_left = -94
	_boss_bar.offset_right = 94
	_boss_bar.offset_top = -30
	_boss_bar.offset_bottom = -26
	_boss_bar.hide()
	_painted_boss_cues = _banner("", 12, Color("#fff0ad"), Control.PRESET_CENTER_TOP, 73)
	_painted_boss_cues.offset_left = -135
	_painted_boss_cues.offset_right = 135
	_painted_boss_cues.add_theme_stylebox_override(&"normal", _bar_style(Color("#512c27")))
	_painted_boss_cues.add_theme_constant_override(&"outline_size", 3)
	_painted_boss_cues.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painted_boss_cues.hide()
	_stardust = _label("", 8, Color("#efcd93"))
	_stardust.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_stardust)
	_stardust.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stardust.offset_left = -144
	_stardust.offset_right = -11
	_stardust.offset_top = 9
	_stardust.offset_bottom = 19
	_coins = _label("", 8, Color("#f7d783"))
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_coins)
	_coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_coins.offset_left = -144
	_coins.offset_right = -11
	_coins.offset_top = 25
	_coins.offset_bottom = 39
	_witch_status = _label("", 8, Color("#e1cbea"))
	_witch_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_witch_status)
	_witch_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_witch_status.offset_left = -160
	_witch_status.offset_right = -11
	_witch_status.offset_top = 42
	_witch_status.offset_bottom = 57
	_witch_status.hide()
	_full_rain_timer = _label("", 8, Color("#f3d4ff"))
	_full_rain_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_full_rain_timer)
	_full_rain_timer.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_full_rain_timer.offset_left = -125
	_full_rain_timer.offset_right = -11
	_full_rain_timer.offset_top = 60
	_full_rain_timer.hide()
	_merchant_hint = _label("", 8, Color("#ffe0a8"))
	_merchant_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_merchant_hint)
	_merchant_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_merchant_hint.offset_left = -125
	_merchant_hint.offset_right = -11
	_merchant_hint.offset_top = 77
	_merchant_hint.hide()
	_landmark_hint = _banner("", 8, Color("#eed6a3"), Control.PRESET_CENTER_BOTTOM, -66)
	_landmark_hint.hide()
	_inventory = _right_notice(Color("#d5c4eb"), 95)
	_inventory.hide()
	_sand_blind_hint = _right_notice(Color("#f5cc95"), 129)
	_sand_blind_hint.hide()
	_control_hint = _banner("", 8, CREAM, Control.PRESET_CENTER_BOTTOM, -19)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	prompt.hide()
	warning.hide()
	equipment.hide()
	pause_text.hide()
	_build_result_panel()
	_refresh_control_hints()


func _input(event: InputEvent) -> void:
	var method := ControlMethod.UNKNOWN
	if event is InputEventKey and event.pressed and not event.echo:
		method = ControlMethod.DESKTOP
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		method = ControlMethod.DESKTOP
	elif event is InputEventJoypadButton and event.pressed:
		method = ControlMethod.GAMEPAD
	elif event is InputEventJoypadMotion and _is_active_combat_axis(event):
		method = ControlMethod.GAMEPAD
	if method != ControlMethod.UNKNOWN and method != _last_control_method:
		_last_control_method = method
		_refresh_control_hints()


func _is_active_combat_axis(event: InputEventJoypadMotion) -> bool:
	# The action dead zones already distinguish meaningful motion from stick drift.
	return (
		event.is_action_pressed(&"move_west") or event.is_action_pressed(&"move_east")
		or event.is_action_pressed(&"move_north") or event.is_action_pressed(&"move_south")
		or event.is_action_pressed(&"guide")
	)


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and _last_control_method == ControlMethod.GAMEPAD and Input.get_connected_joypads().is_empty():
		_last_control_method = ControlMethod.DESKTOP
	_refresh_control_hints()


func _refresh_control_hints() -> void:
	var controller := (
		_last_control_method == ControlMethod.GAMEPAD
		or (_last_control_method == ControlMethod.UNKNOWN and not Input.get_connected_joypads().is_empty())
	)
	_control_hint.text = "左摇杆 移动   RT 引导   LB 装备   Menu 暂停   View 选图" if controller else "WASD 移动   空格长按引导   Tab 装备   Esc 暂停   R 重开   F10 选图"
	pause_text.text = "已暂停 · 按 Menu 继续" if controller else "已暂停 · 按 Esc 继续"
	_result_controls.text = "X 重新出发    View 返回选图" if controller else "R 重新出发    F10 返回选图"


func guide_binding_label() -> String:
	match _last_control_method:
		ControlMethod.DESKTOP: return "空格"
		ControlMethod.GAMEPAD: return "RT"
	return "空格 / RT"


func flash_meteor(elapsed: float) -> void:
	if elapsed - _meteor_flash_at < METEOR_FLASH_INTERVAL:
		return
	_meteor_flash_at = elapsed


func clear_meteor_flash() -> void:
	_meteor_flash_at = -INF
	_meteor_flash.hide()


func set_meteor_countdown(seconds: int, overlap: bool) -> void:
	_meteor_warning_shade.visible = seconds > 0 and not _meteor_flash.visible and not _combo_tint.visible
	if seconds <= 0:
		return
	warning.visible = true
	var line := "%s · 陨石 %d 秒" % [warning.text, seconds] if overlap else "陨石即将落地 · %d 秒" % seconds
	if overlap and not _warning_fits(line):
		line = "天灾叠加 · 陨石即将落地 · %d 秒" % seconds
	warning.text = line


func set_thunder_outlook(remaining: float, age: float, overlap: bool, meteor_pending: bool) -> void:
	var strength := 1.0 - smoothstep(0.0, 0.44, age)
	_thunder_outlook.visible = remaining > 0.0 and age >= 0.0 and strength > 0.0 and not meteor_pending and not _combo_tint.visible and not _meteor_flash.visible and not _evolution_burst.visible
	if _thunder_outlook.visible:
		(_thunder_outlook.material as ShaderMaterial).set_shader_parameter(&"strength", strength)
	if remaining > 0.0 and not meteor_pending:
		warning.visible = true
		var suffix := "首雷 %d 秒" % ceili(remaining)
		var line := "%s · %s" % [warning.text, suffix] if overlap else "雷暴将至 · " + suffix
		warning.text = line if not overlap or _warning_fits(line) else "天灾叠加 · " + suffix


func set_blizzard_outlook(remaining: float, overlap: bool, higher_priority: bool) -> void:
	_blizzard_outlook.visible = remaining > 0.0 and not higher_priority and not _combo_tint.visible and not _meteor_flash.visible and not _evolution_burst.visible
	if _blizzard_outlook.visible:
		var chill := 1.0 - clampf(remaining / 3.0, 0.0, 1.0)
		_blizzard_outlook.color = Color(0.38, 0.65, 1.0, lerpf(0.07, 0.15, chill))
	if remaining > 0.0 and not higher_priority:
		warning.visible = true
		var line := "%s · 暴雪 %d 秒" % [warning.text, ceili(remaining)] if overlap else "暴风雪将至 · %d 秒" % ceili(remaining)
		if overlap and not _warning_fits(line):
			line = "天灾叠加 · 暴雪 %d 秒" % ceili(remaining)
		warning.text = line


func flash_combo(tint: Color, elapsed: float) -> void:
	if elapsed - _combo_flash_at >= COMBO_FLASH_INTERVAL:
		_combo_flash_color = tint
		_combo_flash_at = elapsed


func clear_combo_flash() -> void:
	_combo_flash_at = -INF
	_combo_tint.hide()


func set_combo_tint(elapsed: float, fire_glow: float) -> void:
	var age := elapsed - _combo_flash_at
	var flash := age >= 0.0 and age < COMBO_FLASH_SECONDS
	var tint := Color(1.0, 0.51, 0.19, fire_glow * 0.10)
	if _meteor_flash.visible or _evolution_burst.visible:
		tint.a = 0.0
	elif flash:
		tint = Color(_combo_flash_color, 0.13 * (1.0 - age / COMBO_FLASH_SECONDS))
	_combo_tint.visible = tint.a > 0.0
	if _combo_tint.visible:
		_combo_tint.color = tint


func set_acid_outlook(remaining: float, overlap: bool, higher_priority: bool, full_arena: bool) -> void:
	_acid_outlook.visible = remaining > 0.0 and not higher_priority and not _combo_tint.visible and not _meteor_flash.visible and not _evolution_burst.visible
	if _acid_outlook.visible:
		var buildup := 1.0 - clampf(remaining / 2.0, 0.0, 1.0)
		_acid_outlook.color = Color(0.75, 0.32, 0.88, lerpf(0.08, 0.16, buildup))
	if remaining > 0.0 and not higher_priority:
		warning.visible = true
		var timer := "%s %d 秒" % ["全场酸雨" if full_arena else "局部酸雨", ceili(remaining)]
		var line := warning.text + " · " + timer if overlap else "将至 · " + timer
		if overlap and not _warning_fits(line):
			line = "天灾叠加 · " + timer
		warning.text = line


func _update_meteor_flash(elapsed: float) -> void:
	var remaining := 1.0 - (elapsed - _meteor_flash_at) / METEOR_FLASH_SECONDS
	_meteor_flash.visible = remaining > 0.0
	if _meteor_flash.visible:
		_meteor_flash.color = Color(1.0, 1.0, 1.0, minf(1.0, remaining) * 0.15)


func update_status(hp: int, build: RunBuild, kills: int, elapsed: float, storm: Storm, active: StringName, time_left := -1.0, abyss_goal := "", battle_active := true) -> void:
	_update_meteor_flash(elapsed)
	_update_evolution_burst(elapsed, battle_active and hp > 0)
	health.value = hp
	var t := int(elapsed)
	@warning_ignore("integer_division")
	var clock := "%02d:%02d" % [t / 60, t % 60]
	var prefix := clock + "   "
	if time_left >= 0.0:
		var seconds := ceili(time_left)
		@warning_ignore("integer_division")
		var remaining := "%02d:%02d" % [seconds / 60, seconds % 60]
		prefix = "用时 %s · 剩余 %s\n" % [clock, remaining] if abyss_goal.is_empty() else "%s · 余 %s\n%s   " % [abyss_goal, remaining, clock]
	status.text = "%s生命 %d   击败 %d\nLv.%d   经验 %d/%d" % [
		prefix, hp, kills, build.level, build.xp, RunBuild.cost_for(build.level + 1),
	]
	guide.visible = battle_active
	if not battle_active:
		warning.hide()
		prompt.hide()
		evolution.hide()
		return
	var ready := maxf(0.0, storm.guide_ready_at - elapsed)
	if elapsed < _guide_confirm_until:
		guide.text = _guide_confirm
	elif storm.guide_charge > 0.0:
		guide.text = "引导中 %d%%" % int(storm.guide_charge / Storm.GUIDE_SECONDS * 100)
	elif not storm.guide_offset.is_zero_approx():
		var bearing := Biomes.bearing_text(storm.guide_offset, Storm.GUIDE_DISTANCE)
		guide.text = "待偏移 %s" % bearing
		if ready > 0.0:
			guide.text += " · %ds" % ceili(ready)
	else:
		guide.text = "引导就绪" if ready <= 0.0 else "引导冷却 %ds" % ceili(ready)
	warning.visible = active != &"" or storm.first_outlook(elapsed)
	if active != &"":
		match active:
			Storm.ACID: warning.text = "酸雨 · 火区熄灭"
			Storm.THUNDER: warning.text = "雷暴 · 离开落点和水洼"
			Storm.QUAKE: warning.text = "地震 · 离开裂缝"
			Storm.MAGMA: warning.text = "熔岩裂隙 · 离开岩浆带"
			Storm.BLIZZARD: warning.text = "暴风雪 · 靠近篝火可取暖" if _has_warmth_hearths else "暴风雪 · 视野受限"
			Storm.TORNADO: warning.text = "龙卷风 · 远离吸附范围"
			Storm.FLOOD: warning.text = "洪水 · 退到干地"
			_: warning.text = "陨石雨 · 离开危险圈"
	elif warning.visible:
		warning.text = "天灾预告 · %s %d 秒" % [Storm.NAMES[storm.next_kind], ceili(Storm.FIRST_IMPACT - elapsed)]
	prompt.visible = hp <= 0
	evolution.visible = elapsed < _evolution_ends and hp > 0


func set_map_name(value: String, abyss: bool, hero_name: String, max_hp: int, warmth_hearths: bool, hero_trait: String) -> void:
	_map_label.text = "%s  /  %s%s" % [value, hero_name, " · 深渊" if abyss else ""]
	_equipment_hero = hero_name
	_equipment_trait = hero_trait
	health.max_value = max_hp
	_has_warmth_hearths = warmth_hearths


func set_visibility(anchor: Vector2, units_per_pixel: float, snow: bool, sand: bool, steam := false, blind := false, boss_snow := false, poison_fog := false) -> void:
	_field_mask.visible = snow or sand or steam or blind or poison_fog
	if not _field_mask.visible:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var material := _field_mask.material as ShaderMaterial
	var distance := 1.85 if steam else (2.85 if blind else (3.0 if snow else 4.0))
	if poison_fog:
		distance = minf(distance, 2.45)
	if boss_snow:
		distance = 1.55
	var projected := Vector2(distance, distance * 0.78) / units_per_pixel
	_field_center = anchor
	_field_clear_radius = projected * 0.9
	material.set_shader_parameter("radius", projected / viewport_size)
	material.set_shader_parameter("center", anchor / viewport_size)
	var haze := Color(0.17, 0.29, 0.43, 0.88) if snow else Color(0.45, 0.27, 0.15, 0.88)
	if steam:
		haze = Color(0.68, 0.75, 0.74, 0.91)
	material.set_shader_parameter("haze", Color(0.27, 0.34, 0.18, 0.87) if poison_fog else haze)


func can_read_enemy_at(point: Vector2) -> bool:
	return not _field_mask.visible or ((point - _field_center) / _field_clear_radius).length_squared() < 1.0


func set_elite_resistance(kind: StringName, anchor: Vector2) -> void:
	if _elite_resistance_kind != kind:
		_elite_resistance_kind = kind
		_elite_resistance.visible = Storm.NAMES.has(kind)
		if _elite_resistance.visible:
			_elite_resistance_text.text = "免疫 · " + Storm.NAMES[kind]
			_elite_resistance_text.add_theme_color_override("font_color", EnemyDirector.RESISTANCE_TINTS[kind])
	if not _elite_resistance.visible:
		return
	_elite_resistance.position = (anchor - Vector2(_elite_resistance.size.x * 0.5, _elite_resistance.size.y + 2.0)).round()


func use_painted_weather() -> void:
	var rain_art := Painted.effect(&"acid-rain")
	var snow_art := Painted.effect(&"blizzard")
	if rain_art == null or snow_art == null:
		return
	_painted_weather = true
	for view in [_rain, _snow, _ambient_precipitation]:
		var visual := ShaderMaterial.new()
		visual.shader = PAINTED_WEATHER
		view.material = visual
		view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_rain.texture = rain_art
	_snow.texture = snow_art


func _update_painted_weather(view: TextureRect, elapsed: float, kind: StringName, tint: Color) -> void:
	var visual := view.material as ShaderMaterial
	visual.set_shader_parameter(&"clock", elapsed)
	visual.set_shader_parameter(&"tint", tint)
	visual.set_shader_parameter(&"heading", Vector2(0.30, 1.7) if kind == AmbientWeather.DRIZZLE else Vector2(0.44, 0.36))


func configure_snow(metadata: Dictionary) -> void:
	_snow_fps = float(metadata["fps"])
	_snow_frames = PixelFx.frames_for(SNOW_SHEET, metadata)


func set_shadow_step(active: bool, left: float, blocked: bool, timed_clock := false) -> void:
	_shadow_step.visible = active
	var offset := 22.0 if timed_clock else 0.0
	var height := (118.0 if active else 96.0) if chronicle else (126.0 if active else 104.0)
	_left_status_panel.size.y = height + offset
	_shelter_panel.position.y = (135.0 if active else 113.0) + offset
	_waiting_chest_panel.position.y = 173.0 + offset
	if not active:
		return
	if left > 0.0:
		_shadow_step.text = "暗影步冷却 · %d 秒" % ceili(left)
	else:
		_shadow_step.text = "暗影步 · 受控不可用" if blocked else "暗影步就绪 · Shift / RB"


func set_ice_fan(camera: Camera3D, lanes: Node3D) -> void:
	_project_attack_lanes(camera, _ice_fan, lanes, Color("#9aeaffd0"))


func set_lord_charge(camera: Camera3D, lane: Node3D) -> void:
	_project_attack_lanes(camera, _lord_charge, lane, Color("#ffba91"))


func set_wrath_warning(camera: Camera3D, lanes: Node3D, ring: MeshInstance3D) -> void:
	var tint := Color("#ffe5b6")
	if is_instance_valid(lanes):
		var stripe := lanes.get_child(0) as MeshInstance3D
		tint = Color(stripe.material_override.albedo_color, 1.0).lerp(tint, 0.40)
	_project_attack_lanes(camera, _wrath_lanes, lanes, tint)
	_wrath_ring.visible = is_instance_valid(ring)
	if _wrath_ring.visible:
		_wrath_ring.modulate = ring.material_override.albedo_color
		_project_ground_ring(camera, _wrath_ring, ring.global_position, (ring.mesh as PlaneMesh).size.x * 0.5)


func _project_attack_lanes(camera: Camera3D, layer: Node2D, lanes: Node3D, tint: Color) -> void:
	layer.visible = is_instance_valid(lanes)
	if not layer.visible:
		return
	var origin := lanes.global_position
	var start := PixelCamera.project_ui(camera, origin).round()
	for i in range(lanes.get_child_count()):
		if i >= layer.get_child_count():
			var line := Line2D.new()
			line.width = 1.0
			layer.add_child(line)
		var lane := lanes.get_child(i) as Node3D
		var end := PixelCamera.project_ui(camera, origin + 2.0 * (lane.global_position - origin)).round()
		var line := layer.get_child(i) as Line2D
		line.default_color = tint
		line.points = PackedVector2Array([start, end])


func set_snow(elapsed: float, live: bool) -> void:
	_snow.visible = live and not _snow_frames.is_empty()
	if _snow.visible and _painted_weather:
		_update_painted_weather(_snow, elapsed, AmbientWeather.FLURRY, Color("#dcecff"))
	elif _snow.visible:
		_snow.texture = _snow_frames[int(elapsed * _snow_fps) % _snow_frames.size()]


func set_lightning_warnings(camera: Camera3D, strikes: Array[Lightning], now: float, live: bool, locked_first: Vector3) -> void:
	if not live:
		_lightning_warnings.hide()
		return
	var index := 0
	for bolt in strikes:
		if not bolt.warning_active(now):
			continue
		_project_lightning_warning(camera, bolt.global_position, index)
		index += 1
	if locked_first.is_finite():
		_project_lightning_warning(camera, locked_first, index)
		index += 1
	_hide_unused_markers(_lightning_warnings, index)
	_lightning_warnings.visible = index > 0


func _project_lightning_warning(camera: Camera3D, center: Vector3, index: int) -> void:
	if index == _lightning_warnings.get_child_count():
		var marker := Sprite2D.new()
		marker.texture = _warning_art()
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		marker.modulate = Lightning.WARNING_TINT
		_lightning_warnings.add_child(marker)
	var marker := _lightning_warnings.get_child(index) as Sprite2D
	marker.show()
	_project_ground_ring(camera, marker, center + Vector3.UP * 0.034, Lightning.RADIUS)


func set_enemy_charge_warnings(camera: Camera3D, enemies: Array[Actor], mage_speed: float, live: bool, now: float) -> void:
	if not live or enemies.is_empty():
		_enemy_charge_warnings.hide()
		return
	var index := 0
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var motion := EnemyDirector.pending_charge_motion(enemy, mage_speed, now)
		var tint := Color("#ff9dbd") if enemy.elite_stage == 1 else Color("#ffc184")
		if motion.is_zero_approx():
			motion = EnemyDirector.pending_dive_motion(enemy, now)
			tint = Color("#ffdf94")
		if motion.is_zero_approx():
			continue
		var pulse := -1.0
		if painted_woodland and enemy.kind == &"werewolf":
			pulse = 0.5 + 0.5 * sin(now * TAU * 2.2)
		_project_enemy_charge(camera, index, enemy.position.slide(Vector3.UP), motion, tint, pulse)
		index += 1
	_hide_unused_markers(_enemy_charge_warnings, index)
	_enemy_charge_warnings.visible = index > 0


func _project_enemy_charge(camera: Camera3D, index: int, origin: Vector3, motion: Vector3, tint: Color, pulse := -1.0) -> void:
	if index == _enemy_charge_warnings.get_child_count():
		var marker := Line2D.new()
		marker.width = 1.0
		_enemy_charge_warnings.add_child(marker)
	var marker := _enemy_charge_warnings.get_child(index) as Line2D
	var axis := motion.normalized()
	var tip := origin + motion
	var base := tip - axis * 0.42
	var side := axis.cross(Vector3.UP) * 0.24
	var end := PixelCamera.project_ui(camera, tip).round()
	marker.points = PackedVector2Array([
		PixelCamera.project_ui(camera, origin + axis * 0.36).round(), end,
		PixelCamera.project_ui(camera, base + side).round(), end, PixelCamera.project_ui(camera, base - side).round(),
	])
	marker.width = 2.15 if pulse >= 0.0 else 1.0
	marker.default_color = tint.lerp(Color("#fff0b5"), pulse * 0.45) if pulse >= 0.0 else tint
	_style_woodland_charge(marker, camera, origin, tint, pulse)
	marker.show()


func _style_woodland_charge(marker: Line2D, camera: Camera3D, origin: Vector3, tint: Color, pulse: float) -> void:
	if pulse < 0.0:
		for node in marker.get_children():
			node.hide()
		return
	if marker.get_child_count() == 0:
		for width in [4.0, 1.1]:
			var layer := Line2D.new()
			layer.width = width
			layer.show_behind_parent = true
			marker.add_child(layer)
	var outline := marker.get_child(0) as Line2D
	outline.default_color = Color("#4c281c")
	outline.points = marker.points
	outline.show()
	var tremor := marker.get_child(1) as Line2D
	var points := PackedVector2Array()
	var radius := lerpf(0.50, 0.82, pulse)
	for i in range(17):
		var angle := TAU * float(i) / 16.0
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * radius
		points.append(PixelCamera.project_ui(camera, origin + offset))
	tremor.points = points
	tremor.default_color = Color(tint, lerpf(0.6, 0.28, pulse))
	tremor.show()


func has_visibility_mask() -> bool:
	return _field_mask.visible


func show_ground_warnings(enabled: bool) -> void:
	_ground_warnings.visible = enabled


func project_recovery_outlines(camera: Camera3D, rings: Array[MeshInstance3D], subtle_woodland := false) -> void:
	_recovery_rings.visible = not rings.is_empty()
	if _recovery_rings.visible:
		_project_hazard_rings(camera, _recovery_rings, rings, false)
		if subtle_woodland:
			for i in range(rings.size()):
				var marker := _recovery_rings.get_child(i) as Sprite2D
				# The painted texture is larger than the pixel texture used by the shared projection.
				if not chronicle:
					marker.scale *= PIXEL_RING.get_size() / marker.texture.get_size()
				marker.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				marker.modulate = Color(0.74, 0.79, 0.60, 0.52)


func project_ground_warnings(camera: Camera3D, rings: Array[MeshInstance3D], strips: Array[MeshInstance3D], centerlines: Array[MeshInstance3D]) -> void:
	_project_hazard_rings(camera, _ground_rings, rings, false)
	_project_pending_edges(camera, _ground_edges, strips, centerlines)


func project_foresight(camera: Camera3D, forecast: StormForesight) -> void:
	_forecast_ground.visible = forecast != null
	if forecast == null:
		return
	_project_hazard_rings(camera, _forecast_rings, forecast.rings, false)
	_project_pending_edges(camera, _forecast_edges, forecast.strips, forecast.centerlines)


func _project_pending_edges(camera: Camera3D, layer: Node2D, strips: Array[MeshInstance3D], centerlines: Array[MeshInstance3D]) -> void:
	for i in range(strips.size()):
		_project_ground_edge(camera, layer, strips[i], i, false, false)
	for i in range(centerlines.size()):
		_project_ground_edge(camera, layer, centerlines[i], strips.size() + i, true, false)
	_hide_unused_markers(layer, strips.size() + centerlines.size())


func project_active_hazards(camera: Camera3D, rings: Array[MeshInstance3D], strips: Array[MeshInstance3D]) -> void:
	_project_hazard_rings(camera, _ground_active_rings, rings, true)
	for i in range(strips.size()):
		_project_ground_edge(camera, _ground_active_edges, strips[i], i, false, true)
	_hide_unused_markers(_ground_active_edges, strips.size())


func set_boss_sector(camera: Camera3D, outline: PackedVector3Array, active: bool) -> void:
	_boss_sector.visible = not outline.is_empty()
	if not _boss_sector.visible:
		return
	var points := PackedVector2Array()
	for point in outline:
		points.append(PixelCamera.project_ui(camera, point).round())
	_boss_sector.points = points
	_boss_sector.default_color = Color("#ff9959ae") if active else Color("#ffd098")


func _project_hazard_rings(camera: Camera3D, layer: Node2D, rings: Array[MeshInstance3D], active: bool) -> void:
	for i in range(rings.size()):
		var ring := rings[i]
		if i == layer.get_child_count():
			var marker := Sprite2D.new()
			marker.texture = _warning_art()
			marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			layer.add_child(marker)
		var marker := layer.get_child(i) as Sprite2D
		marker.modulate = _ground_outline_tint(ring, active)
		_project_ground_ring(camera, marker, ring.global_position, (ring.mesh as PlaneMesh).size.x * 0.5)
		marker.show()
	_hide_unused_markers(layer, rings.size())


func _project_ground_edge(camera: Camera3D, layer: Node2D, source: MeshInstance3D, index: int, centerline: bool, active: bool) -> void:
	if index == layer.get_child_count():
		var edge := Line2D.new()
		edge.width = 1.0
		layer.add_child(edge)
	var edge := layer.get_child(index) as Line2D
	var half_size := (source.mesh as PlaneMesh).size * 0.5
	var points := PackedVector2Array()
	if centerline:
		for local in [Vector3(0, 0, -half_size.y), Vector3(0, 0, half_size.y)]:
			points.append(PixelCamera.project_ui(camera, source.to_global(local)).round())
	else:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
			points.append(PixelCamera.project_ui(camera, source.to_global(Vector3(corner.x * half_size.x, 0, corner.y * half_size.y))).round())
	edge.points = points
	edge.default_color = _ground_outline_tint(source, active)
	edge.show()


func _ground_outline_tint(source: MeshInstance3D, active: bool) -> Color:
	var tint := (source.material_override as StandardMaterial3D).albedo_color
	tint.a = 0.68 if active else maxf(tint.a, 0.84)
	return tint


func _hide_unused_markers(layer: Node2D, used: int) -> void:
	for i in range(used, layer.get_child_count()):
		(layer.get_child(i) as CanvasItem).hide()


func set_foresight(kind: StringName) -> void:
	_foresight_hint.visible = kind != &""
	if _foresight_hint.visible:
		_foresight_hint.text = "逆天之瞳 · %s%s" % [Storm.NAMES[kind], "（全场）" if kind == Storm.ACID or kind == Storm.BLIZZARD else ""]


func set_warmth(hint: String, cold_left: float) -> void:
	_warmth.visible = not hint.is_empty()
	if cold_left == INF:
		_warmth.text = hint
	else:
		var cold := "严寒 · 每秒扣血" if cold_left <= 0.0 else "严寒 %d 秒后扣血" % ceili(cold_left)
		_warmth.text = cold + "｜" + hint


func set_guide_outlook(hint: String) -> void:
	_guide_outlook.visible = not hint.is_empty() and not _warmth.visible and (not _pending_weather.visible or not hint.contains("\n"))
	_guide_outlook.text = hint


func set_shelter(hint: String) -> void:
	_shelter_panel.visible = not hint.is_empty()
	_shelter_detail.text = hint


func set_waiting_chest(passive: String) -> void:
	_waiting_chest_panel.visible = not passive.is_empty()
	if _waiting_chest_panel.visible:
		_waiting_chest_text.text = "%s需空被动位\n按住 Tab / LB 管理装备" % passive


func set_recovery_hint(hint: String) -> void:
	_recovery_hint.visible = not hint.is_empty()
	_recovery_hint.text = hint


func set_flood_exposure(exposed: bool) -> void:
	_flood_hint.visible = exposed


func set_tornado_capture(captured: bool) -> void:
	_tornado_escape_hint.visible = captured


func set_pending_weather(remaining: Dictionary, full_acid_warning := false, separate_single := false) -> void:
	var entries := PackedStringArray()
	var needs_separate_timer := separate_single
	for kind: StringName in remaining:
		var left: float = remaining[kind]
		if left > 0.0 and left < INF:
			var name: String = "冰崩" if kind == IceCollapse.COUNTDOWN_ID else Storm.NAMES[kind]
			if kind == Storm.ACID:
				name = ("全场" if full_acid_warning else "局部") + name
			entries.append("%s %d秒" % [name, ceili(left)])
			needs_separate_timer = needs_separate_timer or kind in [Storm.QUAKE, Storm.MAGMA, Storm.TORNADO, Storm.FLOOD, IceCollapse.COUNTDOWN_ID]
	_pending_weather.visible = not entries.is_empty() and (needs_separate_timer or entries.size() > 1)
	if not _pending_weather.visible or entries == _pending_weather_entries:
		return
	_pending_weather_entries = entries
	_pending_weather.text = _weather_countdown_lines(entries)


func _weather_countdown_lines(entries: PackedStringArray) -> String:
	var lines := PackedStringArray()
	var line := "即将生效 · " + entries[0]
	var font := _pending_weather.get_theme_font("font")
	var font_size := _pending_weather.get_theme_font_size("font_size")
	for i in range(1, entries.size()):
		var extended := line + " / " + entries[i]
		if font.get_string_size(extended, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= WEATHER_TEXT_WIDTH - 2:
			line = extended
		else:
			lines.append(line)
			line = entries[i]
	lines.append(line)
	return "\n".join(lines)


func set_ice_warning(camera: Camera3D, region: Vector3) -> void:
	_ice_warning.visible = region.z > 0.0
	if not _ice_warning.visible:
		return
	_project_ground_ring(camera, _ice_warning, Vector3(region.x, 0.054, region.y), region.z)


func _warning_art() -> Texture2D:
	if chronicle:
		return CHRONICLE_SEAL
	return Painted.RING if painted_mode else PIXEL_RING


func _project_ground_ring(camera: Camera3D, sprite: Sprite2D, center: Vector3, radius: float) -> void:
	var screen := PixelCamera.project_ui(camera, center)
	var x_edge := PixelCamera.project_ui(camera, center + Vector3.RIGHT * radius)
	var z_edge := PixelCamera.project_ui(camera, center + Vector3.BACK * radius)
	var span := Vector2(absf(x_edge.x - screen.x), absf(z_edge.y - screen.y)) * 2.0
	sprite.position = screen.round()
	sprite.scale = span / (sprite.texture.get_size() if chronicle else PIXEL_RING.get_size())


func _scrim(at: Vector2, size: Vector2, right: bool) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(0.08, 0.10, 0.13, 0.64)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	if right:
		rect.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	rect.offset_left = at.x
	rect.offset_top = at.y
	rect.offset_right = at.x + size.x
	rect.offset_bottom = at.y + size.y
	if chronicle:
		rect.color = Color(Chronicle.INK, 0.93)
		var trim := ColorRect.new()
		trim.color = Color(Chronicle.BRASS, 0.74)
		trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.add_child(trim)
		trim.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		trim.offset_right = 1.5
	return rect


func configure_rain(metadata: Dictionary) -> void:
	_rain_fps = float(metadata["fps"])
	_rain_frames = PixelFx.frames_for(ACID_SHEET, metadata)
	_drizzle_frames.clear()
	for frame in _rain_frames:
		# Use falling drops only, without the atlas's ground-level splash band.
		var drops := AtlasTexture.new()
		drops.atlas = frame.atlas
		var region := frame.region
		region.size.y = floorf(region.size.y * 0.85)
		drops.region = region
		drops.filter_clip = true
		_drizzle_frames.append(drops)


func set_ambient_weather(elapsed: float, kind: StringName, intensity: float, live: bool, dominant: bool, buildup: float) -> void:
	_ambient_label.visible = live
	_storm_charge_label.visible = live
	_storm_charge.visible = live
	if live:
		_ambient_label.text = "基础天气 · " + AmbientWeather.NAMES[kind]
		_storm_charge.value = buildup
	_ambient_precipitation.visible = live and not dominant and intensity > 0.0
	if not _ambient_precipitation.visible:
		return
	if _painted_weather:
		var asset := &"acid-rain" if kind == AmbientWeather.DRIZZLE else (&"weather-wind" if kind == AmbientWeather.DUST else &"blizzard")
		_ambient_precipitation.texture = Painted.effect(asset)
		_update_painted_weather(_ambient_precipitation, elapsed, kind, Color(AMBIENT_TINTS[kind], intensity * 0.34))
		return
	var frames := _drizzle_frames if kind == AmbientWeather.DRIZZLE else _snow_frames
	if frames.is_empty():
		_ambient_precipitation.hide()
		return
	var rate := _rain_fps if kind == AmbientWeather.DRIZZLE else _snow_fps * 0.5
	_ambient_precipitation.texture = frames[int(elapsed * rate) % frames.size()]
	var opacity := intensity * (0.21 if kind == AmbientWeather.DUST else 0.34)
	(_ambient_precipitation.material as ShaderMaterial).set_shader_parameter(&"tint", Color(AMBIENT_TINTS[kind], opacity))


func set_weather(elapsed: float, full_rain: bool) -> void:
	var active := full_rain and not _rain_frames.is_empty()
	_rain.visible = active
	if active and _painted_weather:
		_update_painted_weather(_rain, elapsed, AmbientWeather.DRIZZLE, Color("#b9d28a"))
	elif active:
		_rain.texture = _rain_frames[int(elapsed * _rain_fps) % _rain_frames.size()]


func show_hazard_overlap(names: String) -> void:
	var line := "天灾叠加  /  " + names
	warning.text = line if _warning_fits(line) else "天灾叠加"


func _warning_fits(line: String) -> bool:
	var font := warning.get_theme_font("font")
	return font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, warning.get_theme_font_size("font_size")).x <= warning.size.x


func show_acid_status(live: bool, full_arena: bool) -> void:
	if not live:
		warning.text = "酸雨预警"
	else:
		warning.text = "全场酸雨 · 火区熄灭" if full_arena else "局部酸雨 · 离开紫色区域"


func set_full_rain_timer(remaining: float) -> void:
	_full_rain_timer.visible = remaining > 0.0
	if _full_rain_timer.visible:
		_full_rain_timer.text = "全场酸雨 · 余 %d 秒" % ceili(remaining)


func set_painted_boss_cues(cues: PackedStringArray) -> void:
	_painted_boss_cues.visible = not cues.is_empty()
	if _painted_boss_cues.visible:
		var text := "\n".join(cues)
		if _painted_boss_cues.text != text:
			_painted_boss_cues.text = text
			_painted_boss_cues.offset_bottom = 76 + _painted_boss_cues.get_minimum_size().y


func set_boss(hp: int, phase: int, intro: float, stardust: int, boss_name := "", max_hp := 2000, hint := "", arriving := PackedStringArray(), secondary_attack := "") -> void:
	_boss_bar.visible = hp >= 0
	_boss_backdrop.visible = hp >= 0
	_boss_backdrop.offset_top = -66 if not hint.is_empty() else -50
	_boss_title.visible = hp >= 0
	_boss_hint.visible = hp >= 0 and not hint.is_empty()
	_secondary_boss_attack.visible = hp >= 0 and not secondary_attack.is_empty()
	if _secondary_boss_attack.visible:
		var row_height := ceili(_secondary_boss_attack.get_minimum_size().y)
		var top := -63 - row_height - 2 if _boss_hint.visible else -63
		_secondary_boss_attack.offset_top = top
		_secondary_boss_attack.offset_bottom = top + row_height
		_secondary_boss_attack.text = secondary_attack
		_boss_backdrop.offset_top = top - 3
	if hp >= 0:
		_boss_bar.max_value = max_hp
		_boss_bar.value = hp
		_boss_title.text = "%s  ·  阶段 %d  ·  %d / %d" % [boss_name, phase, hp, max_hp]
		_boss_hint.text = hint
	_boss_intro_shade.visible = intro > 0.0
	if _boss_intro_shade.visible:
		(_boss_intro_shade.material as ShaderMaterial).set_shader_parameter(&"strength", PixelCamera.intro_strength(intro))
	_boss_banner.visible = intro > 0.0 and not arriving.is_empty()
	if _boss_banner.visible:
		var rows := PackedStringArray()
		for name in arriving:
			rows.append("%s  ·  降临" % name)
		_boss_banner.text = "\n".join(rows)
		var height := maxf(22.0, _boss_banner.get_minimum_size().y + 2.0)
		var top := -19.0 - (height - 22.0) * 0.5
		_boss_banner.offset_top = top
		_boss_banner.offset_bottom = top + height
	_stardust.text = "星辰粉尘 %d" % stardust


func show_run_result(won: bool, abyss: bool, seconds: int, kills: int, bosses: int, reward: Dictionary[StringName, int], extra_minutes: int, final_cleared: bool, saved: bool, mode_name := "", cause := "", daily_time := "", deadline_reached := false, abyss_bounty := 0) -> void:
	prompt.hide()
	_boss_intro_shade.hide()
	_boss_banner.hide()
	_painted_boss_cues.hide()
	var outcome := "通关" if won else ("超时" if deadline_reached and not abyss else "挑战结束")
	_result_title.text = "%s  ·  %s" % [mode_name if not mode_name.is_empty() else ("深渊" if abyss else "标准"), outcome]
	@warning_ignore("integer_division")
	var duration := "%02d:%02d" % [seconds / 60, seconds % 60] if daily_time.is_empty() else daily_time
	_result_stats.text = "%s %s    击败 %d    首领 %d" % ["用时" if won and not daily_time.is_empty() else "存活", duration, kills, bosses]
	if not cause.is_empty():
		_result_stats.text += "\n倒下原因 · " + cause
	elif abyss and deadline_reached and not final_cleared:
		_result_stats.text += "\n已达时限 · 未击败最终首领"
	_result_award.text = _stardust_result_text(reward, extra_minutes, final_cleared) if saved else "存档写入失败\n恢复写入后，再重试退出或重开"
	if saved and abyss_bounty > 0:
		_result_award.text += "\n深渊赏金 +%d 金币" % abyss_bounty
	_result.show()


func _stardust_result_text(reward: Dictionary[StringName, int], extra_minutes: int, final_cleared: bool) -> String:
	var message := "获得 %d 星辰粉尘" % reward[&"total"]
	if extra_minutes > 0:
		message += "  ·  深渊 +%d%%" % (extra_minutes * 50)
	message += "\n存活与击败 %d  ·  首领 %d" % [reward[&"base"], reward[&"boss"]]
	var bonuses: PackedStringArray = []
	if reward[&"victory"] > 0:
		bonuses.append("通关 %d" % reward[&"victory"])
	if reward[&"final_clear"] > 0:
		bonuses.append("最终首领奖励 %d" % reward[&"final_clear"])
	if reward[&"abyss"] > 0:
		bonuses.append("深渊加成 %d" % reward[&"abyss"])
	if not bonuses.is_empty():
		message += "\n" + "  ·  ".join(bonuses)
	if final_cleared:
		message += "\n已记录真结局与加雷斯圣铠解锁"
	return message


func show_result_backup_warning() -> void:
	_result_award.text += "\n主存档已保存 · 备用存档未更新"


func _build_result_panel() -> void:
	var style := _bar_style(Color("#232122"))
	style.set_border_width_all(1)
	style.border_color = Color("#bba27d")
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	_result.add_theme_stylebox_override("panel", style)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.custom_minimum_size = Vector2(250, 98)
	center.add_child(_result)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	_result.add_child(list)
	_result_title = _result_line(list, "", 16, CREAM)
	_result_stats = _result_line(list, "", 8, MUTED)
	_result_award = _result_line(list, "", 8, Color("#f7d783"))
	_result_controls = _result_line(list, "", 8, CREAM)
	_result.hide()


func _result_line(list: VBoxContainer, value: String, size: int, tint: Color) -> Label:
	var label := _label(value, size, tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(label)
	return label


func set_sand_blind(remaining: float) -> void:
	_sand_blind_hint.visible = remaining > 0.0
	if _sand_blind_hint.visible:
		_sand_blind_hint.text = "沙暴盲 · 索敌受扰 %d 秒" % ceili(remaining)


func set_witch_status(hint: String) -> void:
	_witch_status.visible = not hint.is_empty()
	_witch_status.text = hint


func set_economy(hint: String, compasses: int, bonus_seconds: int) -> void:
	_landmark_hint.visible = not hint.is_empty()
	_landmark_hint.text = hint
	var notices := PackedStringArray()
	if compasses > 0:
		notices.append("Q / Y 气象罗盘×%d" % compasses)
	if bonus_seconds > 0:
		notices.append("双倍经验 %ds" % bonus_seconds)
	_inventory.text = "\n".join(notices)
	_inventory.visible = not notices.is_empty()


func set_merchant_hint(hint: String) -> void:
	_merchant_hint.visible = not hint.is_empty()
	_merchant_hint.text = hint


func show_guide_applied(offset: Vector3, elapsed: float) -> void:
	_guide_confirm = "已偏移 " + Biomes.bearing_text(offset, Storm.GUIDE_DISTANCE)
	_guide_confirm_until = elapsed + 2.5


func set_coins(amount: int, revival := false) -> void:
	_coins.text = "金币 %d%s" % [amount, " · 复活×1" if revival else ""]


func show_notice(message: String, elapsed: float, seconds := 3.0) -> void:
	if elapsed == _evolution_notice_at and Engine.get_process_frames() == _evolution_notice_frame:
		return
	evolution.text = message
	_evolution_ends = elapsed + seconds


func show_progress_save_error() -> void:
	evolution.text = "进度未保存 · 已保留对局"
	evolution.show()
	_evolution_ends = INF


func show_evolution(weapon: String, elapsed: float) -> void:
	_evolution_notice_at = elapsed
	_evolution_notice_frame = Engine.get_process_frames()
	evolution.text = "武器进化  ·  %s" % weapon
	_evolution_ends = elapsed + 3.0
	if elapsed - _evolution_at >= EVOLUTION_SECONDS:
		_evolution_at = elapsed


func _update_evolution_burst(elapsed: float, alive: bool) -> void:
	var age := elapsed - _evolution_at
	_evolution_burst.visible = alive and age >= 0.0 and age < EVOLUTION_SECONDS
	if not _evolution_burst.visible:
		return
	var glow := _evolution_burst.material as ShaderMaterial
	glow.set_shader_parameter(&"progress", age / EVOLUTION_SECONDS)
	glow.set_shader_parameter(&"global_strength", 0.0 if _meteor_flash.visible else 1.0)
	glow.set_shader_parameter(&"center", player_silhouette.position)
	glow.set_shader_parameter(&"canvas_size", get_viewport().get_visible_rect().size)


func set_overlays(paused: bool, show_build: bool, build: RunBuild, passive_cursor: int) -> void:
	pause_text.visible = paused
	equipment.visible = show_build and not paused and not prompt.visible
	equipment.get_parent().visible = equipment.visible
	_equipment_spells.get_parent().visible = equipment.visible
	if equipment.visible:
		_update_equipment(build, passive_cursor)
	_layout_boss_for_equipment(equipment.visible and _boss_bar.visible)


func _layout_boss_for_equipment(compact: bool) -> void:
	_boss_compact.visible = compact
	_control_hint.visible = not compact
	_boss_bar.offset_top = -5 if compact else -30
	_boss_bar.offset_bottom = -2 if compact else -26
	_boss_backdrop.offset_left = -232 if compact else -116
	_boss_backdrop.offset_right = 232 if compact else 116
	_boss_backdrop.offset_bottom = 0 if compact else -23
	if compact:
		_boss_backdrop.offset_top = -22
		var title := _boss_title.text
		if _secondary_boss_attack.visible:
			# The compact health bar already conveys HP. Keep room for both instructions.
			title = title.get_slice("  ·  ", 0)
		_boss_compact.text = title + ("  /  " + _boss_hint.text if _boss_hint.visible else "")
		if _secondary_boss_attack.visible:
			_boss_compact.text += "  /  " + _secondary_boss_attack.text
			_secondary_boss_attack.hide()
		_boss_title.hide()
		_boss_hint.hide()


func _make_equipment_label(right: bool) -> Label:
	var panel := _scrim(Vector2(-212 if right else 8, 112), Vector2(204, 135), right)
	panel.color = Color(0.08, 0.10, 0.13, 0.98)
	panel.hide()
	var label := _label("", 8, CREAM)
	label.add_theme_constant_override("line_spacing", -1)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 6
	label.offset_right = -6
	label.offset_top = 3
	label.offset_bottom = -3
	return label


func _update_equipment(build: RunBuild, passive_cursor: int) -> void:
	var passives := PackedStringArray()
	var has_active_evolution := false
	for id in build.passives:
		var item := "%d %s Lv.%d" % [passives.size() + 1, build.title(id), build.passives[id]]
		if build.evolution_using(id) != &"":
			item += "◆"
			has_active_evolution = true
		passives.append("【%s】" % item if passives.size() == passive_cursor else item)
	equipment.text = "%s · Lv.%d\n天赋：%s\n被动 %d/%d\n%s" % [
		_equipment_hero, build.level, _equipment_trait, passives.size(), RunBuild.MAX_SLOTS, _equipment_rows(passives, 2, "暂无被动"),
	]
	if has_active_evolution:
		equipment.text += "\n◆ 卸下会解除进化"
	if not passives.is_empty():
		equipment.text += "\nTab+数字 / LB+←→、A 卸下"
	var spells := PackedStringArray()
	for id in build.weapons:
		var name: String = RunBuild.WEAPONS[id][2] if build.evolved(id) else build.title(id)
		spells.append("%s Lv.%d" % [name, build.weapons[id]])
	var perks := PackedStringArray()
	for id in build.perks:
		perks.append(build.title(id).trim_prefix("元素融合："))
	_equipment_spells.text = "法术 %d/%d\n%s\n本局词条\n%s" % [
		spells.size(), RunBuild.MAX_SLOTS, _equipment_rows(spells, 2, "暂无法术"), _equipment_rows(perks, 3, "暂无词条"),
	]


func _equipment_rows(names: PackedStringArray, columns: int, empty: String) -> String:
	if names.is_empty():
		return empty
	var rows := PackedStringArray()
	for start in range(0, names.size(), columns):
		rows.append(" / ".join(names.slice(start, start + columns)))
	return "\n".join(rows)


func _banner(text: String, size: int, tint: Color, preset: Control.LayoutPreset, y: int) -> Label:
	var label := _label(text, size, tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	label.offset_left = -236
	label.offset_right = 236
	label.offset_top = y
	label.offset_bottom = y + size + 3
	return label


func _right_notice(tint: Color, y: int) -> Label:
	var label := _label("", 8, tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	label.offset_left = -145
	label.offset_right = -11
	label.offset_top = y
	label.offset_bottom = y + 11
	return label


func _label(text: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	PixelUi.style(label, size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 1)
	return label


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style
