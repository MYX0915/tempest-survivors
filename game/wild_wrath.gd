extends "res://game/boss_actor.gd"

const Storm = preload("res://game/storm.gd")
const Element = preload("res://game/wrath_element.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const HEALTH := 10000
const SPLIT_AT := 7000
const RAGE_AT := 4000
const RAGE_STRIKE_RADIUS := 1.15
const RAGE_STRIKE_WINDUP := 0.65
const BARRAGE_WINDUP := 0.50
const BARRAGE_OFFSETS := [-0.21, 0.0, 0.21]
const BARRAGE_SPEED := 5.8
const BARRAGE_LIFETIME := 3.5
const REFLECTION_HINT_SECONDS := 0.9
const RAGE_STORMS: Array[StringName] = [Storm.METEOR, Storm.THUNDER, Storm.TORNADO, Storm.QUAKE]
const BOLT_COLORS := [Color("#ff754a"), Color("#b8e9fb"), Color("#59b9fa"), Color("#bf86ee")]
const PARTICLE_COLORS := [Color("#d5f3e4"), Color("#fd893f"), Color("#d3ad70"), Color("#60c9f5")]

var _order: Array[int] = [0, 1, 2, 3]
var _elements: Array[Element] = []
var _cursor := 0
var _focus: Ring
var _storm_at := 0.0
var _rage_started := false
var _rage_strike: Ring
var _rage_strike_at: float
var _rage_strike_center: Vector3
var _cast_at := 0.0
var _barrage: Node3D
var _barrage_origin: Vector3
var _barrage_heading: Vector3
var _attack := 0
var _motes: MultiMeshInstance3D
var _pair: Array[StringName] = []
var _reflection_amount := 0
var _reflection_hint_until := 0.0


func setup(arena: Node) -> void:
	_arena = arena
	configure(&"gargoyle_lord")
	kind = &"wild_wrath"
	encounter_id = kind
	title = "荒野之怒"
	dust_reward = 0
	chest_items.assign([RunBuild.STORM_EYE, RunBuild.CORE, RunBuild.FROST, RunBuild.TIDE])
	max_hp = HEALTH
	hp = HEALTH
	collision_mask = 0
	sprite.hide()
	set_sprite_height(1.25)
	_storm_at = arena._time + 1.0
	_cast_at = arena._time + 1.7
	var variants := [[Storm.METEOR, Storm.TORNADO], [Storm.THUNDER, Storm.QUAKE], [Storm.ACID, Storm.MAGMA]]
	_pair.assign(variants[arena._rng.randi_range(0, variants.size() - 1)])
	_make_motes()


func invulnerable() -> bool:
	return phase == 2 and _cursor < _order.size()


func airborne() -> bool:
	return true


func incoming_limit(amount: int) -> int:
	if phase == 1:
		return mini(amount, maxi(0, hp - SPLIT_AT))
	if phase == 2:
		return mini(amount, maxi(0, hp - RAGE_AT))
	return amount


func after_damage() -> void:
	if phase == 1 and hp <= SPLIT_AT:
		_begin_split()
	elif phase == 2 and not invulnerable() and hp <= RAGE_AT:
		_clear_barrage()
		phase = 3
		_storm_at = _arena._time
		_cast_at = _arena._time + 0.6
		_arena._hud.show_notice("荒野之怒 · 终极天灾", _arena._time)


func objective_hint() -> String:
	if not invulnerable():
		if is_instance_valid(_rage_strike):
			return "近身重击 · 离开警示圈"
		if is_instance_valid(_barrage):
			return "弹幕将至 · 横移躲开"
		if phase == 3 and _arena._time < _reflection_hint_until:
			return "天灾反伤 · −%d 生命" % _reflection_amount
		return "承受天灾可反击首领" if phase == 3 else ""
	var labels := PackedStringArray()
	for i in range(_cursor, _order.size()):
		labels.append(Element.LABELS[_order[i]])
	var echo := exposed_element()
	if echo == null:
		return "依序击破：%s" % " › ".join(labels)
	return "依序击破：%s · %d/%d" % [" › ".join(labels), echo.hp, echo.max_hp]


func note_reflection(amount: int) -> void:
	_reflection_amount = amount
	_reflection_hint_until = _arena._time + REFLECTION_HINT_SECONDS
	var origin: Vector3 = _arena._player.sprite.global_position
	var target := position + Vector3.UP * 1.1
	_arena._hud.final_reflection_arcs.emit_strike(origin, PackedVector3Array([target]), _arena._time)


func warning_ring() -> Ring:
	return _focus if invulnerable() else _rage_strike


func exposed_element() -> Element:
	if not invulnerable():
		return null
	var echo := _elements[_order[_cursor]]
	return echo if is_instance_valid(echo) and echo.hp > 0 and echo.vulnerable else null


func element_defeated(element: Element) -> void:
	if _cursor >= _order.size() or element.element != _order[_cursor]:
		return
	_cursor += 1
	_set_vulnerable_element()
	if not invulnerable():
		_cast_at = _arena._time + 0.4
		_storm_at = _arena._time + 4.0
		_arena._hud.show_notice("元素屏障瓦解", _arena._time)


func tick(delta: float, target: Vector3) -> void:
	_draw_motes()
	if invulnerable():
		_update_elements(delta, target)
		advance(Vector3.ZERO, 0.0, delta)
		return
	if stun_time > 0.0 or _arena._time < frozen_until:
		_clear_rage_strike()
		_clear_barrage()
		advance(Vector3.ZERO, 0.0, delta)
		return
	if _arena._time >= _storm_at:
		_cast_disasters()
	if phase == 3 and not is_instance_valid(_barrage) and _tick_rage_strike(target):
		advance(Vector3.ZERO, 0.0, delta)
		return
	if _tick_barrage(target):
		advance(Vector3.ZERO, 0.0, delta)
		return
	var relative := target - position
	var travel := relative.normalized()
	var rain: bool = _arena._rain_at(position)
	if phase < 3:
		var side := travel.cross(Vector3.UP)
		travel = (side + travel * clampf((relative.length() - 4.6) * 0.8, -1.2, 1.2)).normalized()
	advance(travel, (6.7 if phase == 3 else 3.3) * (1.31 if rain else 1.0), delta)


func _tick_rage_strike(target: Vector3) -> bool:
	if is_instance_valid(_rage_strike):
		if _arena._time >= _rage_strike_at:
			paint_release_at = _arena._time
			_clear_rage_strike()
			cooldown = 0.95
			var in_reach := target.distance_squared_to(_rage_strike_center) <= RAGE_STRIKE_RADIUS * RAGE_STRIKE_RADIUS
			if in_reach and (target == _rage_strike_center or not _arena._wall_between(_rage_strike_center, target)):
				_arena._hurt_player(50, self, &"wrath_strike")
		return true
	if cooldown > 0.0 or target.distance_squared_to(position) > RAGE_STRIKE_RADIUS * RAGE_STRIKE_RADIUS:
		return false
	_rage_strike_center = position.slide(Vector3.UP)
	_rage_strike_at = _arena._time + RAGE_STRIKE_WINDUP
	_rage_strike = make_marker(_rage_strike_center, RAGE_STRIKE_RADIUS, Color("#ffad78"))
	return true


func _clear_rage_strike() -> void:
	if is_instance_valid(_rage_strike):
		_rage_strike.hide()
		_rage_strike.queue_free()
		_rage_strike = null


func clear_ground_attacks() -> void:
	_clear_rage_strike()
	_clear_barrage()


func _cast_disasters() -> void:
	var kinds := RAGE_STORMS if phase == 3 else _pair
	var entering_rage := phase == 3 and not _rage_started
	for kind in kinds:
		if entering_rage or not _arena._has_disaster(kind):
			_arena._start_disaster(kind)
	_rage_started = phase == 3
	_storm_at = _arena._time + (12.0 if phase == 3 else 17.0)


func _tick_barrage(target: Vector3) -> bool:
	if is_instance_valid(_barrage):
		if _arena._time + 0.0001 >= _cast_at:
			paint_release_at = _arena._time
			release_attack_bolts()
			var tint: Color = BOLT_COLORS[_attack % BOLT_COLORS.size()]
			for offset in BARRAGE_OFFSETS:
				var direction := _barrage_heading.rotated(Vector3.UP, offset)
				_arena._enemy_director.launch_bolt(_arena, _barrage_origin, direction, 50, tint, BARRAGE_SPEED, BARRAGE_LIFETIME, true, self, &"wrath_barrage")
			_attack += 1
			_clear_barrage()
			_cast_at = _arena._time + (2.1 if phase == 3 else 3.4)
		return true
	if _arena._time < _cast_at - BARRAGE_WINDUP:
		return false
	return _begin_barrage(target)


func _begin_barrage(target: Vector3) -> bool:
	if not reserve_attack_bolts(BARRAGE_OFFSETS.size()):
		return false
	_barrage_origin = position.slide(Vector3.UP)
	_barrage_heading = _barrage_origin.direction_to(target.slide(Vector3.UP))
	if _barrage_heading.is_zero_approx():
		_barrage_heading = Vector3.BACK
	_cast_at = _arena._time + BARRAGE_WINDUP
	var tint: Color = BOLT_COLORS[_attack % BOLT_COLORS.size()]
	_barrage = make_attack_lanes(_barrage_origin, _barrage_heading, BARRAGE_OFFSETS, BARRAGE_SPEED * BARRAGE_LIFETIME, tint)
	return true


func _clear_barrage() -> void:
	release_attack_bolts()
	if is_instance_valid(_barrage):
		_barrage.hide()
		_barrage.queue_free()
		_barrage = null


func _begin_split() -> void:
	_clear_barrage()
	phase = 2
	for i in range(_order.size() - 1, 0, -1):
		var swap: int = _arena._rng.randi_range(0, i)
		var item := _order[i]
		_order[i] = _order[swap]
		_order[swap] = item
	for i in range(4):
		var angle := TAU * i / 4.0
		var offset := Vector3(cos(angle), 0, sin(angle)) * 3.0
		var at: Vector3 = _arena._open_wave_position(position, offset)
		var echo := Element.new()
		echo.setup(i)
		if _arena._art_preview != null:
			Painted.style_sprite(echo.sprite, Painted.part(&"wrath_element"), 0.91)
		echo.position = at.slide(Vector3.UP)
		echo.next_shot = _arena._time + 1.2 + i * 0.36
		_arena.add_child(echo)
		_arena._enemies.append(echo)
		_elements.append(echo)
	_focus = Ring.new()
	_focus.configure(0.78, Color("#fff1ad"))
	_arena.add_child(_focus)
	_set_vulnerable_element()


func _set_vulnerable_element() -> void:
	for echo in _elements:
		if is_instance_valid(echo) and echo.hp > 0:
			echo.presentation(_cursor < _order.size() and echo.element == _order[_cursor])
	_update_focus()


func _update_focus() -> void:
	if not is_instance_valid(_focus):
		return
	if not invulnerable():
		_focus.queue_free()
		_focus = null
		return
	var echo := exposed_element()
	if echo != null:
		_focus.position = echo.position + Vector3.UP * 0.036


func _update_elements(delta: float, target: Vector3) -> void:
	for echo in _elements:
		if not is_instance_valid(echo) or echo.hp <= 0:
			continue
		var towards := echo.position.direction_to(target)
		var ring := towards.cross(Vector3.UP) + towards * clampf((echo.position.distance_to(target) - 4.8) * 0.5, -1.5, 1.5)
		var can_cast: bool = echo.stun_time <= 0.0 and _arena._time >= echo.frozen_until
		echo.advance(ring.normalized() if can_cast else Vector3.ZERO, 2.05, delta)
		if can_cast and _arena._time >= echo.next_shot and _arena._enemy_director.launch_bolt(
			_arena, echo.position, towards, 16, BOLT_COLORS[echo.element], 5.2, 2.5, true, echo):
			echo.next_shot = _arena._time + 5.0
	_update_focus()


func _make_motes() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.13, 0.13, 0.13)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = 60
	_motes = MultiMeshInstance3D.new()
	_motes.multimesh = batch
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)
	_draw_motes()


func _draw_motes() -> void:
	var time: float = _arena._time
	for index in range(60):
		var band := index % 4
		var angle := index * 2.39996 + time * (1.7 + float(band) * 0.35)
		var r := 0.24 + float(index % 13) * 0.088
		var scale_factor := 1.3 if phase == 3 else 1.0
		var point := Vector3(cos(angle) * r, 0.35 + float(index % 17) * 0.081 + sin(angle * 2.0) * 0.18, sin(angle) * r) * scale_factor
		_motes.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, point))
		var tint: Color = PARTICLE_COLORS[band].darkened(0.53) if invulnerable() else PARTICLE_COLORS[band]
		_motes.multimesh.set_instance_color(index, tint)


func painted_telegraph(now: float) -> String:
	if invulnerable():
		return ""
	if is_instance_valid(_rage_strike) and now < _rage_strike_at:
		return "荒野之怒 · 终极重击｜离开震圈"
	if is_instance_valid(_barrage):
		return "荒野之怒 · 弹幕｜避开射线"
	return ""
